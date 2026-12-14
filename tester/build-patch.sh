#!/bin/sh
# Builds tester/PoB2-SimpleMode-patch.zip: the program files, the Windows runtime, the latest
# passive tree, and a manifest that points PoB's auto-updater at this fork's `main` branch.
# Testers unzip it over the official PoB2 portable folder (which supplies the older trees).
#
# Run from the repo root after `python3 update_manifest.py --in-place`.
set -e
ROOT=$(pwd)
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

cd "$ROOT/src"
tar cf - \
	--exclude=./Export --exclude=./Builds --exclude='./TreeData/0_*' --exclude=./runtime \
	--exclude=./HeadlessWrapper.lua --exclude=./LaunchInstall.lua --exclude=./_SimpleGraphic.def.lua \
	--exclude=./Settings.xml --exclude=./poe_api_response.json --exclude='./luacov*' \
	. | (cd "$STAGE" && tar xf -)

# Windows runtime (exe, dlls, fonts) so it always matches this code; {space} in repo names = a space
cp -r "$ROOT/runtime/." "$STAGE/"
for f in "$STAGE"/*{space}*; do
	[ -e "$f" ] && mv "$f" "$(echo "$f" | sed 's/{space}/ /g')"
done
rm -f "$STAGE/lua/lua-profiler.lua" "$STAGE/SimpleGraphic.cfg" "$STAGE/imgui.ini" "$STAGE/SimpleGraphic.log"

cp "$ROOT/changelog.txt" "$ROOT/LICENSE.md" "$ROOT/help.txt" "$STAGE/"
cp "$ROOT/SIMPLE-MODE-TESTERS.md" "$STAGE/README - Simple mode.md"
# branch + platform make PoB run in normal (auto-updating) mode
sed 's#<Version number="\([^"]*\)" />#<Version number="\1" branch="main" platform="win32" />#' \
	"$ROOT/manifest.xml" > "$STAGE/manifest.xml"

rm -f "$ROOT/tester/PoB2-SimpleMode-patch.zip"
cd "$STAGE" && zip -q -r -9 "$ROOT/tester/PoB2-SimpleMode-patch.zip" .
echo "Built tester/PoB2-SimpleMode-patch.zip"
