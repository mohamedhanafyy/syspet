#!/usr/bin/env bash
# SysPet collector - "the senses".
# Every LOG_INTERVAL seconds: read the host's vital signs, decide the mood,
# append one line to history.csv, write current.json for the web page and
# raise alerts on state changes.

# Where things are. Defaults are the paths inside the container; set them to
# /proc, /sys, ./data ... to run the same script directly on a Linux host.
CONFIG=${CONFIG:-/config/thresholds.env}
DATA_DIR=${DATA_DIR:-/data}
HOST_PROC=${HOST_PROC:-/host/proc}
HOST_SYS=${HOST_SYS:-/host/sys}
HOSTNAME_FILE=${HOSTNAME_FILE:-/host/hostname}

source "$CONFIG"
source "$(dirname "$0")/alerts.sh"

HISTORY="$DATA_DIR/history.csv"
HEADER="epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood"

# ---------- small helpers ----------

# Bash can only compare integers, our numbers have decimals -> ask awk.
# Usage: if greater 12.5 10; then ...
greater() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a > b) }'
}

# ---------- sensors ----------

# Prints "idle wall": idle CPU time (all CPUs together) and the time since
# boot, both in 1/100 s ("jiffies"). CPU% needs TWO samples: these counters
# only ever grow, so usage is the difference between two readings.
#
# Why idle and not "busy / total" (the textbook formula)? On our VirtualBox
# VM the kernel LOSES timer ticks on a busy vCPU: one core running "yes" for
# 3 s logged 100 ticks instead of 300, so busy/total said 11% instead of 25%.
# Idle time is measured exactly, so: CPU% = 1 - idle / (wall time x CPUs).
# (Full story: evidence/bug-stories.md.)
read_cpu() {
    local label user nice system idle iowait rest
    read -r label user nice system idle iowait rest < "$HOST_PROC/stat"
    local uptime rest2
    read -r uptime rest2 < "$HOST_PROC/uptime"      # e.g. "1234.56 ..."
    echo "$((idle + iowait)) ${uptime/./}"           # 1234.56 s -> 123456
}

# Number of CPUs = number of "cpu0", "cpu1", ... lines in /proc/stat.
NCPU=$(grep -c '^cpu[0-9]' "$HOST_PROC/stat")

# Prints "rx_bytes tx_bytes" summed over the real network cards.
# We read /proc/1/net/dev (PID 1 = host init) instead of /proc/net/dev,
# because /proc/net/dev shows the network of whoever reads it - inside a
# container that would be the container's own tiny network.
read_net() {
    awk '
        NR > 2 {
            split($0, parts, ":")
            name = parts[1]
            gsub(/ /, "", name)
            # Skip loopback and Docker virtual cards: that traffic never
            # leaves the machine, so it is not "the network is busy".
            if (name == "lo" || name ~ /^(docker|veth|br-)/) next
            split(parts[2], f, " ")
            rx += f[1]
            tx += f[9]
        }
        END { print rx + 0, tx + 0 }
    ' "$HOST_PROC/1/net/dev"
}

# Memory used % = (MemTotal - MemAvailable) / MemTotal.
# MemAvailable (not MemFree) because Linux fills free RAM with cache that it
# gives back instantly; MemFree would make a healthy machine look full.
read_mem() {
    awk '
        /^MemTotal:/     { total = $2 }
        /^MemAvailable:/ { avail = $2 }
        END { printf "%.1f", (total - avail) * 100 / total }
    ' "$HOST_PROC/meminfo"
}

# Free disk % of the disk that holds our data folder (a bind mount of the
# host folder, so df sees the host's real disk). Avail/Size, like "df -h".
read_disk_free() {
    df -P "$DATA_DIR" | awk 'NR == 2 { printf "%.1f", $4 * 100 / $2 }'
}

read_load1() {
    local load1 rest
    read -r load1 rest < "$HOST_PROC/loadavg"
    echo "$load1"
}

# CPU temperature in Celsius, or "NA" when the machine has no sensor
# (our VirtualBox VM has none). Tries the kernel thermal zones first, then
# lm-sensors. Never fails: "NA" makes the mood logic use zombies instead.
read_temp() {
    local best="NA"
    local zone value
    for zone in "$HOST_SYS"/class/thermal/thermal_zone*/temp; do
        [ -r "$zone" ] || continue          # glob did not match -> no zones
        value=$(cat "$zone" 2>/dev/null) || continue
        value=$((value / 1000))             # kernel reports millidegrees
        if [ "$best" = "NA" ] || [ "$value" -gt "$best" ]; then
            best=$value
        fi
    done
    if [ "$best" = "NA" ] && command -v sensors > /dev/null; then
        # First "+45.0°C" style number printed by lm-sensors.
        value=$(sensors 2>/dev/null | grep -o '+[0-9]*\.[0-9]*°C' | head -1 | tr -d '+°C')
        [ -n "$value" ] && best=${value%.*}
    fi
    echo "$best"
}

# Zombie = process that finished but whose parent never collected it.
# /proc/PID/status has a line "State:  Z (zombie)" for each one.
# We read status, NOT /proc/PID/stat: reading another user's stat makes the
# kernel run a ptrace permission check, Docker's AppArmor profile denies it
# and writes an audit line to the kernel log - hundreds every 5 seconds
# (bug-stories.md). cat skips processes that exit while we read (bug 4).
read_zombies() {
    cat "$HOST_PROC"/[0-9]*/status 2>/dev/null |
        awk '/^State:/ && $2 == "Z" { n++ } END { print n + 0 }'
}

# ---------- mood ----------

# Was there a SECURITY alert (from the guard dog) in the last few minutes?
scared_recently() {
    local last when now
    last=$(grep '| SECURITY |' "$ALERTS_LOG" 2>/dev/null | tail -1 | cut -d'|' -f1)
    [ -n "$last" ] || return 1
    when=$(date -d "$last" +%s 2>/dev/null) || return 1
    now=$(date +%s)
    [ $((now - when)) -lt "$SCARED_HOLD_SECONDS" ]
}

# Does the brain predict trouble? Only trust a FRESH prediction: if the brain
# container died, an old "Tired in 12 min" must not keep the pet worried.
brain_worried() {
    local file="$DATA_DIR/prediction.json"
    [ -r "$file" ] || return 1
    local mood epoch now
    mood=$(sed -n 's/.*"predicted_mood": *"\([A-Za-z]*\)".*/\1/p' "$file")
    epoch=$(sed -n 's/.*"epoch": *\([0-9]*\).*/\1/p' "$file")
    now=$(date +%s)
    [ -n "$mood" ] && [ "$mood" != "Happy" ] && [ -n "$epoch" ] &&
        [ $((now - epoch)) -lt "$PREDICTION_MAX_AGE_SECONDS" ]
}

# Order matters: the first rule that matches wins. Danger first (security,
# fever), then real problems, then the future (Worried), then rest.
decide_mood() {
    if scared_recently; then
        echo "Scared"
    elif [ "$is_fever" = "yes" ]; then
        echo "Feverish"
    elif [ "$is_hungry" = "yes" ]; then
        echo "Hungry"
    elif [ "$is_tired" = "yes" ]; then
        echo "Tired"
    elif brain_worried; then
        echo "Worried"
    elif [ "$quiet_seconds" -ge $((SLEEP_AFTER_MINUTES * 60)) ]; then
        echo "Sleeping"
    else
        echo "Happy"
    fi
}

# ---------- main loop ----------

if [ ! -s "$HISTORY" ]; then
    echo "$HEADER" > "$HISTORY"
fi

hostname=$(cat "$HOSTNAME_FILE" 2>/dev/null || hostname)
quiet_seconds=0
echo "collector: logging every ${LOG_INTERVAL}s to $HISTORY"

while true; do
    # Two samples, 1 second apart, for CPU% and network speed.
    read -r idle1 wall1 <<< "$(read_cpu)"
    read -r rx1 tx1 <<< "$(read_net)"
    sleep 1
    read -r idle2 wall2 <<< "$(read_cpu)"
    read -r rx2 tx2 <<< "$(read_net)"

    cpu=$(awk -v i=$((idle2 - idle1)) -v w=$((wall2 - wall1)) -v n="$NCPU" '
        BEGIN {
            if (w <= 0) { print 0; exit }
            busy = 100 * (1 - i / (w * n))
            if (busy < 0) busy = 0          # rounding when fully idle
            printf "%.1f", busy
        }')
    rx_kbps=$(awk -v d=$((rx2 - rx1)) 'BEGIN { printf "%.1f", d / 1024 }')
    tx_kbps=$(awk -v d=$((tx2 - tx1)) 'BEGIN { printf "%.1f", d / 1024 }')
    mem=$(read_mem)
    disk_free=$(read_disk_free)
    load1=$(read_load1)
    temp=$(read_temp)
    zombies=$(read_zombies)
    net_total=$(awk -v r="$rx_kbps" -v t="$tx_kbps" 'BEGIN { print r + t }')

    # Turn numbers into yes/no facts using the thresholds from the config.
    is_tired=no
    if greater "$cpu" "$TIRED_CPU_PCT" || greater "$load1" "$TIRED_LOAD"; then
        is_tired=yes
    fi
    is_mem=no
    greater "$mem" "$MEM_WARN_PCT" && is_mem=yes
    is_hungry=no
    greater "$HUNGRY_DISK_FREE_PCT" "$disk_free" && is_hungry=yes
    # Fever: real temperature when we have it, the extra metric otherwise.
    is_fever=no
    if [ "$temp" != "NA" ]; then
        [ "$temp" -ge "$FEVER_TEMP_C" ] && is_fever=yes
        fever_text="CPU temperature ${temp}C"
    else
        [ "$zombies" -ge "$FEVER_ZOMBIES" ] && is_fever=yes
        fever_text="$zombies zombie process(es)"
    fi
    net_busy=false
    greater "$net_total" "$NET_BUSY_KBPS" && net_busy=true

    # Sleeping needs quiet for several minutes, not one quiet sample.
    if greater "$SLEEP_CPU_PCT" "$cpu" && greater "$SLEEP_NET_KBPS" "$net_total"; then
        quiet_seconds=$((quiet_seconds + LOG_INTERVAL))
    else
        quiet_seconds=0
    fi

    check_state cpu  "$is_tired"  "CPU high: ${cpu}% (load $load1)" "CPU back to normal: ${cpu}%"
    check_state mem  "$is_mem"    "Memory high: ${mem}% used" "Memory back to normal: ${mem}% used"
    check_state disk "$is_hungry" "Disk low: only ${disk_free}% free" "Disk OK again: ${disk_free}% free"
    check_state fever "$is_fever" "Fever: $fever_text" "Fever gone: $fever_text"

    mood=$(decide_mood)
    epoch=$(date +%s)
    stamp=$(date -d "@$epoch" '+%Y-%m-%d %H:%M:%S')

    echo "$epoch,$stamp,$hostname,$cpu,$mem,$disk_free,$load1,$rx_kbps,$tx_kbps,$temp,$zombies,$mood" >> "$HISTORY"

    # JSON wants null, not the string NA, for "no temperature".
    temp_json=$temp
    [ "$temp" = "NA" ] && temp_json=null

    # Write to a temp file then rename: rename is atomic, so the web page
    # never reads a half-written JSON file.
    cat > "$DATA_DIR/current.json.tmp" <<JSON
{
  "epoch": $epoch,
  "timestamp": "$stamp",
  "hostname": "$hostname",
  "cpu_pct": $cpu,
  "mem_pct": $mem,
  "disk_free_pct": $disk_free,
  "load1": $load1,
  "net_rx_kbps": $rx_kbps,
  "net_tx_kbps": $tx_kbps,
  "net_busy": $net_busy,
  "temp_c": $temp_json,
  "zombies": $zombies,
  "quiet_seconds": $quiet_seconds,
  "interval": $LOG_INTERVAL,
  "mood": "$mood"
}
JSON
    mv "$DATA_DIR/current.json.tmp" "$DATA_DIR/current.json"

    sleep $((LOG_INTERVAL - 1))
done
