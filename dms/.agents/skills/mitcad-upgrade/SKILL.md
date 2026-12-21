---
name: mitcad-upgrade
description: >-
  Upgrade the Mitcad AppImage on this machine to the latest GitHub release:
  download, checksum-verify, install into /opt/apps, archive the old version,
  refresh icons, update the desktop launcher and the OpenCode MCP config, and
  restart the MCP bridge. Use when asked to upgrade/update Mitcad, get a new
  Mitcad version, or redeploy Mitcad.
---

# Mitcad upgrade (download → verify → install → archive → launcher+MCP → restart)

Mitcad is the parametric CAD AppImage in `/opt/apps` (versioned filename, e.g.
`Mitcad-0.94.0-x86_64.AppImage`). Generic AppImage conventions (hicolor icons,
desktop-entry rules) live in the `appimage-install` skill; this skill is the
Mitcad-specific end-to-end procedure, including the two places the version is
referenced outside `/opt/apps`: the user launcher and the OpenCode MCP config.

## Approval: pre-approved — do not ask for a plan approval

**The user has pre-approved running this skill's actions (2026-12-21). When
this skill is invoked, execute the steps directly — no plan presentation or
approval round-trip.** The standing approval covers: downloading the release
AppImage, checksum verification, installing it into `/opt/apps` (via `pkexec`),
archiving the previous version, icon comparison/refresh, updating the desktop
launcher and `~/.config/opencode/opencode.json`, restarting the MCP bridge
processes, and scratch cleanup.

Still stop and ask for anything the skill does not cover — in particular:
deleting an archived AppImage outright, changing other apps or system
services, or anything destructive beyond this procedure.

## Step 0 — pre-flight (read-only)

```bash
ls -la /opt/apps/ /opt/apps/archive/ | grep -i mit     # installed + archived versions
grep -E '^(Exec|TryExec|X-AppImage-Version)' ~/.local/share/applications/mitcad.desktop
grep -A4 '"mitcad"' ~/.config/opencode/opencode.json    # MCP command path (must match)
curl -s https://api.github.com/repos/mitcad/Mitcad/releases/latest
```

From the API JSON take: `tag_name` (e.g. `v0.94.0`), the asset named
`Mitcad-<ver>-x86_64.AppImage` → its `browser_download_url`, `size`, and
`digest` (format `sha256:<hex>`). If the installed version equals the latest,
stop and say so.

## Step 1 — download and verify

```bash
curl -L --fail -o ~/Downloads/Mitcad-<ver>-x86_64.AppImage <browser_download_url>
sha256sum ~/Downloads/Mitcad-<ver>-x86_64.AppImage   # must equal the digest; abort on mismatch
chmod +x ~/Downloads/Mitcad-<ver>-x86_64.AppImage   # curl leaves it non-executable!
```

## Step 2 — install into /opt/apps

`/opt/apps` is root-owned and `sudo` here has **no TTY** (fails with "a terminal
is required to read the password"). Use `pkexec` — it prompts in the desktop
session:

```bash
pkexec mv ~/Downloads/Mitcad-<ver>-x86_64.AppImage /opt/apps/
```

## Step 3 — archive the old version

Convention on this machine: previous versions go to `/opt/apps/archive/`
(never delete without being asked):

```bash
pkexec mv /opt/apps/Mitcad-<oldver>-x86_64.AppImage /opt/apps/archive/
```

## Step 4 — icons (usually unchanged — compare, don't assume)

`--appimage-extract` **silently extracts nothing** on Mitcad (known since
0.89.0). Fall back to `unsquashfs`:

```bash
APP=/opt/apps/Mitcad-<ver>-x86_64.AppImage
TMP=/tmp/opencode/mitcad-extract; mkdir -p "$TMP"
readelf -S "$APP" | awk '/\.squashfs/{print $6}'   # usually empty for Mitcad
# fallback: scan for the hsqs magic, then TEST each candidate —
# false positives exist; the valid one parses, the rest say "Can't find a valid SQUASHFS superblock":
python3 -c "data=open('$APP','rb').read(200*1024*1024); off=0
while True:
    i=data.find(b'hsqs',off)
    if i<0: break
    print(i); off=i+1"
unsquashfs -o <off> -l "$APP" | head                # verify the chosen offset
```

**Path-filtered extraction with `-o` silently writes 0 files** (exit 0, nothing
extracted) even though `-l` lists them — do a full extraction instead (~1.3 GB,
tmpfs scratch is fine, delete it afterwards):

```bash
unsquashfs -o <off> -d "$TMP" -f "$APP"
ls "$TMP"    # inspect the real layout before copying — paths may differ from the -l listing
for f in "$TMP"/usr/share/icons/hicolor/*/apps/mitcad.png; do
  sz=$(basename "$(dirname "$(dirname "$f")")")
  cmp -s "$f" ~/.local/share/icons/hicolor/$sz/apps/mitcad.png && echo "$sz same" || echo "$sz CHANGED"
done
```

If any size changed, copy the new PNGs over `~/.local/share/icons/hicolor/<sz>/apps/mitcad.png`.

## Step 5 — desktop launcher

Edit `~/.local/share/applications/mitcad.desktop` — three fields only; keep the
header comment block, the `env QT_SCALE_FACTOR=1.5` wrapper and the `-- %u`
argument separator:

- `Exec=env QT_SCALE_FACTOR=1.5 "/opt/apps/Mitcad-<ver>-x86_64.AppImage" -- %u`
- `TryExec=/opt/apps/Mitcad-<ver>-x86_64.AppImage`
- `X-AppImage-Version=<ver>`

Verify:

```bash
desktop-file-validate ~/.local/share/applications/mitcad.desktop
update-desktop-database ~/.local/share/applications
test -x /opt/apps/Mitcad-<ver>-x86_64.AppImage && echo TryExec-ok
```

## Step 6 — OpenCode MCP config

`~/.config/opencode/opencode.json` → `mcp.servers.mitcad.command[0]` still
points at the old path (now archived) — update it to the new AppImage path, or
every MCP restart fails:

```json
"command": ["/opt/apps/Mitcad-<ver>-x86_64.AppImage", "cli", "mcp", "--connect"],
```

OpenCode picks the change up when the server process is (re)spawned.

## Step 7 — restart the MCP bridges

```bash
pgrep -af 'mcp --connect'          # note: pairs — AppImage wrapper + mitcad-cli inside its mount
pkill -f 'mitcad-cli mcp --connect'
pgrep -af 'mcp --connect'          # OpenCode respawns them on the next tool call — should show the NEW version path
```

Nuances:

- The respawned bridge must show the new `/opt/apps/Mitcad-<ver>-...` path; if
  it still shows the old one, the config edit didn't take — re-check step 6.
- `cli mcp --connect` bridges to an **already-open desktop document**. If the
  Mitcad GUI isn't running, tool calls answer "MitCad is not running: start
  Mitcad (or reopen the design)" — that is expected and not an upgrade failure.
  (Headless alternative for reference: `cli mcp --workspace DIR`.)
- Do not kill/restart the user's Mitcad GUI without being asked.

## Step 8 — verify and clean up

```bash
timeout 60 /opt/apps/Mitcad-<ver>-x86_64.AppImage cli --version   # → mitcad-cli <ver>
rm -rf /tmp/opencode/mitcad-extract
```

Optionally exercise the MCP server with a read-only call (e.g. `document_list`)
through the session's tool catalog.

## Gotchas (learned 2026-12-21, 0.89.0 → 0.94.0)

- `sudo` without a TTY fails → `pkexec` works and prompts on the desktop session.
- Fresh `curl` downloads have **no exec bit**; `mv` preserves that, so `chmod +x`
  before/after the move (the `appimage-install` skill's "keeps the exec bit"
  only holds if the source already had it).
- Old versions accumulate in `/opt/apps/archive/` — archive, don't delete.
- `unsquashfs -o <offset>` with path arguments extracts 0 files silently; full
  extraction with `-f` works.
- The hsqs magic appears more than once in the file; only one offset parses —
  test candidates with `unsquashfs -l` before extracting.
- Two references outside `/opt/apps` must be updated with the version: the
  launcher and `opencode.json`. Missing either leaves a half-upgraded system.