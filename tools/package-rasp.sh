#!/bin/sh
# Stage the RASP parser for Chezweb, without a compiler or SBCL installation.
set -eu
cd "$(dirname "$0")/.."
root=$PWD
case $(uname -s) in MINGW*|MSYS*|CYGWIN*) arch=x86_64_windows;; *) arch=$(uname -m)_$(uname -s | tr '[:upper:]' '[:lower:]');; esac
stage=build/dist/sbcl-rasp
mkdir -p build/dist
[ ! -e "$stage" ] || mv "$stage" "$(mktemp -d build/dist/previous.XXXXXX)/sbcl-rasp"
mkdir -p "$stage/rasp/bin/$arch" "$stage/rasp/tag" "$stage/rasp/morph" "$stage/rasp/prob"
cp INSTALL.md "$stage/"
cp rasp/COPYING rasp/COPYING.LESSER "$stage/rasp/"
cp -R rasp/scripts "$stage/rasp/"
cp -R rasp/tag/auxiliary_files "$stage/rasp/tag/"
mkdir -p "$stage/rasp/valex"
cp rasp/valex/valex-lrec5.lex rasp/valex/COPYING "$stage/rasp/valex/"
cp rasp/morph/verbstem.list "$stage/rasp/morph/"
cp -R rasp/prob/code rasp/prob/data "$stage/rasp/prob/"
cp rasp/prob/patch*.lsp "$stage/rasp/prob/"
for name in sentence token label morpha gde-sbcl; do
 program=rasp/bin/$arch/$name
 if [ -f "$program.exe" ]; then cp "$program.exe" "$stage/rasp/bin/$arch/"; else cp "$program" "$stage/rasp/bin/$arch/"; fi
done
find "$stage" -type d -name bkp -prune -exec rm -rf {} +
case $(uname -s) in
 MINGW*|MSYS*)
  ldd "$stage/rasp/bin/$arch/"* | awk '$3 ~ /^\/ucrt64\// {print $3}' | sort -u > build/dist/dlls.txt
  while IFS= read -r dll; do cp "$dll" "$stage/rasp/bin/$arch/"; done < build/dist/dlls.txt
  cp -R /ucrt64/share/licenses "$stage/runtime-licenses"
  ;;
esac
printf 'Package: %s\n' "$stage"
