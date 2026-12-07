# SysPet brain - predict the mood in the next HORIZON minutes.
# Input : history.csv (epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,...)
# Output: prediction.json on stdout.
#
# Method, per metric, using only the last WINDOW minutes of history:
#   1. Moving average: average of the OLDER half vs the NEWER half of the
#      window - this is the "CPU avg rose from 20% to 55%" in the reason.
#   2. Linear trend: least-squares straight line through the points
#      (x = minutes, y = value). Its slope is "% per minute".
#   3. From the line's value now, how many minutes until it crosses the
#      threshold? If that is within the horizon -> we predict trouble.
#
# Variables passed in with -v: now, window_min, horizon_min, min_samples,
#   tired_cpu, tired_load, hungry_disk

BEGIN {
    FS = ","
    n = 0
    names[1] = "cpu";  column[1] = 4; label[1] = "CPU";       unit[1] = "%"; limit[1] = tired_cpu;   up[1] = 1; mood[1] = "Tired"
    names[2] = "load"; column[2] = 7; label[2] = "Load";      unit[2] = "";  limit[2] = tired_load;  up[2] = 1; mood[2] = "Tired"
    names[3] = "disk"; column[3] = 6; label[3] = "Free disk"; unit[3] = "%"; limit[3] = hungry_disk; up[3] = 0; mood[3] = "Hungry"
}

# Keep only data rows (skip the header) that are inside the window.
# "<= now" matters only when replaying old history for testing.
NR > 1 && $1 >= now - window_min * 60 && $1 <= now {
    n++
    x[n] = ($1 - now) / 60          # minutes ago, so "now" is x = 0
    for (m = 1; m <= 3; m++) {
        y[m, n] = $(column[m]) + 0
    }
}

# Least-squares line through (x[i], y[m,i]); sets slope and value_now.
function fit_line(m,    i, sx, sy, sxx, sxy, denominator) {
    sx = 0; sy = 0; sxx = 0; sxy = 0
    for (i = 1; i <= n; i++) {
        sx  += x[i]
        sy  += y[m, i]
        sxx += x[i] * x[i]
        sxy += x[i] * y[m, i]
    }
    denominator = n * sxx - sx * sx
    if (denominator == 0) slope = 0
    else slope = (n * sxy - sx * sy) / denominator
    # The line's value at x = 0 (now). Smoother than the last raw sample.
    value_now = sy / n - slope * (sx / n)
}

# Average of samples from index first to last.
function average(m, first, last,    i, sum) {
    sum = 0
    for (i = first; i <= last; i++) sum += y[m, i]
    return sum / (last - first + 1)
}

function json_escape(s) {
    gsub(/"/, "\\\"", s)
    return s
}

END {
    if (n < min_samples) {
        predicted = "Happy"
        reason = "Still learning: only " n " samples in the last " window_min " min (need " min_samples ")."
    } else {
        span = -x[1]                   # minutes covered by the window
        half = int(n / 2)
        best_time = -1                 # earliest crossing found so far
        steady_text = ""

        for (m = 1; m <= 3; m++) {
            fit_line(m)
            old_avg = average(m, 1, half)
            new_avg = average(m, half + 1, n)

            # Minutes until the line crosses the limit (-1 = never/not soon).
            minutes = -1
            already = 0
            if (up[m]) {
                if (value_now >= limit[m]) already = 1
                else if (slope > 0) minutes = (limit[m] - value_now) / slope
            } else {
                if (value_now <= limit[m]) already = 1
                else if (slope < 0) minutes = (value_now - limit[m]) / (-slope)
            }

            direction = (new_avg >= old_avg) ? "rose" : "fell"
            story = sprintf("%s avg %s from %.1f%s to %.1f%s in %.0f min", \
                label[m], direction, old_avg, unit[m], new_avg, unit[m], span)

            if (already && ((up[m] && slope >= 0) || (!up[m] && slope <= 0))) {
                # Already past the limit and not getting better.
                this_time = 0
                this_text = story "; already past " limit[m] unit[m] " and not improving"
            } else if (minutes >= 0 && minutes <= horizon_min) {
                this_time = minutes
                this_text = sprintf("%s; at this rate it crosses %s%s in %.0f min", \
                    story, limit[m], unit[m], minutes)
            } else {
                this_time = -1
            }

            if (this_time >= 0 && (best_time < 0 || this_time < best_time)) {
                best_time = this_time
                predicted = mood[m]
                reason = this_text
            }
            if (m == 1) steady_text = story
        }

        if (best_time < 0) {
            predicted = "Happy"
            reason = steady_text "; no limit is crossed in the next " horizon_min " min."
        }
    }

    printf "{\n"
    printf "  \"epoch\": %d,\n", now
    printf "  \"horizon_minutes\": %d,\n", horizon_min
    printf "  \"samples\": %d,\n", n
    printf "  \"predicted_mood\": \"%s\",\n", predicted
    printf "  \"reason\": \"%s\"\n", json_escape(reason)
    printf "}\n"
}
