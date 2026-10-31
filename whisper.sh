#!/bin/bash

# ============================================
# USER EDITABLE
# ============================================
DURATION=30          # max recording length in seconds
KEY=any              # any key stops; set to e.g. 'q' to require a specific key
# ============================================

WAV=/tmp/rec.wav
COLS=$(tput cols)

draw_timer() {
    local label=" ${1}s "
    printf "\r\033[2K%$((COLS - ${#label}))s\033[93m%s\033[0m" "" "$label"
}

clear_line() { printf "\r\033[2K"; }

echo "Recording... (press any key to stop, max ${DURATION}s)"

# Start arecord in background (no -d; we stop it ourselves)
arecord -f S16_LE -r 16000 -c 1 -q "$WAV" &
ARECORD_PID=$!

# Start timer
start_ms=$(date +%s%3N)
elapsed=0

# Wait for keypress OR timeout OR arecord death
while kill -0 "$ARECORD_PID" 2>/dev/null; do
    now_ms=$(date +%s%3N)
    elapsed=$(( (now_ms - start_ms) / 1000 ))
    remaining=$(( DURATION - elapsed ))
    (( remaining < 0 )) && remaining=0
    draw_timer "$remaining"

    (( elapsed >= DURATION )) && break

    # Poll keyboard for 100ms
    if read -rsn1 -t 0.1 key; then
        if [[ "$KEY" == "any" || "$key" == "$KEY" ]]; then
            break
        fi
    fi
done

# Stop arecord gracefully
kill -INT "$ARECORD_PID" 2>/dev/null
wait "$ARECORD_PID" 2>/dev/null

clear_line
echo "Stopped after ${elapsed}s."

whisper_out() {
    whisper-cli -m ~/Documents/ggml-tiny.bin -f "$WAV" 2>/dev/null \
    | grep -E '^\[[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3} --> [0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}\]' \
    | sed -E 's/^\[[^]]*\]\s*//'
}

output=$(whisper_out)
printf '%s\n' "$output" | xclip -selection clipboard
printf '%s\n' "$output"
