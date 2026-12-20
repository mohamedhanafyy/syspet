# Bug stories

Real bugs we hit while building and testing SysPet on Hanafy's VM
(2026-12-06 and 2026-12-07). Every error message below is copied from the
terminal, the container logs, `data/history.csv` or the kernel log.
Each story: **error** - **what we thought** - **what it really was** - **fix**.

---

## 1. The web container could not start: "read-only file system" (face)

**Error** (2026-12-06 04:21, `docker compose up`):
```
error mounting "/home/mohamedhanafy/syspet/data" to rootfs at "/www/data":
create mountpoint for /www/data mount: make mountpoint "/www/data":
mkdirat /var/lib/docker/rootfs/overlayfs/.../www/data: read-only file system
```
**What we thought:** wrong permissions on our `data/` folder.

**What it really was:** the web container is `read_only: true` and `./web` is
mounted at `/www`. To mount `./data` at `/www/data`, Docker must first create
the empty folder `/www/data` as a mount point - inside a read-only file system.

**Fix:** the mount point exists in the repo: `web/data/.gitkeep`. Docker no
longer needs to create anything.

## 2. `exec: "httpd": executable file not found` (face)

**Error** (2026-12-06 04:22):
```
exec: "httpd": executable file not found in $PATH
```
**What we thought:** a PATH problem in our command.

**What it really was:** we used `alpine:3`, assuming it has busybox's `httpd`
like busybox does. Alpine's busybox build no longer includes the `httpd`
applet (it moved to the separate `busybox-extras` package).

**Fix:** use the official `busybox:stable` image, which has `httpd`. It is also
smaller and needs no `apk add`, which matters for a read-only container.

## 3. The brain predicted "Tired" on an idle machine (brain)

**Error** (2026-12-06 04:23, `data/prediction.json`, VM idle):
```
"predicted_mood": "Tired",
"reason": "CPU avg rose from 2.0% to 4.3% in 1 min; at this rate it crosses 50% in 8 min"
```
**What we thought:** the least-squares slope formula in `predict.awk` was wrong.

**What it really was:** the formula was right - on a made-up rising series it
gave the expected answer (3 %/min, crossing 50 % in 3 min). The problem was the
data: only 13 samples (1 minute). The small CPU blip caused by Docker starting
the containers becomes a steep line, and a steep line extrapolated 30 minutes
crosses any limit.

**Fix:** `BRAIN_MIN_SAMPLES` 12 -> 60 (later 48 with a 5-min window): the brain
says "Still learning" until it has minutes of evidence.

## 4. The zombie column was sometimes empty (senses)

**Error** (2026-12-07 20:51, after a reboot) - `history.csv` lines with an
empty zombies field, and a strange alert:
```
1796669509,2026-12-07 20:51:49,mohamedhanafy-VirtualBox,6.1,27.7,60.8,3.78,1.5,1.4,NA,,Scared
2026-12-07 20:51:49 | INFO | Fever gone:  zombie process(es)
```
**What we thought:** "no zombies" was printed as an empty string instead of 0.

**What it really was:** we ran `awk '...' /host/proc/[0-9]*/stat`. Bash expands
the `*` into ~280 file names first; if a process exits before awk reaches its
file, gawk stops with a **fatal** error and never runs its `END` block, so
nothing is printed. Reproduced inside the container:
```
awk: cmd. line:1: fatal: cannot open file `/host/proc/7888/stat' for reading: No such file or directory
```
We saw it right after a reboot, probably because many processes start and stop then.

**Fix:** `cat ... 2>/dev/null | awk` - `cat` skips a missing file and goes on.
(Bug 10 later changed the files from `stat` to `status`; the `cat | awk` stayed.)

## 5. After a reboot the guard dog barked at ~10 random UDP ports (guard)

**Error** (2026-12-07 20:51):
```
2026-12-07 20:51:41 | SECURITY | New listening port: udp 0.0.0.0:48940
2026-12-07 20:51:41 | SECURITY | New listening port: udp 0.0.0.0:51705
2026-12-07 20:51:41 | SECURITY | New listening port: udp 0.0.0.0:52926
... (and more)
```
**What we thought:** something really started servers at boot.

**What it really was:** a minute later `ss -tulnp` no longer showed any of them.
All were in `32768-60999`, the range in `/proc/sys/net/ipv4/ip_local_port_range`
that the kernel hands out to **client** sockets (programs talking out, e.g. the
desktop session and browser starting). They are not servers waiting for
connections.

**Fix:** the guard ignores UDP ports at or above the start of that range
(read from `/proc/sys/net/ipv4/ip_local_port_range`, not hard-coded).

## 6. The guard dog barked at our own browser and docker CLI (guard)

**Error** (2026-12-07):
```
2026-12-07 20:51:41 | SECURITY | Unknown process using CPU: firefox (pid 5382, 71.2%)
2026-12-07 20:53:07 | SECURITY | Unknown process using CPU: docker-compose (pid 8160, 194%)
```
**What we thought:** that the allowlist we wrote on day 1 covered normal use.

**What it really was:** the matching worked - the allowlist was simply
incomplete. Firefox starts with the desktop session, and `docker compose`
was our own command.

**Fix:** `firefox` (+ its helper processes) and `docker`, `docker-compose`,
`docker-proxy` added to `config/guard-allowlist.txt`. (See bug 8 for the
real reason so many short programs looked like CPU hogs.)

## 7. "24 hours without a fever" after 10 minutes of data (brain, bonus)

**Error** (2026-12-07 20:56, `data/memory.json`):
```
{"name": "24 hours without a fever", "earned": true, "detail": "40.4 h fever-free so far"},
```
We had about 10 minutes of real history at that moment.

**What we thought:** at first we believed the number - it looked plausible.

**What it really was:** "fever-free time" was `last sample - first sample`.
The first samples were from 2026-12-06 04:22; the VM was then switched off
for ~40 hours. Time when the computer is off is not time the pet watched.

**Fix:** add up only the gaps between consecutive samples that are 60 s or
less. Result after the fix: `"0.1 h fever-free so far"`.

## 8. Every new program looked like a CPU hog (guard)

**Error** (2026-12-07 20:57-20:59):
```
2026-12-07 20:57:33 | SECURITY | Unknown process using CPU: snap-update-ns (pid 14019, 122%)
2026-12-07 20:58:06 | SECURITY | Unknown process using CPU: depmod (pid 14237, 53.8%)
2026-12-07 20:59:26 | SECURITY | Unknown process using CPU: WebExtensions (pid 16119, 50.7%)
```
**What we thought:** the allowlist was too short again (bug 6).

**What it really was:** `ps` `%CPU` is **CPU time divided by the time the
process has been alive**. A program that is 1 second old and used 1 second of
CPU shows 100 %, even if it ends a moment later. Snap, depmod and the browser
start short helper processes all the time. Adding them all to the allowlist
would never end.

**Fix:** only judge processes alive for at least `GUARD_MIN_AGE_SECONDS` (30 s,
via `ps -o etimes=`). A real miner or runaway loop runs much longer than that.

## 9. `yes` used a full core, but SysPet said 8 % CPU (senses)

**Error** (2026-12-07, CPU experiment run 1, 21:07-21:09, `yes > /dev/null`
on 4 vCPUs): `history.csv` said 8-11 % CPU; we expected ~25 %. The pet stayed
Happy.

**What we thought:** `yes` was throttled by a cgroup CPU limit. We checked:
`cpu.max` was `max 100000` (= no limit) for our session, user and user.slice.

**What it really was:** `top` showed `yes` at **99.4 %**, and `vmstat` agreed
with our collector (~90 % idle). So the kernel's own total was wrong. Per-CPU
`/proc/stat` over 3 seconds (300 ticks expected per CPU):
```
cpu2  user    4 sys   96 idle    0     <- the CPU running yes: only 100 ticks
cpu0  user    1 sys    3 idle  291
```
The VirtualBox guest **lost timer ticks on the busy vCPU**: busy time was
under-counted, while idle time (measured precisely by the kernel when a CPU
goes idle) was still right.

**Fix:** compute CPU % from idle time and the wall clock:
`CPU % = 100 x (1 - idle_delta / (uptime_delta x number_of_CPUs))`
with `uptime` from `/proc/uptime`. Test: `yes` -> 26-32 %, idle -> 1-2 %
(vmstat agrees). After Hyper-V was turned off (bug 11) the busy vCPU still
logged only 226 of 300 ticks, so we kept this formula.

## 10. The kernel log filled with AppArmor "DENIED ptrace" (senses)

**Error** (2026-12-07 21:26, `journalctl -k`):
```
apparmor="DENIED" operation="ptrace" class="ptrace" profile="docker-default"
  pid=32539 comm="cat" requested_mask="read" denied_mask="read" peer="unconfined"
kauditd_printk_skb: 183 callbacks suppressed
```
270 such lines from `cat` in 3 minutes.

**What we thought:** that our zombie count was broken by these denials.

**What it really was:** reading worked (the zombie count was right). Reading
another user's `/proc/PID/stat` makes the kernel check "may this process
ptrace that one?" before showing a few private fields (like the instruction
pointer). Docker's default AppArmor profile says no, and **logs** every no.
Our collector read ~280 of these files every 5 seconds.

**Fix:** read the `State:` line of `/proc/PID/status` instead - it has the
same state letter and needs no ptrace check:
`cat /host/proc/[0-9]*/status 2>/dev/null | awk '/^State:/ && $2 == "Z" { n++ } ...'`.
After the fix: 0 denials from the collector. The guard's `ps aux` still causes
them (we counted 110 logged lines in 2 minutes at 23:02, 2026-12-07), because
`ps` must read every `/proc/PID/stat`. We accept that: `ps` is required by the
spec, and turning AppArmor off for the guard container would be worse.

## 11. The whole VM froze for 10 minutes during the CPU test (environment)

**Error** (2026-12-07, CPU run 2): the script did `sleep 120` at 21:14:14 and
continued at **21:25:33**. `history.csv` had no line for 621 s. Kernel log:
```
watchdog: BUG: soft lockup - CPU#0 stuck for 575s! [swapper/0:0]
watchdog: BUG: soft lockup - CPU#3 stuck for 575s! [yes:28961]
rcu: rcu_preempt kthread timer wakeup didn't happen for 617086 jiffies!
chronyd[1195]: Forward time jump detected!
systemd[1]: systemd-journald.service: Watchdog timeout (limit 3min)!
```
**What we thought:** our collector or Docker hung.

**What it really was:** not our code at all - every program in the VM stopped,
including the kernel's own watchdogs. The Windows host had Hyper-V enabled, so
VirtualBox ran through Hyper-V's "native API" instead of using VT-x directly.
In that mode, under CPU load, the guest lost timer interrupts (this made
bug 9 much worse) and here stopped completely. Run 1's 54-second gap was the same
problem, smaller.

**Fix:** Hanafy disabled Hyper-V / VBS on Windows and restarted. VirtualBox
now shows VT-x/AMD-V with nested paging. We then **redid the idle baseline and
all three experiments** (the old numbers no longer describe this machine).
No freezes since: every `sleep 120` took exactly 120 s.

## 12. A 10-minute trend window was too slow to see a slow ramp (brain)

**Error** (2026-12-07 22:39-22:44): we ramped CPU slowly (stress-ng
`--cpu-load` 10 % -> 60 % of one core, total CPU 4 % -> 16 %). The pet stayed
**Happy** the whole time and became Worried only at 22:44:04, when the ramp
had already ended.

**What we thought:** that the ramp had not raised the CPU enough.

**What it really was:** two things. (a) Our replay tool was wrong: replaying
the brain at an old time also read rows *after* that time - fixed by
`$1 <= now` in `predict.awk`. (b) With a correct replay: the 10-minute window
still contained the 29 % spike from the `yes` test 6 minutes earlier. A
straight line through "high, then low, then slowly rising" is almost flat.

**Fix:** we replayed the brain on the real history with 3 window sizes:

| window | ramp detected | false alarms when idle |
|---|---|---|
| 10 min | 4 / 21 | 5 / 20 |
| 7 min | 12 / 21 | 1 / 20 |
| 5 min | **18 / 21** | **0 / 20** |

`BRAIN_WINDOW_MINUTES=5`. Live retest at 22:49: Worried after 90 s of ramp,
at 6.6 % CPU.

## 13. Opening the Files app scared the pet (guard)

**Error** (2026-12-07 23:44, during the CPU re-run for a screenshot) - 16 alerts in 20 s:
```
2026-12-07 23:44:18 | SECURITY | New listening port: udp [ff02::c]%veth9ccb30f:3702
2026-12-07 23:44:28 | SECURITY | New listening port: udp [fe80::8849:16ff:fe16:e283]%vethfea1135:3702
```
The pet went Scared instead of Tired.

**What we thought:** something attached to Docker's virtual network cards
(`veth...`), because every address was scoped to a `veth` interface.

**What it really was:** `ss -tulnp` showed one program on port 3702 on *every*
interface (also `10.0.2.15` and `enp0s3`): `python3 /usr/bin/wsdd --discovery`,
started at 23:44:14 by `gvfsd-network` - GNOME's Windows-network discovery,
launched when the Files app was opened (to save the screenshot). The guard was
right that a new service was listening; it just is a harmless, known one.

**Fix:** `GUARD_ALLOWED_PORTS="udp:3702"` in `config/thresholds.env`; `list_ports`
skips any `proto:port` in that list.

## 14. Zero bytes in history.csv and alerts.log after a hard reset (environment)

**Error** (found 2026-12-07 23:45): `file data/alerts.log` said `data` instead
of text, and the host's `grep` printed nothing for lines we could see with `tail`.
`cat -A` showed line 70 starting with 60 `^@` (NUL) bytes:
```
^@^@^@^@...^@2026-12-07 21:39:51 | WARNING | CPU high: 66.3% (load 1.17)
```
history.csv had 95 NUL bytes before its `21:39:51` line.

**What we thought:** our scripts wrote something wrong.

**What it really was:** 21:39 is when the VM was hard-reset while Hyper-V was
being turned off (bug 11). After an unclean power-off, ext4 can leave the last
block of a file that was being appended to filled with zeros. GNU grep then
treats the whole file as binary. Inside the containers busybox `grep` does not
do that, so the pet's moods were never affected.

**Fix:** with the collector and guard stopped, `tr -d '\000'` on both files
(same number of lines before and after; no real data touched). Nothing to fix
in the code.

## 15. "-499338.6 h fever-free" on the page (brain)

**Error** (seen on the page 2026-12-20 11:45), in the achievements:
```
[ ] 24 hours without a fever - -499338.6 h fever-free so far
```

**What it really was:** line 3165 of history.csv started with 285 NUL bytes, the
same damage as bug 14. The journal of that session stops at 2026-12-19 00:23:56
with no shutdown messages: the VM was powered off uncleanly again. awk reads
NUL bytes + a number as 0, so `memory.awk` took that row's time as 1970 and
added `0 - 1797632633` seconds to the total.

**Fix:** `memory.awk` now skips rows whose time is not above 0
(`NR > 1 && $1 + 0 > 0`). After the fix: `3.9 h fever-free so far`. In bug 14 we
only cleaned the file and said there was nothing to fix in the code; that was
wrong, because it can happen after any unclean power-off.

## 16. VS Code and a dead process scared the pet (guard)

**Error** (2026-12-20):
```
2026-12-20 11:36:23 | SECURITY | Unknown process using CPU: MainThread (pid 3959, 71.5%)
2026-12-20 11:51:44 | SECURITY | Unknown process using CPU: yes <defunct> (pid 21034, 90.6%)
```
Both `node` and `yes` were already in the allowlist. `MainThread` had also
alerted on 2026-12-07 and 2026-12-18.

**What it really was:**
- `ps` showed pid 3959 is the VS Code server, started 35 s before the alert.
  It runs on Node.js, which names its main thread `MainThread`, so `ps` never
  shows the name `node`.
- `yes` was a zombie: it had been killed, but the test script that started it
  had not collected it yet. For a zombie, `ps` still shows the old %CPU and adds
  ` <defunct>` to the name, so the name no longer matched the allowlist.

**Fix:** `MainThread` is in `config/guard-allowlist.txt` (the same trust as
`node`), and `check_processes` skips processes in state `Z`. Retest: a busy
Node.js program and a killed `yes` gave no alert; an unknown program called
`sneaky` still did.
