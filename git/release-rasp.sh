#!/bin/sh
# Publish tested parser archives from CI's dist/ directory.
set -eu
cd "$(dirname "$0")/.."
version=$(tr -d '\r\n' < VERSION)
tag=v$version
repo=FemtoEmacs/sbcl-rasp
if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
 echo "$tag already exists; leaving its files unchanged."
 exit 0
fi
for file in rasp-linux-amd64.tar.gz rasp-linux-arm64.tar.gz rasp-windows-amd64.zip; do test -s "dist/$file"; done
git archive --format=tar.gz --prefix="sbcl-rasp-$version/" HEAD > "dist/rasp-$version-source.tar.gz"
(cd dist && sha256sum ./* > SHA256SUMS)
sha=$(git rev-parse HEAD)
gh release create "$tag" -R "$repo" --draft --target "$sha" --title "RASP $version" --notes-file INSTALL.md
gh release upload "$tag" -R "$repo" dist/*
gh release edit "$tag" -R "$repo" --draft=false --prerelease=false --latest
