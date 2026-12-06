#!/usr/bin/env bash
# SysPet alerts - sourced by collector.sh (not run on its own).
# Writes "timestamp | level | message" lines to alerts.log, but only when a
# metric CHANGES state (ok -> high or high -> ok). Without this, a CPU that
# stays busy for 10 minutes would write 120 identical lines and bury the
# alerts that matter.

ALERTS_LOG="$DATA_DIR/alerts.log"

# Remembers the last state of every metric: STATE[cpu]=high or ok.
# Lives in memory only, so after a restart a metric that is still high
# alerts once more - that is on purpose, the user should hear about it.
declare -A STATE

log_alert() {
    local level=$1
    local message=$2
    printf '%s | %s | %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$message" >> "$ALERTS_LOG"
}

# check_state NAME IS_HIGH HIGH_MESSAGE OK_MESSAGE
#   IS_HIGH is "yes" or "no" (decided by the caller from the thresholds).
check_state() {
    local name=$1
    local is_high=$2
    local high_msg=$3
    local ok_msg=$4
    local old=${STATE[$name]:-ok}

    if [ "$is_high" = "yes" ] && [ "$old" = "ok" ]; then
        log_alert "WARNING" "$high_msg"
        STATE[$name]=high
    elif [ "$is_high" = "no" ] && [ "$old" = "high" ]; then
        log_alert "INFO" "$ok_msg"
        STATE[$name]=ok
    fi
}
