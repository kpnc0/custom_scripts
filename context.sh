#!/bin/bash
# context-patch.sh - Generate a full patch from empty state to current HEAD
# Respects .gitignore, skips binary detection (assumes gitattributes handle it)

set -euo pipefail

OUTPUT_FILE="context.patch"

# --- Territory Check ---
if ! git rev-parse --git-dir > /dev/null 2>&1; then
    echo "ERROR: Not in a git repository. Run this script inside a git working tree." >&2
    exit 1
fi

# --- Prey Count Warning ---
FILE_COUNT=$(git ls-files | wc -l)
if [ "$FILE_COUNT" -gt 1000 ]; then
    echo "WARNING: Repository has $FILE_COUNT tracked files. Patch may be VERY large." >&2
    echo "         Consider generating for a subdirectory or using git log -p instead." >&2
    read -p "Continue anyway? [y/N] " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Aborted by user." >&2
        exit 0
    fi
fi

# --- The Hunt ---
git ls-files | while read -r file; do
    # Skip if git explicitly marks as binary (standard practice)
    git check-attr binary "$file" 2>/dev/null | grep -q "binary: set" && continue
    
    # Generate diff from the void to current version
    git diff --no-index /dev/null "$file" 2>/dev/null || true
done > "$OUTPUT_FILE"

echo "✓ Patch written to: $OUTPUT_FILE"
echo "  ($FILE_COUNT files processed, $(grep -c '^diff --git' "$OUTPUT_FILE" 2>/dev/null || echo 0) files included)"
