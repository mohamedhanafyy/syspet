# Stress diary - Hanafy's VM

| | |
|---|---|
| Machine | VirtualBox VM on a Windows host, Ubuntu 26.04.1 LTS, kernel 7.0.0-44 |
| User @ host | `mohamedhanafy@mohamedhanafy-VirtualBox` |
| CPU / RAM / disk | 4 vCPU, 5.4 GB RAM, 40 GB disk (`/dev/sda2`) |
| Temperature | none - no `thermal_zone`, no `sensors` -> `temp_c` = NA, Feverish uses zombies |
| Date | 2026-12-07 (all times EET, local VM clock) |
| SysPet | `docker compose up -d`, LOG_INTERVAL = 5 s |

All lines below are copied unchanged from `data/history.csv`. Start and end
times were written by the experiment script itself (`date` before and after
each command) into `data/experiments.log`.

> **Important:** these experiments ran with the *provisional* thresholds
> (TIRED_CPU_PCT=50, HUNGRY_DISK_FREE_PCT=10, MEM_WARN_PCT=85), so the `mood`
> column often says Happy. That is exactly why we ran them: the numbers below
> are what `config/thresholds.env` is now based on. The mood tests with the
> final thresholds are at the end.

## Screenshots

One screenshot per experiment (slots below, inside sections 1-3). Each one
must show **the SysPet page** (mood + numbers reacting) **and a terminal**
where you just ran `whoami; hostname; date` (here: mohamedhanafy / mohamedhanafy-VirtualBox).

How to add one:
1. Save the image in this folder with the exact name given in the slot
   (e.g. `evidence/stress-diary/hanafy-cpu.png`).
2. In the slot, replace the line in backticks with the same text **without**
   the backticks, so the image shows.
3. `git add evidence/stress-diary/hanafy-cpu.png evidence/stress-diary/hanafy-vm.md`,
   commit, `git pull`, `git push`.


---

## 0. Idle baseline

- **Command:** none - nothing running except Ubuntu, VS Code Remote-SSH and the 5 SysPet containers
- **Start:** 2026-12-07 22:16:44 **End:** 22:21:44 (5 min, 59 samples)

| Metric | min | avg | max |
|---|---|---|---|
| cpu_pct | 0.2 | 1.79 | 6.6 |
| mem_pct | 33.3 | 33.89 | 36.1 |
| disk_free_pct | 61.6 | 61.6 | 61.6 |
| load1 | 0.02 | 0.14 | 0.44 |
| net rx+tx KB/s | | | 1419 (largest spike in all quiet windows) |
| zombies | 0 | 0 | 0 |

```
epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood
1796674604,2026-12-07 22:16:44,mohamedhanafy-VirtualBox,6.6,35.8,61.6,0.44,4.0,9.2,NA,0,Happy
1796674610,2026-12-07 22:16:50,mohamedhanafy-VirtualBox,2.0,36.1,61.6,0.40,3.5,67.2,NA,0,Happy
1796674615,2026-12-07 22:16:55,mohamedhanafy-VirtualBox,1.0,36.1,61.6,0.37,0.7,0.6,NA,0,Happy
... (59 rows in total, all Happy) ...
1796674890,2026-12-07 22:21:30,mohamedhanafy-VirtualBox,1.7,33.3,61.6,0.10,1.0,1.1,NA,0,Happy
1796674895,2026-12-07 22:21:35,mohamedhanafy-VirtualBox,1.7,33.4,61.6,0.09,0.8,0.8,NA,0,Happy
1796674900,2026-12-07 22:21:40,mohamedhanafy-VirtualBox,1.7,33.4,61.6,0.08,0.5,0.5,NA,0,Happy
```

## 1. CPU - `yes > /dev/null` for 2 minutes

- **Command:** `yes > /dev/null & YP=$!; sleep 120; kill $YP`
- **Start:** 2026-12-07 22:21:44 **Killed:** 22:23:44 **Watched until:** 22:25:44
- **Expected:** one of 4 vCPUs fully busy -> about 25 % total CPU.
- **Seen:** 25.7 - 38.2 % (avg 26.8) while running, back to 0-4 % within one
  sample after the kill. load1 only reached 0.88: the 1-minute load average
  is a slow, smoothed value and one process can push it to at most ~1.


**Screenshot - CPU test** (re-run of the same command for the screenshot:
`yes > /dev/null` from 2026-12-07 23:46:51 to 23:48:51; the history lines below are
from the original run at 22:21:44). Terminal: `whoami; hostname; date` at 23:47:32.
Page: Tired, CPU 27.5 %, last heartbeat 23:47:33. (Browser bookmarks bar cropped out.)

![Hanafy - CPU test](hanafy-cpu.png)

```
epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood
1796674906,2026-12-07 22:21:46,mohamedhanafy-VirtualBox,25.7,33.5,61.6,0.07,0.5,0.6,NA,0,Happy
1796674911,2026-12-07 22:21:51,mohamedhanafy-VirtualBox,26.0,33.5,61.6,0.15,0.5,0.5,NA,0,Happy
1796674916,2026-12-07 22:21:56,mohamedhanafy-VirtualBox,26.7,33.5,61.6,0.22,0.9,0.9,NA,0,Happy
1796674921,2026-12-07 22:22:01,mohamedhanafy-VirtualBox,26.5,33.5,61.6,0.28,0.5,0.5,NA,0,Happy
1796674926,2026-12-07 22:22:06,mohamedhanafy-VirtualBox,25.7,33.5,61.6,0.34,0.5,0.6,NA,0,Happy
1796674931,2026-12-07 22:22:11,mohamedhanafy-VirtualBox,27.2,34.2,61.6,0.39,312.6,5.9,NA,0,Happy
1796674936,2026-12-07 22:22:16,mohamedhanafy-VirtualBox,27.0,34.0,61.6,0.44,661.5,13.5,NA,0,Happy
1796674941,2026-12-07 22:22:21,mohamedhanafy-VirtualBox,38.2,33.9,61.6,0.48,365.9,7.6,NA,0,Happy
1796674946,2026-12-07 22:22:26,mohamedhanafy-VirtualBox,26.5,33.8,61.6,0.53,0.2,0.3,NA,0,Happy
1796674951,2026-12-07 22:22:31,mohamedhanafy-VirtualBox,25.7,33.7,61.6,0.56,0.2,0.2,NA,0,Happy
1796674956,2026-12-07 22:22:36,mohamedhanafy-VirtualBox,26.5,33.7,61.6,0.60,0.4,0.4,NA,0,Happy
1796674961,2026-12-07 22:22:41,mohamedhanafy-VirtualBox,26.0,33.7,61.6,0.63,0.2,0.2,NA,0,Happy
1796674966,2026-12-07 22:22:46,mohamedhanafy-VirtualBox,25.7,33.7,61.6,0.66,0.2,0.2,NA,0,Happy
1796674971,2026-12-07 22:22:51,mohamedhanafy-VirtualBox,26.2,33.7,61.6,0.69,0.2,0.3,NA,0,Happy
1796674976,2026-12-07 22:22:56,mohamedhanafy-VirtualBox,26.0,33.7,61.6,0.71,0.9,1.5,NA,0,Happy
1796674981,2026-12-07 22:23:01,mohamedhanafy-VirtualBox,26.5,33.7,61.6,0.74,0.2,0.2,NA,0,Happy
1796674986,2026-12-07 22:23:06,mohamedhanafy-VirtualBox,26.0,33.7,61.6,0.78,0.2,0.2,NA,0,Happy
1796674991,2026-12-07 22:23:11,mohamedhanafy-VirtualBox,26.7,33.8,61.6,0.80,0.2,0.2,NA,0,Happy
1796674996,2026-12-07 22:23:16,mohamedhanafy-VirtualBox,26.7,33.7,61.6,0.81,0.2,0.2,NA,0,Happy
1796675001,2026-12-07 22:23:21,mohamedhanafy-VirtualBox,25.7,33.8,61.6,0.83,0.2,0.2,NA,0,Happy
1796675006,2026-12-07 22:23:26,mohamedhanafy-VirtualBox,26.5,33.7,61.6,0.84,0.2,0.2,NA,0,Worried
1796675011,2026-12-07 22:23:31,mohamedhanafy-VirtualBox,26.7,33.7,61.6,0.85,0.1,0.1,NA,0,Worried
1796675016,2026-12-07 22:23:36,mohamedhanafy-VirtualBox,26.5,33.7,61.6,0.87,0.2,0.2,NA,0,Worried
1796675021,2026-12-07 22:23:41,mohamedhanafy-VirtualBox,26.5,34.0,61.6,0.88,0.3,0.3,NA,0,Worried
1796675026,2026-12-07 22:23:46,mohamedhanafy-VirtualBox,0.7,33.8,61.6,0.81,0.1,0.1,NA,0,Worried
1796675032,2026-12-07 22:23:52,mohamedhanafy-VirtualBox,1.7,33.8,61.6,0.74,0.2,0.3,NA,0,Worried
1796675037,2026-12-07 22:23:57,mohamedhanafy-VirtualBox,0.7,33.8,61.6,0.68,0.2,0.2,NA,0,Worried
1796675042,2026-12-07 22:24:02,mohamedhanafy-VirtualBox,1.0,33.8,61.6,0.63,0.2,0.2,NA,0,Worried
1796675047,2026-12-07 22:24:07,mohamedhanafy-VirtualBox,0.5,33.7,61.6,0.58,0.2,0.3,NA,0,Worried
1796675052,2026-12-07 22:24:12,mohamedhanafy-VirtualBox,0.0,33.8,61.6,0.53,0.2,0.2,NA,0,Worried
1796675057,2026-12-07 22:24:17,mohamedhanafy-VirtualBox,0.0,33.7,61.6,0.49,0.2,0.2,NA,0,Worried
1796675062,2026-12-07 22:24:22,mohamedhanafy-VirtualBox,1.0,33.8,61.6,0.45,0.2,0.3,NA,0,Happy
1796675067,2026-12-07 22:24:27,mohamedhanafy-VirtualBox,1.2,33.7,61.6,0.41,0.2,0.2,NA,0,Happy
1796675072,2026-12-07 22:24:32,mohamedhanafy-VirtualBox,1.2,33.7,61.6,0.38,0.2,0.2,NA,0,Happy
1796675077,2026-12-07 22:24:37,mohamedhanafy-VirtualBox,1.7,33.7,61.6,0.35,0.2,0.3,NA,0,Happy
1796675082,2026-12-07 22:24:42,mohamedhanafy-VirtualBox,1.5,33.7,61.6,0.32,0.2,0.2,NA,0,Happy
1796675088,2026-12-07 22:24:48,mohamedhanafy-VirtualBox,0.7,33.7,61.6,0.29,0.2,0.2,NA,0,Happy
1796675093,2026-12-07 22:24:53,mohamedhanafy-VirtualBox,1.5,33.7,61.6,0.27,0.3,0.6,NA,0,Happy
1796675098,2026-12-07 22:24:58,mohamedhanafy-VirtualBox,0.5,33.7,61.6,0.25,0.2,0.2,NA,0,Happy
1796675103,2026-12-07 22:25:03,mohamedhanafy-VirtualBox,0.7,33.7,61.6,0.23,0.1,0.1,NA,0,Happy
1796675108,2026-12-07 22:25:08,mohamedhanafy-VirtualBox,1.2,33.8,61.6,0.29,0.3,0.2,NA,0,Happy
1796675113,2026-12-07 22:25:13,mohamedhanafy-VirtualBox,0.7,33.8,61.6,0.27,0.1,0.1,NA,0,Happy
1796675118,2026-12-07 22:25:18,mohamedhanafy-VirtualBox,1.4,33.8,61.6,0.25,0.1,0.1,NA,0,Happy
1796675123,2026-12-07 22:25:23,mohamedhanafy-VirtualBox,0.7,33.8,61.6,0.23,0.3,0.2,NA,0,Happy
1796675128,2026-12-07 22:25:28,mohamedhanafy-VirtualBox,3.9,33.7,61.6,0.21,3.8,2.5,NA,0,Happy
1796675133,2026-12-07 22:25:33,mohamedhanafy-VirtualBox,0.7,33.7,61.6,0.19,0.4,1.2,NA,0,Happy
1796675138,2026-12-07 22:25:38,mohamedhanafy-VirtualBox,1.0,33.7,61.6,0.17,0.2,0.1,NA,0,Happy
1796675143,2026-12-07 22:25:43,mohamedhanafy-VirtualBox,1.9,33.5,61.6,0.16,0.3,0.2,NA,0,Happy
```

## 2. Disk - `fallocate -l 1G big.tmp`, then delete

- **Commands:** `fallocate -l 1G big.tmp` ... `sleep 60` ... `rm big.tmp`
- **Start:** 2026-12-07 22:25:44 **Deleted:** 22:26:44 **Watched until:** 22:27:44
- `df -h /` right after fallocate: `/dev/sda2  40G  14G  24G  38% /`
- **Seen:** disk_free_pct 61.6 -> **59.1** within one sample (fallocate only
  reserves blocks, it does not write 1 GB, so it is instant), back to 61.6
  right after `rm`. On a 40 GB disk 1 GB is only 2.5 points - see the
  HUNGRY_DISK_FREE_PCT comment in `config/thresholds.env`.


> **Screenshot slot - disk test:** _page Hungry (or disk free dropped), terminal with `whoami; hostname; date` while big.tmp exists_
> _The run above had no screenshot: re-run the same command for it, and write the re-run's date and time under the image. The history lines above stay as recorded._
>
> `![Hanafy - disk test](hanafy-disk.png)`

```
epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood
1796675143,2026-12-07 22:25:43,mohamedhanafy-VirtualBox,1.9,33.5,61.6,0.16,0.3,0.2,NA,0,Happy
1796675149,2026-12-07 22:25:49,mohamedhanafy-VirtualBox,0.7,33.5,59.1,0.15,0.3,0.2,NA,0,Happy
1796675154,2026-12-07 22:25:54,mohamedhanafy-VirtualBox,1.0,33.5,59.1,0.14,0.5,0.2,NA,0,Happy
1796675159,2026-12-07 22:25:59,mohamedhanafy-VirtualBox,0.7,33.5,59.1,0.12,0.3,0.2,NA,0,Happy
1796675164,2026-12-07 22:26:04,mohamedhanafy-VirtualBox,0.7,33.5,59.1,0.83,1.4,3.8,NA,0,Happy
1796675169,2026-12-07 22:26:09,mohamedhanafy-VirtualBox,2.2,33.5,59.1,0.77,0.4,0.3,NA,0,Happy
1796675174,2026-12-07 22:26:14,mohamedhanafy-VirtualBox,1.0,33.5,59.1,0.71,0.4,0.4,NA,0,Happy
1796675179,2026-12-07 22:26:19,mohamedhanafy-VirtualBox,0.7,33.5,59.1,0.65,0.4,0.4,NA,0,Happy
1796675184,2026-12-07 22:26:24,mohamedhanafy-VirtualBox,1.7,33.5,59.1,0.60,0.4,0.4,NA,0,Happy
1796675189,2026-12-07 22:26:29,mohamedhanafy-VirtualBox,1.0,33.5,59.1,0.55,0.4,0.4,NA,0,Happy
1796675194,2026-12-07 22:26:34,mohamedhanafy-VirtualBox,0.5,33.5,59.1,0.50,0.6,0.7,NA,0,Happy
1796675199,2026-12-07 22:26:39,mohamedhanafy-VirtualBox,1.5,33.5,59.1,0.46,0.5,0.5,NA,0,Happy
1796675204,2026-12-07 22:26:44,mohamedhanafy-VirtualBox,2.7,33.5,61.6,0.43,1.0,1.2,NA,0,Sleeping
1796675210,2026-12-07 22:26:50,mohamedhanafy-VirtualBox,1.7,33.4,61.6,0.39,0.2,0.3,NA,0,Sleeping
1796675215,2026-12-07 22:26:55,mohamedhanafy-VirtualBox,4.3,33.4,61.6,0.36,0.9,0.8,NA,0,Sleeping
1796675220,2026-12-07 22:27:00,mohamedhanafy-VirtualBox,2.4,33.4,61.6,0.49,0.2,0.3,NA,0,Sleeping
1796675225,2026-12-07 22:27:05,mohamedhanafy-VirtualBox,1.7,33.4,61.6,0.45,0.2,0.3,NA,0,Sleeping
1796675230,2026-12-07 22:27:10,mohamedhanafy-VirtualBox,0.9,33.4,61.6,0.42,0.2,0.3,NA,0,Worried
1796675235,2026-12-07 22:27:15,mohamedhanafy-VirtualBox,0.5,33.4,61.6,0.38,0.2,0.3,NA,0,Worried
1796675240,2026-12-07 22:27:20,mohamedhanafy-VirtualBox,3.2,33.4,61.6,0.35,1.6,1.5,NA,0,Worried
1796675245,2026-12-07 22:27:25,mohamedhanafy-VirtualBox,1.2,33.4,61.6,0.32,1.0,0.4,NA,0,Worried
1796675250,2026-12-07 22:27:30,mohamedhanafy-VirtualBox,1.7,33.5,61.6,0.30,0.2,0.3,NA,0,Worried
1796675255,2026-12-07 22:27:35,mohamedhanafy-VirtualBox,1.5,33.5,61.6,0.27,0.2,0.3,NA,0,Worried
1796675261,2026-12-07 22:27:41,mohamedhanafy-VirtualBox,8.2,33.5,61.6,0.25,1401.5,17.8,NA,0,Happy
```

## 3. Memory - `stress-ng --vm 1 --vm-bytes 75% --timeout 120s`

- **Command:** `stress-ng --vm 1 --vm-bytes 75% --timeout 120s --metrics-brief`
- **Start:** 2026-12-07 22:27:44 **End:** 22:29:44 **Watched until:** 22:31:45
- stress-ng said: `vm: using 1.04GB per stressor instance (total 1.04GB of 1.39GB available memory)`
  - "75 %" is 75 % of what stress-ng calls *available* (the free RAM), not of
    all 5.4 GB. So mem_pct rose from 33.7 % to a peak of only **55.7 %**.
- **Seen:** mem_pct 33.7 -> 55.7 % (it goes up and down as the vm stressor
  allocates and frees), CPU ~25 % (the stressor also keeps one vCPU busy).


> **Screenshot slot - memory test:** _memory % up on the page, terminal with `whoami; hostname; date` while stress-ng runs_
> _The run above had no screenshot: re-run the same command for it, and write the re-run's date and time under the image. The history lines above stay as recorded._
>
> `![Hanafy - memory test](hanafy-mem.png)`

```
epoch,timestamp,hostname,cpu_pct,mem_pct,disk_free_pct,load1,net_rx_kbps,net_tx_kbps,temp_c,zombies,mood
1796675266,2026-12-07 22:27:46,mohamedhanafy-VirtualBox,29.6,41.4,61.6,0.23,0.2,0.3,NA,0,Happy
1796675271,2026-12-07 22:27:51,mohamedhanafy-VirtualBox,27.0,53.7,61.6,0.72,0.2,0.3,NA,0,Happy
1796675277,2026-12-07 22:27:57,mohamedhanafy-VirtualBox,25.7,33.8,61.6,0.74,0.1,0.1,NA,0,Happy
1796675282,2026-12-07 22:28:02,mohamedhanafy-VirtualBox,26.7,46.4,61.6,0.76,0.2,0.2,NA,0,Happy
1796675287,2026-12-07 22:28:07,mohamedhanafy-VirtualBox,26.7,53.4,61.6,0.78,0.2,0.2,NA,0,Happy
1796675292,2026-12-07 22:28:12,mohamedhanafy-VirtualBox,27.0,53.4,61.6,0.80,0.2,0.2,NA,0,Worried
1796675297,2026-12-07 22:28:17,mohamedhanafy-VirtualBox,27.7,53.4,61.6,0.81,0.2,0.2,NA,0,Worried
1796675302,2026-12-07 22:28:22,mohamedhanafy-VirtualBox,26.5,53.4,61.6,0.83,0.2,0.2,NA,0,Worried
1796675307,2026-12-07 22:28:27,mohamedhanafy-VirtualBox,27.7,53.4,61.6,0.84,0.2,0.2,NA,0,Worried
1796675312,2026-12-07 22:28:32,mohamedhanafy-VirtualBox,26.7,53.3,61.6,0.86,0.2,0.2,NA,0,Worried
1796675317,2026-12-07 22:28:37,mohamedhanafy-VirtualBox,27.0,53.3,61.6,0.87,0.2,0.2,NA,0,Worried
1796675322,2026-12-07 22:28:42,mohamedhanafy-VirtualBox,11.9,37.9,61.6,0.88,0.2,0.2,NA,0,Worried
1796675327,2026-12-07 22:28:47,mohamedhanafy-VirtualBox,5.3,53.4,61.6,0.89,0.2,0.2,NA,0,Worried
1796675332,2026-12-07 22:28:52,mohamedhanafy-VirtualBox,25.7,53.3,61.6,0.90,0.2,0.3,NA,0,Worried
1796675337,2026-12-07 22:28:57,mohamedhanafy-VirtualBox,28.2,55.7,61.6,0.91,0.2,0.2,NA,0,Worried
1796675342,2026-12-07 22:29:02,mohamedhanafy-VirtualBox,26.0,53.4,61.6,0.91,0.1,0.1,NA,0,Worried
1796675347,2026-12-07 22:29:07,mohamedhanafy-VirtualBox,27.7,44.3,61.6,0.92,0.1,0.1,NA,0,Worried
1796675352,2026-12-07 22:29:12,mohamedhanafy-VirtualBox,25.7,33.9,61.6,0.93,0.1,0.1,NA,0,Worried
1796675357,2026-12-07 22:29:17,mohamedhanafy-VirtualBox,27.2,33.7,61.6,0.93,0.1,0.1,NA,0,Worried
1796675362,2026-12-07 22:29:22,mohamedhanafy-VirtualBox,25.5,33.7,61.6,0.94,0.1,0.1,NA,0,Worried
1796675367,2026-12-07 22:29:27,mohamedhanafy-VirtualBox,27.0,33.8,61.6,0.94,0.1,0.1,NA,0,Worried
1796675372,2026-12-07 22:29:32,mohamedhanafy-VirtualBox,25.7,33.8,61.6,0.95,0.1,0.1,NA,0,Worried
1796675377,2026-12-07 22:29:37,mohamedhanafy-VirtualBox,27.7,33.9,61.6,0.95,0.1,0.1,NA,0,Worried
1796675382,2026-12-07 22:29:42,mohamedhanafy-VirtualBox,26.5,34.1,61.6,0.96,0.1,0.1,NA,0,Worried
1796675388,2026-12-07 22:29:48,mohamedhanafy-VirtualBox,2.0,33.5,61.6,0.88,0.1,0.1,NA,0,Worried
1796675393,2026-12-07 22:29:53,mohamedhanafy-VirtualBox,1.7,33.4,61.6,0.81,0.2,0.3,NA,0,Worried
1796675398,2026-12-07 22:29:58,mohamedhanafy-VirtualBox,2.2,33.4,61.6,0.74,0.1,0.1,NA,0,Worried
1796675403,2026-12-07 22:30:03,mohamedhanafy-VirtualBox,8.5,33.4,61.6,0.68,0.0,0.0,NA,0,Worried
1796675408,2026-12-07 22:30:08,mohamedhanafy-VirtualBox,3.2,33.4,61.6,0.63,0.9,1.1,NA,0,Worried
1796675413,2026-12-07 22:30:13,mohamedhanafy-VirtualBox,0.0,33.4,61.6,0.58,0.1,0.1,NA,0,Worried
1796675418,2026-12-07 22:30:18,mohamedhanafy-VirtualBox,3.1,33.4,61.6,0.53,0.1,0.1,NA,0,Worried
1796675423,2026-12-07 22:30:23,mohamedhanafy-VirtualBox,1.0,33.4,61.6,0.49,0.2,0.3,NA,0,Worried
1796675428,2026-12-07 22:30:28,mohamedhanafy-VirtualBox,3.5,33.5,61.6,0.45,0.1,0.1,NA,0,Worried
1796675433,2026-12-07 22:30:33,mohamedhanafy-VirtualBox,1.2,33.5,61.6,0.41,0.1,0.1,NA,0,Worried
1796675438,2026-12-07 22:30:38,mohamedhanafy-VirtualBox,1.2,33.5,61.6,0.38,0.2,0.3,NA,0,Worried
1796675443,2026-12-07 22:30:43,mohamedhanafy-VirtualBox,1.5,33.5,61.6,0.35,0.1,0.1,NA,0,Worried
1796675449,2026-12-07 22:30:49,mohamedhanafy-VirtualBox,1.0,33.5,61.6,0.32,0.1,0.1,NA,0,Worried
1796675454,2026-12-07 22:30:54,mohamedhanafy-VirtualBox,1.2,33.5,61.6,0.30,0.1,0.1,NA,0,Happy
1796675459,2026-12-07 22:30:59,mohamedhanafy-VirtualBox,1.5,33.5,61.6,0.27,7.7,3.4,NA,0,Happy
1796675464,2026-12-07 22:31:04,mohamedhanafy-VirtualBox,1.0,33.5,61.6,0.25,0.1,0.1,NA,0,Happy
1796675469,2026-12-07 22:31:09,mohamedhanafy-VirtualBox,1.2,33.5,61.6,0.23,0.3,0.2,NA,0,Happy
1796675474,2026-12-07 22:31:14,mohamedhanafy-VirtualBox,0.0,33.5,61.6,0.21,0.1,0.1,NA,0,Happy
1796675479,2026-12-07 22:31:19,mohamedhanafy-VirtualBox,0.7,33.5,61.6,0.19,0.1,0.1,NA,0,Happy
1796675484,2026-12-07 22:31:24,mohamedhanafy-VirtualBox,0.0,33.5,61.6,0.18,0.3,0.2,NA,0,Happy
1796675489,2026-12-07 22:31:29,mohamedhanafy-VirtualBox,0.7,33.5,61.6,0.16,0.8,0.2,NA,0,Happy
1796675494,2026-12-07 22:31:34,mohamedhanafy-VirtualBox,0.5,33.5,61.6,0.15,0.1,0.1,NA,0,Happy
1796675499,2026-12-07 22:31:39,mohamedhanafy-VirtualBox,2.0,33.5,61.6,0.14,0.3,0.3,NA,0,Happy
1796675505,2026-12-07 22:31:45,mohamedhanafy-VirtualBox,1.2,33.8,61.6,0.21,0.2,0.3,NA,0,Happy
```

---

## 4. Mood tests with the final thresholds

Run after `config/thresholds.env` was set from the numbers above (script
times in `data/experiments.log`). Mood changes only, from `history.csv`:

| Time | cpu % | mem % | disk free % | zombies | mood | what we did |
|---|---|---|---|---|---|---|
| 22:33:41 | 2.2 | 34.2 | 61.6 | 0 | Happy | before |
| 22:33:51 | 29.2 | 34.2 | 61.6 | 0 | **Tired** | `yes > /dev/null` started 22:33:46 |
| 22:34:52 | 1.2 | 34.1 | 61.6 | 0 | Worried | yes killed 22:34:46 (brain still sees the spike in its window) |
| 22:35:32 | 1.2 | 34.3 | 61.6 | 0 | Happy | |
| 22:35:47 | 2.2 | 34.5 | 59.1 | 0 | **Hungry** | `fallocate -l 1G big.tmp` 22:35:46 |
| 22:36:28 | 0.2 | 34.0 | 61.6 | 0 | Happy | `rm big.tmp` 22:36:26 |
| 22:36:58 | 2.0 | 34.1 | 61.6 | 3 | **Feverish** | 3x `bash -c 'sleep 1 & exec sleep 45'` 22:36:56 |
| 22:37:44 | 1.0 | 34.2 | 61.6 | 0 | Worried | zombies reaped |
| 22:47:02 | 4.7 | 34.1 | 61.6 | 0 | **Sleeping** | idle since 22:44:02 |
| 22:48:18 | 0.5 | 34.8 | 61.6 | 0 | **Scared** | ssh with a wrong password 22:48:02 |

Worried, live, with the 5-minute brain window (`stress-ng --cpu 1 --cpu-load N`,
N = 10, 20 ... 60 %, one minute each, from 22:49:25): total CPU rose 4 % -> 16 %,
never above the 20 % Tired limit, and the pet became **Worried at 22:50:55**
(cpu 6.6 %) and stayed Worried until 22:53:25, when a guard test made it Scared.

Alerts written during the mood tests (`data/alerts.log`):
```
2026-12-07 22:33:51 | WARNING | CPU high: 29.2% (load 0.07)
2026-12-07 22:34:52 | INFO | CPU back to normal: 1.2%
2026-12-07 22:35:47 | WARNING | Disk low: only 59.1% free
2026-12-07 22:36:28 | INFO | Disk OK again: 61.6% free
2026-12-07 22:36:58 | WARNING | Fever: 3 zombie process(es)
2026-12-07 22:37:44 | INFO | Fever gone: 0 zombie process(es)
2026-12-07 22:48:14 | SECURITY | 1 failed login attempt(s): Failed password for mohamedhanafy from 127.0.0.1 port 53154 ssh2
2026-12-07 22:53:25 | SECURITY | File changed: /etc/hosts
2026-12-07 22:55:06 | SECURITY | File changed: /etc/hosts
```

---

## Earlier runs (before Hyper-V was turned off) - kept for honesty

The first CPU runs, earlier the same evening, were made while VirtualBox was
running on top of Windows Hyper-V. They gave wrong-looking numbers and led to
bugs 9 and 11 in `evidence/bug-stories.md`:

- **Run 1, 21:07:06-21:09:07** `yes > /dev/null`: history.csv showed only
  8-11 % CPU (expected ~25 %) and no line at all between 21:07:05 and 21:07:59.
- **Run 2, 21:14:14** `yes > /dev/null`, `sleep 120`: the sleep came back at
  21:25:33. The VM was frozen for ~10 minutes (kernel: "soft lockup - CPU#0
  stuck for 575s").

After Hyper-V was disabled and Windows restarted, all experiments above were
redone from scratch, including the idle baseline.
