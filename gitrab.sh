#!/usr/bin/env bash
set -euo pipefail

CACHE="$HOME/.gitrab"
mkdir -p "$CACHE/repos" "$CACHE/trees" "$CACHE/refs"

gh() {
  local a=(-fsSL)
  [[ -n "${GITHUB_TOKEN:-}" ]] && a+=(-H "Authorization: token $GITHUB_TOKEN")
  curl "${a[@]}" "$@"
}

slug() { printf '%s' "$1" | tr '/' '_'; }

get_ref() {
  local repo="$1" rf="$CACHE/refs/$(slug "$1")"
  [[ -s "$rf" ]] || gh "https://api.github.com/repos/$repo" \
    | jq -r '.default_branch' | tee "$rf" >/dev/null
  cat "$rf"
}

pick_repo() {
  local repo
  if [[ $# -eq 0 ]]; then
    repo=$(ls "$CACHE/repos" 2>/dev/null | sed 's/_/\//' | fzf -e --prompt="repo> ") || exit 1
  else
    repo="$1"
  fi
  [[ -n "$repo" ]] || exit 1
  touch "$CACHE/repos/$(slug "$repo")"
  printf '%s' "$repo"
}

pick_file() {
  local repo="$1" cf ref file
  cf="$CACHE/trees/$(slug "$repo")"
  if [[ -s "$cf" ]]; then
    read -rp "Use cached tree? [Y/n] " yn
    if [[ ! "$yn" =~ ^[Nn] ]]; then
      printf '%s\n%s\n' "$(get_ref "$repo")" \
        "$(fzf -e --prompt="file> " --height=40% --reverse < "$cf")"
      return
    fi
  fi
  ref=$(gh "https://api.github.com/repos/$repo" | jq -r '.default_branch')
  echo "$ref" > "$CACHE/refs/$(slug "$repo")"
  read -rp "Tree view of $repo? [y/N] " yn
  if [[ "$yn" =~ ^[Yy] ]]; then
    gh "https://api.github.com/repos/$repo/git/trees/$ref?recursive=1" \
      | jq -r '.tree[] | select(.type=="blob") | .path' > "$cf"
    file=$(fzf -e --prompt="file> " --height=40% --reverse < "$cf")
  else
    read -rp "File path: " file
  fi
  [[ -n "$file" ]] || { echo "aborted" >&2; exit 1; }
  printf '%s\n%s\n' "$ref" "$file"
}

main() {
  local repo ref file out
  repo=$(pick_repo "$@")
  { read -r ref; read -r file; } < <(pick_file "$repo")
  read -rp "Save as [$(basename "$file")]: " out
  out="${out:-$(basename "$file")}"
  gh -o "$out" "https://raw.githubusercontent.com/$repo/$ref/$file"
  echo "saved: $out"
}

main "$@"
