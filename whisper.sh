#!/bin/bash
echo "Recording for 10 seconds..."
arecord -f S16_LE -r 16000 -c 1 -d 10 -q /tmp/rec.wav
echo "Stop"

whisper-cli -m ~/Documents/ggml-tiny.bin -f /tmp/rec.wav 2>/dev/null | grep -E '^\[[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3} --> [0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}\]'

