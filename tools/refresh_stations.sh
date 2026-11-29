#!/usr/bin/env bash
# Regenerates Stations.lua (the camp station each recipe needs, by recipe ID) from the installed game client's data,
# prints what changed and runs the checks. Run it before a release when a game patch has come out:
#   tools/refresh_stations.sh ["<World of Warcraft folder>"]
# Downloads the public TACT key list (wowdev/TACTKeys) to decrypt the client's tables; nothing else leaves the PC.
set -euo pipefail
cd "$(dirname "$0")/.."
WOW="${1:-/mnt/WD850SN/Games/World of Warcraft}"
[ -f "$WOW/.build.info" ] || { echo "No game client at $WOW"; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL -o "$tmp/keys.txt" https://raw.githubusercontent.com/wowdev/TACTKeys/master/WoW.txt
TMPDIR="$tmp" PYTHONDONTWRITEBYTECODE=1 python3 -I tools/gen_stations.py "$WOW" "$tmp/keys.txt" > "$tmp/Stations.lua"

ids() { grep -oE '^\[[0-9]+\]' "$1" | tr -d '[]' | sort; }
if [ -f Stations.lua ]; then
	ids Stations.lua > "$tmp/old"
	ids "$tmp/Stations.lua" > "$tmp/new"
	echo "Recipes: $(comm -13 "$tmp/old" "$tmp/new" | wc -l) added, $(comm -23 "$tmp/old" "$tmp/new" | wc -l) gone"
fi

cp "$tmp/Stations.lua" Stations.lua
tools/check.sh --quiet
git diff --stat -- Stations.lua
