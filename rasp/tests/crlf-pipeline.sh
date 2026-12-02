#!/bin/sh
# Compare real parser output with LF and Windows-style morphology output.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/rasp-crlf.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
case $(uname -s) in
 MINGW*|MSYS*|CYGWIN*) arch=x86_64_windows; native_root=$(cygpath -m "$root");;
 *) arch=$(uname -m)_$(uname -s | tr '[:upper:]' '[:lower:]'); native_root=$root;;
esac
cat > "$work/morph" <<'MORPH'
#!/bin/sh
"$RASP_CRLF_BINARY" -atf "$RASP_CRLF_DATA" | awk '{printf "%s\r\n", $0}'
MORPH
chmod +x "$work/morph"
printf 'The cats ran.\n' | bash "$root/scripts/rasp.sh" -p '-o gt' > "$work/lf"
printf 'The cats ran.\n' | RASP_CRLF_BINARY="$root/bin/$arch/morpha" RASP_CRLF_DATA="$native_root/morph/verbstem.list" rasp_morph="$work/morph" bash "$root/scripts/rasp.sh" -p '-o gt' > "$work/crlf"
grep -q ncsubj "$work/lf"
cmp "$work/lf" "$work/crlf"
echo 'PASS CRLF morphology output produces the same nonempty parse as LF'
