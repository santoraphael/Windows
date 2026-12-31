#!/bin/bash
# Run locally in Terminal. Only Apple's own secure prompt handles the password.
set -euo pipefail
cd "$(dirname "$0")/.."
profile="${NOTARY_PROFILE:-Hypercube-Windows}"
name=Windows-0.2.23-universal.dmg
src="build/$name"
(cd build && shasum -a 256 -c "$name.sha256")
Scripts/check-dmg.sh "$src"
[[ "${1:-}" != --check ]] || exit 0
hash=$(shasum -a 256 "$src" | cut -d ' ' -f1)
state=".build/notary/$hash"
mkdir -p "$state" build/Notarized
if [[ -s "build/Notarized/$name" && -s "$state/$name" ]] && cmp -s "$state/$name" "build/Notarized/$name"; then
    (cd build/Notarized && shasum -a 256 -c "$name.sha256")
    Scripts/check-dmg.sh "build/Notarized/$name" --notarized
    exit 0
fi
if ! xcrun notarytool history --keychain-profile "$profile" > /dev/null; then
    if [[ ! -t 0 ]]; then exit 1; fi
    echo 'Para usar o Developer ID da Hypercube Labs, configure o acesso à Apple.'
    echo 'Use uma senha específica de app criada em https://account.apple.com/'
    read -r -p 'E-mail da conta Apple (Enter para cancelar) > ' apple
    [[ -n "$apple" ]] || exit 1
    xcrun notarytool store-credentials "$profile" --apple-id "$apple" --team-id 7HKPC39KG5
fi
if [[ ! -s "$state/submit.json" ]]; then
    xcrun notarytool submit "$src" --keychain-profile "$profile" --no-progress --output-format json > "$state/upload.tmp"
    plutil -extract id raw "$state/upload.tmp" >/dev/null
    mv "$state/upload.tmp" "$state/submit.json"
fi
id=$(plutil -extract id raw "$state/submit.json")
echo "Apple • $id"
xcrun notarytool wait "$id" --keychain-profile "$profile" --timeout 30m || echo 'Consultando status…'
xcrun notarytool info "$id" --keychain-profile "$profile" --output-format json > "$state/info.json"
status=$(plutil -extract status raw "$state/info.json")
echo "$status"
case "$status" in
    Accepted) ;;
    'In Progress') echo 'Abra este arquivo mais tarde para continuar o mesmo envio.'; exit 2 ;;
    *) xcrun notarytool log "$id" --keychain-profile "$profile" "$state/log.json"
       echo "$state/log.json"; exit 1 ;;
esac
cp "$src" "$state/$name"
xcrun stapler staple "$state/$name"
Scripts/check-dmg.sh "$state/$name" --notarized
cp "$state/$name" build/Notarized/
(cd build/Notarized && shasum -a 256 "$name" > "$name.sha256")
echo "Concluído. $PWD/build/Notarized/$name"
