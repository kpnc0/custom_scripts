# Needs mirage model in ~/.cargo/bin/
# YOu may have to compile it yourself.

#!/bin/sh
set -eu

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 <image.png|jpg>" >&2
  exit 2
fi

exec mirage "$1" --model "$HOME/.models/mirage.cact"

