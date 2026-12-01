#ifndef SCHEMER_NATIVE_HOST_H
#define SCHEMER_NATIVE_HOST_H
#include <stddef.h>
typedef struct sc_module sc_module;
typedef char *(*sc_editor_fn)(const char *, void *);
sc_module *sc_module_open(const unsigned char *, size_t, sc_editor_fn, void *, char **);
void sc_module_set_input(sc_module *, const char *);
int sc_module_run(sc_module *, int, char **, char **, char **);
void sc_module_close(sc_module *);
/* Machine code kept for many instances, and saved in a directory (NULL:
 * not saved) so that the next start need not make it again. */
typedef struct sc_code sc_code;
sc_code *sc_code_load(const unsigned char *, size_t, const char *, char **);
sc_module *sc_module_open_code(sc_code *, sc_editor_fn, void *, char **);
void sc_code_free(sc_code *);
#endif
