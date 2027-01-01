# Syncthing vault hosting on the Home Assistant Raspberry Pi

Status: **Option A live** on the Pi (`a0d7b954-syncthing`), the Linux host `zarchy`, the macOS peer `ZeeMac.local`, and the daily git backup committer.

## Goal

Use the Raspberry Pi running Home Assistant as an always-on Syncthing host for `Zedros-Vault`, so per-project OpenCode usage snapshots from multiple machines converge even when no laptop is online. Git remains the versioned backup; Syncthing becomes the live transport.

## How the usage tool behaves in this setup

The tool's cross-machine invariant is **one writer per file**:

- Each machine writes only `Projects/token-usage/_machines/<machine-id>.json` (numeric aggregates, config hashes, history entries — no prompts, DB copies, or secrets).
- `Usage Index.md`, `Global Usage.md`, `global-usage.json`, each `usage-<slug>.md`, and each repo's gitignored `.opencode-usage.md` are deterministic artifacts regenerated from the union of all machine snapshots.
- Derived files are written only when their content changes, and `readSnapshots()` ignores `.sync-conflict-*` and `.stfolder`, so Syncthing conflict files cannot corrupt the merge.
- Machine ID lives outside the vault at `~/.local/share/opencode-usage/machine-id` (`0600`), overridable with `PU_MACHINE_ID`.

Consequence: two machines syncing at the same time cannot conflict over a snapshot. To pick up another machine's snapshot, run `pu sync` (or `project-usage sync`) on the target machine; automatic 60 s throttled sync runs only after a local `opencode` invocation.

## Prerequisites to confirm

1. **Home Assistant flavour:** HA OS (add-on ecosystem, restricted host filesystem) vs HA Supervised / HA Core on Raspberry Pi OS or Debian (normal `apt` services). This decides Option A or B.
2. **Pi storage:** enough space for the vault (~1409 notes today, small) plus Syncthing's versioning database; check SD card wear if HA OS runs on SD.
3. **Vault path on each machine:** `OBSIDIAN_VAULT_PATH` (exported via `~/.dotfiles/scripts/env/obsidian.sh`) points at `~/Obsidian/Zedros-Vault` on macOS and `~/Documents/Zedros-Vault` on Linux; Syncthing shares that exact folder on each laptop and `/share/Zedros-Vault` on the Pi. macOS `Desktop & Documents in iCloud` is enabled, so `~/Documents` is iCloud-managed — the Syncthing vault deliberately lives in `~/Obsidian` outside iCloud to avoid two sync engines over the same files. `scripts/env/obsidian.sh` overrides stale inherited iCloud `OBSIDIAN_VAULT_PATH` values.
4. **Network:** static Pi hostname/IP or mDNS; Syncthing relay allowed only if needed (LAN-only is preferable).

## Option A — Home Assistant OS with the official Syncthing add-on

- Install the Syncthing add-on from the Home Assistant add-on store (requires approval).
- HA OS add-ons have restricted filesystem access (typically `/config`, `/share`, `/ssl`, `/local/addons`). verify which paths the add-on exposes in its current version; the practical choice is to place the synced vault under `/share/Zedros-Vault` on the Pi and share that directory, or map an approved path via the add-on configuration.
- Expose Syncthing's device ID and add each laptop as a trusted device; accept shares from the Pi on each laptop.
- Enable folder versioning (Simple File Versioning or TrashCan) so accidental deletions are recoverable.
- Keep the Syncthing GUI bound to LAN / behind Home Assistant authentication; do not port-forward it.

**Trade-off:** simplest operational setup on HA OS, but the vault's location on the Pi is constrained by add-on filesystem permissions and `~/Documents/Zedros-Vault` on laptops must map to `/share/Zedros-Vault` on the Pi (Syncthing folder labels may differ; that is fine).

## Option B — HA Supervised/Core on Debian or Raspberry Pi OS

- Install Syncthing (`apt install syncthing`, requires approval) and run it as a systemd service under a dedicated user.
- Share the Pi's vault directory (e.g. `/home/zedro/Documents/Zedros-Vault` or `/srv/Zedros-Vault`) and pair each laptop via device ID.
- Configure ignores: `.sync-conflict-*`, `.stfolder`, `.stversions/`, `.DS_Store`, `.obsidian/workspace.json`.
- Enable file versioning and restrict the GUI/API to LAN (`127.0.0.1:8384` with SSH tunnel, or LAN with auth).

**Trade-off:** full control over paths and service configuration; more manual maintenance than the add-on.

## Vault ignore hygiene (both options)

Add to `Zedros-Vault/.gitignore` when enabling Syncthing:

```gitignore
.sync-conflict-*
.stfolder/
.stversions/
.stignore
```

`.DS_Store` and `.obsidian/` are already ignored. Note that `_machines/*.json` must **not** be ignored — it is the transport. Keep the vault's git remote (`git@github.com:PedroZappa/Zedros-Vault.git`) as backup only.

Syncthing's per-folder ignores (`.stignore`, not git-tracked) on every peer:

```text
.sync-conflict-*
.stfolder
.stversions/
.DS_Store
.obsidian/workspace.json
.git/
```

`.git/` is excluded so each machine keeps its own backup history; Syncthing must never replicate `.git`.

## Cutover procedure

1. Confirm every machine has run `project-usage sync` at least once so `_machines/<id>.json` exists and is committed via git.
2. Stand up Syncthing on the Pi (Option A or B), pair devices, and share the vault folder with ignore patterns above.
3. Let the initial sync complete; check `find "$OBSIDIAN_VAULT_PATH/Projects/token-usage/_machines" -name '.sync-conflict-*'` is empty.
4. Run `project-usage sync` on each machine and verify `machines: N` in `Projects/token-usage/Global Usage.md` equals the number of active OpenCode machines.
5. Stop running git pull/push as the live vault transport on the laptops. Git backup runs **daily from one designated machine only** (`zarchy`, via `~/.local/bin/vault-backup` and `~/.config/systemd/user/vault-backup.timer`): it checks for `.sync-conflict-*`, runs `project-usage sync`, fetches without pulling, and commits/pushes only if local history still contains `origin/main`. Other machines must not commit or push the vault, or the separate `.git` histories diverge.
6. Verify each project's gitignored `.opencode-usage.md` shows the same merged numbers on every machine that has that repo checked out.

## macOS peer setup (complete)

The Pi's share was accepted into a fresh `~/Obsidian/Zedros-Vault` (outside iCloud) and synced down from the Pi first. The old iCloud vault remains only in `~/Library/Mobile Documents/.Trash/Zedros-Vault`; it is not an active sync peer. Open `~/Obsidian/Zedros-Vault` in Obsidian.

- **Pi device:** `a0d7b954-syncthing` — `5MHTJ5E-NZFYF5Z-L4VJHFZ-R276TP3-XWA2JER-FD6TNR5-3QLZUWW-XTMCHQV`
- **Linux device (`zarchy`):** `DRUDIXO-7ZZQN6I-W5YJNLU-2FX74VY-5GRT5YS-HZ2JPDZ-SOSUPN6-RT22SQW`
- **macOS device (`ZeeMac.local`):** `PTRLUNY-ZWJ23W3-FU2ORWL-NLKMFRT-OR7GOLM-2CJHGIQ-MIZEUSJ-KE6KZAP`
- **Folder ID:** `zedros-vault` · **Label:** `Zedros-Vault` · **Group:** `Obsidian` · **Type:** Send & Receive (never Receive Encrypted)
- **Folder path:** absolute `/Users/zedro/Obsidian/Zedros-Vault` in `~/Library/Application Support/Syncthing/config.xml` (never a cwd-relative path)
- **Versioning:** Trash Can, 30 days · **Ignores:** the six `.stignore` lines above written to `~/Obsidian/Zedros-Vault/.stignore` (gitignored)
- **Autostart:** LaunchAgent `~/Library/LaunchAgents/local.syncthing.plist` (`/opt/homebrew/bin/syncthing serve --no-browser --no-restart --home=... --log-file=...`, `WorkingDirectory=/Users/zedro/Obsidian`, `RunAtLoad`/`KeepAlive`); logs in `~/.local/state/syncthing/`
- After the initial sync, run `project-usage sync` on macOS; `machines: N` in `Global Usage.md` should then count the macOS machine.
- Do **not** enable a git backup committer on macOS; the daily committer on `zarchy` owns backups.

## Optional improvement later

A systemd path unit (or Syncthing's `inotify`-driven sync plus a lightweight watcher) could trigger `project-usage sync` automatically whenever `_machines/*.json` changes, removing the need to run `pu sync` manually to see another machine's update. Defer until the basic setup is stable.

## Rollback

Disable/remove the Syncthing folder share, resume git pull/push for the vault, and run `project-usage sync` on each machine. Machine snapshots are plain JSON in `_machines/`, so no special recovery is needed.
