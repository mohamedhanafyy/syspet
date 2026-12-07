#!/usr/bin/env bash
# SysPet brain - every BRAIN_INTERVAL seconds, read history.csv and write
# prediction.json. All the maths is in predict.awk; this loop only feeds it.

CONFIG=${CONFIG:-/config/thresholds.env}
DATA_DIR=${DATA_DIR:-/data}
HERE=$(dirname "$0")

source "$CONFIG"

HISTORY="$DATA_DIR/history.csv"
echo "brain: predicting every ${BRAIN_INTERVAL}s from $HISTORY"

while true; do
    if [ -s "$HISTORY" ]; then
        # Temp file + rename = the collector and the web page never read a
        # half-written prediction.
        awk -v now="$(date +%s)" \
            -v window_min="$BRAIN_WINDOW_MINUTES" \
            -v horizon_min="$BRAIN_HORIZON_MINUTES" \
            -v min_samples="$BRAIN_MIN_SAMPLES" \
            -v tired_cpu="$TIRED_CPU_PCT" \
            -v tired_load="$TIRED_LOAD" \
            -v hungry_disk="$HUNGRY_DISK_FREE_PCT" \
            -f "$HERE/predict.awk" "$HISTORY" > "$DATA_DIR/prediction.json.tmp"
        mv "$DATA_DIR/prediction.json.tmp" "$DATA_DIR/prediction.json"

        # Bonus: long-term memory (worst weekday) and achievements.
        awk -v now="$(date +%s)" -f "$HERE/memory.awk" "$HISTORY" > "$DATA_DIR/memory.json.tmp"
        mv "$DATA_DIR/memory.json.tmp" "$DATA_DIR/memory.json"
    fi
    sleep "$BRAIN_INTERVAL"
done
