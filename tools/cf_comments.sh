#!/usr/bin/env bash
# Prints every CurseForge comment thread of the project as one JSON array (replies nested in .replies), from the
# website's own JSON endpoint (no official comments API; plain curl works, the HTML pages are behind Cloudflare).
# Saves a copy in ~/.cache/cff/cf-comments.json. Exits 1 when the fetch fails.
#
# Usage: tools/cf_comments.sh [--cached]   --cached: reuse the saved copy when under 10 minutes old
set -euo pipefail
cf_project=1791788
cache="$HOME/.cache/cff/cf-comments.json"
mkdir -p "$(dirname "$cache")"
if [ "${1:-}" = "--cached" ] && [ -s "$cache" ] && [ -n "$(find "$cache" -mmin -10)" ]; then
	cat "$cache"
	exit 0
fi
posts="[]"
total=0
for page in $(seq 0 99); do
	json=$(curl -sf -A "Mozilla/5.0" "https://www.curseforge.com/api/v1/mods/$cf_project/comments?page=$page&pageSize=20") || exit 1
	total=$(jq '.pagination.totalCount' <<<"$json")
	# Any other page number than the one asked for means the site ignored it: older posts would be missed silently.
	[ "$(jq '.pagination.index' <<<"$json")" = "$page" ] || { echo "!!! CurseForge ignored the page number: paging changed" >&2; exit 1; }
	[ "$(jq '.data | length' <<<"$json")" = 0 ] && break
	posts=$(jq -c --slurpfile have <(printf '%s' "$posts") '$have[0] + .data' <<<"$json")
done
# A page holds 20 posts, so a long thread is cut: its other replies come on a later page without their thread. Put every
# reply back under the post that started its thread (oldest first, not nested in each other).
threads=$(jq -c '
	([.[] | recurse(.replies[]?)] | unique_by(.id) | map(del(.replies))) as $all
	| (reduce $all[] as $p ({}; .["\($p.id)"] = $p.parentId)) as $parent
	| def root: . as $id | $parent["\($id)"] as $p | if $p != null and ($parent | has("\($p)")) then $p | root else $id end;
	$all | group_by(.id | root)
	| map((.[0].id | root) as $r | (map(select(.id == $r))[0]) + {replies: (map(select(.id != $r)) | sort_by(.datePosted))})
	| sort_by(-.datePosted)' <<<"$posts")
got=$(jq '[.[] | recurse(.replies[]?)] | length' <<<"$threads")
[ "$got" -ge "$total" ] || echo "!!! CurseForge: got $got of $total posts, NOT all checked. Run again." >&2
printf '%s\n' "$threads" > "$cache"
printf '%s\n' "$threads"
