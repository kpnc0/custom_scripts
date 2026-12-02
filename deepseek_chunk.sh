#!/usr/bin/env bash
# split_chats.sh
# Splits exported LLM chat .md files into request-response pairs.
# Output: <name>-1.md, <name>-2.md, ... <name>-n.md
# Originals are deleted only after a valid, complete split.
#
# Usage: ./split_chats.sh <directory>

set -euo pipefail

if [[ $# -ne 1 ]]; then
		echo "Usage: $0 <directory>" >&2
		exit 1
fi

DIR="$1"

if [[ ! -d "$DIR" ]]; then
		echo "Error: '$DIR' is not a directory" >&2
		exit 1
fi

# Split one file into pairs. Returns 0 if valid and written, 1 if invalid.
split_file() {
		local file="$1"
		local base="${file%.md}"
		local tmpdir
		tmpdir="$(mktemp -d)"

		# awk parses message headers and groups bodies by role.
		# A message header looks like: ## msg 3 — USER — 2026-...
		awk -v outdir="$tmpdir" '
				BEGIN { role = ""; n = 0; msgs = 0 }
				/^## msg [0-9]+ — (USER|ASSISTANT) — / {
						if (role != "") close(fn)
						role = ($0 ~ /— USER —/) ? "USER" : "ASSISTANT"
						msgs++
						types[msgs] = role
						fn = outdir "/msg_" msgs ".txt"
						printf "" > fn
						next
				}
				role != "" { print >> fn }
				END {
						if (role != "") close(fn)
						print msgs > (outdir "/count.txt")
						for (i = 1; i <= msgs; i++) print types[i] > (outdir "/type_" i ".txt")
				}
		' "$file"

		local count
		count="$(cat "$tmpdir/count.txt" 2>/dev/null || echo 0)"

		# Validate: even count, alternating USER then ASSISTANT.
		if (( count == 0 || count % 2 != 0 )); then
				rm -rf "$tmpdir"
				return 1
		fi
		for (( i = 1; i <= count; i += 2 )); do
				local t1 t2
				t1="$(cat "$tmpdir/type_$i.txt")"
				t2="$(cat "$tmpdir/type_$((i + 1)).txt")"
				if [[ "$t1" != "USER" || "$t2" != "ASSISTANT" ]]; then
						rm -rf "$tmpdir"
						return 1
				fi
		done

		# Write each pair as <base>-N.md. Keep the header lines so the
		# pair stays self-describing, then the request and response bodies.
		local pair=1
		for (( i = 1; i <= count; i += 2 )); do
				local out="${base}-${pair}.md"
				{
						cat "$tmpdir/msg_$i.txt"
						echo "---"
						cat "$tmpdir/msg_$((i + 1)).txt"
				} > "$out"
				pair=$((pair + 1))
		done

		rm -rf "$tmpdir"
		return 0
}

converted=0
skipped=0

# Process files without globbing issues on spaces.
while IFS= read -r -d '' file; do
		if split_file "$file"; then
				rm -f -- "$file"
				echo "converted: $file"
				converted=$((converted + 1))
		else
				echo "skipped (invalid pairs): $file" >&2
				skipped=$((skipped + 1))
		fi
done < <(find "$DIR" -maxdepth 1 -type f -name '*.md' -print0)

echo "Done. converted=$converted skipped=$skipped"
