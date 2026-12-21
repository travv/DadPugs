#!/bin/bash
# Build and publish a DadPugs release. Every step is gated on its own exit code.
#   tools/release.sh 0.1.0 "release notes" [pre]
# Refuses to publish unless: TOC version matches, the tree is clean, tests pass,
# and the extracted zip holds a non-empty TOC, every file it lists, the fonts and
# all 8 boss icons. Pass "pre" as the third argument for a GitHub pre-release.
set -u
V="${1:?usage: tools/release.sh X.Y.Z \"notes\" [pre]}"
NOTES="${2:-}"
PRE="${3:-}"
cd "$(dirname "$0")/.." || exit 1
TOC=DadPugs/DadPugs.toc

grep -q "^## Version: $V$" "$TOC" || { echo "STOP: $TOC does not say Version: $V"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "STOP: uncommitted changes"; exit 1; }
git rev-parse "v$V" >/dev/null 2>&1 && { echo "STOP: tag v$V already exists"; exit 1; }

LOG=/tmp/dadpugs-tests.log
python3 -m unittest discover tests > "$LOG" 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "STOP: tests failed (rc=$rc), see $LOG"; tail -20 "$LOG"; exit 1; }
grep -q "^OK" "$LOG" || { echo "STOP: no OK line in $LOG"; exit 1; }

mkdir -p dist
ZIP="dist/DadPugs-v$V.zip"
rm -f "$ZIP"
git archive --format=zip --prefix=DadPugs/ -o "$ZIP" HEAD:DadPugs || { echo "STOP: git archive failed"; exit 1; }

# Check the artifact itself, not the pipeline that made it.
CHECK=$(mktemp -d)
unzip -q "$ZIP" -d "$CHECK" || { echo "STOP: zip does not extract"; exit 1; }
[ "$(ls "$CHECK")" = "DadPugs" ] || { echo "STOP: zip top level is not just DadPugs/"; exit 1; }
[ -s "$CHECK/DadPugs/DadPugs.toc" ] || { echo "STOP: TOC missing or empty in the zip"; exit 1; }
grep -q "^## Version: $V$" "$CHECK/DadPugs/DadPugs.toc" || { echo "STOP: zipped TOC has the wrong version"; exit 1; }
for f in $(grep -E '^[A-Za-z_]+\.lua' "$CHECK/DadPugs/DadPugs.toc"); do
  [ -s "$CHECK/DadPugs/$f" ] || { echo "STOP: $f listed in the TOC but missing or empty in the zip"; exit 1; }
done
for f in media/Geist-Regular.ttf media/Geist-SemiBold.ttf media/GeistMono-Regular.ttf media/OFL.txt; do
  [ -s "$CHECK/DadPugs/$f" ] || { echo "STOP: $f missing from the zip"; exit 1; }
done
n=$(ls "$CHECK/DadPugs/media/bosses/"*.tga 2>/dev/null | wc -l | tr -d ' ')
[ "$n" = "8" ] || { echo "STOP: expected 8 boss icons in the zip, found $n"; exit 1; }
echo "zip OK: $(unzip -l "$ZIP" | tail -1)"
rm -rf "$CHECK"

FLAGS=(--latest)
[ "$PRE" = "pre" ] && FLAGS=(--prerelease)
git tag -a "v$V" -m "DadPugs v$V" || { echo "STOP: tag failed"; exit 1; }
git push origin main "v$V" || { echo "STOP: push failed"; exit 1; }
gh release create "v$V" "$ZIP" --title "DadPugs v$V" --notes "$NOTES" "${FLAGS[@]}" || { echo "STOP: gh release failed"; exit 1; }
echo "published v$V"
