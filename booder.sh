boo() {
    # Usage: boo <directory>
    # Prints "Boo" on write, sends a desktop notification with the file, and
    # appends a timestamped line to /tmp/boo-<timestamp>.log

    local dir="${1:?usage: boo <directory>}"
    [[ -d "$dir" ]] || { echo "boo: not a directory: $dir" >&2; return 1; }
    command -v inotifywait >/dev/null || { echo "boo: inotifywait missing" >&2; return 1; }

    local log="/tmp/boo-$(date +%Y%m%d-%H%M%S).log"
    printf 'boo: watching %s -> log %s\n' "$dir" "$log"

    inotifywait -m -r -e modify,create,delete,move,attrib \
        --format '%w%f %e' "$dir" |
    while read -r file event; do
        printf 'Boo: %s\n' "$file"
        notify-send --app-name=boo "Boo" "$event: $file" 2>/dev/null
        printf '%s\t%s\t%s\n' "$(date -Is)" "$event" "$file" >> "$log"
    done
}

boo $1
