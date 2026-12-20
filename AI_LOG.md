# AI log

An honest record of how AI was used in this project.

## Tool

**Claude Code** (Anthropic, model Claude Opus 5.5), running in VS Code over
Remote-SSH on Hanafy's Ubuntu VM. It could run shell commands on the VM, so
everything below was executed on the real machine, not imagined.

## What the AI did

Hanafy gave Claude Code the full project brief (the spec, our creature idea,
the team split and the rules: keep code simple, never invent measurements or
bugs, commit in small steps, ask before sudo and before GitHub). Claude Code then:

1. **Checked the environment** (OS, VirtualBox, Docker Engine vs Desktop, gh,
   git identity, temperature sensors, journalctl, sshd).
2. **Wrote the code**: collector, alerts, web page and faces, brain, guard dog,
   report, Dockerfile and docker-compose.yml, bonus features.
3. **Ran every test on the VM**: idle baseline, the 3 stress experiments,
   each mood, all 4 guard checks, and screenshots of the page with headless
   Firefox to check the layout.
4. **Debugged**: the 16 bugs in `evidence/bug-stories.md` all came up during
   these runs. For each one it read the actual error, tested a guess, and only
   then changed code (e.g. bug 9: checked cgroup limits, then `top`, then
   per-CPU `/proc/stat` before changing the CPU formula).
5. **Set the thresholds** from the measured numbers and wrote the docs.
6. **Committed** in small steps, as Hanafy, with no AI trailer (his rule).

## What the humans did

- **Hanafy:** wrote the brief and the rules; chose the parrot; set up the VM,
  Docker and GitHub CLI; found and turned off Hyper-V on the Windows host when
  the AI reported the 10-minute VM freeze (bug 11); ran the sudo commands for
  the changed-file test himself; reviewed the work as it went.
- **Karim and Ahmed:** _(to fill in - e.g. reviewing your part, running the
  stress diary on your own machine, drawing / adjusting faces, the live
  explanation)_

## Prompts that shaped the result

- "Keep code as simple as possible - each member must explain their part line
  by line." -> plain loops and ifs, comments that explain *why*.
- "Never invent data, measurements or bugs." -> the stress diary and bug
  stories only contain copied output; empty slots stay empty.
- "Set the thresholds from the real numbers, with a comment on each." -> every
  line in `config/thresholds.env` names the measurement it came from.

## What we checked ourselves

- Every number in `evidence/stress-diary/hanafy-vm.md` can be found in
  `data/history.csv` on Hanafy's VM.
- Every error message in `evidence/bug-stories.md` came from the terminal,
  container logs or `journalctl`.
- Each member must be able to explain their own files without the AI.

## Where the AI was wrong first

Being honest about this is part of the log:
- It used `alpine:3` for the web server, assuming it had `httpd` (bug 2).
- Its first brain needed only 1 minute of data and cried wolf (bug 3).
- Its first "24 h without a fever" counted the time the VM was switched off (bug 7).
- It first chose a 10-minute trend window; measuring showed 5 minutes works better (bug 12).
