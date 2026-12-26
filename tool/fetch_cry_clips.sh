#!/usr/bin/env bash
# Fetches 160 clips of ESC-50 (crying, cats, creaking doors, breathing) to
# measure the crying label with. ESC-50 is for non-commercial use: never commit
# or ship them. Usage: fetch_cry_clips.sh folder
set -euo pipefail
from=https://raw.githubusercontent.com/karolpiczak/ESC-50/master
mkdir -p "$1"
curl -sSf --retry 3 "$from/meta/esc50.csv" |
  awk -F, '$4 ~ /^(crying_baby|cat|door_wood_creaks|breathing)$/ {print $4 "." $1, $1}' |
  xargs -P 6 -n 2 sh -c 'curl -sSf --retry 3 -o "$0/$1" "'"$from"'/audio/$2"' "$1"
test "$(ls "$1" | wc -l)" -eq 160
