#!/usr/bin/env bash
# gitrab.sh - fetch and browse GitHub repository metadata
#
# Usage:
#   gitrab.sh --fetch owner/repo [...]   # fetch & cache repo metadata + tree
#   gitrab.sh --size  [owner/repo ...]   # show size (fzf picker if no args)
#   gitrab.sh                            # read-only browser over cached repos
#
# Required: bash>=4 curl jq awk coreutils
# Optional: fzf (pickers), GITHUB_TOKEN (raises API rate limit)
#
# Cache ($HOME/.gitrab):
#   repos/   remembered repositories (one empty file per slug)
#   refs/    default branch per repo
#   trees/   blob paths per repo
#   sizes/   cached /repos/{owner}/{repo} JSON responses
#
# Environment:
#   GITHUB_TOKEN      optional; raises the API rate limit
#   GITRAB_SIZE_TTL   seconds a cached size stays fresh (default 86400, 0=forever)
#   GITRAB_SIZE_WARN  warn above this size in KiB (default 102400=100 MiB, 0=never)

set -euo pipefail

CACHE="$HOME/.gitrab"
mkdir -p "$CACHE/repos" "$CACHE/refs" "$CACHE/trees" "$CACHE/sizes"

TTL="${GITRAB_SIZE_TTL:-86400}"
WARN_KB="${GITRAB_SIZE_WARN:-102400}"

# ---------- helpers ----------------------------------------------------------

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
  r="${r#/}"; r="${r%/}"
  printf '%s' "$r"
}

# human age from mtime (epoch) -> "3m", "2h", "5d", ...
age_of() {
  local f="$1" t age
  [[ -s "$f" ]] || { printf '—'; return; }
  t=$(mtime "$f")
  (( t > 0 )) || { printf '—'; return; }
  age=$(( $(date +%s) - t ))
  if   (( age <   60 )); then printf '%ds' "$age"
  elif (( age < 3600 )); then printf '%dm' $(( age / 60 ))
  elif (( age < 86400 )); then printf '%dh' $(( age / 3600 ))
  else                       printf '%dd' $(( age / 86400 ))
  fi
}

human_size() {
  awk -v kb="$1" 'BEGIN {
    split("B KiB MiB GiB TiB", u, " ")
    b = kb * 1024; i = 1
    while (b >= 1024 && i < 5) { b /= 1024; i++ }
    if (i == 1) printf "%d %s", b, u[i]
    else        printf "%.1f %s", b, u[i]
  }'
}

# prompt on the tty (stdout of callers is often captured by $())
ask() {
  local prompt="$1" def="$2" yn=""
  if [[ -r /dev/tty ]]; then
    read -rp "$prompt [$def] " yn < /dev/tty || yn=""
    printf '%s' "${yn:-$def}"
  else
    printf '%s' "$def"
  fi
}

# ---------- pickers ----------------------------------------------------------

pick_cached_repo() {
  local repo
  repo=$(ls "$CACHE/repos" 2>/dev/null | sed 's/_/\//' \
         | fzf -e --prompt="repo:  ") || exit 1
  [[ -n "$repo" ]] || exit 1
  printf '%s' "$repo"
}

# fzf over the cached tree for $repo; aborts if no cache exists
pick_cached_file() {
  local repo="$1" cf
  cf="$CACHE/trees/$(slug "$repo")"
  if [[ ! -s "$cf" ]]; then
    echo "error: no cached tree for $repo." >&2
    echo "       run: $(basename "$0") --fetch $repo" >&2
    return 1
  fi
  fzf -e --prompt="file> " --height=40% --reverse < "$cf"
}

# ---------- --fetch ----------------------------------------------------------

fetch_one() {
  local repo
  repo=$(normalize "$1")
  local sl; sl=$(slug "$repo")
  local ref_json tree_json ref_file tree_file size_file

  ref_json=$(mktemp); tree_json=$(mktemp)
  ref_file="$CACHE/refs/$sl"
  tree_file="$CACHE/trees/$sl"
  size_file="$CACHE/sizes/$sl.json"

  if ! gh -o "$ref_json" "https://api.github.com/repos/$repo"; then
    rm -f "$ref_json" "$tree_json"
    echo "error: cannot fetch $repo (missing, private or rate limited)" >&2
    return 1
  fi
  local ref
  ref=$(jq -r '.default_branch // empty' "$ref_json")
  if [[ -z "$ref" ]]; then
    rm -f "$ref_json" "$tree_json"
    echo "error: no default branch for $repo" >&2
    return 1
  fi

  if ! gh "https://api.github.com/repos/$repo/git/trees/$ref?recursive=1" \
       -o "$tree_json" \
     || ! jq -e '.tree' "$tree_json" >/dev/null 2>&1; then
    rm -f "$ref_json" "$tree_json"
    echo "error: cannot fetch tree for $repo@$ref" >&2
    return 1
  fi

    if jq -e '.truncated == true' "$tree_json" >/dev/null 2>&1; then
      rm -f "$ref_json" "$tree_json"
      echo "error: tree for $repo@$ref was truncated by GitHub (too many/large)" >&2
      echo "       try a shallow clone instead:" >&2
      echo "       git clone --depth 1 https://github.com/$repo.git" >&2
      return 1
    fi
  # All-or-nothing commit into the cache.
  mv "$ref_json"  "$size_file"      # reuse the JSON as the size cache too
  printf '%s\n'   "$ref"        > "$ref_file"
  jq -r '.tree[] | select(.type=="blob") | .path' \
                   "$tree_json" > "$tree_file.tmp" \
    && mv "$tree_file.tmp" "$tree_file"
  rm -f "$tree_json"
  touch "$CACHE/repos/$sl"

  printf 'fetched: %s (branch %s, %d files)\n' \
    "$repo" "$ref" "$(wc -l < "$tree_file")"
}

# ---------- --size -----------------------------------------------------------

fetch_size() {
  # Return the JSON body for $repo, honoring TTL and asking before reusing.
  local repo="$1" cf age yn
  cf="$CACHE/sizes/$(slug "$repo").json"

  if [[ -s "$cf" ]]; then
    age=$(( $(date +%s) - $(mtime "$cf") ))
    if (( TTL == 0 || age < TTL )); then
      yn=$(ask "Use cached size for $repo? (${age}s old)" "N")
      if [[ "$yn" =~ ^[Yy] ]]; then
        cat "$cf"; return 0
      fi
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
    cat "$cf"; return 0
  fi
  echo "error: cannot fetch $repo (missing, private or rate limited)" >&2
  return 1
}

show_size() {
  local repo meta size branch pushed
  repo=$(normalize "$1")
  meta=$(fetch_size "$repo") || return 1
  size=$(jq -r '.size // empty'         <<<"$meta")
  branch=$(jq -r '.default_branch // "?"' <<<"$meta")
  pushed=$(jq -r '.pushed_at // "?"'    <<<"$meta")
  [[ -n "$size" ]] || { echo "error: no size for $repo" >&2; return 1; }

  printf 'repo:    %s\n' "$repo"
  printf 'branch:  %s\n' "$branch"
  printf 'size:    %s (%s KiB packed)\n' "$(human_size "$size")" "$size"
  printf 'pushed:  %s\n' "$pushed"
  printf 'fetched: %s ago\n' "$(age_of "$CACHE/sizes/$(slug "$repo").json")"
  printf 'clone:   https://github.com/%s.git\n' "$repo"
  if (( WARN_KB > 0 && size >= WARN_KB )); then
    printf 'note:    large repository (> %s), clone may be slow\n' \
      "$(human_size "$WARN_KB")"
  fi
}

# ---------- default: read-only browser ---------------------------------------

browse() {
  local repo ref file out
  repo=$(pick_cached_repo)
  touch "$CACHE/repos/$(slug "$repo")"

  # strictly read-only: if the tree isn't cached, refuse
  file=$(pick_cached_file "$repo") || exit 1
  [[ -n "$file" ]] || { echo "aborted" >&2; exit 1; }

  ref=$(cat "$CACHE/refs/$(slug "$repo")" 2>/dev/null || true)
  [[ -n "$ref" ]] || { echo "error: no cached ref for $repo" >&2; exit 1; }

  read -rp "Save as [$(basename "$file")]: " out
  out="${out:-$(basename "$file")}"
  gh -o "$out" "https://raw.githubusercontent.com/$repo/$ref/$file"
  echo "saved: $out"
}

# ---------- main -------------------------------------------------------------

usage() {
  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
}

main() {
  local mode="browse"
  local -a repos=()

  case "${1:-}" in
    -h|--help)  usage; exit 0 ;;
    --fetch)    mode="fetch"; shift ;;
    --size)     mode="size";  shift ;;
    "")         : ;;
    *)          echo "error: unknown option '$1' (try --help)" >&2; exit 2 ;;
  esac
  while (( $# )); do repos+=("$1"); shift; done

  case "$mode" in
    fetch)
      (( ${#repos[@]} )) || { echo "usage: $0 --fetch owner/repo [...]" >&2; exit 2; }
      local rc=0 r
      for r in "${repos[@]}"; do fetch_one "$r" || rc=1; done
      exit "$rc"
      ;;
    size)
      if (( ${#repos[@]} == 0 )); then
        repos=("$(pick_cached_repo)")
      fi
      local rc=0 r sep=""
      for r in "${repos[@]}"; do
        printf '%s' "$sep"; show_size "$r" || rc=1
        sep=$'\n'
      done
      exit "$rc"
      ;;
    browse)
      (( ${#repos[@]} == 0 )) || { echo "error: browse mode takes no arguments" >&2; exit 2; }
      browse
      ;;
  esac
}

main "$@"
