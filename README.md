# SysPet - your computer, as a parrot

```
        \\ | //
       .-'"""'-.        Hi, I'm Sudo.
      /  ^   ^  \       I watch your Linux machine and show
     |    ___    |      how it feels. All good! All good!
     |    \ /    |
      \    V    /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====
```

SysPet is a system monitor for Linux that shows your computer's health as
**Sudo**, an ASCII parrot on a web page. It reads real metrics from `/proc`,
`/sys`, `df`, `ss` and `ps`, keeps a CSV history, predicts the next 30 minutes,
watches for security events, and changes mood:

| Mood | When |
|---|---|
| Happy | everything below the warning levels |
| Tired | CPU % or load average above the limit |
| Hungry | free disk space below the limit |
| Feverish | CPU temperature too high - or, with no sensor (VMs), too many zombie processes |
| Scared | the guard dog saw a security event in the last 2 minutes |
| Worried | the brain predicts trouble in the next 30 minutes |
| Sleeping | very low activity for 3 minutes |

AAST - Operating Systems, Project 12.

## Setup and run

You need Linux with **Docker Engine** and the **Docker Compose plugin**.

```bash
git clone https://github.com/mohamedhanafyy/syspet.git
cd syspet
docker compose up -d          # builds one small image, starts 5 containers
```

Open **http://localhost:8080**. (From another computer: `http://<vm-ip>:8080`,
or forward port 8080 in VS Code.) Data appears within 5 seconds; the brain
starts predicting after 4 minutes of history.

```bash
docker compose ps             # all 5 services should be "Up"
docker compose logs -f guard  # watch one service
tail -f data/history.csv      # the raw history
docker compose down           # stop (data/ is kept)
```

**Your user id is not 1000?** The containers run as uid/gid 1000 (the first
user on Ubuntu) so they can write to `./data`. Check with `id -u`; if it is
different, create a file `.env` next to docker-compose.yml:
```
SYSPET_UID=1001
SYSPET_GID=1001
```

**Changing a threshold or the log interval:** edit `config/thresholds.env`,
then `docker compose restart`. Every value there has a comment saying which
measurement it came from.

**Failed-login check:** needs `/var/log/auth.log` (Ubuntu with rsyslog) and the
`adm` group to be gid 4 (standard on Ubuntu). To test it, install
`openssh-server` and try `ssh wronguser@localhost`.

## Architecture

```
   HOST (read-only)                       CONTAINERS (non-root, read-only rootfs)
 ┌──────────────────────┐
 │ /proc  /sys          │──────────▶ collector ──writes──▶ data/history.csv
 │ /etc/hostname        │            (senses)    ├────────▶ data/current.json
 └──────────────────────┘                        └────────▶ data/alerts.log  (WARNING/INFO)
                                          ▲  reads prediction.json   ▲
                                          │  + SECURITY lines        │
                                          │                          │
                                        brain ◀──reads── history.csv │
                                          ├──writes──▶ data/prediction.json
                                          └──writes──▶ data/memory.json
 ┌──────────────────────┐                                            │
 │ host processes (ps)  │  pid: host                                 │
 │ host ports (ss)      │──network_mode: host──▶ guard ──writes──────┘ (SECURITY)
 │ /var/log/auth.log    │                        (dog)    data/guard/*.baseline
 │ /etc/passwd, hosts.. │
 └──────────────────────┘
                                        report ◀──reads── history.csv, alerts.log
                                          └──writes──▶ data/report.html, limits.json

   browser ──every 3 s──▶ web (busybox httpd :8080)
                           serves web/  (index.html, style.css, app.js, charts.js, faces.js)
                           and data/    (current.json, history.csv, alerts.log,
                                         prediction.json, memory.json, limits.json,
                                         report.html) read-only
```

All services share one folder, `./data` (gitignored). Nothing talks over the
network except the browser to the web server: the services only read and
write files. Only the guard gets `pid: host` and `network_mode: host`, because
`ps` and `ss` must see the host, not the container.

## Repository layout

```
collector/   collector.sh, alerts.sh          - senses
brain/       brain.sh, predict.awk, memory.awk - brain
guard/       guard.sh                          - guard dog
web/         index.html, style.css, app.js, charts.js, faces.js, report.sh - face
config/      thresholds.env, guard-allowlist.txt
data/        runtime output (gitignored)
evidence/    stress-diary/, bug-stories.md, decisions.md
Dockerfile, docker-compose.yml, DESIGN.md, AI_LOG.md
```

## Who owns what

| Part | Owner | GitHub |
|---|---|---|
| Senses (collector) | Karim | karimmoaawed186 |
| Face & skeleton (web, docker-compose, report) | Ahmed | Ahmed2511 |
| Brain + Guard dog | Hanafy | mohamedhanafyy |

## Faces

All 7 faces are in `web/faces.js`.

| Mood | Face idea | Sentence (Sudo repeats itself) | Drawn by |
|---|---|---|---|
| Happy | `^ ^` eyes, crest up | "All good! All good! Squawk!" | |
| Tired | heavy `-` eyelids, crest down | "Too much work... too much work..." | |
| Hungry | `o o` eyes, open beak, crumbs | "Feed me disk space! Feed me disk space!" | |
| Feverish | `@ @` eyes, red cheeks, thermometer | "Zombies in my nest! Zombies in my nest!" | |
| Scared | `O O` eyes, crest straight up, open beak | "Intruder! Intruder! SQUAWK!" | |
| Worried | frowning brows, sweat drop | "Trouble coming... trouble coming..." | |
| Sleeping | closed eyes, flat crest, `Z z` | "zzz... crackers... crackers... zzz" | |

## Try the moods

| Mood | Command |
|---|---|
| Tired | `yes > /dev/null &` ... then `kill %1` |
| Hungry | `fallocate -l 1G big.tmp` ... then `rm big.tmp` |
| Feverish | `for i in 1 2 3; do bash -c 'sleep 1 & exec sleep 45' & done` |
| Scared | `ssh wronguser@localhost` (wrong password), or start a server: `python3 -m http.server 9999` |
| Worried | slowly rising load: `for n in 10 20 30 40 50 60; do stress-ng --cpu 1 --cpu-load $n --timeout 60s; done` |
| Sleeping | touch nothing for 3 minutes |

## More

- `DESIGN.md` - the 5 design choices and why
- `evidence/stress-diary/` - our measurements; `evidence/bug-stories.md` - real bugs

