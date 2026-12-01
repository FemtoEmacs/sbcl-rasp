/* Native compiled Scheme bridge. Legacy editor objects stay in femtoscheme;
 * compatible Scheme executes in Wasmtime. The compiler runs in this process,
 * in an instance of its own; no shell or process is used for compilation. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include "llt/llt.h"
#include "flisp.h"
#include "../schemer/native-host.h"
static unsigned compiled_count, executed_count, callback_count;
typedef struct module {int id;sc_module *wasm;struct module *next;} module;
typedef struct cache {char *request;unsigned char *bytes;size_t size;struct cache *next;} cache;
static module *modules;static cache *cache_head;static int next_id;
static char *readfile(const char *path,size_t *size){FILE *f=fopen(path,"rb");if(!f)return NULL;char *s=NULL;size_t cap=0,n=0;char b[8192];size_t k;while((k=fread(b,1,sizeof b,f))){if(n+k+1>cap){cap=(n+k+1)*2;s=realloc(s,cap);if(!s)abort();}memcpy(s+n,b,k);n+=k;}int bad=ferror(f);fclose(f);if(bad){free(s);return NULL;}if(!s)s=malloc(1);s[n]=0;if(size)*size=n;return s;}
static char *editor_request(const char *text,void *user){(void)user;callback_count++;value_t s=cvalue_static_cstring(text);value_t result=fl_applyn(1,symbol_value(symbol("schemer-editor-request")),s);return strdup(cvalue_data(result));}
static value_t response(int ok,const char *value,const char *output,int id){value_t r=FL_NIL;fl_gc_handle(&r);r=fl_cons(fixnum(id),r);r=fl_cons(string_from_cstr(output?output:""),r);r=fl_cons(string_from_cstr(value?value:""),r);r=fl_cons(ok?FL_T:FL_F,r);fl_free_gc_handles(1);return r;}
/* The compiler runs in this process, in a Wasmtime instance of its own:
 * no editor callback, and no file but its request.  Its machine code is
 * made (or loaded, already saved, from schemer/) once per session
 * (sc_code_load); every request gets a fresh instance of it, so that one
 * compilation cannot see another's state. */
static sc_code *compiler;
static int nibble(char c){return c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:-1;}
static int compile_request(const char *request,unsigned char **bytes,size_t *size,char **error){
 if(!compiler){
  value_t install=symbol_value(symbol("*install-dir*"));
  const char *root=install==UNBOUND?".":cvalue_data(install);
  char path[4096],directory[4096];size_t n=0;
  snprintf(path,sizeof path,"%s/schemer/compiler.wasm",root);
  snprintf(directory,sizeof directory,"%s/schemer",root);
  char *wasm=readfile(path,&n);
  if(!wasm){*error=strdup("Keep schemer/compiler.wasm beside the editor");return 0;}
  compiler=sc_code_load((unsigned char *)wasm,n,directory,error);
  free(wasm);
  if(!compiler)return 0;
 }
 char *value=NULL,*output=NULL,*failure=NULL;
 sc_module *m=sc_module_open_code(compiler,NULL,NULL,error);
 if(!m)return 0;
 sc_module_set_input(m,request);
 int ok=sc_module_run(m,0,&value,&output,&failure);
 if(!ok){
  /* what the compiler printed, then why it failed */
  size_t len=strlen(output?output:"")+strlen(failure?failure:"")+64;
  *error=malloc(len);
  snprintf(*error,len,"%s%s%s",output?output:"",output&&*output?"\n":"",failure?failure:"Compiled compiler failed");
 }else{
  size_t n=strlen(output);
  if(n<16||(n&1)||strncmp(output,"0061736d",8)){*error=strdup("Compiler did not return a WebAssembly module");ok=0;}
  else{
   *bytes=malloc(n/2);*size=n/2;
   if(!*bytes)abort();
   for(size_t k=0;k<n&&ok;k+=2){
    int hi=nibble(output[k]),lo=nibble(output[k+1]);
    if(hi<0||lo<0){*error=strdup("Invalid compiler output");ok=0;free(*bytes);*bytes=NULL;}
    else (*bytes)[k/2]=(unsigned char)(hi*16+lo);
   }
  }
 }
 sc_module_close(m);free(value);free(output);free(failure);
 return ok;
}
static value_t native_run(value_t *args,uint32_t n){
 argcount("native-schemer-run",n,2);char *request=strdup(tostring(args[0],"native-schemer-run"));int keep=args[1]!=FL_F;
 cache *c;for(c=cache_head;c&&strcmp(c->request,request);c=c->next){}
 char *error=NULL,*value=NULL,*output=NULL;if(!c){c=calloc(1,sizeof *c);c->request=request;if(!compile_request(request,&c->bytes,&c->size,&error)){value_t r=response(0,error,"",0);free(error);free(c->request);free(c);return r;}c->next=cache_head;cache_head=c;compiled_count++;}else free(request);
 sc_module *m=sc_module_open(c->bytes,c->size,editor_request,NULL,&error);int ok=m&&sc_module_run(m,0,&value,&output,&error);int id=0;
 if(ok){executed_count++;if(keep){module *p=calloc(1,sizeof *p);p->id=id=++next_id;p->wasm=m;p->next=modules;modules=p;m=NULL;}}
 value_t r=response(ok,ok?value:error,output,id);sc_module_close(m);free(error);free(value);free(output);return r;
}
static value_t native_invoke(value_t *args,uint32_t n){argcount("native-schemer-invoke",n,1);int id=tofixnum(args[0],"native-schemer-invoke");module *p;for(p=modules;p&&p->id!=id;p=p->next){}if(!p)return response(0,"Compiled procedure is no longer available","",0);char *error=NULL,*value=NULL,*output=NULL;int ok=sc_module_run(p->wasm,1,&value,&output,&error);if(ok)executed_count++;value_t r=response(ok,ok?value:error,output,id);free(error);free(value);free(output);return r;}
static value_t native_status(value_t *args,uint32_t n){(void)args;argcount("native-schemer-status",n,0);char s[256];snprintf(s,sizeof s,"Wasmtime / Schemer WasmGC: %u compilations, %u executions, %u editor callbacks",compiled_count,executed_count,callback_count);return string_from_cstr(s);}
static void cleanup(void){sc_code_free(compiler);compiler=NULL;while(modules){module *p=modules;modules=p->next;sc_module_close(p->wasm);free(p);}while(cache_head){cache *p=cache_head;cache_head=p->next;free(p->request);free(p->bytes);free(p);}}
void compiled_init(void){static builtinspec_t api[]={{"native-schemer-run",native_run},{"native-schemer-invoke",native_invoke},{"native-schemer-status",native_status},{NULL,NULL}};assign_global_builtins(api);atexit(cleanup);}
