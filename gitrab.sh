#!/usr/bin/env bash
set -euo pipefail

CACHE="$HOME/.gitrab"
mkdir -p "$CACHE/repos"

gh() {
  local a=(-fsSL)
  [[ -n "${GITHUB_TOKEN:-}" ]] && a+=(-H "Authorization: token $GITHUB_TOKEN")
  curl "${a[@]}" "$@"
}

slug() { printf '%s' "$1" | tr '/' '_'; }

pick_repo() {
  if [[ $# -eq 0 ]]; then
    repo=$(ls "$CACHE/repos" 2>/dev/null | sed 's/_/\//' | fzf -e --prompt="repo> ") || exit 1
  else
    repo="$1"
  fi
  [[ -n "$repo" ]] || exit 1
  touch "$CACHE/repos/$(slug "$repo")"
}

pick_file() {
  local ref cf
  cf="$CACHE/trees/$(slug "$repo")"
  ref=$(gh "https://api.github.com/repos/$repo" | jq -r '.default_branch')
  if [[ -s "$cf" ]]; then
    read -rp "Use cached tree? [Y/n] " yn
    [[ "$yn" =~ ^[Nn] ]] || { printf '%s\n%s\n' "$ref" "$(fzf -e --prompt="file> " --height=40% --reverse < "$cf")"; return; }
  fi
  read -rp "Tree view of $repo? [y/N] " yn
  if [[ "$yn" =~ ^[Yy] ]]; then
    mkdir -p "$CACHE/trees"
    gh "https://api.github.com/repos/$repo/git/trees/$ref?recursive=1" \
      | jq -r '.tree[] | select(.type=="blob") | .path' | tee "$cf" \
      | fzf -e --prompt="file> " --height=40% --reverse
    file=$(fzf -e --prompt="file> " --height=40% --reverse < "$cf")
  else
    read -rp "File path: " file
  fi
  printf '%s\n%s\n' "$ref" "$file"
}

main() {
  local repo ref file out
  pick_repo "$@"
  { read -r ref; read -r file; } < <(pick_file)
  [[ -n "$file" ]] || { echo "aborted" >&2; exit 1; }
  read -rp "Save as [$(basename "$file")]: " out
  out="${out:-$(basename "$file")}"
  gh -o "$out" "https://raw.githubusercontent.com/$repo/$ref/$file"
  echo "saved: $out"
}

main "$@"
