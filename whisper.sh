#!/bin/bash

# ============================================
# USER EDITABLE: Recording duration (seconds)
# ============================================
DURATION=10
# ============================================

# Terminal width
COLS=$(tput cols)

# Draw timer on the right side, in yellow, overwriting the same line
draw_timer() {
    local remaining=$1
    local label=" ${remaining}s "
    # Move to column 1, clear line, print padding then yellow timer
		printf "\r\033[2K%s\033[93m%s\033[0m" "" "$label"
}

echo "Recording... "

# Run arecord in background
arecord -f S16_LE -r 16000 -c 1 -d "$DURATION" -q /tmp/rec.wav &
ARECORD_PID=$!

# Tick down the timer while arecord is running
for ((i=DURATION; i>0; i--)); do
    draw_timer "$i"
    sleep 1
done
wait $ARECORD_PID
draw_timer 0
echo   # newline after timer

whisper_out() {
	whisper-cli -m ~/Documents/ggml-tiny.bin -f /tmp/rec.wav 2>/dev/null \
	| grep -E '^\[[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3} --> [0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}\]' | sed -E 's/\[[0-9:.,]+\s*-->\s*[0-9:.,]+\]\s*//'
}

output=$(whisper_out)
echo "$output" | xclip -selection clipboard
echo "$output"

