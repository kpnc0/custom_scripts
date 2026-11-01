#!/usr/bin/env bash
# gitsize.sh - report the size of a GitHub repository before cloning it
#
# Usage:
#   gitsize.sh                    # pick a repository with fzf (from the gitrab cache)
#   gitsize.sh owner/repo [...]   # query one or more repositories
#
# Required tools:
#   bash >= 4    (arrays, [[ ]], $'..')
#   curl         (GitHub API requests)
#   jq           (JSON parsing)
#   awk          (human-readable size formatting)
#   coreutils    (mkdir, date, stat, touch, ls, sed, tr, basename)
# Optional tools:
#   fzf          (interactive repository picker; only used when no argument is given)
# Environment:
#   GITHUB_TOKEN      optional; raises the API rate limit (60 -> 5000 req/h)
#   GITRAB_SIZE_TTL   seconds a cached response stays fresh (default 86400, 0 = forever)
#   GITRAB_SIZE_WARN  warn above this size in KiB (default 102400 = 100 MiB, 0 = never)
#
# Cache (shared with gitrab.sh):
#   $HOME/.gitrab/repos/   remembered repositories (one empty file per slug)
#   $HOME/.gitrab/sizes/   cached /repos/{owner}/{repo} API responses
#
# Note: the reported number is GitHub's `size` field (KiB of packed git data,
# history included) - i.e. roughly what `git clone` will download.

set -euo pipefail

CACHE="$HOME/.gitrab"
mkdir -p "$CACHE/repos" "$CACHE/sizes"

TTL="${GITRAB_SIZE_TTL:-86400}"
WARN_KB="${GITRAB_SIZE_WARN:-102400}"

gh() {
  local a=(-fsSL)
  [[ -n "${GITHUB_TOKEN:-}" ]] && a+=(-H "Authorization: token $GITHUB_TOKEN")
  curl "${a[@]}" "$@"
}

slug() { printf '%s' "$1" | tr '/' '_'; }

mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }

# accept owner/repo, https URLs, ssh URLs and a trailing .git
normalize() {
  local r="$1"
  r="${r#https://github.com/}"
  r="${r#http://github.com/}"
  r="${r#git@github.com:}"
  r="${r%.git}"
  r="${r#/}"
  r="${r%/}"
  printf '%s' "$r"
}

pick_repo() {
  local repo
  if [[ $# -eq 0 ]]; then
    repo=$(ls "$CACHE/repos" 2>/dev/null | sed 's/_/\//' | fzf -e --prompt="repo> ") || exit 1
  else
    repo=$(normalize "$1")
  fi
  [[ -n "$repo" ]] || exit 1
  touch "$CACHE/repos/$(slug "$repo")"
  printf '%s' "$repo"
}

fetch_meta() {
  local repo="$1" cf age
  cf="$CACHE/sizes/$(slug "$repo").json"
  if [[ -s "$cf" ]]; then
    age=$(( $(date +%s) - $(mtime "$cf") ))
    if (( TTL == 0 || age < TTL )); then
      cat "$cf"
      return 0
    fi
  fi
  if gh -o "$cf.tmp" "https://api.github.com/repos/$repo"; then
    mv "$cf.tmp" "$cf"
    cat "$cf"
    return 0
  fi
  rm -f "$cf.tmp"
  if [[ -s "$cf" ]]; then
    echo "warning: network failure, using stale cache for $repo" >&2
    cat "$cf"
    return 0
  fi
  echo "error: cannot fetch $repo (missing, private or rate limited)" >&2
  return 1
}

human() {
  awk -v kb="$1" 'BEGIN {
    split("B KiB MiB GiB TiB", u, " ")
    b = kb * 1024; i = 1
    while (b >= 1024 && i < 5) { b /= 1024; i++ }
    if (i == 1) printf "%d %s", b, u[i]
    else        printf "%.1f %s", b, u[i]
  }'
}

show() {
  local repo="$1" meta size branch pushed
  meta=$(fetch_meta "$repo") || return 1
  size=$(jq -r '.size // empty' <<<"$meta")
  branch=$(jq -r '.default_branch // "unknown"' <<<"$meta")
  pushed=$(jq -r '.pushed_at // "unknown"' <<<"$meta")
  [[ -n "$size" ]] || { echo "error: no size reported for $repo" >&2; return 1; }
  printf 'repo:   %s\n' "$repo"
  printf 'branch: %s\n' "$branch"
  printf 'size:   %s (%s KiB packed)\n' "$(human "$size")" "$size"
  printf 'pushed: %s\n' "$pushed"
  printf 'clone:  https://github.com/%s.git\n' "$repo"
  if (( WARN_KB > 0 && size >= WARN_KB )); then
    printf 'note:   large repository (> %s), clone may be slow\n' "$(human "$WARN_KB")"
  fi
}

main() {
  local -a repos=()
  local rc=0 r sep=""
  if [[ $# -eq 0 ]]; then
    repos=("$(pick_repo)")
  else
    for r in "$@"; do
      repos+=("$(pick_repo "$r")")
    done
  fi
  for r in "${repos[@]}"; do
    printf '%s' "$sep"
    show "$r" || rc=1
    sep=$'\n'
  done
  exit "$rc"
}

main "$@"
