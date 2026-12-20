#!/usr/bin/env bash
# SysPet report - turn the last hour of history.csv into a styled HTML page
# (data/report.html) with a summary table, a mood table, an inline SVG chart
# and the alerts of that hour. Runs once; the "report" service repeats it.
#
# Also writes data/limits.json: the limits from thresholds.env, so the web page
# can draw them without having its own copy of the numbers.
#
# Run by hand on the host:
#   CONFIG=config/thresholds.env DATA_DIR=./data bash web/report.sh

CONFIG=${CONFIG:-/config/thresholds.env}
source "$CONFIG"

DATA_DIR=${DATA_DIR:-/data}
HISTORY="$DATA_DIR/history.csv"
OUT="$DATA_DIR/report.html"

# Temp file + rename, so the page never reads a half-written file.
cat > "$DATA_DIR/limits.json.tmp" <<JSON
{
  "tired_cpu": $TIRED_CPU_PCT,
  "mem_warn": $MEM_WARN_PCT,
  "hungry_disk": $HUNGRY_DISK_FREE_PCT
}
JSON
mv "$DATA_DIR/limits.json.tmp" "$DATA_DIR/limits.json"

if [ ! -s "$HISTORY" ]; then
    echo "report: no history yet" >&2
    exit 0
fi

now=$(date +%s)
since=$((now - 3600))
generated=$(date '+%Y-%m-%d %H:%M:%S')
since_text=$(date -d "@$since" '+%Y-%m-%d %H:%M:%S')
hostname=$(tail -1 "$HISTORY" | cut -d, -f3)

# ---------- 1. tables + chart, all from one pass of awk ----------
# Chart: 720 x 220 px. x = seconds within the hour, y = 0..100 %.
body=$(awk -F, -v since="$since" '
    NR > 1 && $1 >= since {
        n++
        t[n] = $1; cpu[n] = $4; mem[n] = $5; disk[n] = $6; load[n] = $7
        moods[$12]++
        # Running min / max / sum for the summary table.
        for (c = 4; c <= 7; c++) {
            v = $c + 0
            if (n == 1 || v < lo[c]) lo[c] = v
            if (n == 1 || v > hi[c]) hi[c] = v
            sum[c] += v
        }
    }

    # Turn one series into an SVG "x1,y1 x2,y2 ..." points list.
    function points(series,    i, x, y, out) {
        out = ""
        for (i = 1; i <= n; i++) {
            x = 40 + (t[i] - since) / 3600 * 670
            y = 200 - series[i] * 1.8          # 100% -> 20px from the top
            out = out sprintf("%.1f,%.1f ", x, y)
        }
        return out
    }

    END {
        if (n == 0) { print "<p>No samples in the last hour.</p>"; exit }

        name[4] = "CPU %"; name[5] = "Memory used %"; name[6] = "Disk free %"; name[7] = "Load (1 min)"
        print "<h2>Summary</h2>"
        printf "<p>%d samples.</p>\n", n
        print "<table><tr><th>Metric</th><th>Min</th><th>Average</th><th>Max</th></tr>"
        for (c = 4; c <= 7; c++) {
            printf "<tr><td>%s</td><td>%.1f</td><td>%.1f</td><td>%.1f</td></tr>\n", \
                name[c], lo[c], sum[c] / n, hi[c]
        }
        print "</table>"

        print "<h2>Moods</h2>"
        print "<table><tr><th>Mood</th><th>Samples</th><th>Share</th></tr>"
        for (m in moods) {
            printf "<tr><td class=\"mood %s\">%s</td><td>%d</td><td>%.0f%%</td></tr>\n", \
                m, m, moods[m], moods[m] * 100 / n
        }
        print "</table>"

        print "<h2>CPU and memory over the hour</h2>"
        print "<svg viewBox=\"0 0 720 230\" class=\"chart\">"
        # Grid lines every 25%.
        for (p = 0; p <= 100; p += 25) {
            y = 200 - p * 1.8
            printf "<line x1=\"40\" y1=\"%.0f\" x2=\"710\" y2=\"%.0f\" class=\"grid\"/>", y, y
            printf "<text x=\"34\" y=\"%.0f\" class=\"axis\" text-anchor=\"end\">%d%%</text>\n", y + 4, p
        }
        print "<text x=\"40\" y=\"222\" class=\"axis\">-60 min</text>"
        print "<text x=\"710\" y=\"222\" class=\"axis\" text-anchor=\"end\">now</text>"
        printf "<polyline points=\"%s\" class=\"cpu\"/>\n", points(cpu)
        printf "<polyline points=\"%s\" class=\"mem\"/>\n", points(mem)
        print "</svg>"
        print "<p class=\"legend\"><span class=\"cpu-key\">CPU %</span> <span class=\"mem-key\">Memory %</span></p>"
    }
' "$HISTORY")

# ---------- 2. alerts of the last hour ----------
# Timestamps are "YYYY-MM-DD HH:MM:SS", so plain text comparison = time order.
alerts=$(awk -F' [|] ' -v since="$since_text" '
    $1 >= since { printf "<tr class=\"%s\"><td>%s</td><td>%s</td><td>%s</td></tr>\n", $2, $1, $2, $3 }
' "$DATA_DIR/alerts.log" 2>/dev/null)
[ -n "$alerts" ] || alerts='<tr><td colspan="3">No alerts - a quiet hour.</td></tr>'

# ---------- 3. the page ----------
cat > "$OUT.tmp" <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>SysPet report - $hostname</title>
<style>
  body { font-family: "Segoe UI", Ubuntu, sans-serif; background: #0f2027; color: #e8f1f2;
         max-width: 820px; margin: 30px auto; padding: 0 20px; }
  h1 { margin-bottom: 0; }
  .sub { color: #9fb3b8; margin-top: 4px; }
  h2 { color: #7CFC8A; font-size: 1.1rem; margin-top: 28px; }
  table { border-collapse: collapse; width: 100%; }
  th, td { padding: 6px 10px; border-bottom: 1px solid #2c4a52; text-align: left; }
  th { background: #203a43; }
  tr:nth-child(even) td { background: rgba(255,255,255,0.03); }
  .chart { width: 100%; background: #13262d; border-radius: 10px; }
  .grid { stroke: #2c4a52; stroke-width: 1; }
  .axis { fill: #9fb3b8; font-size: 11px; }
  .cpu { fill: none; stroke: #FFB347; stroke-width: 2; }
  .mem { fill: none; stroke: #4FC3F7; stroke-width: 2; }
  .cpu-key { color: #FFB347; } .mem-key { color: #4FC3F7; margin-left: 16px; }
  .mood.Happy { color: #7CFC8A; } .mood.Tired { color: #FFB347; } .mood.Hungry { color: #F4D35E; }
  .mood.Feverish { color: #FF6B6B; } .mood.Scared { color: #C77DFF; }
  .mood.Worried { color: #4FC3F7; } .mood.Sleeping { color: #8E9AAF; }
  tr.SECURITY td { color: #C77DFF; } tr.WARNING td { color: #FFB347; }
  pre { color: #7CFC8A; }
</style>
</head>
<body>
<pre>
   \\\\ | //
  .-'"""'-.   SysPet report
 /  ^   ^  \\  written by Sudo the parrot
 |   \\ /   |
  '-._V_.-'
</pre>
<h1>The last hour on $hostname</h1>
<p class="sub">From $since_text to $generated</p>
$body
<h2>Alerts in this hour</h2>
<table><tr><th>Time</th><th>Level</th><th>Message</th></tr>
$alerts
</table>
</body>
</html>
HTML
mv "$OUT.tmp" "$OUT"
echo "report: wrote $OUT"
