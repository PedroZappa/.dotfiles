---
description: Diagnose Linux system issues systematically with read-only evidence before proposing fixes.
agent: orchestrator
model: opencode-go/hy4-flash#high
---

Diagnose this Linux issue: $ARGUMENTS

## Procedure

1. **Capture symptoms.** Ask for or extract exact error messages, timing, reproducibility, and recent changes. Distinguish reported facts from assumptions.
2. **Gather read-only evidence** relevant to the symptom. Choose selectively from:
   - `uname -a`, `hostnamectl`, `systemctl --failed`, `systemctl status <unit>`
   - `journalctl -p err -b --no-pager -n 100`, `journalctl -u <unit> -n 100 --no-pager`
   - `dmesg --level=err,warn` (if permitted), `ip -br a`, `ss -tulpn`, `df -h`, `free -h`, `ps aux --sort=-%cpu | head`
   - relevant files under `/etc` and `~/.config`
3. **Isolate the root cause.** Form competing hypotheses, then test them with the least invasive command that distinguishes them. Use `debugger` or `security-auditor` when appropriate. For process crashes or core dumps, use the `omarchy-diagnose-crash` skill.
4. **Propose a reversible fix** with exact commands, expected effect, verification steps, and rollback. Order diagnostics before remediation.

## Guardrails

- Do not install software, run `sudo`, edit system config, restart services, or delete anything without explicit approval.
- Never claim a fix worked unless the symptom was verified after applying it.
- Report exact commands run, findings, confirmed root cause vs remaining hypotheses, and what needs approval.
