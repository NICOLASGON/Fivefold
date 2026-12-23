#!/bin/bash
# Builds the game for Windows, macOS and Linux, one archive each, in export/.
# Usage: tools/export.sh            (GODOT=/path/to/godot to use another one)
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${GODOT:-}" ]; then
	for candidate in "/Applications/Godot 4.7.2.app/Contents/MacOS/Godot" "$(command -v godot || true)" /Applications/Godot.app/Contents/MacOS/Godot; do
		if [ -x "$candidate" ]; then GODOT="$candidate"; break; fi
	done
fi
[ -n "${GODOT:-}" ] || { echo "Godot introuvable : GODOT=/chemin/vers/godot tools/export.sh" >&2; exit 1; }

version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
mkdir -p export/windows export/macos export/linux
"$GODOT" --headless --path . --import

# Godot can report an error and still exit with 0: check the file too.
build() { # preset, file
	rm -f "$2"
	"$GODOT" --headless --path . --export-release "$1" "$2"
	[ -s "$2" ] || { echo "Échec de l'export $1" >&2; exit 1; }
}
build Windows export/windows/Fivefold.exe
build macOS export/macos/Fivefold.zip
build Linux export/linux/Fivefold.x86_64

windows="export/Fivefold-$version-windows.zip"
macos="export/Fivefold-$version-macos.zip"
linux="export/Fivefold-$version-linux.tar.gz"
rm -f "$windows" "$macos" "$linux"
zip -jq "$windows" export/windows/Fivefold.exe
cp export/macos/Fivefold.zip "$macos"
chmod +x export/linux/Fivefold.x86_64
tar -czf "$linux" -C export/linux Fivefold.x86_64  # keeps the file executable
ls -lh "$windows" "$macos" "$linux"
