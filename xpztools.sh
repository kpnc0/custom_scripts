
bluetooth() {
	printf '\33[95mNeeds Sudo\033[0m\n'
	sudo sv start bluetoothd
}

wifi_password() {
    local wifi_name
    wifi_name="$(nmcli -t -f NAME connection show | fzf -e)" || return
    [[ -n "$wifi_name" ]] || return
		echo "$wifi_name"
    sudo nmcli -s -g 802-11-wireless-security.psk connection show "$wifi_name"
}

nvme_writes() {
    awk '{
        printf "writes_completed=%s sectors_written=%s bytes=%.0f GiB=%.3f\n",
               $5, $7, $7 * 512, $7 * 512 / 1073741824
    }' /sys/block/nvme0n1/stat
}

write_live() {
    watch -n 2 'awk '\''{printf "writes_completed=%s sectors_written=%s bytes=%.0f GiB=%.3f\n", $5, $7, $7*512, $7*512/1073741824}'\'' /sys/block/nvme0n1/stat'
}


xbps_mass_verify() {
	#!/bin/sh
	for p in "$@"; do
		if xbps-query -RS "$p" >/dev/null 2>&1; then
			printf '\e[42m%s\e[0m\n' "$p"
		else
			printf '\033[31m%s\033[0m\n' "$p"
			xbps-query -Rs "$p" 2>/dev/null | while read -r line; do
				printf '  %s\n' "$line"
			done
		fi
	done
}

restricted_shell_home() {
    local home
    local -a home_args
    if [[ $# -ge 1 ]]; then
        # Writable persistent home: resolve to an absolute path and bind it rw.
        home=$(realpath -m -- "$1") || return 1
        if [[ ! -d "$home" ]]; then
            echo "restricted_shell_home: not a directory: $home" >&2
            return 1
        fi
        home_args=(--bind "$home" "$home")
    else
        # Ephemeral home in RAM (original behavior).
        home=/tmp/home
        home_args=(--dir "$home")
    fi
    bwrap \
        --ro-bind / / \
        --dev /dev \
        --proc /proc \
        --tmpfs /tmp \
        "${home_args[@]}" \
        --setenv HOME "$home" \
        --setenv USER "$(id -un)" \
        --setenv LOGNAME "$(id -un)" \
        --setenv SHELL /bin/bash \
        --chdir "$home" \
        --unshare-user \
        --unshare-pid \
        --unshare-ipc \
        --unshare-uts \
        --unshare-cgroup \
        --die-with-parent \
        bash
}

jcode() {
    bwrap \
        --ro-bind /usr /usr \
        --ro-bind /lib /lib \
        --ro-bind /lib64 /lib64 \
        --ro-bind /bin /bin \
        --ro-bind /etc /etc \
        --bind "$HOME/.jcode" "$HOME/.jcode" \
        --bind "$PWD" "$PWD" \
        --dev /dev \
        --proc /proc \
        --tmpfs /tmp \
        --tmpfs /var/tmp \
        --unshare-pid \
        --die-with-parent \
        jcode
}

agy() {
    local proj; proj=$(realpath -- "$PWD")
    bwrap \
        --unshare-pid \
        --unshare-uts \
        --unshare-ipc \
        --unshare-cgroup \
        --die-with-parent \
        --new-session \
        --proc /proc \
        --dev /dev \
        --tmpfs /tmp \
        --tmpfs /var/tmp \
        --ro-bind /usr /usr \
        --ro-bind /lib /lib \
        --ro-bind /lib64 /lib64 \
        --ro-bind /bin /bin \
        --ro-bind /sbin /sbin \
        --ro-bind /etc /etc \
        --bind "$HOME/.gemini" "$HOME/.gemini" \
        --bind "$proj" "$proj" \
        --ro-bind "$HOME/.local/bin/agy" /tmp/agy \
        --chdir "$proj" \
        -- /tmp/agy
}

nyaswarm() {
    local proj; proj=$(realpath -- "$PWD")
    bwrap \
        --unshare-pid \
        --unshare-uts \
        --unshare-ipc \
        --unshare-cgroup \
        --die-with-parent \
        --new-session \
        --proc /proc \
        --dev /dev \
        --tmpfs /tmp \
        --tmpfs /var/tmp \
        --ro-bind /usr /usr \
        --ro-bind /lib /lib \
        --ro-bind /lib64 /lib64 \
        --ro-bind /bin /bin \
        --ro-bind /sbin /sbin \
        --ro-bind /etc /etc \
        --bind "$HOME/.nyaswarm" "$HOME/.nyaswarm" \
        --bind "$proj" "$proj" \
        --ro-bind "$HOME/.local/bin/nyaswarm" /tmp/nyaswarm-cli \
        --chdir "$proj" \
        -- /tmp/nyaswarm-cli
}

portablemc() { # xpz-labs: bubble-wrapped portablemc
  bwrap \
    --ro-bind / / \
    --dev /dev \
		--dev-bind /dev/dri /dev/dri \
    --proc /proc \
    --tmpfs /tmp \
    --tmpfs "$HOME" \
    --ro-bind "$HOME/.Xauthority" "$HOME/.Xauthority" \
    --ro-bind /tmp/.X11-unix /tmp/.X11-unix \
    --bind "$HOME/.minecraft" "$HOME/.minecraft" \
		--bind "$HOME/.cache/portablemc-cache" "$HOME/.cache/portablemc-cache" \
    --bind "$XDG_RUNTIME_DIR" "$XDG_RUNTIME_DIR" \
    --setenv HOME "$HOME" \
    --setenv DISPLAY "$DISPLAY" \
    --setenv XAUTHORITY "$HOME/.Xauthority" \
    --die-with-parent \
		--unshare-net \
    -- portablemc start --jvm-arg="-Dorg.lwjgl.system.jemalloc.libname=/usr/lib/libjemalloc.so.2" "$@"
}
extract_links() {
		# extract_links.sh — extract URLs from a file
		# Usage:
		#   source extract_links.sh
		#   extract_links <file> [options]
		# Options:
		#   -u, --urls      Extract all http(s) URLs (default)
		#   -m, --mp4       Only .mp4 URLs
		#   -i, --img       Only image URLs (.jpg .jpeg .png .gif .webp .svg)
		#   -d, --dedupe    Remove duplicates
		#   -h, --help      Show help
		# Examples:
		#   extract_links page.html
		#   extract_links page.html -m
		#   extract_links page.html -u -d
		#   extract_links api.json | head -20
    local file=""
    local mode="urls"
    local dedupe=0
    # ---- parse args ----
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -u|--urls)   mode="urls"; shift ;;
            -m|--mp4)    mode="mp4";  shift ;;
            -i|--img)    mode="img";  shift ;;
            -d|--dedupe) dedupe=1;    shift ;;
            -h|--help)
                sed -n '3,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
                return 0
                ;;
            -*)
                echo "extract_links: unknown option '$1'" >&2
                return 2
                ;;
            *)
                [[ -z "$file" ]] && file="$1" || {
                    echo "extract_links: too many arguments" >&2
                    return 2
                }
                shift
                ;;
        esac
    done
    # ---- validate ----
    if [[ -z "$file" ]]; then
        echo "extract_links: no input file" >&2
        return 2
    fi
    if [[ ! -r "$file" ]]; then
        echo "extract_links: cannot read '$file'" >&2
        return 2
    fi
    # ---- pick regex ----
    # Character class excludes: whitespace, quotes, angle brackets,
    # backslashes, and common JSON/HTML delimiters. This stops the
    # match cleanly at the URL boundary instead of running 100 chars.
		local base='https?://[^][ "<>\\(){}|^`]+'
    local regex
    case "$mode" in
        urls) regex="${base}" ;;
        mp4)  regex="${base}\.mp4(\?[^\"'\'' <>\\]*)?" ;;
        img)  regex="${base}\.(jpe?g|png|gif|webp|svg|avif)(\?[^\"'\'' <>\\]*)?" ;;
    esac
    local out
    out=$(grep -aoE "$regex" "$file")
    # Handle JSON-escaped slashes: https:\/\/foo -> https://foo
    out=$(printf '%s\n' "$out" | sed 's#\\/#/#g')
    # Remove empty lines
    out=$(printf '%s\n' "$out" | sed '/^$/d')
    # Optional dedupe (preserves first-seen order)
    if [[ $dedupe -eq 1 ]]; then
        out=$(printf '%s\n' "$out" | awk '!seen[$0]++')
    fi
    printf '%s\n' "$out"
}

remind() {
  local when="$1"; shift
  local msg="$*"
  # --- parse time into seconds ---
  local secs=0
  local re='([0-9]+)([smh])'
  local rest="$when"
  while [[ $rest =~ $re ]]; do
    local n="${BASH_REMATCH[1]}" u="${BASH_REMATCH[2]}"
    case $u in
      s) (( secs += n ));;
      m) (( secs += n * 60 ));;
      h) (( secs += n * 3600 ));;
    esac
    rest="${rest#*${BASH_REMATCH[0]}}"
  done
  if (( secs == 0 )); then
    echo "remind_after: bad time '$when' (use e.g. 25m, 90s, 1h30m)" >&2
    return 1
  fi
  # --- fire-and-forget background timer ---
  ( sleep "$secs"
    notify-send -u critical -a "remind_after" \
      "xpz4y" "$msg" ) &
  # --- colored confirmation (ADHD: make the receipt visible) ---
  printf 'Reminder in \033[1;33m%s\033[0m --> \033[1;32m%s\033[0m\n' \
    "$when" "$msg"
}

remember(){
	# in -> [void, ~/Scripts/pin_list.md]; 
	# out -> [void, notification_call];
	local remind_list=$(cat ~/Scripts/pin_list.md)
	notify-send --app-name=boo "xpz4y" "\n$remind_list" 
}
