#!/bin/bash
# Package a local demo with downloads, never an upload.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build/Site"
package="Windows-0.2.22-universal.dmg"
release="$PWD/build/Notarized"
(cd "$release" && shasum -a 256 -c "$package.sha256")
Scripts/check-dmg.sh "$release/$package" --notarized
stage=$(mktemp -d "$PWD/build/site-stage.XXXXXX")
cp "$release/$package" "$release/$package.sha256" "$stage/"
cp Site/* "$stage/"
for locale in pt-BR en; do
    for film in Windows Arrange; do
        movie="build/Film/$film-$locale.mp4"
        if [[ ! -s "$movie" ]]; then
            echo "Run Video/render.sh first to generate all demo videos." >&2
            exit 1
        fi
        cp "$movie" "$stage/"
    done
done
chmod 755 "$stage"
chmod 644 "$stage"/*
# A clean destination keeps all older, unnotarized downloads off the site.
if [[ -d "$out" ]]; then
    backup=$(mktemp -d "$PWD/.build/previous-site.XXXXXX")
    mv "$out" "$backup/Site"
fi
mv "$stage" "$out"
echo "$out/index.html"
# Byte ranges let the browser seek and resume at the same point in the other language.
if [[ "${1:-}" == "--serve" ]]; then
    ruby -run -e httpd -- --bind-address=127.0.0.1 --port="${PORT:-8341}" "$out"
fi
