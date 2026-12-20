# SysPet - Design

Five design choices, and why we made them. Details of every option we
considered: `evidence/decisions.md`. Bugs that changed our design:
`evidence/bug-stories.md`.

## 1. Log format

`data/history.csv`, one line every `LOG_INTERVAL` (5) seconds, with a header:

```
epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood
1796675641,2026-12-07 22:34:01,mohamedhanafy-VirtualBox,26.7,34.4,61.6,0.21,0.1,0.1,NA,0,Tired
```

- **CSV, not a database:** the spec asks for it, and every tool we use (awk,
  the report, a spreadsheet, `tail -f`) reads CSV directly.
- **Two time columns:** `epoch` (seconds since 1970) is for maths - the brain
  needs "minutes ago" for its trend line, and the report needs "last 3600 s".
  `timestamp` is for people reading the file.
- **`hostname`:** each team member runs SysPet on their own machine; the column
  proves which machine a line came from (stress diaries).
- **Rates, not counters, for the network:** KB/s over 1 second, so a line
  means something on its own.
- **`temp_c` = `NA`** when there is no sensor, never a fake 0.
- **`mood` in every line:** the brain's memory (worst weekday, achievements)
  and the report's mood table need the mood history, not only the numbers.
- **Why 5 s:** a 2-minute stress test becomes ~24 points (enough for a trend),
  and a day is ~17,000 lines (~1.5 MB) - no rotation needed for this project.

Alerts are a separate log, `data/alerts.log`: `timestamp | level | message`,
levels `INFO`, `WARNING`, `SECURITY`. Only state *changes* are logged.

## 2. Thresholds

All thresholds live in `config/thresholds.env` and were **measured** on our VM
(not guessed): a 5-minute idle baseline, then the 3 stress experiments
(`evidence/stress-diary/hanafy-vm.md`). Rule we used: **the limit goes between
the highest "normal" value and the lowest "stressed" value**.

| Threshold | Normal (idle) | Stressed | Chosen |
|---|---|---|---|
| TIRED_CPU_PCT | max 6.6 % | one core busy: min 25.7 % | **20** |
| MEM_WARN_PCT | max 36.1 % | stress-ng peak 55.7 % | **50** |
| HUNGRY_DISK_FREE_PCT | 59.1 % (2026-12-20) | with 1 GB file: 56.6 % | **57.5** |
| FEVER_ZOMBIES | 0, with 1-zombie blips | test: 3 | **3** |
| NET_BUSY_KBPS | max 1419 KB/s | download: up to 2577 KB/s | **2000** |
| SLEEP_CPU_PCT | max 6.6 % | - | **8** |
| TIRED_LOAD | max 0.44 | never above 0.96 | **4.0** (= number of vCPUs) |

Two honest notes:
- **Disk:** on a 40 GB disk, 1 GB is only 2.5 points, so 57.5 % is a demo value.
  On a real machine we would use ~10 %. The first limit was 60.5 % (idle was
  61.6 % on 2026-12-07); the disk filled up over two weeks and the pet was
  always Hungry, so we measured again.
- **Temperature (FEVER_TEMP_C=80):** not measurable on our VM (no sensor), so
  it is a common "too hot" value for desktop CPUs, used only where a sensor exists.

The measuring also taught us things no guess would have: our VM lost timer
ticks under load (bug 9), and the brain needed a 5-minute window, not 10
(bug 12).

## 3. Personality - Sudo the parrot

- **Name: Sudo.** The one word every Linux user shouts at their computer; a
  parrot that says "sudo" is a joke any Linux user will get.
- **Why a parrot:** parrots *repeat* what they hear. That is exactly what a
  monitor does with alerts. So Sudo's way of talking is to **repeat the last
  alert twice**: `CPU high: 29.2%` becomes **"CPU high! CPU high! Squawk!"**
  (for 60 s after the alert). Otherwise it says one of its mood sentences, and
  every sentence repeats its key words: "Feed me disk space! Feed me disk space!"
- **Habit:** Sudo **ruffles its feathers when the network is busy**
  (`net_busy` in current.json, rx+tx > NET_BUSY_KBPS) - the face shakes and the
  page says "ruffling feathers (network busy)".
- **Faces:** a front view with a crest on top (`\\ | //`), round head, hooked
  beak (`\ /` over `V`), wings and a perch (`====`). The mood changes the
  crest (flat `~ ~ ~` asleep, straight up `| | | | |` scared), the eyes
  (`^ ^`, `- -`, `@ @`, `O O`), the beak (open when hungry or scared) and
  extras (a thermometer when feverish, `Z z` when sleeping, a sweat drop when
  worried). Each mood also has its own colour and animation (breathing,
  slow breathing when asleep, shaking when scared).
- **Mood priority** (first match wins): Scared > Feverish > Hungry > Tired >
  Worried > Sleeping > Happy. Danger first, then real problems now, then
  problems in the future, then rest.

## 4. Extra metric - zombie processes

Our VM has no temperature sensor (no `/sys/class/thermal/thermal_zone*`, no
`lm-sensors`), so Feverish uses an extra metric: the **number of zombie
processes**.

- **Why zombies:** it is a real OS-course concept - a child process that has
  exited but whose parent never called `wait()`, so it keeps a slot in the
  process table. A few are harmless and short-lived; many mean a buggy parent
  program, which really is a sign the system is "sick".
- **How:** count `State: Z (zombie)` lines in `/proc/*/status` (bug 10 explains
  why `status` and not `stat`).
- **Threshold 3:** we saw single zombies for one sample during normal use, so 1
  would make the pet sick for nothing.
- **Temperature code is kept:** on a Linux machine with sensors, Feverish uses
  the real CPU temperature and zombies are only logged.
- **Demo:** `bash -c 'sleep 1 & exec sleep 45'` - the shell replaces itself
  with `sleep 45`, which never waits for its child `sleep 1`, so the child is a
  zombie for 45 s. Three of them make Sudo Feverish.

## 5. Report style

`web/report.sh` writes `data/report.html` every minute (the `report` service);
it is linked from the main page.

- **One self-contained HTML file:** inline CSS and an inline SVG chart, no JS
  and no external files, so it can be emailed or opened from disk.
- **Same look as the page:** dark teal background and the mood colours, and
  Sudo's face at the top - the report is "written by the parrot".
- **Contents:** a summary table (min / average / max of CPU, memory, free disk,
  load), a mood table (how many samples in each mood, with %), a line chart of
  CPU and memory over the hour, and every alert of that hour.
- **Chart built by awk:** each sample becomes an SVG point
  (`x = seconds into the hour`, `y = 200 - value x 1.8`), drawn as a
  `<polyline>` with grid lines every 25 %. No library, about 20 lines.
