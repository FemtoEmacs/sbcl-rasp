#!/bin/bash

 ##############################################################################
 # Copyright 2002, 2006, 2011, 2012, 2017 John Carroll, Oeistein Andersen     #
 #                                                                            #
 # This file is part of RASP.                                                 #
 #                                                                            #
 # RASP is free software: you can redistribute it and/or modify it            #
 # under the terms of the GNU Lesser General Public License as published      #
 # by the Free Software Foundation, either version 3 of the License, or       #
 # (at your option) any later version.                                        #
 #                                                                            #
 # RASP is distributed in the hope that it will be useful,                    #
 # but WITHOUT ANY WARRANTY; without even the implied warranty of             #
 # MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the              #
 # GNU Lesser General Public License for more details.                        #
 #                                                                            #
 # You should have received a copy of the GNU Lesser General Public License   #
 # along with RASP.  If not, see <http://www.gnu.org/licenses/>.              #
 ##############################################################################

#
# Run the complete RASP toolkit: sentence boundary detector - tokeniser -
# ... - parser. Insert the appropriate value for the shell variable RASP
# right below this comment. Nothing else in the file should be changed.
#
# Example invocation:
#
# ./rasp.sh -m < README > README.parses
#

RASP=$(cd -- "$(dirname -- "$0")/.." && pwd)

# Chezweb's bundled Windows shell has OSTYPE but does not need uname.
case "$OSTYPE" in
 cygwin*|msys*|mingw*) arch=x86_64_windows;;
 *) arch=`uname -m | sed "s/i.86/ix86/"`_`uname -s | tr "[:upper:]" "[:lower:]"`
    if [ "$arch" = ix86_darwin ] && [ "$(sysctl -n hw.optional.x86_64)" = 1 ]; then arch=x86_64_darwin; fi;;
esac

tempf=/tmp/${USER:-${USERNAME:-rasp}}-$(basename -- "$0")-$$


if [ ! -d "$RASP" ]; then
  printf "%s: could not read RASP directory '%s'\n" "$0" "$RASP" > /dev/stderr
  exit 1
fi

# Retain intermediate text even in Chezweb's minimal shell, which has awk
# but may not include tee. All stages here are newline-delimited text.
save_stage() {
 if command -v tee >/dev/null 2>&1; then tee "$1";
 else awk -v file="$1" '{print; print > file}'; fi
}

# Process any command line options

debug="false"
tagout="O60"   # c2s: several tags per word by default; -1 restores one tag
parseopts=
wspans=
while getopts 1dhmp:wxX:t: opt
do
     case $opt in
     1) tagout="O36";;
     d) debug="true";;
     h) hardwrap="-h";;
     m) tagout="O60";;
     p) parseopts="$OPTARG";;
     t) tempf="$OPTARG";;
     w) wspans="-w";;
     x) xmlinput="-x";;
     X) xmlinput="-x"; psilothron="$OPTARG";;
     ?) echo "Usage: $0 [-1] [-d] [-h] [-m] [-p<parseopts>] [-w] [-x]";
        exit 1;;
     esac
done


if [ $debug = "true" ]; then
   parseopts=`echo $parseopts "-d"`
fi

# Native Windows tools need drive paths even when launched from Cygwin.
native_rasp=$RASP
case "$arch" in *_windows) native_rasp=$(cygpath -m "$RASP");; esac

# Quote default paths: home folders may contain spaces.
run_sentence() { if [ -n "${rasp_sentence:-}" ]; then $rasp_sentence $xmlinput $hardwrap; else "$RASP/bin/$arch/sentence" $xmlinput $hardwrap; fi; }
run_token() { if [ -n "${rasp_tokenise:-}" ]; then $rasp_tokenise $wspans; else "$RASP/bin/$arch/token" $wspans; fi; }
run_tag() {
 if [ -n "${rasp_tag:-}" ]; then $rasp_tag; else
  "$RASP/bin/$arch/label" - B1 b C1 N W \
   t "$native_rasp/tag/auxiliary_files/slb.trn" d "$native_rasp/tag/auxiliary_files/seclarge-c2s.lex" \
   j "$native_rasp/tag/auxiliary_files/unkstats-seclarge" m "$native_rasp/tag/auxiliary_files/tags.map" $tagout
 fi
}
run_morph() { if [ -n "${rasp_morph:-}" ]; then $rasp_morph; else "$RASP/bin/$arch/morpha" -atf "$native_rasp/morph/verbstem.list"; fi; }
run_parse() { if [ -n "${rasp_parse:-}" ]; then $rasp_parse; else "$RASP/scripts/rasp_parse.sh" $parseopts; fi; }

# XML handling
if [ "$psilothron" ]; then
  ${rasp_psilothron:-eval $RASP/xml/psilothron.perl $psilothron}
else
  cat
fi |

# Find sentence boundaries adding sentence-initial anchors ^, then tokenise.

run_sentence | tr -d '\r' |
run_token | tr -d '\r' | save_stage "$tempf.token" |

# Tag, either with single tag per word, or with multiple tags for increased
# robustness if -m command line option specified.
#
#  W tag turns on uncapatilised look up as captialised

run_tag | tr -d '\r' |
sed "s/&raspsquo;/'/g;" |
sed "s/&rasprsquo;/\xE2\x80\x99/g;" |
save_stage "$tempf.tag" |


# If multiple tags per word add wordforms to tag alternatives, else put
# sentences one to a line. Append part-of-speech tags to wordforms so morph
# can pick them up.

if [ $tagout = "O60" ]; then
  awk 'BEGIN{out=1}
    /^\^\^/  {out=1}
    /^\^ \^/ {out=0}
    out      {
               gsub(/_/,"\\&rasp_underscore;");
               print; next}
    {gsub(/\[\*\+\]/,"")
     if ($0 ~ /^<w(>| )/)
       {s1=match($0,"^(<w(>|[ ]+[^>]*>))+"); l1=RLENGTH;
        s2=match($0,"(</w(>|[ ]+[^>]*>))+"); l2=RLENGTH;
        ws=substr($0,s1,s2-1); w=substr($0,s1+l1,s2-s1-l1); we=substr($0,s2,l2); $0=substr($0,s2+l2+1)}
     else
       {ws=$1; w=$1; we=""; sub(/^[^ ]* /,"",$0)}
     for (i=1; i<=NF; i++) \
       {colon=match($i,/:[-0-9e.]*$/)
        tag=substr($i,1,colon-1)
        score=substr($i,colon+1)
        alt[ws "_" tag we]=score}
     printf "%s ",w
     for (x in alt) {printf "%s &rasp_colon;%s ",x,alt[x]; delete alt[x]}
     printf "\n"}'
else
  awk 'BEGIN{out=1}
    /^\^\^/  {if (!out) {printf "\n"}; out=1}
    /^\^ \^/ {if (!out) {printf "\n"}; out=0}
    out      {
               gsub(/_/,"\\&rasp_underscore;");
               print; next}
    {
     if ($0 ~ /^<w(>| )/)
       {tag=$NF;
        s2=match($0,"(</w(>|[ ]+[^>]*>))+"); l2=RLENGTH;
        printf "%s_%s%s ",substr($0,1,s2-1),tag,substr($0,s2,l2)}
     else
       {printf "%s_%s ",$1,$2}
    }
    END{if (!out) {printf "\n"}}'
fi | save_stage "$tempf.forms" | 

# Morph analyse

# Native Windows tools emit CRLF; the Lisp parser expects LF.
run_morph | tr -d '\r' |
sed 's/ &rasp_colon;/:/g; s/&rasp_underscore;/_/g' | save_stage "$tempf.data" |

# Run parser

run_parse

rasp_status=$?


# Remove intermediate files

if [ $debug = "false" ]; then
  rm -f "$tempf.token" "$tempf.tag" "$tempf.forms" "$tempf.data"
fi

exit $rasp_status
