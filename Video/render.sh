#!/bin/bash
# Run Scripts/test.sh first to build the local Rectangle module.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build/Film"
debug="$PWD/.build/Tests/Build/Products/Debug"
include="$PWD/.build/Tests/SourcePackages/checkouts/MASShortcut/Framework/include"
bin="$debug/Windows.app/Contents/MacOS"
mkdir -p "$out"
echo "module MASShortcut { header \"$include/Shortcut.h\" export * }" > "$out/MASShortcut.modulemap"
sips -s format png -Z 1840 Site/madeira.svg --out "$out/madeira.png" >/dev/null
cp Video/Film.swift "$out/main.swift"
swiftc -O -I "$debug" -I "$include" -Xcc -fmodule-map-file="$out/MASShortcut.modulemap" \
    -Xlinker -rpath -Xlinker "$bin" "$bin/Windows.debug.dylib" "$out/main.swift" Video/Arrangement.swift -o "$out/Film"
if [[ "${1:-}" == "frames" ]]; then
    shift
    "$out/Film" "$@"
    exit
fi
for film in ${FILM:-Windows Arrange}; do
    case "$film" in
        Windows) frames=1110 ;;
        Arrange) frames=1140 ;;
        *) exit 1 ;;
    esac
    for lang in pt-BR en; do
        FILM="$film" "$out/Film" "$lang" | ffmpeg -loglevel warning -y -f rawvideo -pix_fmt bgra -s 1440x1440 -framerate 60 -i - \
            -vf "scale=1080:1080:flags=lanczos:out_color_matrix=bt709,format=yuv420p" \
            -c:v libx264 -threads 5 -crf 15 -preset fast -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
            -movflags +faststart "$out/$film-$lang.tmp.mp4"
        test "$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$out/$film-$lang.tmp.mp4")" = "$frames"
        mv "$out/$film-$lang.tmp.mp4" "$out/$film-$lang.mp4"
    done
done
