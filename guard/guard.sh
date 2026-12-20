#!/usr/bin/env bash
# SysPet guard dog - every GUARD_INTERVAL seconds, run 4 security checks.
# Anything suspicious goes to alerts.log with level SECURITY, which makes
# the collector switch the pet to "Scared".
#
#   1. failed logins       (auth.log, or journalctl when run on the host)
#   2. new listening ports (ss -tuln vs a saved baseline)
#   3. unknown processes using a lot of CPU (ps vs an allowlist)
#   4. changed files       (sha256sum vs a saved baseline)

CONFIG=${CONFIG:-/config/thresholds.env}
ALLOWLIST=${ALLOWLIST:-/config/guard-allowlist.txt}
DATA_DIR=${DATA_DIR:-/data}
HOST_ROOT=${HOST_ROOT:-/host}               # where the host's / is visible
AUTH_LOG=${AUTH_LOG:-$HOST_ROOT/var/log/auth.log}

source "$CONFIG"

ALERTS_LOG="$DATA_DIR/alerts.log"
STATE_DIR="$DATA_DIR/guard"                 # baselines survive restarts
mkdir -p "$STATE_DIR"

log_security() {
    printf '%s | SECURITY | %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$ALERTS_LOG"
    echo "guard: $1"
}

# ---------- check 1: failed logins ----------

# We remember how many lines of auth.log we already read and only look at
# the new ones, so an old failed login is never reported twice.
auth_seen=-1          # -1 = first run: skip everything that is already there
last_journal_check=$(date +%s)

check_failed_logins() {
    local new_lines="/tmp/auth.new"

    if [ -r "$AUTH_LOG" ]; then
        local total
        total=$(wc -l < "$AUTH_LOG")
        if [ "$auth_seen" -lt 0 ] || [ "$total" -lt "$auth_seen" ]; then
            # First run, or the file was rotated (it got shorter): start here.
            [ "$auth_seen" -lt 0 ] && auth_seen=$total || auth_seen=0
        fi
        tail -n +$((auth_seen + 1)) "$AUTH_LOG" | head -n $((total - auth_seen)) > "$new_lines"
        auth_seen=$total
    elif command -v journalctl > /dev/null; then
        # Host without auth.log (no rsyslog): ask systemd's journal instead.
        journalctl --no-pager -q --since "@$last_journal_check" > "$new_lines" 2>/dev/null
        last_journal_check=$(date +%s)
    else
        return
    fi

    # "Failed password" = wrong password; "Invalid user" = unknown username.
    local failed count first
    failed=$(grep -E 'sshd.*(Failed password|Invalid user)' "$new_lines")
    [ -n "$failed" ] || return
    count=$(echo "$failed" | wc -l)
    first=$(echo "$failed" | head -1 | grep -oE '(Failed password|Invalid user).*' | cut -c1-80)
    log_security "$count failed login attempt(s): $first"
}

# ---------- check 2: new listening ports ----------

# One line per listener, e.g. "tcp 0.0.0.0:22".
list_ports() {
    ss -tulnH | awk '{ print $1, $5 }' | while read -r proto address; do
        # Loopback-only listeners cannot be reached from another machine.
        # VS Code Remote-SSH opens random ones on every reconnect, which
        # would scare the pet for nothing.
        if [ "$GUARD_IGNORE_LOOPBACK" = "yes" ]; then
            case "$address" in
                127.*|\[::1\]*) continue ;;
            esac
        fi
        # UDP sockets on a port the kernel hands out to CLIENTS (the
        # ephemeral range, 32768-60999 on Linux) are programs talking out,
        # e.g. a browser at login - not a server waiting for strangers.
        port=${address##*:}
        if [ "$proto" = "udp" ] && [ "$port" -ge "$EPHEMERAL_LOW" ]; then
            continue
        fi
        # Known, harmless services from the config, e.g. "udp:3702" (wsdd,
        # the desktop's network discovery). Spaces around the list make
        # " udp:3702 " match only the whole word, never "udp:37020".
        case " $GUARD_ALLOWED_PORTS " in
            *" $proto:$port "*) continue ;;
        esac
        echo "$proto $address"
    done | sort -u
}

# First port of the client (ephemeral) range, e.g. "32768   60999" -> 32768.
read -r EPHEMERAL_LOW EPHEMERAL_HIGH < /proc/sys/net/ipv4/ip_local_port_range

declare -A ALERTED_PORT

check_ports() {
    local baseline="$STATE_DIR/ports.baseline"
    local current="/tmp/ports.now"
    list_ports > "$current"

    if [ ! -s "$baseline" ]; then
        cp "$current" "$baseline"
        echo "guard: saved port baseline ($(wc -l < "$baseline") listeners)"
        return
    fi

    # comm -13: lines only in the second file = listeners not in the baseline.
    local port
    comm -13 "$baseline" "$current" > /tmp/ports.new
    while read -r port; do
        [ -n "$port" ] || continue
        if [ -z "${ALERTED_PORT[$port]}" ]; then
            log_security "New listening port: $port"
            ALERTED_PORT[$port]=1
        fi
    done < /tmp/ports.new
}

# ---------- check 3: unknown high-CPU processes ----------

is_allowed() {
    local name=$1
    local pattern
    while read -r pattern; do
        # Skip comments and blank lines; patterns may use * like "stress-ng*".
        case "$pattern" in ''|\#*) continue ;; esac
        [[ "$name" == $pattern ]] && return 0
    done < "$ALLOWLIST"
    return 1
}

declare -A ALERTED_PID

check_processes() {
    local user pid cpu rest name age
    # Highest CPU first, so we can stop at the first one under the limit.
    ps aux --sort=-%cpu --no-headers | while read -r user pid cpu rest; do
        awk -v c="$cpu" -v l="$GUARD_CPU_PCT" 'BEGIN { exit !(c > l) }' || break
        # ps %CPU = CPU time / time alive. A process alive for 1 second that
        # used 1 second of CPU shows 100%, so every short command looks like
        # a CPU hog. Only judge processes alive for a while.
        age=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
        [ -n "$age" ] && [ "$age" -ge "$GUARD_MIN_AGE_SECONDS" ] || continue
        # State Z = zombie: it already ended, so it cannot be using CPU now.
        # ps still shows its old %CPU and adds " <defunct>" to its name.
        [ "$(ps -o state= -p "$pid" 2>/dev/null)" = "Z" ] && continue
        # Process name as the kernel knows it (no path, max 15 characters).
        name=$(ps -o comm= -p "$pid" 2>/dev/null)
        [ -n "$name" ] || continue
        is_allowed "$name" && continue
        echo "$pid $cpu $name"
    done > /tmp/procs.bad

    while read -r pid cpu name; do
        [ -n "$pid" ] || continue
        if [ -z "${ALERTED_PID[$pid]}" ]; then
            log_security "Unknown process using CPU: $name (pid $pid, ${cpu}%)"
            ALERTED_PID[$pid]=1
        fi
    done < /tmp/procs.bad
}

# ---------- check 4: changed files ----------

check_files() {
    local baseline="$STATE_DIR/files.baseline"
    local file hash old

    for file in $GUARD_WATCH_FILES; do
        [ -r "$HOST_ROOT$file" ] || continue
        hash=$(sha256sum "$HOST_ROOT$file" | cut -d' ' -f1)
        old=$(grep " $file\$" "$baseline" 2>/dev/null | cut -d' ' -f1)

        if [ -z "$old" ]; then
            echo "$hash $file" >> "$baseline"          # first time we see it
        elif [ "$old" != "$hash" ]; then
            log_security "File changed: $file"
            # Accept the new version so we alert once per change, not forever.
            grep -v " $file\$" "$baseline" > /tmp/files.tmp
            echo "$hash $file" >> /tmp/files.tmp
            cp /tmp/files.tmp "$baseline"
        fi
    done
}

# ---------- main loop ----------

echo "guard: checking every ${GUARD_INTERVAL}s"
while true; do
    check_failed_logins
    check_ports
    check_processes
    check_files
    sleep "$GUARD_INTERVAL"
done
