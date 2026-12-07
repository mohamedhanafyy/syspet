# Stress diary - Ahmed's machine

Fill this in on YOUR OWN machine. Copy lines from YOUR `data/history.csv`,
never from someone else's file. Write the real times (`date` before and
after each command).

| | |
|---|---|
| Machine | _(laptop model / VM? OS + version - `cat /etc/os-release`)_ |
| User @ host | _(output of `whoami` and `hostname`)_ |
| CPU / RAM / disk | _(`nproc`, `free -h`, `df -h /`)_ |
| Temperature | _(does `ls /sys/class/thermal/` show thermal_zone*? does `sensors` work?)_ |
| Date | |
| SysPet | `docker compose up -d`, LOG_INTERVAL = 5 s |

## Screenshot

> _Slot: screenshot of the SysPet page during one experiment, with a terminal
> next to it that shows `whoami` and `hostname` - it must be YOUR username
> and hostname._
>
> `![Ahmed - SysPet during the CPU test](ahmed-cpu.png)`

## 0. Idle baseline (5 minutes, touch nothing)

- **Start:** **End:**

| Metric | min | avg | max |
|---|---|---|---|
| cpu_pct | | | |
| mem_pct | | | |
| disk_free_pct | | | |
| load1 | | | |
| zombies | | | |

Tip - stats of a time window (put your own epoch numbers):
```bash
awk -F, -v s=START_EPOCH -v e=END_EPOCH 'NR>1 && $1>=s && $1<=e' data/history.csv
```

## 1. CPU - `yes > /dev/null` for 2 minutes

- **Command:** `yes > /dev/null & YP=$!; sleep 120; kill $YP`
- **Start:** **Killed:**
- **What happened to cpu_pct / load1 / mood:**

```
(paste the matching history.csv lines here)
```

## 2. Disk - `fallocate -l 1G big.tmp`, then delete

- **Commands:** `fallocate -l 1G big.tmp` ... `rm big.tmp`
- **Start:** **Deleted:**
- **What happened to disk_free_pct / mood:**

```
(paste the matching history.csv lines here)
```

## 3. Memory - `stress-ng --vm 1 --vm-bytes 75% --timeout 120s`

(Install first if missing: `sudo apt install stress-ng`.)

- **Start:** **End:**
- **What stress-ng printed ("using X GB of Y GB available"):**
- **What happened to mem_pct / mood:**

```
(paste the matching history.csv lines here)
```

## 4. Compared with Hanafy's VM

_(One paragraph: are your numbers different? Why - more cores, real CPU
temperature, SSD, more RAM...? Would our thresholds fit your machine?)_
