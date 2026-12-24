---
title: "SysPet: your computer, as a parrot"
subtitle: "Project documentation, AAST Operating Systems (Project 12th)"
author:
  - "Karim: senses (collector)"
  - "Ahmed: face and skeleton (web page, Docker Compose, report)"
  - "Mohamed Hanafy: brain and guard dog"
date: "24 December 2026"
---

```{=openxml}
<w:p><w:r><w:br w:type="page"/></w:r></w:p>
```

# Introduction

**SysPet** is a system monitor for Linux. Instead of showing a wall of numbers, it shows the health of the computer as a pet: **Sudo**, an ASCII-art parrot on a web page.

SysPet measures the real machine every five seconds: CPU use, memory, free disk space, load average, network traffic, temperature and zombie processes. It saves every measurement in a CSV history file, predicts what will happen in the next 30 minutes, and watches for security events. From all of this it picks **one mood** for Sudo:

| Mood | What it means |
|---|---|
| Happy | Everything is below the warning levels. |
| Tired | The CPU is busy, or the load average is high. |
| Hungry | Free disk space is low. |
| Feverish | The CPU is too hot or, on a machine with no temperature sensor, there are too many zombie processes. |
| Scared | The guard dog found a security event in the last 2 minutes. |
| Worried | The brain predicts trouble in the next 30 minutes. |
| Sleeping | The machine has been very quiet for 3 minutes. |

**Goal.** The project shows the operating-system concepts of the course on a real machine: where Linux keeps its process, memory and CPU information (`/proc`, `/sys`), process states (zombies), file permissions and hashes, open network ports, and containers with limited rights. The rule for the code was that each team member must be able to explain their own part line by line, so the code is plain bash and awk with comments that explain *why*.

**Why a parrot.** Parrots repeat what they hear, and a monitor repeats alerts. For 60 seconds after an alert, Sudo repeats it twice ("CPU high! CPU high! Squawk!"). The name is the one word every Linux user types at their computer.

**What the page shows.** The parrot with its mood and a speech bubble; the vital signs, each with its limit; the brain's prediction and its reason; a live graph of the last 5 minutes; a coloured strip of Sudo's moods in the last hour; the last 5 alerts; and a bonus card with the worst weekday and achievements. A separate page shows a report of the last hour.

**Where it was built and tested.** Everything in this document was measured on one machine: Hanafy's VirtualBox virtual machine (Ubuntu 26.04.1 LTS, kernel 7.0.0-44, 4 virtual CPUs, 5.4 GB RAM, 40 GB disk, no temperature sensor), with Docker Engine and the Docker Compose plugin.

# System design

## Architecture

SysPet is five small programs, each in its own Docker container. They never talk to each other over the network. They only read and write files in one shared folder, `./data`, which is a bind mount of a folder in the project. If one container stops, the others keep running.

![SysPet architecture: the five services and the files they share in ./data](architecture.png){width=100%}

| Service | Owner | Runs | Job |
|---|---|---|---|
| collector | Karim | every 5 s | Measures the machine, decides the mood, writes the history and the current values, raises WARNING/INFO alerts |
| brain | Hanafy | every 15 s | Predicts the mood in 30 minutes from the last 5 minutes of history; also writes the long-term memory |
| guard | Hanafy | every 10 s | Four security checks; writes SECURITY alerts |
| report | Ahmed | every 60 s | Writes an HTML report of the last hour, and the limits for the page |
| web | Ahmed | always | Serves the page and the data files (busybox httpd, port 8080) |

The source of this diagram is `docs/documentation/architecture.dot` (Graphviz).

## Data flow, step by step

1. Every 5 seconds the **collector** reads the host's `/proc` and `/sys` files and `df`.
2. It compares each number with the limits in `config/thresholds.env`.
3. It reads the newest SECURITY line in `alerts.log` (written by the guard) and the brain's `prediction.json`.
4. It picks one mood, using a fixed order (section *Moods*).
5. It appends one line to `history.csv` and replaces `current.json`. When a metric crosses a limit, or comes back, it adds one line to `alerts.log`.
6. Every 15 seconds the **brain** reads the last 5 minutes of `history.csv` and replaces `prediction.json`. It also reads the whole history and replaces `memory.json`.
7. Every 10 seconds the **guard** runs its four checks against the host. If one finds something, it adds a SECURITY line to `alerts.log`. On the next sample the collector makes Sudo Scared.
8. Every 60 seconds the **report** service writes `report.html` and `limits.json`.
9. The **browser** asks the web server for the files every 3 seconds and redraws the parrot, the numbers, the graph and the alerts.

Every JSON file is written to a temporary file first and then renamed with `mv`. A rename is atomic, so a reader always gets the complete old file or the complete new one, never half a file.

## File formats

### history.csv

One line every 5 seconds, with a header line.

| Column | Meaning |
|---|---|
| epoch | Seconds since 1970, used for maths (the brain's "minutes ago", the report's "last 3600 s") |
| timestamp | The same time, readable (local time of the machine) |
| hostname | The machine the line came from |
| cpu_pct | CPU use of the whole machine, % |
| mem_pct | Memory used, % = (MemTotal - MemAvailable) / MemTotal |
| disk_free_pct | Free space on the disk that holds `./data`, % |
| load1 | 1-minute load average |
| net_rx_kbps, net_tx_kbps | Network received and sent, KB/s, measured over 1 second |
| temp_c | CPU temperature in °C, or `NA` when there is no sensor |
| zombies | Number of zombie processes |
| mood | The mood chosen for this sample |

A real sample from `data/history.csv` (2026-12-24, just after a CPU ramp test, so the mood is Worried):

```
$ head -1 data/history.csv; tail -5 data/history.csv
epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood
1798115217,2026-12-24 14:26:57,mohamedhanafy-VirtualBox,14.5,36.6,58.8,1.28,2.2,26.5,NA,0,Worried
1798115222,2026-12-24 14:27:02,mohamedhanafy-VirtualBox,5.4,36.6,58.8,1.18,0.7,0.8,NA,0,Worried
1798115227,2026-12-24 14:27:07,mohamedhanafy-VirtualBox,10.5,36.6,58.8,1.08,1.0,1.1,NA,0,Worried
1798115232,2026-12-24 14:27:12,mohamedhanafy-VirtualBox,14.6,36.4,58.8,1.00,6.1,14.4,NA,0,Worried
1798115238,2026-12-24 14:27:18,mohamedhanafy-VirtualBox,9.3,36.4,58.8,0.92,5.4,46.6,NA,0,Worried
```

### alerts.log

One line per event: `timestamp | level | message`. The levels are **INFO** (back to normal), **WARNING** (a limit was crossed) and **SECURITY** (written by the guard dog). The collector only writes a line when a metric **changes** state, so a CPU that stays busy for 10 minutes writes one WARNING, not 120. Real lines:

```
$ tail -8 data/alerts.log
2026-12-24 14:25:50 | WARNING | CPU high: 26.9% (load 1.09)
2026-12-24 14:26:05 | INFO | CPU back to normal: 19.1%
2026-12-24 14:26:10 | WARNING | CPU high: 24.5% (load 1.62)
2026-12-24 14:26:15 | INFO | CPU back to normal: 19.6%
2026-12-24 14:26:21 | WARNING | CPU high: 29.9% (load 1.52)
2026-12-24 14:26:36 | INFO | CPU back to normal: 19.8%
2026-12-24 14:26:41 | WARNING | CPU high: 27.0% (load 1.36)
2026-12-24 14:26:52 | INFO | CPU back to normal: 8.4%
```

### prediction.json

| Field | Meaning |
|---|---|
| epoch | When the brain made this prediction |
| horizon_minutes | How far ahead it predicts (30) |
| samples | How many history lines were in the window |
| predicted_mood | Happy, Tired or Hungry |
| reason | A sentence a person can read |

A real sample, written at the same time as the history lines above:

```
$ cat data/prediction.json
{
  "epoch": 1798115231,
  "horizon_minutes": 30,
  "samples": 58,
  "predicted_mood": "Tired",
  "reason": "CPU avg rose from 13.0% to 19.2% in 5 min; already past 20% and not improving"
}
```

### current.json

The newest measurement, for the web page. It has the same numbers as the last history line, plus `net_busy` (the network habit), `quiet_seconds` (for Sleeping) and `interval`:

```
$ cat data/current.json
{
  "epoch": 1798115238,
  "timestamp": "2026-12-24 14:27:18",
  "hostname": "mohamedhanafy-VirtualBox",
  "cpu_pct": 9.3,
  "mem_pct": 36.4,
  "disk_free_pct": 58.8,
  "load1": 0.92,
  "net_rx_kbps": 5.4,
  "net_tx_kbps": 46.6,
  "net_busy": false,
  "temp_c": null,
  "zombies": 0,
  "quiet_seconds": 0,
  "interval": 5,
  "mood": "Worried"
}
```

### Other files

- `memory.json`: worst weekday and achievements (written by the brain).
- `limits.json`: the three limits the page draws on its bars (written by the report service from `thresholds.env`).
- `report.html`: the last-hour report.
- `guard/ports.baseline`, `guard/files.baseline`: what the guard dog remembers as normal.
- `experiments.log`: start and end times written by our test scripts.

# Components

## Collector: the senses

- **Owner:** Karim.
- **Files:** `collector/collector.sh`, `collector/alerts.sh`.
- **Purpose:** measure the machine every `LOG_INTERVAL` (5) seconds, decide the mood, save it.
- **Inputs:** host files mounted read-only, `thresholds.env`, `alerts.log` (SECURITY lines), `prediction.json`.
- **Outputs:** `history.csv`, `current.json`, WARNING and INFO lines in `alerts.log`.

### What it reads, and why

| Metric | File (host's, mounted at /host) | Why this file |
|---|---|---|
| CPU % | `/proc/stat` (idle time) and `/proc/uptime` (wall clock) | The raw counters the kernel keeps; no extra tools needed. See below for why idle time and not busy time. |
| Number of CPUs | the `cpuN` lines of `/proc/stat` | Needed to turn idle time into a percentage. |
| Memory % | `/proc/meminfo` (MemTotal, MemAvailable) | MemAvailable counts cache that Linux gives back at once. MemFree would make a healthy machine look full. |
| Free disk % | `df -P /data` | `/data` is a bind mount of the host folder, so `df` sees the host's real disk without mounting the host's whole `/`. |
| Load | `/proc/loadavg` | The kernel's 1-minute load average. |
| Network | `/proc/1/net/dev` | `/proc/net/dev` shows the network of the process that reads it, which inside a container is the container's own network. PID 1 is the host's init, so its file shows the host's network. Loopback and Docker's virtual cards are skipped. |
| Temperature | `/sys/class/thermal/thermal_zone*/temp`, then `sensors` | Works on a laptop with sensors; our VM has none, so the value is `NA`. |
| Zombies | the `State:` line of `/proc/PID/status` for every process | Reading `/proc/PID/stat` instead caused AppArmor "DENIED ptrace" log floods (bug 10). |
| Hostname | `/etc/hostname` | To say which machine a line came from. |

### Key logic

**CPU %.** CPU use needs two readings one second apart, because the counters only grow. The textbook formula (busy time / total time) was wrong on our VM, because VirtualBox loses timer ticks on a busy virtual CPU (bug 9). Idle time stays exact, so the collector uses `CPU % = 100 × (1 - idle_delta / (uptime_delta × number_of_CPUs))`:

*`collector/collector.sh`, lines 40–46:*

```
read_cpu() {
    local label user nice system idle iowait rest
    read -r label user nice system idle iowait rest < "$HOST_PROC/stat"
    local uptime rest2
    read -r uptime rest2 < "$HOST_PROC/uptime"      # e.g. "1234.56 ..."
    echo "$((idle + iowait)) ${uptime/./}"           # 1234.56 s -> 123456
}
```

**Zombies.** `cat` skips a process that exits while it is being read; awk counts the lines whose state is `Z` (bug 4):

*`collector/collector.sh`, lines 123–126:*

```
read_zombies() {
    cat "$HOST_PROC"/[0-9]*/status 2>/dev/null |
        awk '/^State:/ && $2 == "Z" { n++ } END { print n + 0 }'
}
```

**Choosing the mood.** The first rule that matches wins:

*`collector/collector.sh`, lines 156–170:*

```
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
```

**Alerts only on change.** `check_state` remembers the last state of each metric and writes a line only when it changes:

*`collector/alerts.sh`, lines 23–37:*

```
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
```

**Config values used:** `LOG_INTERVAL`, `TIRED_CPU_PCT`, `TIRED_LOAD`, `MEM_WARN_PCT`, `HUNGRY_DISK_FREE_PCT`, `FEVER_TEMP_C`, `FEVER_ZOMBIES`, `NET_BUSY_KBPS`, `SLEEP_CPU_PCT`, `SLEEP_NET_KBPS`, `SLEEP_AFTER_MINUTES`, `SCARED_HOLD_SECONDS`, `PREDICTION_MAX_AGE_SECONDS`.

## Brain

- **Owner:** Hanafy.
- **Files:** `brain/brain.sh` (the loop), `brain/predict.awk` (the prediction), `brain/memory.awk` (bonus memory).
- **Purpose:** answer "if things go on like this, will Sudo be in trouble in the next 30 minutes?"
- **Input:** `history.csv`. It reads no `/proc` file; it only uses the collector's history.
- **Outputs:** `prediction.json`, `memory.json`.

### The loop

Every `BRAIN_INTERVAL` (15) seconds, if the history is not empty, `brain.sh` passes the settings to awk with `-v` (awk cannot read `thresholds.env` itself), writes the answer to a temporary file and renames it:

*`brain/brain.sh`, lines 14–26:*

```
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
```

### How the prediction works

1. Keep only the history lines from the last `BRAIN_WINDOW_MINUTES` (5).
2. If there are fewer than `BRAIN_MIN_SAMPLES` (48, about 4 minutes), answer "Still learning" and Happy. With only 1 minute of data, the start-up blip of the containers was extrapolated to "Tired in 8 min" (bug 3).
3. For each of three metrics (CPU and load for Tired, free disk for Hungry):
   - **Moving average:** the average of the older half and of the newer half of the window. This gives the readable reason, for example "CPU avg rose from 13.0 % to 19.2 % in 5 min".
   - **Trend:** the least-squares straight line through all the points (x = minutes, y = value). Its slope is "% per minute", and its value at "now" is smoother than the last raw sample.
   - **Crossing time:** how many minutes until the line reaches the limit. For example, CPU at 15 % rising 1 % per minute reaches 20 % in 5 minutes.
4. If a metric crosses within `BRAIN_HORIZON_MINUTES` (30), or is already past its limit and not improving, it is a candidate. The earliest crossing wins.
5. If none crosses, the prediction is Happy.

The crossing calculation:

*`brain/predict.awk`, lines 78–86:*

```
            minutes = -1
            already = 0
            if (up[m]) {
                if (value_now >= limit[m]) already = 1
                else if (slope > 0) minutes = (limit[m] - value_now) / slope
            } else {
                if (value_now <= limit[m]) already = 1
                else if (slope < 0) minutes = (value_now - limit[m]) / (-slope)
            }
```

**How the prediction becomes Worried:** the collector reads `prediction.json`. If the prediction is not Happy and is younger than `PREDICTION_MAX_AGE_SECONDS` (120 s), and no stronger mood applies, Sudo is Worried. The age check means that a dead brain cannot keep Sudo worried forever.

### Memory (bonus)

`memory.awk` reads the whole history. It writes:

- **Worst day of the week:** the weekday with the largest share of "bad" samples (any mood except Happy and Sleeping). Days with fewer than 60 samples are ignored.
- **Six achievements:** first heartbeat, 1000 heartbeats, 24 hours without a fever, survived a stress test (Tired, then Happy again), the guard dog's first catch, and night owl (watched between midnight and 5 am). Fever-free time only counts gaps of 60 s or less between samples, so time when the VM was switched off does not count (bug 7). Damaged rows with no valid time are skipped (bug 15).

**Config values used:** `BRAIN_INTERVAL`, `BRAIN_WINDOW_MINUTES`, `BRAIN_HORIZON_MINUTES`, `BRAIN_MIN_SAMPLES`, `TIRED_CPU_PCT`, `TIRED_LOAD`, `HUNGRY_DISK_FREE_PCT`.

## Guard dog

- **Owner:** Hanafy.
- **File:** `guard/guard.sh`, with `config/guard-allowlist.txt`.
- **Purpose:** four security checks every `GUARD_INTERVAL` (10) seconds. Anything suspicious becomes a SECURITY line in `alerts.log`.
- **Inputs:** the host's `/var/log/auth.log`, the host's open ports (`ss`), the host's processes (`ps`), four files in the host's `/etc`, and `/proc/sys/net/ipv4/ip_local_port_range`.
- **Outputs:** SECURITY lines in `alerts.log`; baselines in `data/guard/`.

The four checks are explained in their own chapter (*Guard dog*). The main idea of all four: **remember what is normal, report only what is new, and report it once.**

**Config values used:** `GUARD_INTERVAL`, `GUARD_CPU_PCT`, `GUARD_MIN_AGE_SECONDS`, `GUARD_WATCH_FILES`, `GUARD_IGNORE_LOOPBACK`, `GUARD_ALLOWED_PORTS`.

## Web page and report

- **Owner:** Ahmed.
- **Files:** `web/index.html`, `web/style.css`, `web/app.js` (page logic), `web/charts.js` (graph and mood strip), `web/faces.js` (the 7 faces), `web/report.sh` (the report).
- **Purpose:** show the parrot and the data. Plain HTML, CSS and JavaScript, no frameworks or libraries.
- **Inputs:** `current.json`, `alerts.log`, `prediction.json`, `memory.json`, `limits.json`, `history.csv`, all read over HTTP from the web server.
- **Output:** what the user sees; the report service writes `report.html` and `limits.json`.

**How the page works.** Every 3 seconds `app.js` fetches the files (with `cache: "no-store"`, because they change all the time) and redraws everything. If `current.json` is older than four log intervals, the page says that Sudo cannot hear the collector. `history.csv` grows all day, so the page downloads it only once and then adds the newest measurement from `current.json`; if it misses some samples (for example when the tab was in the background), it downloads the file again:

*`web/charts.js`, lines 35–46:*

```
async function updateSamples(current) {
  const last = samples[samples.length - 1];
  if (!last || current.epoch - last.epoch > current.interval * 3) {
    samples = parseHistory(await getText("data/history.csv"));
  } else if (current.epoch > last.epoch) {
    samples.push({ epoch: current.epoch, cpu: current.cpu_pct,
                   mem: current.mem_pct, disk: current.disk_free_pct,
                   mood: current.mood });
  }
  samples = samples.filter((s) => s.epoch > current.epoch - TIMELINE_SECONDS);
}
```

**Bonus features on the page:** a two-note chirp for each mood when the mood changes (Web Audio API, off until the user clicks, because browsers block sound before a click); a background that follows the time of day of the viewer; the worst weekday and achievements; blinking eyes; a hop when the mood changes; animations turned off for users who ask their system for reduced motion.

**The report.** `report.sh` uses one awk pass over the last hour of `history.csv` to write a summary table (min, average, max), a mood table, and an SVG line chart of CPU and memory, then adds the alerts of that hour. It is one self-contained HTML file with no JavaScript.

## Docker Compose: the skeleton

- **Owner:** Ahmed.
- **Files:** `Dockerfile`, `docker-compose.yml`, `.gitattributes`.
- **One shared base image** (`syspet-base`, alpine with bash, gawk, procps, iproute2 and coreutils) for collector, brain, guard and report. The scripts are not copied into the image: each service mounts its own folder read-only at `/app`, so editing a script only needs a restart.
- **The web server** uses the official `busybox:stable` image, which includes `httpd` (alpine's busybox does not: bug 2).
- **Line endings:** `.gitattributes` forces LF for scripts, so a teammate on Windows cannot break them with CRLF.

The guard is the only service with a view of the host, and the compose file says why:

*`docker-compose.yml`, lines 40–52:*

```
  guard:
    <<: *base
    command: ["bash", "/app/guard.sh"]
    # pid: host - "ps aux" must see the HOST's processes, not only the
    #   guard's own two processes inside its container.
    # network_mode: host - "ss -tuln" lists the listening ports of the
    #   network it lives in; we need the host's ports, not the container's.
    # Both are needed only here; no other service gets this host view.
    pid: host
    network_mode: host
    # Group 4 = "adm" on Ubuntu: the group allowed to read /var/log/auth.log.
    group_add:
      - "4"
```

The full `docker-compose.yml` is in the appendix.

# Moods

The collector checks the rules **from top to bottom**, and the first one that matches wins. Danger comes first, then problems happening now, then problems in the future, then rest. Example: if the CPU is at 50 % and someone changed `/etc/hosts`, both Tired and Scared are true, and Sudo is Scared.

| Order | Mood | Rule | Value in thresholds.env | How the value was chosen |
|---|---|---|---|---|
| 1 | Scared | A SECURITY line in the last `SCARED_HOLD_SECONDS` | 120 s | Long enough to see on the page (40 page refreshes), short enough that Sudo calms down by himself |
| 2 | Feverish | Temperature ≥ `FEVER_TEMP_C`; with no sensor, zombies ≥ `FEVER_ZOMBIES` | 80 °C; 3 zombies | 80 °C could not be measured (no sensor) and is a common "too hot" value. Zombies: 0 when idle, with single-zombie blips during normal use, so 3 ignores the blips |
| 3 | Hungry | Free disk < `HUNGRY_DISK_FREE_PCT` | 57.5 % | Re-measured on 2026-12-20: idle 59.1 %, with a 1 GB file 56.6 %; the limit is between them |
| 4 | Tired | CPU > `TIRED_CPU_PCT` or load > `TIRED_LOAD` | 20 %; 4.0 | CPU: idle max 6.6 %, one busy core 25.7–38.2 %. Load: never above 0.96 in any test; 4.0 = number of CPUs |
| 5 | Worried | A fresh prediction that is not Happy | horizon 30 min, window 5 min | Window chosen by replaying the brain on real history (bug 12) |
| 6 | Sleeping | CPU < `SLEEP_CPU_PCT` and network < `SLEEP_NET_KBPS` for `SLEEP_AFTER_MINUTES` | 8 %; 1500 KB/s; 3 min | Just above the idle CPU peak (6.6 %) and the biggest quiet network spike (1419 KB/s) |
| 7 | Happy | None of the above | – | – |

Memory has a WARNING alert above `MEM_WARN_PCT` (50 %) but no mood of its own. The network has a habit instead of a mood: above `NET_BUSY_KBPS` (2000 KB/s) Sudo ruffles his feathers.

## The faces

The faces are drawn in `web/faces.js`. Each mood changes the crest, the eyes, the beak and some extras, and has its own colour.

**Happy** (colour `#7CFC8A`): "All good! All good! Squawk!", "Pretty system! Pretty system!", "Sudo is happy! Sudo is happy!"

```
        \\ | //
       .-'"""'-.
      /  ^   ^  \
     |    ___    |
     |    \ /    |
      \    V    /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====
```

**Tired** (colour `#FFB347`): "Too much work... too much work...", "CPU so heavy... CPU so heavy... *yawn*"

```
        .  |  .
       .-'"""'-.
      /  _   _  \
     |   -   -   |
     |    \ /    |
      \    V    /   ~
       '-.___.-'  ~
      /|  . .  |\
     / |  . .  | \
   ====\_______/====
```

**Hungry** (colour `#F4D35E`): "Feed me disk space! Feed me disk space!", "Disk is empty! Disk is empty! Crackers please!"

```
        \\ | //
       .-'"""'-.
      /  o   o  \
     |    ___    |
     |   / _ \   |
      \  \___/  /
       '-.___.-'   * crumbs *
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====
```

**Feverish** (colour `#FF6B6B`): "Hot hot! Something's wrong! Something's wrong!", "Zombies in my nest! Zombies in my nest!"

```
        ~  |  ~
       .-'"""'-.   _
      /  @   @  \ | |
     | *  ___  * || |
     |    \ /    ||_|
      \    V    /(___)
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====
```

**Scared** (colour `#C77DFF`): "Intruder! Intruder! SQUAWK!", "Who's there?! Who's there?!"

```
       | | | | |
       .-'"""'-.
      /  O   O  \
     |    ___    |  !!
     |   / _ \   |
      \  \___/  /
       '-.___.-'
     \\|  ~ ~  |//
       |  ~ ~  |
   ====\_______/====
```

**Worried** (colour `#4FC3F7`): "Trouble coming... trouble coming...", "I have a bad feeling! A bad feeling!"

```
        \\ | //
       .-'"""'-.
      /  \   /  \ '
     |   o   o   |
     |    \ /    |
      \   _V_   /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====
```

**Sleeping** (colour `#8E9AAF`): "zzz... crackers... crackers... zzz", "Shhh... system sleeping... sleeping..."

```
         ~ ~ ~       z
       .-'"""'-.   Z
      /         \ z
     |   -   -   |
     |    \ /    |
      \    V    /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====
```

Who drew each face: TODO — Karim and Ahmed (the "Drawn by" column of the faces table in `README.md` is still empty).

# Guard dog

The guard dog runs four checks every 10 seconds. Each one writes a SECURITY line when it finds something, and the collector then shows Sudo as Scared for 2 minutes after the last such line.

## Check 1: failed logins

- **Detects:** SSH login attempts with a wrong password (`Failed password`) or an unknown user name (`Invalid user`).
- **How:** it reads `/var/log/auth.log` (mounted read-only; the container gets the `adm` group, gid 4, which may read it). It remembers how many lines it has already read and only looks at new ones, so an old failed login is never reported twice. On the first run it skips everything already in the file. If the file gets shorter (it was rotated), it starts again from the top. On a host without `auth.log` it asks systemd's journal instead.
- **Tested:** an SSH login with a wrong password on 2026-12-07 gave `22:48:14 | SECURITY | 1 failed login attempt(s): Failed password for mohamedhanafy from 127.0.0.1 port 53154 ssh2`, and Sudo was Scared at 22:48:18. An unknown user name on 2026-12-18 gave `Failed password for invalid user wronguser from 127.0.0.1 port 39730 ssh2`.

## Check 2: new listening ports

- **Detects:** a program that starts waiting for connections from other computers, for example a backdoor.
- **How:** `ss -tulnH` lists the listening ports. The guard runs with `network_mode: host`, so it sees the host's ports. On the first run the list is saved as a baseline in `data/guard/ports.baseline`; after that, every port that is not in the baseline is reported, once. Three kinds of harmless ports are ignored, each because of a real false alarm: loopback ports (only this machine can reach them; VS Code opens random ones), UDP ports in the client range from `/proc/sys/net/ipv4/ip_local_port_range` (programs talking out, not servers, bug 5), and the known services in `GUARD_ALLOWED_PORTS` (`udp:3702`, GNOME's network discovery, bug 13).

*`guard/guard.sh`, lines 84–90:*

```
        # Known, harmless services from the config, e.g. "udp:3702" (wsdd,
        # the desktop's network discovery). Spaces around the list make
        # " udp:3702 " match only the whole word, never "udp:37020".
        case " $GUARD_ALLOWED_PORTS " in
            *" $proto:$port "*) continue ;;
        esac
        echo "$proto $address"
```

- **Tested:** a test server on port 9999 on 2026-12-06 gave `04:25:46 | SECURITY | New listening port: tcp 0.0.0.0:9999`. To repeat it: `python3 -m http.server 9999`, then stop it with Ctrl+C.

## Check 3: unknown programs using a lot of CPU

- **Detects:** a program that is not on the allowlist and uses more than `GUARD_CPU_PCT` (50 %) of one core, for example a hidden crypto miner.
- **How:** `ps aux --sort=-%cpu` lists the busiest processes first (the guard runs with `pid: host`, so it sees the host's processes). It stops at the first one under the limit. A process is only judged if it has been alive for at least `GUARD_MIN_AGE_SECONDS` (30 s), because `ps` shows CPU as an average over the process's whole life, so every new short command looks busy (bug 8). Zombies are skipped, because a process that has ended cannot use CPU (bug 16). The name is compared with the patterns in `config/guard-allowlist.txt`.

*`guard/guard.sh`, lines 145–154:*

```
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
```

- **Tested:** on 2026-12-20, a copy of python3 renamed `sneaky` and running a busy loop gave `11:59:46 | SECURITY | Unknown process using CPU: sneaky (pid 29605, 99.8%)`. In the same test, a busy Node.js program (shown by `ps` as `MainThread`) and a killed `yes` left as a zombie gave no alert.

## Check 4: changed important files

- **Detects:** changes to `/etc/passwd` (users), `/etc/group` (groups), `/etc/hosts` (names and addresses) and `/etc/ssh/sshd_config` (remote login settings). An attacker could add a user, give a user admin rights, send the user to a fake website, or weaken SSH.
- **How:** it keeps a sha256 hash (a "fingerprint") of each file in `data/guard/files.baseline`. If one character changes, the hash is completely different. The modification time is not used, because `touch` can fake it. After an alert the new hash is saved, so each change is reported once and Sudo calms down by himself.

*`guard/guard.sh`, lines 172–186:*

```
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
```

- **Tested:** on 2026-12-07 Hanafy added a line to `/etc/hosts` with sudo: `22:53:25 | SECURITY | File changed: /etc/hosts`. Removing the line again: `22:55:06 | SECURITY | File changed: /etc/hosts`. Sudo was Scared until 22:57:06, two minutes after the last alert, and Happy again at the next samples.

# Thresholds and measurements

All thresholds are in `config/thresholds.env`, and each has a comment saying which measurement it came from. The rule we used: **the limit goes between the highest "normal" value and the lowest "stressed" value.** All runs below are from Hanafy's VM; the exact history lines are in `evidence/stress-diary/hanafy-vm.md`.

**The first measurements were redone.** The first CPU runs on 2026-12-07 were made while VirtualBox ran on top of Windows Hyper-V. They gave numbers that were too low (8–11 % CPU for one busy core, where about 25 % was expected), and the whole VM froze for about 10 minutes (bug 11). Hanafy turned off Hyper-V on the Windows host and restarted it. After that, the idle baseline and all three experiments were done again from scratch, and only the new numbers were used.

## Idle baseline

2026-12-07, 22:16:44 to 22:21:44 (5 minutes, 59 samples). Nothing ran except Ubuntu, VS Code Remote-SSH and the 5 SysPet containers.

| Metric | min | avg | max |
|---|---|---|---|
| cpu_pct | 0.2 | 1.79 | 6.6 |
| mem_pct | 33.3 | 33.89 | 36.1 |
| disk_free_pct | 61.6 | 61.6 | 61.6 |
| load1 | 0.02 | 0.14 | 0.44 |
| network rx + tx | | | 1419 KB/s (largest spike in all quiet windows) |
| zombies | 0 | 0 | 0 |

## Stress experiments

| Experiment | Command | Time (2026-12-07) | Result |
|---|---|---|---|
| CPU | `yes > /dev/null` for 2 minutes | 22:21:44–22:23:44 | 25.7–38.2 % (avg 26.8 %), one of 4 CPUs busy. Back to 0–4 % one sample after the kill. load1 only reached 0.88 |
| Disk | `fallocate -l 1G big.tmp`, delete after 60 s | 22:25:44–22:26:44 | Free disk 61.6 % → 59.1 % within one sample, back to 61.6 % after `rm` |
| Memory | `stress-ng --vm 1 --vm-bytes 75% --timeout 120s` | 22:27:44–22:29:44 | Memory 33.7 % → peak 55.7 %. stress-ng takes 75 % of the *free* memory (1.04 GB), not of all 5.4 GB |
| Network | download of an Ubuntu ISO with curl | 22:58:05–22:58:30 | 1352–2577 KB/s per sample (average 1.85 MB/s) |

## Thresholds chosen

| Threshold | Normal | Stressed | Chosen |
|---|---|---|---|
| TIRED_CPU_PCT | max 6.6 % | min 25.7 % | **20** |
| MEM_WARN_PCT | max 36.1 % | peak 55.7 % | **50** |
| HUNGRY_DISK_FREE_PCT | 59.1 % (re-measured 2026-12-20) | 56.6 % with 1 GB | **57.5** |
| FEVER_ZOMBIES | 0, with 1-zombie blips | test: 3 | **3** |
| NET_BUSY_KBPS | max 1419 KB/s | up to 2577 KB/s | **2000** |
| SLEEP_CPU_PCT | max 6.6 % | – | **8** |
| TIRED_LOAD | max 0.44 | never above 0.96 | **4.0** (number of CPUs) |

**The disk limit is a demo value.** On a 40 GB disk, 1 GB is only about 2.5 percentage points, so the limit has to be close to normal to make the experiment visible; on a real machine we would use about 10 %. The first limit was 60.5 % (idle was 61.6 % on 2026-12-07). Over two weeks the disk filled up to 59.1 % free and Sudo was Hungry all the time, so we measured again on 2026-12-20 and set 57.5 %. On 2026-12-24 free disk was 58.8 %, which is only 1.3 points above the limit.

**Temperature was not measured.** Our VM has no sensor, so `FEVER_TEMP_C=80` is a common value, used only on machines with a sensor.

**Other team members' machines:** TODO — Karim: stress diary on your own machine (`evidence/stress-diary/karim-machine.md` is still an empty template). TODO — Ahmed: the same for `evidence/stress-diary/ahmed-machine.md`.

# Screens

The team decided not to include screenshots of the moods in this document. Section *Testing* lists the time and the result of each mood test, and the history lines of every experiment are in `evidence/stress-diary/hanafy-vm.md`. The diary also has one screenshot of the CPU test (`evidence/stress-diary/hanafy-cpu.png`).

The terminal views are below as text. They were captured on 2026-12-24 at about 14:27, on Hanafy's VM.

**The five services running:**

```
$ docker compose ps
NAME                 IMAGE                COMMAND                  SERVICE     CREATED       STATUS          PORTS
syspet-brain-1       syspet-base:latest   "bash /app/brain.sh"     brain       2 weeks ago   Up 17 minutes   
syspet-collector-1   syspet-base:latest   "bash /app/collector…"   collector   2 weeks ago   Up 17 minutes   
syspet-guard-1       syspet-base:latest   "bash /app/guard.sh"     guard       2 weeks ago   Up 17 minutes   
syspet-report-1      syspet-base:latest   "bash -c 'source /co…"   report      2 weeks ago   Up 17 minutes   
syspet-web-1         busybox:stable       "httpd -f -p 8080 -h…"   web         2 weeks ago   Up 17 minutes   0.0.0.0:8080->8080/tcp, [::]:8080->8080/tcp
```

**The last lines of history.csv, alerts.log and prediction.json** are shown in section *File formats*.

# Testing

Each mood and each guard check was triggered for real. Times are the VM's local clock (EET). Unless noted, the tests ran on 2026-12-07, after the final thresholds were set (the disk limit was 60.5 % at that time; it was re-tested with 57.5 % on 2026-12-20).

## Moods

| Mood | How we triggered it | Result |
|---|---|---|
| Happy | Nothing running (idle baseline) | All 59 samples Happy, 22:16:44–22:21:44 |
| Tired | `yes > /dev/null &` at 22:33:46 | Tired at 22:33:51, WARNING "CPU high: 29.2% (load 0.07)". After the kill at 22:34:46: Worried (the brain still saw the spike), Happy at 22:35:32 |
| Hungry | `fallocate -l 1G big.tmp` at 22:35:46 | Hungry at 22:35:47, WARNING "Disk low: only 59.1% free"; Happy at 22:36:28 after `rm big.tmp`. With the new limit, on 2026-12-20: WARNING at 11:42:41: "Disk low: only 56.6% free", Hungry |
| Feverish | `for i in 1 2 3; do bash -c 'sleep 1 & exec sleep 45' & done` at 22:36:56 | 3 zombies, Feverish at 22:36:58, WARNING "Fever: 3 zombie process(es)" |
| Scared | SSH login with a wrong password at 22:48:02 | Scared at 22:48:18 (more guard tests in the next table) |
| Worried | `for n in 10 20 30 40 50 60; do stress-ng --cpu 1 --cpu-load $n --timeout 60s; done` from 22:49:25 | Total CPU rose 4 % → 16 %, never above the 20 % Tired limit. Worried at 22:50:55 (CPU 6.6 %) |
| Worried, again | the same kind of ramp on 2026-12-24 from 14:22:36 | Worried at 14:25:34; prediction "CPU avg rose from 11.2% to 15.7% in 5 min; at this rate it crosses 20% in 2 min" |
| Sleeping | Nothing touched from 22:44:02 | Sleeping at 22:47:02, after 3 quiet minutes |
| Memory alert (no mood) | `stress-ng --vm 1 --vm-bytes 1500M --vm-keep --timeout 60s` on 2026-12-24, 14:27:52–14:28:53 | WARNING at 14:27:54: "Memory high: 57.3% used", then INFO at 14:28:56: "Memory back to normal: 30.0% used". The mood was Tired, because the memory stressor also keeps one CPU busy |

## Guard checks

| Check | How we triggered it | Result |
|---|---|---|
| Failed logins | SSH with a wrong password (2026-12-07 22:48) and with an unknown user (2026-12-18 22:22) | SECURITY alert for each, Sudo Scared |
| New ports | A test server on port 9999 (2026-12-06) | `New listening port: tcp 0.0.0.0:9999` |
| Unknown CPU program | A busy loop named `sneaky` (2026-12-20 11:59) | SECURITY alert; no alert for a busy Node.js program or a zombie |
| Changed files | A line added to `/etc/hosts` and removed again (2026-12-07 22:53 and 22:55) | One SECURITY alert per change; Sudo Happy again 2 minutes after the last one |

## Other checks

- **Clean start:** the repository was cloned into an empty folder and the `syspet-base` image was deleted first; `docker compose up` built the image and started all 5 services.
- **Brain window:** the brain was replayed on the recorded history with windows of 10, 7 and 5 minutes (bug 12): the 5-minute window detected a slow ramp in 18 of 21 checks and gave 0 false alarms in 20 idle checks.
- **Page:** the page was opened in headless Firefox to check the layout and that the scripts run without errors.

# Bugs

These are the real bugs we hit while building and testing SysPet. Every error message is copied from the terminal, the container logs, `history.csv` or the kernel log; the full stories are in `evidence/bug-stories.md`. The commit is the one that contains the fix.

| # | Bug | Part | Commit |
|---|---|---|---|
| 1 | The web container could not start: "read-only file system" | Ahmed (face) | 474a86f |
| 2 | exec: "httpd": executable file not found | Ahmed (face) | 7ff676e |
| 3 | The brain predicted "Tired" on an idle machine | Hanafy (brain) | f7e2602 (60), 4e0a1cc (48) |
| 4 | The zombie column was sometimes empty | Karim (senses) | bc68529 |
| 5 | After a reboot the guard barked at about 10 random UDP ports | Hanafy (guard) | 71da743 |
| 6 | The guard barked at our own browser and docker CLI | Hanafy (guard) | 71da743, 8b547c6 |
| 7 | "24 hours without a fever" after 10 minutes of data | Hanafy (brain, bonus) | 6a0e9e7 (fixed before the feature was first committed) |
| 8 | Every new program looked like a CPU hog | Hanafy (guard) | d67d740 |
| 9 | yes used a full core, but SysPet said 8 % CPU (VM timer ticks) | Karim (senses) | 2d4cbdb |
| 10 | The kernel log filled with AppArmor "DENIED ptrace" | Karim (senses) | 81079a3 |
| 11 | The whole VM froze for 10 minutes during the CPU test | environment | 0e36f0d (thresholds from the new measurements) |
| 12 | A 10-minute brain window was too slow to see a slow ramp | Hanafy (brain) | 4e0a1cc |
| 13 | Opening the Files app scared the pet | Hanafy (guard) | 9b4d643 |
| 14 | Zero bytes in history.csv and alerts.log after a hard reset | environment | – (data cleaned by hand) |
| 15 | "-499338.6 h fever-free" on the page | Hanafy (brain) | 41e1fb5 |
| 16 | VS Code and a dead process scared the pet | Hanafy (guard) | 7ae8050 |

## Bug 1: The web container could not start: "read-only file system"

*Part: Ahmed (face). Fix commit: 474a86f.*

- **Symptom:** `docker compose up` failed: `make mountpoint "/www/data": ... read-only file system`.
- **How we found it:** The error message on the first start (2026-12-06 04:21).
- **Root cause:** The web container is read-only and `./web` is mounted at `/www`. To mount `./data` at `/www/data`, Docker must first create the empty folder `/www/data` inside a read-only file system.
- **Fix:** The mount point exists in the repository: `web/data/.gitkeep`.

## Bug 2: `exec: "httpd": executable file not found`

*Part: Ahmed (face). Fix commit: 7ff676e.*

- **Symptom:** The web container exited at once.
- **How we found it:** The error message (2026-12-06 04:22).
- **Root cause:** We used `alpine:3`, assuming its busybox has `httpd`. Alpine moved `httpd` to the separate `busybox-extras` package.
- **Fix:** Use the official `busybox:stable` image, which has `httpd`.

## Bug 3: The brain predicted "Tired" on an idle machine

*Part: Hanafy (brain). Fix commit: f7e2602 (60), 4e0a1cc (48).*

- **Symptom:** `prediction.json` said "CPU avg rose from 2.0% to 4.3% in 1 min; at this rate it crosses 50% in 8 min" while the VM was idle.
- **How we found it:** Reading the prediction right after the first start (2026-12-06 04:23). The slope formula was checked on a made-up series and was right.
- **Root cause:** Only 13 samples (1 minute). The CPU blip of Docker starting the containers became a steep line, and a steep line extrapolated 30 minutes crosses any limit.
- **Fix:** `BRAIN_MIN_SAMPLES` 12 → 60, later 48 with the 5-minute window: the brain says "Still learning" until it has minutes of evidence.

## Bug 4: The zombie column was sometimes empty

*Part: Karim (senses). Fix commit: bc68529.*

- **Symptom:** `history.csv` lines with an empty zombies field, and the alert "Fever gone:  zombie process(es)" (2026-12-07 20:51, after a reboot).
- **How we found it:** Reproduced inside the container: `awk: fatal: cannot open file /host/proc/7888/stat`.
- **Root cause:** Bash expands `/host/proc/[0-9]*/stat` into about 280 file names first. If a process exits before awk reaches its file, gawk stops with a fatal error and never prints its result.
- **Fix:** `cat ... 2>/dev/null | awk`: `cat` skips a missing file and goes on.

## Bug 5: After a reboot the guard barked at about 10 random UDP ports

*Part: Hanafy (guard). Fix commit: 71da743.*

- **Symptom:** `New listening port: udp 0.0.0.0:48940` (SECURITY), and more (2026-12-07 20:51).
- **How we found it:** A minute later `ss -tulnp` no longer showed any of them.
- **Root cause:** All were in 32768–60999, the range the kernel gives to client sockets (programs talking out), not servers.
- **Fix:** Ignore UDP ports at or above the start of `/proc/sys/net/ipv4/ip_local_port_range`.

## Bug 6: The guard barked at our own browser and docker CLI

*Part: Hanafy (guard). Fix commit: 71da743, 8b547c6.*

- **Symptom:** `Unknown process using CPU: firefox (pid 5382, 71.2%)`, `docker-compose (pid 8160, 194%)` (2026-12-07).
- **How we found it:** Reading the alerts: these were our own programs.
- **Root cause:** The allowlist was incomplete.
- **Fix:** Firefox and its helpers, `docker`, `docker-compose` and `docker-proxy` added to `config/guard-allowlist.txt`.

## Bug 7: "24 hours without a fever" after 10 minutes of data

*Part: Hanafy (brain, bonus). Fix commit: 6a0e9e7 (fixed before the feature was first committed).*

- **Symptom:** `memory.json` said "40.4 h fever-free so far" (2026-12-07 20:56).
- **How we found it:** We had only about 10 minutes of real history at that time.
- **Root cause:** Fever-free time was "last sample - first sample", and the VM had been switched off for about 40 hours in between.
- **Fix:** Add up only gaps of 60 s or less between samples. Result: "0.1 h fever-free so far".

## Bug 8: Every new program looked like a CPU hog

*Part: Hanafy (guard). Fix commit: d67d740.*

- **Symptom:** `snap-update-ns (pid 14019, 122%)`, `depmod (pid 14237, 53.8%)`, `WebExtensions (pid 16119, 50.7%)` (2026-12-07 20:57–20:59).
- **How we found it:** At first we thought the allowlist was too short again.
- **Root cause:** `ps` %CPU is CPU time divided by the time the process has been alive, so a 1-second-old program that used 1 second of CPU shows 100 %.
- **Fix:** Only judge processes alive for at least `GUARD_MIN_AGE_SECONDS` (30 s).

## Bug 9: `yes` used a full core, but SysPet said 8 % CPU (VM timer ticks)

*Part: Karim (senses). Fix commit: 2d4cbdb.*

- **Symptom:** During the first CPU test, `history.csv` said 8–11 % where about 25 % was expected; the pet stayed Happy (2026-12-07 21:07–21:09).
- **How we found it:** `top` showed `yes` at 99.4 %. No cgroup CPU limit was set. Per-CPU `/proc/stat` over 3 seconds showed only 100 ticks on the busy CPU instead of 300.
- **Root cause:** The VirtualBox guest loses timer ticks on a busy virtual CPU, so busy time is under-counted. Idle time is still measured exactly.
- **Fix:** `CPU % = 100 × (1 - idle_delta / (uptime_delta × CPUs))`, with `/proc/uptime`. Test: `yes` → 26–32 %, idle → 1–2 %. After Hyper-V was turned off the busy CPU still logged only 226 of 300 ticks, so the formula was kept.

## Bug 10: The kernel log filled with AppArmor "DENIED ptrace"

*Part: Karim (senses). Fix commit: 81079a3.*

- **Symptom:** `apparmor="DENIED" operation="ptrace" ... comm="cat"`, 270 lines in 3 minutes (2026-12-07 21:26).
- **How we found it:** `journalctl -k`. The zombie count itself was right.
- **Root cause:** Reading another user's `/proc/PID/stat` makes the kernel check ptrace permission for a few private fields. Docker's AppArmor profile says no, and logs each no.
- **Fix:** Read the `State:` line of `/proc/PID/status` instead: 0 denials from the collector. The guard's `ps` still causes about 110 lines per 2 minutes, which we accept.

## Bug 11: The whole VM froze for 10 minutes during the CPU test

*Part: environment. Fix commit: 0e36f0d (thresholds from the new measurements).*

- **Symptom:** A `sleep 120` came back after 11 minutes; `history.csv` had no line for 621 s; the kernel log said "soft lockup - CPU#0 stuck for 575s!" (2026-12-07 21:14–21:25).
- **How we found it:** The kernel log: every program in the VM had stopped, including the kernel's own watchdogs.
- **Root cause:** The Windows host had Hyper-V on, so VirtualBox ran through Hyper-V's "native API". Under CPU load the guest lost timer interrupts (this made bug 9 worse) and here stopped completely.
- **Fix:** Hanafy turned off Hyper-V / VBS on Windows. The idle baseline and all experiments were redone and the thresholds were set from the new numbers.

## Bug 12: A 10-minute brain window was too slow to see a slow ramp

*Part: Hanafy (brain). Fix commit: 4e0a1cc.*

- **Symptom:** During a slow CPU ramp (22:39–22:44) the pet stayed Happy and became Worried only at 22:44:04, after the ramp had ended.
- **How we found it:** Replaying the brain on the recorded history with three window sizes.
- **Root cause:** (a) The replay tool also read rows after the replay time: fixed with `$1 <= now`. (b) The 10-minute window still held the 29 % spike of a test 6 minutes earlier, so the line through "high, low, slowly rising" was almost flat.
- **Fix:** `BRAIN_WINDOW_MINUTES=5`: 18/21 detections and 0/20 false alarms (10 minutes: 4/21 and 5/20). Live retest: Worried after 90 s of ramp.

## Bug 13: Opening the Files app scared the pet

*Part: Hanafy (guard). Fix commit: 9b4d643.*

- **Symptom:** 16 alerts in 20 s like `New listening port: udp [ff02::c]%veth9ccb30f:3702` (2026-12-07 23:44).
- **How we found it:** `ss -tulnp` showed one program on port 3702 on every interface: `wsdd`, started by GNOME when the Files app was opened.
- **Root cause:** A real new listener, but a harmless, known one.
- **Fix:** `GUARD_ALLOWED_PORTS="udp:3702"` in `thresholds.env`.

## Bug 14: Zero bytes in history.csv and alerts.log after a hard reset

*Part: environment. Fix commit: – (data cleaned by hand).*

- **Symptom:** `file data/alerts.log` said "data"; `grep` printed nothing for lines visible with `tail`; `cat -A` showed lines starting with NUL bytes (found 2026-12-07 23:45).
- **How we found it:** `cat -A` on both files.
- **Root cause:** The VM was hard-reset while Hyper-V was being turned off. After an unclean power-off, ext4 can leave the end of a file that was being written filled with zeros.
- **Fix:** With the collector and guard stopped, `tr -d '\000'` on both files (same number of lines before and after). No code change at that time (see bug 15).

## Bug 15: "-499338.6 h fever-free" on the page

*Part: Hanafy (brain). Fix commit: 41e1fb5.*

- **Symptom:** The achievements said "-499338.6 h fever-free so far" (2026-12-20 11:45).
- **How we found it:** Line 3165 of history.csv started with 285 NUL bytes; the journal of that session stopped with no shutdown messages.
- **Root cause:** Another unclean power-off. awk reads NUL bytes + a number as 0, so the row's time was 1970.
- **Fix:** `memory.awk` skips rows whose time is not above 0. Result: "3.9 h fever-free so far".

## Bug 16: VS Code and a dead process scared the pet

*Part: Hanafy (guard). Fix commit: 7ae8050.*

- **Symptom:** `Unknown process using CPU: MainThread (pid 3959, 71.5%)` and `yes <defunct> (pid 21034, 90.6%)` (2026-12-20).
- **How we found it:** `ps` showed pid 3959 was the VS Code server.
- **Root cause:** Node.js names its main thread `MainThread`, so `ps` never shows `node`. The `yes` process was a zombie: `ps` still shows its old %CPU and adds " <defunct>" to its name.
- **Fix:** `MainThread` added to the allowlist; processes in state Z are skipped. Retest: no alert for either, an alert for an unknown program.

# Design decisions

Every option we considered is listed in `evidence/decisions.md`. The main decisions:

- **A Linux virtual machine (VirtualBox) to develop and test on.** SysPet reads `/proc` and `/sys`, so it needs a real Linux kernel. Why a VM was chosen over WSL is not recorded in the repository: TODO — Hanafy. One consequence we found: the VM loses timer ticks on a busy virtual CPU (bug 9) and froze while it ran on Hyper-V (bug 11).
- **Bash and awk only** for the collector, alerts, brain and guard. The project brief requires it; awk does the decimal maths that bash cannot; and it keeps each container tiny.
- **CSV history with a header**, not a database. The brief asks for it, and every tool we use reads CSV directly: awk, the report, a spreadsheet, `tail -f`. Two time columns: epoch for maths, timestamp for people.
- **No frameworks** on the web page: plain HTML, CSS and JavaScript. The page polls static files every 3 seconds, so the server runs no code; busybox httpd is enough.
- **Non-root, read-only containers.** Every service runs as uid 1000 with a read-only root file system and an in-memory `/tmp` (next chapter).
- **Host access only where needed.** Only the guard has `pid: host` (for `ps`) and `network_mode: host` (for `ss`). The collector gets the host's network numbers from `/proc/1/net/dev`, so it does not need host networking.
- **Files as the only interface between services.** Simple to explain and to debug (`tail -f`), and a crashed service does not stop the others. Atomic writes (temporary file + `mv`) prevent half-written files.
- **Thresholds from measurements**, all in one file with a comment on each.
- **Committing to main.** A team rule set by Hanafy at the start: all work goes on the `main` branch, with no per-part branches or pull requests. The reason is not recorded in the repository: TODO — Hanafy.

# Security

| Measure | Where | Why |
|---|---|---|
| Non-root user | `user: "${SYSPET_UID:-1000}:${SYSPET_GID:-1000}"` on every service; `USER 1000:1000` in the Dockerfile | A bug in a script cannot change the system as root |
| Read-only root file system | `read_only: true` on every service | A container cannot change its own programs; scripts can only write to `/data` and `/tmp` |
| tmpfs `/tmp` | `tmpfs: - /tmp` on the base services | A small in-memory folder for temporary files, gone when the container stops |
| Scripts mounted read-only | `./collector:/app:ro`, `./brain:/app:ro`, ... | A container cannot change its own code |
| Host files read-only | `/proc:/host/proc:ro`, `/sys:/host/sys:ro`, `/etc:/host/etc:ro`, `/var/log:/host/var/log:ro`, `/etc/hostname:ro`, `/etc/localtime:ro` | The services can look at the host but never change it |
| Host view only for the guard | `pid: host`, `network_mode: host` on the guard only, with a comment saying why | `ps` and `ss` must see the host; no other service gets this |
| Only the group it needs | `group_add: "4"` (adm) on the guard only | Needed to read `/var/log/auth.log` |
| No extra rights | no `privileged`, no added capabilities, Docker's default AppArmor profile left on | Bug 10: the guard's `ps` causes AppArmor log lines, and we accepted that rather than turn AppArmor off |
| Web server serves files only | busybox httpd, `./web` and `./data` mounted read-only | The server runs no code from the page |

# How to run

You need Linux with Docker Engine and the Docker Compose plugin.

```
git clone https://github.com/mohamedhanafyy/syspet.git
cd syspet
docker compose up -d          # builds one small image, starts 5 containers
docker compose ps             # all 5 services should be "Up"
```

Open **http://localhost:8080** (from another computer: `http://<vm-ip>:8080`, or forward port 8080 in VS Code). Data appears within 5 seconds; the brain starts predicting after about 4 minutes of history.

```
docker compose logs -f guard  # watch one service
tail -f data/history.csv      # the raw history
tail -f data/alerts.log       # alerts as they happen
docker compose down           # stop (data/ is kept)
```

- **User id not 1000?** Check with `id -u`. If it is different, create `.env` next to `docker-compose.yml` with `SYSPET_UID=...` and `SYSPET_GID=...`.
- **Changing a threshold:** edit `config/thresholds.env`, then `docker compose restart`. For example, `BRAIN_HORIZON_MINUTES` is how far ahead the brain predicts.
- **Failed-login check:** needs `/var/log/auth.log` (Ubuntu with rsyslog) and an SSH server (`openssh-server`).

# Limitations and future work

**Limitations**

- **Tested on one machine.** All measurements come from Hanafy's VM. Karim's and Ahmed's stress diaries are still empty (TODO — Karim, TODO — Ahmed).
- **Temperature was never tested**, because the VM has no sensor. Feverish was only tested with zombies.
- **The disk limit is a demo value** close to the normal free space. The disk keeps filling, so it must be measured again when Sudo is Hungry for no reason.
- **The guard trusts process names.** A harmful program could name itself `node` or `bash` and pass check 3.
- **The web server has no password** and listens on all network interfaces (port 8080), so anyone on the same network can see the data and the alerts.
- **The guard's `ps` causes AppArmor log lines** (about 110 per 2 minutes when we counted).
- **`history.csv` is never rotated** (about 1.5 MB per day), and the page downloads it once when it opens.
- **Unclean power-offs can damage the last lines** of the log files (bugs 14 and 15). The code now skips damaged rows, but the VM should be shut down from Ubuntu.
- **The brain only draws straight lines.** It cannot predict sudden events, and it does not predict memory.

**Future work**

- Check the program's path, not only its name, in the guard dog.
- Rotate `history.csv` (for example one file per day) and let the page fetch only the last part.
- Let each machine set its own limits after an automatic idle baseline.
- Bind the web server to localhost by default, or add a password.
- Test Feverish with a real temperature sensor on a laptop.
- Predict memory, and give it its own mood.

# Appendix

## A. config/thresholds.env

```
# SysPet configuration - every threshold and interval lives here.
# Sourced by bash (collector, brain, guard, report): KEY=VALUE, no spaces
# around "=". Change a value, then: docker compose restart
#
# All numbers below were MEASURED on Hanafy's VM (VirtualBox, Ubuntu 26.04,
# 4 vCPU, 5.4 GB RAM, 40 GB disk) on 2026-12-07, after Hyper-V was turned off:
#   idle baseline  22:16:44-22:21:44  (59 samples)
#   CPU  yes       22:21:44-22:23:44
#   disk fallocate 22:25:44-22:26:44
#   mem  stress-ng 22:27:44-22:29:44
# Full numbers: evidence/stress-diary/hanafy-vm.md

# ---------- collector ----------

# One history line every 5 s: fine enough to see a 2-minute stress test as
# ~24 points, small enough to keep history.csv tiny (~1.5 MB per day).
LOG_INTERVAL=5

# Tired (CPU): idle max was 6.6 %, ONE busy core ("yes") gave 25.7-38.2 %.
# 20 sits between: 3x above the idle peak, below the weakest stress sample.
TIRED_CPU_PCT=20

# Tired (load): never above 0.96 in any experiment (load1 lags; 2 min of
# "yes" only reached 0.88). Set to the number of vCPUs (4): above it,
# processes are queueing for a CPU - a backup signal, e.g. for heavy I/O.
TIRED_LOAD=4.0

# Memory alert: idle 33.3-36.1 % used, stress-ng --vm-bytes 75% peaked at
# 55.7 % (stress-ng takes 75 % of FREE memory, not of all RAM). 50 is clearly
# above idle and is crossed by the memory test.
MEM_WARN_PCT=50

# Hungry: re-measured 2026-12-20. Idle free disk is 59.1 %; with the 1 GB file
# it falls to 56.6 %. The limit must sit between them: 57.5 = 1.6 points
# (~640 MB) below normal. It was 60.5 (from 61.6 % idle on 2026-12-07), but the
# disk slowly filled up and Sudo was Hungry all the time. If that happens
# again, re-measure. On a real machine we would use ~10 %; this value exists to
# make the experiment visible.
HUNGRY_DISK_FREE_PCT=57.5

# Feverish, real temperature: our VM has no sensor (no thermal_zone, no
# lm-sensors), so this was NOT measurable here. 80 C is a common "too hot"
# point for desktop CPUs; used only on a machine with a sensor.
FEVER_TEMP_C=80

# Feverish, extra metric (used when temperature is NA): zombie processes.
# Idle on the fast VM: 0. But on 2026-12-07 we saw 1-zombie blips lasting one
# sample (21:02:23, 21:08:14) during normal use. 3 ignores those blips.
FEVER_ZOMBIES=3

# Habit (ruffle feathers): the biggest network spike in QUIET windows was
# 1419 KB/s (VS Code Remote-SSH traffic). A real download (curl of an Ubuntu
# ISO, 22:58:05-22:58:30, avg 1.85 MB/s) gave samples of 1352-2577 KB/s.
# 2000 is never reached when quiet and is reached by half the download samples.
NET_BUSY_KBPS=2000

# Sleeping: CPU below the idle peak (6.6 %) and no network spike above the
# quiet-window maximum (1419 KB/s), for 3 minutes in a row.
SLEEP_CPU_PCT=8
SLEEP_NET_KBPS=1500
SLEEP_AFTER_MINUTES=3

# Scared lasts 2 min after the last SECURITY alert: long enough to see on
# the page (40 polls), short enough that the pet calms down by itself.
SCARED_HOLD_SECONDS=120

# ---------- brain ----------

BRAIN_INTERVAL=15
# Look at the last 5 min (60 samples). Chosen by replaying the brain on the
# real history of 2026-12-07: during a slow CPU ramp (22:39-22:44, 4 % -> 16 %)
# a 5 min window predicted trouble in 18/21 checks, a 10 min window in only
# 4/21 (the old 29 % spike of the "yes" test 6 min earlier kept the line flat);
# in idle windows: 5 min -> 0/20 false alarms, 10 min -> 5/20.
BRAIN_WINDOW_MINUTES=5
BRAIN_HORIZON_MINUTES=30
# Need 4 min (48 samples) before trusting a trend: with 1 min of data the
# start-up blip of the containers was extrapolated to "Tired in 8 min"
# (bug-stories.md, bug 3).
BRAIN_MIN_SAMPLES=48
# A prediction older than this is ignored (brain container died).
PREDICTION_MAX_AGE_SECONDS=120

# ---------- guard dog ----------

GUARD_INTERVAL=10
# Unknown process alert: above 50 % of one core. In normal use the busiest
# long-running process in "ps aux --sort=-%cpu" was 21.5 % (our editor, on
# 2026-12-06); "yes" shows ~100 %. Processes must be alive 30 s first,
# because ps %CPU is a lifetime average (bug-stories.md).
GUARD_CPU_PCT=50
GUARD_MIN_AGE_SECONDS=30
GUARD_WATCH_FILES="/etc/passwd /etc/group /etc/hosts /etc/ssh/sshd_config"
# VS Code Remote-SSH opens random 127.0.0.1 ports on every reconnect.
GUARD_IGNORE_LOOPBACK=yes
# Known listening services that are not an attack ("proto:port", space
# separated). udp:3702 = wsdd, GNOME's Windows-network discovery: opening the
# Files app started it at 2026-12-07 23:44:14 and it listened on every
# interface - 16 SECURITY alerts and a Scared pet (bug-stories.md, bug 13).
GUARD_ALLOWED_PORTS="udp:3702"

# ---------- report ----------

REPORT_INTERVAL=60
```

## B. docker-compose.yml

```
# SysPet - docker compose up, then open http://localhost:8080

# Settings shared by collector, brain, guard and report ("<<: *base" copies
# them in). Volumes are NOT here: a service's own "volumes:" list would
# replace this one, not add to it, so each service lists all its mounts.
x-base: &base
  build: .
  image: syspet-base:latest
  # Never root. 1000 = first user on Ubuntu, so files in ./data are yours.
  user: "${SYSPET_UID:-1000}:${SYSPET_GID:-1000}"
  # The container cannot change its own files; scripts only write to /data
  # and to /tmp (a small in-memory folder).
  read_only: true
  tmpfs:
    - /tmp
  restart: unless-stopped

services:
  collector:
    <<: *base
    command: ["bash", "/app/collector.sh"]
    volumes:
      - ./collector:/app:ro
      - ./config:/config:ro
      - ./data:/data
      - /etc/localtime:/etc/localtime:ro
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /etc/hostname:/host/hostname:ro

  brain:
    <<: *base
    command: ["bash", "/app/brain.sh"]
    volumes:
      - ./brain:/app:ro
      - ./config:/config:ro
      - ./data:/data
      - /etc/localtime:/etc/localtime:ro

  guard:
    <<: *base
    command: ["bash", "/app/guard.sh"]
    # pid: host - "ps aux" must see the HOST's processes, not only the
    #   guard's own two processes inside its container.
    # network_mode: host - "ss -tuln" lists the listening ports of the
    #   network it lives in; we need the host's ports, not the container's.
    # Both are needed only here; no other service gets this host view.
    pid: host
    network_mode: host
    # Group 4 = "adm" on Ubuntu: the group allowed to read /var/log/auth.log.
    group_add:
      - "4"
    # Start after web so its port 8080 is already in the first baseline.
    depends_on:
      - web
    volumes:
      - ./guard:/app:ro
      - ./config:/config:ro
      - ./data:/data
      - /etc/localtime:/etc/localtime:ro
      - /etc:/host/etc:ro
      - /var/log:/host/var/log:ro

  report:
    <<: *base
    # Rebuild data/report.html every REPORT_INTERVAL seconds.
    # $$ = a literal $ for bash (compose would try to fill in a single $).
    command: ["bash", "-c", "source /config/thresholds.env; while true; do bash /app/report.sh; sleep $$REPORT_INTERVAL; done"]
    volumes:
      - ./web:/app:ro
      - ./config:/config:ro
      - ./data:/data
      - /etc/localtime:/etc/localtime:ro

  web:
    # busybox has a tiny web server (httpd); serves files, runs no code.
    image: busybox:stable
    user: "${SYSPET_UID:-1000}:${SYSPET_GID:-1000}"
    read_only: true
    restart: unless-stopped
    command: ["httpd", "-f", "-p", "8080", "-h", "/www"]
    ports:
      - "8080:8080"
    volumes:
      - ./web:/www:ro
      - ./data:/www/data:ro
```

## C. Repository tree

```
syspet/
  .gitattributes
  .gitignore
  AI_LOG.md
  DESIGN.md
  Dockerfile
  README.md
  docker-compose.yml
  brain/
    brain.sh
    memory.awk
    predict.awk
  collector/
    alerts.sh
    collector.sh
  config/
    guard-allowlist.txt
    thresholds.env
  data/
    .gitkeep
  docs/documentation/
    SysPet_Documentation.docx
    SysPet_Documentation.md
    SysPet_Documentation.pdf
    architecture.dot
    architecture.png
  evidence/
    bug-stories.md
    decisions.md
  evidence/stress-diary/
    ahmed-machine.md
    hanafy-cpu.png
    hanafy-vm.md
    karim-machine.md
  guard/
    guard.sh
  web/
    app.js
    charts.js
    faces.js
    index.html
    report.sh
    style.css
  web/data/
    .gitkeep
```
