#!/bin/sh
# Compare real parser output after CRLF from every native pipeline stage.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/rasp-crlf.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
case $(uname -s) in
 MINGW*|MSYS*|CYGWIN*) arch=x86_64_windows; native_root=$(cygpath -m "$root");;
 *) arch=$(uname -m)_$(uname -s | tr '[:upper:]' '[:lower:]'); native_root=$root;;
esac
export RASP_CRLF_BIN="$root/bin/$arch" RASP_CRLF_DATA="$native_root"
cat > "$work/wrapper" <<'WRAPPER'
#!/bin/sh
case "$0" in
 */sentence) "$RASP_CRLF_BIN/sentence" "$@";;
 */token) "$RASP_CRLF_BIN/token" "$@";;
 */tag) "$RASP_CRLF_BIN/label" - B1 b C1 N W t "$RASP_CRLF_DATA/tag/auxiliary_files/slb.trn" d "$RASP_CRLF_DATA/tag/auxiliary_files/seclarge-c2s.lex" j "$RASP_CRLF_DATA/tag/auxiliary_files/unkstats-seclarge" m "$RASP_CRLF_DATA/tag/auxiliary_files/tags.map" O60;;
 */morph) "$RASP_CRLF_BIN/morpha" -atf "$RASP_CRLF_DATA/morph/verbstem.list";;
esac | awk '{printf "%s\r\n", $0}'
WRAPPER
chmod +x "$work/wrapper"
for stage in sentence token tag morph; do cp "$work/wrapper" "$work/$stage"; done
printf 'The cats ran.\n' | bash "$root/scripts/rasp.sh" -p '-o gt' > "$work/lf"
grep -q ncsubj "$work/lf"
for stage in sentence token tag morph all; do
 case "$stage" in
 sentence) set -- "rasp_sentence=$work/sentence";;
 token) set -- "rasp_tokenise=$work/token";;
 tag) set -- "rasp_tag=$work/tag";;
 morph) set -- "rasp_morph=$work/morph";;
 all) set -- "rasp_sentence=$work/sentence" "rasp_tokenise=$work/token" "rasp_tag=$work/tag" "rasp_morph=$work/morph";;
 esac
 printf 'The cats ran.\n' | env "$@" bash "$root/scripts/rasp.sh" -p '-o gt' > "$work/crlf"
 cmp "$work/lf" "$work/crlf"
 echo "PASS CRLF $stage output produces the same nonempty parse as LF"
done
