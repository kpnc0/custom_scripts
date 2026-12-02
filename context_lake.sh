#!/usr/bin/env bash
set -euo pipefail

# Default file search patterns (used when no .searchsphere file exists)
DEFAULT_PATTERNS=("src/pages/*" "src/styles/*" "src/layouts/*")

# Name of the config file
SEARCHSPHERE_FILE=".searchsphere"

# Load patterns: use .searchsphere if present, otherwise defaults + user args
load_patterns() {
    local patterns=()

    if [ -f "$SEARCHSPHERE_FILE" ]; then
        echo "Using patterns from $SEARCHSPHERE_FILE" >&2
        while IFS= read -r line || [ -n "$line" ]; do
            # Skip blank lines and comments
            [[ -z "${line// }" ]] && continue
            [[ "$line" =~ ^[[:space:]]*# ]] && continue
            # Trim trailing whitespace (and carriage returns for CRLF files)
            line="${line%"${line##*[![:space:]]}"}"
            patterns+=("$line")
        done < "$SEARCHSPHERE_FILE"

        if [ ${#patterns[@]} -eq 0 ]; then
            echo "Error: $SEARCHSPHERE_FILE exists but contains no patterns." >&2
            exit 1
        fi
    else
        patterns=("${DEFAULT_PATTERNS[@]}")
    fi

    # Append any additional user-provided arguments
    patterns+=("$@")
    printf '%s\n' "${patterns[@]}"
}

# Read patterns into a global array
mapfile -t PATTERNS < <(load_patterns "$@")

# Collect all matching files from the defined directory patterns.
collect_files() {
    local files=()
    for pattern in "${PATTERNS[@]}"; do
        for file in $pattern; do
            if [ -f "$file" ]; then
                files+=("$file")
            fi
        done
    done
    # Output unique files sorted alphabetically
    printf '%s\n' "${files[@]}" | sort -u
}

# Display the list of found files to the user for review.
list_files() {
    local file_list
    file_list=$(collect_files)

    if [ -z "$file_list" ]; then
        echo "Error: No files found matching the specified patterns." >&2
        exit 1
    fi

    echo "Found the following files:"
    echo "----------------------------------------"
    echo "$file_list"
    echo "----------------------------------------"
}

# Ask the user to confirm before starting the write process.
confirm_action() {
    read -r -p "Do you want to write these files to the context file? (y/N): " response
    case "$response" in
        [yY][eE][sS]|[yY])
            return 0
            ;;
        *)
            echo "Operation cancelled by user."
            exit 0
            ;;
    esac
}

# Write the contents of each file into the output markdown file.
generate_context() {
    local timestamp
    timestamp=$(date +"%Y%m%d%H%M")
    local output_file="${timestamp}-context.md"

    echo "Creating context file: $output_file"

    # Initialize or clear the output file
    > "$output_file"

    while IFS= read -r file; do
        [ -z "$file" ] && continue
        {
            echo "=========$file==========="
            cat "$file"
            echo -e "\n"
        } >> "$output_file"
    done < <(collect_files)

    echo "Success: Content written to $output_file"
}

# Main execution flow
main() {
    list_files
    confirm_action
    generate_context
}

main "$@"
