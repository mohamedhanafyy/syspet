# Decisions

For each component: the options we considered, what we chose, and why.

## Collector (senses) - Karim

| Question | Options | Choice | Why |
|---|---|---|---|
| Language | bash + awk, Python | **bash + awk** | Required by the spec; awk does the decimal maths bash can't. |
| CPU % | `top -bn1`, `mpstat`, `/proc/stat` busy/total, `/proc/stat` idle vs wall clock | **idle vs wall clock** | `/proc/stat` is the raw source (no extra tools). The textbook busy/total formula was wrong on our VM, which loses timer ticks on busy vCPUs (bug 9); idle time stays exact. |
| Memory % | MemFree, MemAvailable | **(MemTotal - MemAvailable) / MemTotal** | MemFree counts cache as "used", so a healthy Linux box looks full. |
| Disk | `df /`, `df` on the data folder, `/proc/mounts` + statfs | **`df -P` on `/data`** | `/data` is a bind mount of the host folder, so df sees the real disk without mounting the host's whole `/` into the container. |
| Network | `/proc/net/dev`, `/proc/1/net/dev`, host network mode | **`/host/proc/1/net/dev`** | `/proc/net/dev` shows the network of the reader (the container). PID 1's file shows the host's, so the collector needs no `network_mode: host`. |
| Temperature | thermal_zone, `sensors`, skip | **thermal_zone, then `sensors`, else "NA"** | Works on a real laptop; on our VM (no sensors) it falls back gracefully. |
| Extra metric | zombies, open files, swap use, number of processes | **zombie processes** | Real OS concept from the course (process states, `wait()`), counted straight from `/proc`, and easy to demo (`bash -c 'sleep 1 & exec sleep 45'`). |
| Zombie count | `ps`, `/proc/PID/stat`, `/proc/PID/status` | **`/proc/PID/status`** | `ps` is not in the collector's needs; `stat` triggered AppArmor ptrace denials (bug 10). |
| Alert spam | alert every sample, alert on state change, cooldown timer | **state change** | One line when CPU goes high, one when it recovers. Simple to explain, nothing to tune. |
| Timestamp | ISO only, epoch only, both | **both columns** | Epoch for maths (brain, report), readable time for humans. |
| Writing JSON | `jq`, printf/heredoc | **heredoc + temp file + `mv`** | No extra tool; `mv` is atomic so the page never reads half a file. |

## Web (face & skeleton) - Ahmed

| Question | Options | Choice | Why |
|---|---|---|---|
| Server | nginx:alpine, busybox httpd, Python http.server | **busybox httpd** | One command, no config file, runs as non-root on port 8080 with a read-only filesystem. nginx needs config changes (pid file, temp dirs) for that. |
| Image | alpine + busybox-extras, busybox | **busybox:stable** | Alpine's busybox has no httpd (bug 2). |
| Live data | polling, WebSockets, Server-Sent Events | **polling every 3 s** | Static files only - the server needs no code. 3 s is fast enough for a 5 s log interval. |
| Faces | images, canvas, ASCII in `<pre>` | **ASCII in `<pre>`** | Required by the spec, and the mood colour is one CSS variable. |
| Sound | audio files, Web Audio API | **Web Audio API** | No files to ship; two-note chirps are 15 lines of JS. Off by default because browsers block sound before a click. |
| Report chart | JS canvas, inline SVG built by the script | **inline SVG from awk** | The report is a single static file that works without JS; awk already has the numbers. |

## Brain - Hanafy

| Question | Options | Choice | Why |
|---|---|---|---|
| Language | awk, JS | **awk** | Runs in the same tiny image as the other services; no Node needed. |
| Moving average | fixed N samples, time window, two halves of the window | **old half vs new half of a 5-min window** | Gives the readable "rose from 20 % to 55 %" sentence directly. |
| Trend | difference first/last, least-squares line | **least-squares line** | Uses every point, so one noisy sample does not decide the prediction. |
| Window | 10, 7, 5 minutes | **5 min** | Measured by replaying the brain on real history (bug 12): 18/21 detections, 0/20 false alarms. |
| Minimum data | 12, 48, 60 samples | **48 (4 min)** | 1 minute of data made a start-up blip look like a crisis (bug 3). |
| What to predict | CPU, load, disk, memory | **CPU + load (Tired), disk free (Hungry)** | These map to moods. Memory has an alert but no mood of its own. |
| Bonus memory | separate file, inside prediction.json | **memory.json** | Different speed of change and different reader; keeps each awk script short. |

## Guard dog - Hanafy

| Question | Options | Choice | Why |
|---|---|---|---|
| Failed logins | journalctl, `/var/log/auth.log` | **auth.log, journalctl as fallback** | auth.log is a plain file we can mount read-only; journalctl is not in the container (it is used when the script runs on a host without auth.log). |
| Reading only new lines | timestamps, line count, byte offset | **line count** | Easy to explain; a shrinking file = rotated, start again. |
| Ports | `ss -tuln`, `netstat` | **`ss -tuln` + baseline file** | `netstat` is deprecated. Baseline saved in `data/guard/` so it survives restarts. |
| Noisy ports | report all, ignore loopback, ignore ephemeral UDP, allowlist known ports | **ignore loopback + ephemeral UDP + `GUARD_ALLOWED_PORTS`** | VS Code opens random 127.0.0.1 ports; client UDP sockets are not servers (bug 5); the desktop's wsdd (udp:3702) is a known service (bug 13). |
| CPU hogs | `ps aux` %CPU, `top`, `/proc` deltas | **`ps aux --sort=-%cpu` + age ≥ 30 s + allowlist** | Required by the spec. %CPU is a lifetime average, so young processes are skipped (bug 8). |
| Changed files | mtime, size, sha256 | **sha256sum + baseline** | mtime can be faked with `touch`; a hash cannot. After an alert the new hash is accepted, so each change alerts once. |
| Host view | run on host, privileged container, `pid: host` + `network_mode: host` | **pid + network host, read-only mounts** | ps and ss need the host's view; nothing more. Still non-root, read-only, no extra capabilities. |

## Infrastructure - Ahmed

| Question | Options | Choice | Why |
|---|---|---|---|
| Images | one per service, one shared base | **one shared base (`syspet-base`)** | One 10-line Dockerfile for 4 services. Scripts are mounted read-only, so editing a script only needs a restart. |
| Data sharing | named volume, bind mount `./data` | **bind mount `./data`** | The team can open `history.csv` directly (stress diary). `data/.gitkeep` makes the folder exist with the user's ownership on clone. |
| User | root, fixed uid 1000, `${SYSPET_UID:-1000}` | **`${SYSPET_UID:-1000}`** | uid 1000 is the first user on Ubuntu; anyone else sets SYSPET_UID in `.env`. |
| Time | UTC, mount `/etc/localtime` | **mount `/etc/localtime`** | Times in history.csv match the clock on the wall (and the stress diary). |
| Config | env vars in compose, one sourced file | **`config/thresholds.env`, sourced by bash** | One place for every number, with a comment explaining it. |
