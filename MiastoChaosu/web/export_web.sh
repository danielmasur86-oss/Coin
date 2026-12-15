#!/bin/bash
# Eksport wersji przeglądarkowej (wymaga Godot 4.5.1 i szablonu web_nothreads_release).
# Użycie: GODOT=/ścieżka/do/godot ./web/export_web.sh [katalog_wyjściowy]
# Plik .wasm jest dzielony na 2 części, a .pck osadzany w stronie (base64),
# bo hosting artefaktów nie przyjmuje plików .pck ani plików > 32 MiB.
set -e
cd "$(dirname "$0")/.."
OUT="${1:-../build/web}"
GODOT="${GODOT:-godot}"
rm -rf "$OUT" && mkdir -p "$OUT"
"$GODOT" --headless --path . --export-release "Web" "$OUT/index.html"
cd "$OUT"
split -n 2 -d -a 1 index.wasm part
mv part0 index.part0.wasm; mv part1 index.part1.wasm
SIZE=$(stat -c %s index.wasm); PCK=$(stat -c %s index.pck)
base64 -w0 index.pck > pck.b64
rm index.wasm index.png index.html
SHELL_HTML="$OLDPWD/web/shell.html"
sed -e "s/const WASM_SIZE = [0-9]*;/const WASM_SIZE = $SIZE;/" -e "s/\"index.pck\":[0-9]*/\"index.pck\":$PCK/" -e "s/\"index.wasm\":[0-9]*/\"index.wasm\":$SIZE/" "$SHELL_HTML" > tmp.html
python3 -c "h=open('tmp.html').read();open('index.html','w').write(h.replace('@@PCK@@',open('pck.b64').read()))"
rm tmp.html pck.b64 index.pck
echo "Gotowe: $OUT"
