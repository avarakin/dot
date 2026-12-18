---
name: appimage-install
description: Install an AppImage into /opt/apps on this machine and register a desktop launcher (.desktop) for it, including icon extraction and MIME associations. Use when asked to install an AppImage, move an AppImage to /opt/apps, set up or fix an AppImage launcher/menu entry, or upgrade an already-installed AppImage.
---

# Installing AppImages into /opt/apps

Conventions established with MitCad (`/opt/apps/Mitcad-0.88.0-x86_64.AppImage`):

- AppImages live in **`/opt/apps`** (root-owned), filename kept as downloaded
  (versioned, e.g. `Mitcad-0.88.0-x86_64.AppImage`).
- Launchers are user-level `.desktop` files in `~/.local/share/applications/`.
- Icons, if extracted from the AppImage, go under
  `~/.local/share/icons/hicolor/<size>x<size>/apps/<name>.png`.
- The user's approval-first rules apply: locating files and reading metadata is
  read-only and can run freely; `mkdir`/`mv`/writing the launcher needs one
  explicit plan approval covering the whole sequence.

## Step 0 — pre-flight (read-only)

```bash
ls -la ~/Downloads/*.AppImage ~/Downloads/*.appimage 2>/dev/null   # or wherever the user said
ls -d /opt/apps && ls -la /opt/apps/                               # already installed?
ls ~/.local/share/applications/ | grep -i <name>                   # existing launcher to reuse/update?
find ~/.local/share/icons /usr/share/icons -maxdepth 4 -iname '*<name>*' 2>/dev/null
```

If a `.desktop` entry already exists for the app, **update it** rather than
creating a duplicate — an earlier install may point at an old path.

App name and version come from the filename (`Mitcad-0.88.0-x86_64.AppImage`
→ MitCad, 0.88.0).

## Step 1 — pull metadata out of the AppImage (writes to a temp dir only)

Many AppImages embed a `.desktop` file and icon(s). Extract them to a scratch
dir (never install from there):

```bash
TMP=$(mktemp -d)
cd "$TMP"
/home/alex/Downloads/Mitcad-0.88.0-x86_64.AppImage --appimage-extract '*.desktop' '*.png' '*.svg'
find squashfs-root -iname '*.desktop' -o -iname '*.png' -o -iname '*.svg'
```

Use the embedded `.desktop` as a starting point (it has correct `Name`,
`Categories`, sometimes `MimeType`), then fix `Exec`/`TryExec` to the final
`/opt/apps` path. If nothing is embedded, write the launcher from the template
below.

**Fallback — when `--appimage-extract` extracts nothing.** Observed on MitCad
0.89.0: the runtime exits 0 but creates no files. Read the squashfs directly
with `unsquashfs` instead:

1. Find the superblock offset by scanning for the `hsqs` magic (reject
candidates with implausible fields, e.g. absurd inode counts; the real test is
that `unsquashfs -l` parses it):

   ```bash
   python3 - <<'EOF'
   data = open('/opt/apps/<file>.AppImage','rb').read(200*1024*1024)
   off = 0
   while True:
       i = data.find(b'hsqs', off)
       if i < 0: break
       print(i, data[i+4:i+16].hex())   # inodes, mkfs_time, block_size fields
       off = i + 1
   EOF
   unsquashfs -o <offset> -l /opt/apps/<file>.AppImage | head
   ```

2. If `readelf -S` shows a `.squashfs` section, use its offset directly.
3. Extract only what is needed — specific paths avoid a full multi-hundred-MB
   extraction:

   ```bash
   unsquashfs -o <offset> -d "$TMP" /opt/apps/<file>.AppImage \
       squashfs-root/mitcad.desktop squashfs-root/mitcad.png \
       'squashfs-root/usr/share/icons/hicolor'
   ```

## Step 2 — install (needs approval)

```bash
sudo mkdir -p /opt/apps
sudo mv ~/Downloads/Mitcad-0.88.0-x86_64.AppImage /opt/apps/   # keeps the exec bit
```

Install icons if extracted (copy into hicolor, then `sudo gtk-update-icon-cache`
is NOT needed for user dirs):

```bash
cp "$TMP"/squashfs-root/usr/share/icons/hicolor/*/apps/mitcad.png \
   ~/.local/share/icons/hicolor/ 2>/dev/null || true   # adapt paths/sizes
```

## Step 3 — launcher

Write `~/.local/share/applications/<name>.desktop` (adapt, don't copy blindly):

```ini
[Desktop Entry]
Type=Application
Name=MitCad
GenericName=Parametric CAD
Comment=Parametric 3D CAD with a design history
Exec="/opt/apps/Mitcad-0.88.0-x86_64.AppImage" -- %u
TryExec=/opt/apps/Mitcad-0.88.0-x86_64.AppImage
Icon=mitcad
StartupWMClass=Mitcad
Terminal=false
Categories=Graphics;3DGraphics;Engineering;
Keywords=CAD;3D;model;
MimeType=application/x-mitcad;model/step;
X-AppImage-Name=MitCad
X-AppImage-Version=0.88.0
```

Rules of thumb:

- **`StartupWMClass`** matters for taskbar grouping — it must match the app's
  `WM_CLASS` (check with `xprop WM_CLASS` while the app runs, or reuse what the
  embedded desktop file/previous entry used).
- **`%u` / `%U` and `MimeType=`** only if the app actually opens files or URLs
  (check its docs or the embedded desktop file). The `--` before `%u` prevents
  file paths/URLs from being parsed as options.
- **`Exec` needs quoting** if the path can ever contain spaces.
- **`Icon=`** is the bare icon name if icons were installed under hicolor;
  otherwise use a freedesktop fallback (`application-x-executable`).

## Step 4 — verify

```bash
desktop-file-validate ~/.local/share/applications/<name>.desktop
update-desktop-database ~/.local/share/applications
test -x /opt/apps/<file>.AppImage && echo TryExec-ok
```

## Upgrading / reinstalling

1. Pre-flight again: the old `.desktop` should point at the old versioned file.
2. `sudo mv` the new AppImage into `/opt/apps` (same approval-first flow).
3. Update `Exec`, `TryExec`, and `X-AppImage-Version` in the launcher.
4. Ask before deleting the old AppImage from `/opt/apps`.

## Troubleshooting

- **`--appimage-extract` extracts nothing** — the runtime may exit 0 without
  creating files (observed on MitCad 0.89.0); use the `unsquashfs -o <offset>`
  fallback from Step 1.
- **"dlopen(): error loading libfuse.so.2"** — no FUSE on this system; run with
  `--appimage-extract-and-run` (append it to `Exec`) or install fuse2.
- **Launcher not appearing** — check `TryExec` resolves, the file is executable,
  and `update-desktop-database` ran; log out/in or `killall -HUP` the menu if
  the desktop is mango/DMS-based.
- **Window not grouped in taskbar** — `StartupWMClass` mismatch; fix with
  `xprop WM_CLASS`.
- **Never `chmod +x` in place inside `/opt/apps` as a workaround for a bad
  move** — re-check the `mv` source and ownership instead.