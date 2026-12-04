---
name: lg-g8-flowpilot
description: Operate the LG G8 ThinQ (LM-G820UM1, codename alphaplus/alphalm, Snapdragon 855) used for FlowPilot/sunnypilot experiments. Use when asked about this phone — bootloader unlock, EDL/firehose flashing, TWRP, installing or reflashing the Android 17 ROM, sunnypilot/AGNOS bring-up, seeding sunnypilot from source, fixing the UI viewport/deviceType bug, slot switching, restoring firmware, re-downloading the donor backup, recovering from a boot loop / fastboot-drop, bringing up WiFi (the vndk v30 libbinder fix) and NetworkManager, fixing the no-RTC boot clock, or compiling the tinygrad model artifacts the G8's camera resolutions need.
---

# LG G8 ThinQ (alphaplus) — FlowPilot device notes

Working dir: `~/Projects/lg-g8-flowpilot/`

## Current state (last verified)

**As of 2026-12-02: sunnypilot 2026.002.002 is BUILT and RUNNING on the phone.**

- Slot `_a` = **AGNOS 18.2** (Ubuntu 24.04.4, kernel `4.14.299-Perf #4`, `/VERSION`=18.2, pristine
  `system_a.img` sha256 `993880ed…`). Slot `_b` = **Android 12 stock donor** — `system_a/vendor_a/product_a`
  extracted from the `G820UM40b_00` KDZ. The A17 ROM that used to live on `_b` was overwritten on purpose
  (its recipe is kept below; it is no longer installed).
- All 16 manager-supervised openpilot processes green; UI fills the 1440×3120 panel; camera ION buffers work;
  `modeld` compiles for `DEV=QCOM` (tinygrad/Adreno); G8 camera intrinsics active (`G8_AGNOS=1`).
- Access: **`adb shell` = uid 0** (`ro.adb.secure=0`, no auth prompt). **ssh also works over a USB ethernet
  adapter in host mode** — user `comma`, key auth via `/data/params/d/GithubSshKeys` (see "Network access").
  The pristine image has **no `ttyACM0` console** — `g8-adb.service` flips the USB gadget to ADB; the AGNOS V3
  fallback ramdisk still offers a serial root shell if adb is unavailable.
- userdata = **ext4** (`UUID cb4cc964-5778-4e1d-b559-e21fc47a6626`, 87 GB free) — AGNOS hard-requires ext4
  (`g8-init.sh` mounts it and `exit 20` on failure; F2FS was rejected). `/` = `system_a`, 96% full, 154 MB free.
- **WiFi works (2026-12-04)** — `wlan0` associates at boot, has internet, and ssh works over it (lab WiFi
  address `192.168.1.161`; ethernet stays preferred at route metric 100 vs 600). See "WiFi: it works".
- **Boot clock fixed (2026-12-04)** — `/data/g8-persistent/g8-time-sync.sh` + `g8-time-sync.service`;
  self-heals to ±3 s on a cold reboot with no network. This also killed an SSL error loop (`certificate
  is not yet valid`) that had been silently breaking every TLS fetch, including the model index.
- **`modeld` + `dmonitoringmodeld` fixed (2026-12-04)** — both were crash-looping on missing per-resolution
  tinygrad artifacts; compiled on-device (road 2016×1136, driver 1640×924), chains verified to model output.
- **Updater off** — `DisableUpdates=1`; `/data/openpilot` is a no-git tarball install so `updated` cannot
  work anyway; the stale `/data/safe_staging` overlay is unmounted and retired.
- **Panda works over USB.** Red Panda H7 (`bbaa:ddcc`, upstream fw) was reflashed by `pandad` itself to this
  fork's firmware (`3801:ddcc`, `DEV-unknown-DEBUG`, fw signature `6b02597c…`) with the panda attached to the
  phone over an OTG adapter. Requires `g8-panda-usbnode.service` (see "Panda over USB").
- Bootloader **unlocked**; ABL fastboot works, `fastboot oem edl` is **not** supported on msmnile/LG.

<details><summary>Prior state (A17 era, historical — ROM no longer flashed)</summary>

- Android 17 ran on slot `_b`: `lineage_alphaplus-userdebug 17 CP2A.260605.016`, `sys.boot_completed=1`,
  GApps installed, userdata F2FS on `dm-39`, SELinux Permissive, `adb root` worked. Modem/WiFi/camera/touch/FP confirmed.
- `boot_a` held **TWRP 3.7**; `dtbo_a/vbmeta_a` hash-identical to `_b`.

</details>
- Device: `ro.product.vendor.device=alphalm`, `ro.board.platform=msmnile`, model `LM-G820UM1` (AT&T), serial `LMG820UM399f2197`.

USB IDs: EDL `05c6:9008` · LG Download Mode `1004:633a` (tap Vol+ for real EDL) · ABL fastboot `18d1:d00d` ·
TWRP fastboot `18d1:4ee0` · AGNOS/openpilot `18d1:d001` · Android 17 `18d1:4ee7` ·
panda app `bbaa:ddcc`/`3801:ddcc`, bootstub `…:ddee`, DFU `…:df11`.
`lsusb` is NOT installed — use `/sys/bus/usb/devices/*/idVendor` (**values have no `0x` prefix** on this kernel).

## Downloads registry

Google Drive (fetch with `tools/gdown-venv/bin/gdown 'https://drive.google.com/uc?id=<ID>'`):

| File | Drive ID | SHA-256 |
|---|---|---|
| Android 17 ROM (TWRP-flashable) | `1ZiLUTsWKC3QzpMobgaOVD8t7y-EesXjv` | `79be571cab02ed09fbe71b63cf051bc59700d392604c45b71674e639f6f0b757` |
| MindTheGapps 17.0.0 | `1jpV80h-r5KmVCI3JCuk65AyIVPA8AO3M` | `dcc32c5f34d14e8e11fed2862f40de1cd7cfc0c31d72de25e143f1c8c1112078` |
| TWRP-3.7-alphaplus-touchfixed.img (47,820,800 B) | `1AjNvMBLu1cJrW1vojYmRDXjTSSLDiUZB` | `40f0f7d0f77a7a847621c1d82fafa6430f8a469c98cb6b8ab87c373696b84c62` |
| microG_Installer_Revived-v4.2.0-Magisk-KSU.zip | `1Kg4bx_UEyRhCCCJwuaeO0XmeG-Jdh-gh` | — |
| microG Aurora/Companion pack | `19jz-wUjX60UDjZZB3imKcHHEA_p-HbzV` | — |
| microG PlayStore variant | `1ABENjOK0l5WnKKnMPuwkuKoaor-rpgJm` | — |

Source pages and other URLs:

- **Android 17 ROM XDA thread** (author *LongBelVL*, member 13506864; thread is tagged `[UNTESTED]`
  — our standalone flash is the first successful data point, reported by us):
  <https://xdaforums.com/t/rom-unofficial-17-alphaplus-untested-lineageos-aosp-17-clean-mindthegapps-17-custom-microg.4810598/>
- **Donor QFIL sector backup** (8.19 GB ZIP; 118 members = 16.56 GB of per-partition sector dumps from a
  Boost/LAO A10 G8). AndroidFileHost, stable fid:
  <https://androidfilehost.com/?fid=14655340768118473749>
  (the `?action=download&download_id=a938e85ba5016df865c63f2f8a71f28e` link is a one-shot token — it expires.)
- **sunnypilot G8 fork** (AGNOS 18.2 base, pre-built images): <https://github.com/jefranc15/sunnypilot-G8>
  — build from **branch `staging-tici`**, pinned to `dc0a31ce6740e3ec980edd2ff9ec814f41ac910c`
  (`master-tici` is 47 commits behind and lacks the recent G8 camera/OIS work; `staging-tici-pre-*`
  are his rollback save-points). AGNOS 18.2 images pair with this branch.
  (upstream: <https://github.com/sunnypilot/sunnypilot>; openpilot: <https://github.com/commaai/openpilot>)
- **LineageOS 21 official for alphaplus** (superseded here, but the maintained route):
  <https://wiki.lineageos.org/devices/alphaplus/install/variant2/> and
  SourceForge re-host `https://sourceforge.net/projects/alcatrazdev-aosp/files/LG%20G8%20(alphalm)/Android%2014/LineageOS/20240818/`
- LG stock firmware (KDZ) index: <https://lgrom.com> — captcha-gated, browser only.

**CLI download gotchas** (all confirmed by direct failure, don't re-litigate them):
- SourceForge and mega.nz hard-block CLI from this host (Cloudflare challenge). `megatools` is installed but useless here.
- XDA attachments sit behind bunny-shield JS → download by hand into `~/Downloads/`.
- `lgrom.com` blocks CLI + reCAPTCHA → browser only.
- AndroidFileHost *works* from CLI when you have a `fid` — direct link form: `https://direct.androidfilehost.com/...`.
- Drive: plain `curl` hits the virus-scan interstitial for large files; use `gdown`.

## Installing / reflashing Android 17 (proven recipe)

The ZIP is **not** an A/B OTA payload — it is a TWRP `update-binary` that streams partitions itself.
Internals: `META-INF/com/google/android/update-binary` (shebang `#!/sbin/sh`), reads every member via
`unzip -p "$ZIPFILE"`, writes the **active slot only** (slot from `ro.boot.slot_suffix`, falling back to
`/proc/cmdline`), except `vbmeta`/`dtbo` which go to **both** slots. Partition sizes are hardcoded to G8
exactly (vendor 1700 MiB, product 2048 MiB, system 3836 MiB); each partition is zero-filled then written in
≤64 MiB segments driven by `parts/<name>.list` seek tables. It does **not** touch identity partitions and
does **not** wipe userdata.

```sh
# 0. Phone in TWRP (see "Recovery access"). Verify tooling:
adb shell 'for c in unzip dd blockdev sha256sum mke2fs sgdisk twrp; do command -v $c; done'
# NOTE: this TWRP build has NO mkfs.f2fs — that's fine, Android formats F2FS itself on first boot.

# 1. Push the ZIPs (they are read straight off /data by the installer, no staging extraction needed)
adb push 18-a17/LineageOS-Android17-alphaplus-XDA-TWRP-flashable.zip /data/media/0/los17/
adb push 18-a17/MindTheGapps-17.0.0-CircleToSearch-Gemini-TWRP-alphaplus.zip /data/media/0/los17/
adb shell 'sha256sum /data/media/0/los17/*.zip'   # compare to the table above

# 2. Clean data (once per fresh install; skip to upgrade in place)
adb shell 'mke2fs -t ext4 -L userdata /dev/block/bootdevice/by-name/userdata'
adb shell 'dd if=/dev/zero of=/dev/block/bootdevice/by-name/metadata bs=1M count=64'
# NEVER `twrp wipe`/erase userdata natively: the 108 GB UNMAP wedges the session (see Landmines).

# 3. Install — unpack only META-INF, then run update-binary headlessly
adb shell 'cd /data/local/tmp && unzip -o /data/media/0/los17/LineageOS-*.zip "META-INF/*"'
adb shell 'sh /data/local/tmp/META-INF/com/google/android/update-binary 3 1 /data/media/0/los17/LineageOS-*.zip'
# args are (version, OUTFD, zipfile). OUTFD=1 → ui_print lands on stdout.
# "can't create /proc/self/fd/3" is COSMETIC: toybox sh lacks /proc/self/fd/N. rc=0 is what matters.
# repeat with the MindTheGapps zip (~195 MB/s, ROM ≈ 190 s)

# 4. VERIFY BY READBACK, not by log output
adb shell 'dd if=/dev/block/bootdevice/by-name/boot_b bs=1M | sha256sum'
#   expect b2eb136efa4bc4d0a27c1a13a272cff5057946ecafab35db11a313d6cf1af683
adb shell 'dd if=/dev/block/bootdevice/by-name/vbmeta_b bs=1M | sha256sum'
#   expect 62073173ba87611e7928e039dad27c48331bfac43a06c5cc7e1fcd668fde48c4

# 5. Reboot; first boot takes a while (F2FS format + ART)
adb shell 'mkdir -p /dev/tmp && cp -a /dev/block /dev/tmp/block 2>/dev/null'  # optional safety
adb reboot
adb wait-for-device shell 'while [ -z "$(getprop sys.boot_completed)" ]; do sleep 5; done; getprop ro.product.device; getprop ro.boot.slot_suffix'
```

GApps sanity: `PrebuiltGmsCoreVic`, `Phonesky`, `system_ext/apex` present after MTG.
CTS note: this build is `userdebug` + **test-keys** + SELinux permissive → **not** Play-Integrity clean;
banking apps will complain. Fixable only with Magisk/Zygisk or a signed build.

## Seeding sunnypilot from source onto AGNOS (proven recipe)

Repo `19-g8revival/sp` = `jefranc15/sunnypilot-G8`, **branch `staging-tici`**, pinned to
`dc0a31ce6740e3ec980edd2ff9ec814f41ac910c` (7 submodules; SHAs in
`24-github/lg-g8-flowpilot/UPSTREAM`). Clone with `git clone -b staging-tici … && git checkout <that sha>`.
`-tici` = comma-3/AGNOS family, `staging` = his integration branch; the G8 port sits on that shared dev
branch (his G8 commits interleave with unrelated car work), so pin the SHA rather than trusting the branch.
The image's `g8-seed-sunnypilot.service` wants `/data/local/tmp/sunnypilot-${TAG}-g8.tar.zst`
(`TAG=v2026.002.002`), extracts it into `/data/openpilot`, runs `/usr/comma/g8-patch-sunnypilot.sh`,
chowns to `comma`, prints `G8_SUNNYPILOT_SEED=PASS`. `g8-openpilot.service` then runs `launch_g8.sh`, which
execs `build.py` (plain `scons`, `jobs = cpu_count/2`, **no network**) and `selfdrive/manager/manager.py`.
Logs: `/data/g8-openpilot.log` (unit has `StandardOutput=append:`), `/data/g8-seed.log`,
`/data/g8-openpilot-patches.log`.

1. `git lfs install --local && git lfs pull` **before anything else** — 263 assets (202 png, 27 svg, 13 ttf,
   11 wav, 5 onnx) are 130-byte pointers otherwise. `scons` fails hard in
   `selfdrive/assets/fonts/process.py` (`load_font_data` → NULL) and the failure looks like a raylib bug.
2. Apply `g8-snapshot/submodule-patches/*.patch` (`msgq_repo-g8.patch` = camera ION buffers,
   `tinygrad_repo-g8.patch` = Adreno compiler). Clone does **not** apply them; `git apply --check` first.
3. Pack **flat at archive root** (contents, not a folder) and exclude junk:
   `tar --zstd --exclude-vcs --exclude=__pycache__ --exclude=.sconsign.dblite --exclude=.pytest_cache -cf … .`
   → 394 MB. Verify the `openpilot/{common,selfdrive,…} -> ../<dir>` symlink farm is at the root.
4. `rm -rf /data/openpilot` **before every reseed** — the script short-circuits on `launch_g8.sh` +
   `.g8_patched`, so `systemctl restart g8-seed-sunnypilot.service` alone silently keeps the old tree.
5. Push the archive to `/data/local/tmp/`, `sha256sum` it on-device, then
   `systemctl restart g8-seed-sunnypilot.service`.
6. Write `/data/openpilot/build.json` (chown `comma:comma`) **or the manager dies** with
   `Exception("invalid build metadata")` — `get_build_metadata()` needs it when there is no `.git`:
   ```json
   {"channel": "staging-tici", "openpilot": {"version": "2026.002.002",
     "release_notes": "<first para of CHANGELOG.md>",
     "git_commit": "<full sha>", "git_origin": "https://github.com/jefranc15/sunnypilot-G8",
     "git_commit_date": "2026-11-18T03:37:34+08:00", "build_style": "local"}}
   ```
7. Patch `system/hardware/g8/hardware.py` → `get_device_type()` must `return "tici"` (see gotcha below).
8. `systemctl start g8-openpilot-patches.service g8-openpilot.service`; the first run builds for tens of
   minutes. Expect `updated` to restart on `git rev-parse` and `models_manager`/`mapd` to fail DNS — both benign.

### The deviceType gotcha (small viewport + dead hardwared)

His patch generator emits `get_device_type() -> "g8"`, but cereal's `DeviceType` enum stops at `mici @7`:
`hardwared` dies (`capnp/schema.c++:566: enum has no such enumerant`) **and** the UI shrinks to 536×240,
because `gui_app._default_width/height()` depend on `big_ui()` = `get_device_type() in ('tici','tizi') or BIG_UI`.
Fix is one value: **`"tici"`** (his own committed `hardware.py` says so). Do **not** add `g8` to the schema —
`modeld` does `DEVICE_CAMERAS[(str(deviceType), str(sensor))]` and would `KeyError`, and `DEVICE_CAMERAS[("tici","unknown")]
= _g8_config` (the IMX520 intrinsics, gated on `G8_AGNOS=1`) would stop applying. Geometry proof:
`SCALE=1.333333` ⇒ `2340×4/3=3120`, `1080×4/3=1440` = the panel `g8_drm_bootstrap.py` modesets (1440×3120, no fbdev).
Durable via `/data/g8-persistent/g8-fix-device-type.sh` + `ExecStartPost` drop-in on `g8-seed-sunnypilot.service`.

### WiFi: it works — the vndk v30 libbinder trick (2026-12-04)

The A12 donor slot is what supplies the wifi stack at all: only **A12** has `com.android.vndk.current`
(91 libs, deleted upstream in A13+), the wifi/tethering apex dirs, and the vendor firmware blobs, which
is why `_b` is A12 and not A17. `/usr/comma/*` wrappers run the LG daemons through
`/opt/lg-android/system/system/apex/com.android.runtime/bin/linker64` (slot `_b` mounted RO there).

The old conclusion — "`vndservicemanager` needs `BpBinder::handle()`, renamed `binderHandle()` in A12,
so it needs Android ≤11 libbinder ⇒ wlan0 never appears" — was **wrong in its last step**. The donor
chroot *also* ships the older **vndk v30** libbinder, which still exports
`_ZNK7android8BpBinder6handleEv`:
`/system/system_ext/apex/com.android.vndk.v30/lib64/libbinder.so`. Four edits and WiFi works:

1. `/usr/comma/g8-lg-vsm-run.sh` — prepend `/system/system_ext/apex/com.android.vndk.v30/lib64` to
   `LD_LIBRARY_PATH` (before the `vndk.current` copy).
2. `/usr/comma/g8-lg-qcwlan-on.sh` — `printf "ON\000" > /dev/wlan`; the driver's `copy_from_user` wants
   3 bytes, so a bare `printf ON` silently no-ops.
3. `/usr/comma/comma-init.sh` — guard `echo 1 > /sys/kernel/boot_wlan/boot_wlan`; that sysfs node does
   not exist on this kernel (use `/dev/wlan`, char 492:0, instead).
4. `/etc/systemd/system/g8-lg-cnss.service` — repoint `Requires=`/`After=` from
   `g8-lg-pm-proxy.service` to `g8-lg-vsm.service`, then `systemctl disable g8-lg-pm-proxy`.
   **A drop-in with empty `Requires=`/`After=` does not remove a dependency on systemd 255** — confirmed
   with `systemctl show -p Requires -p After`; edit the unit file.

Chain: `g8-lg-vsm → g8-lg-cnss (cnss-daemon) → FW_READY → wlan0`, then `g8-lg-qcwlan-on` →
`g8-lg-wifi-layout` → `NetworkManager`. Healthy state: `FW_READY 1/1`,
`State: 0x20d8f`, driver `icnss` on `18800000.qcom,icnss` (QCA6391 PCIe), `wlan0`/`wlan1`/`p2p0` all
present, `g8-lg-vsm` `NRestarts=0`. `g8-lg-pm`/`g8-lg-pm-proxy` stay down and are genuinely optional.
Originals: `/data/g8-wifi-fix-backup/`. **These edits are in `/usr/comma` and `/etc/systemd/system`, so
a `system_a` reflash reverts them and WiFi dies again** (a `/data/openpilot` re-seed does not).

**Reboot-verified:** after a cold boot the chain starts on its own — `g8-lg-vsm` `NRestarts=0`,
`FW_READY 1/1`, `wlan0`/`wlan1`/`p2p0` present, no manual step needed. Apply/verify:

```sh
sudo systemctl daemon-reload
sudo systemctl restart g8-lg-vsm
sudo systemctl start g8-lg-cnss g8-lg-qcwlan-on
systemctl is-active g8-lg-vsm g8-lg-cnss g8-lg-qcwlan-on
sudo grep FW_READY /sys/kernel/debug/icnss/stats        # → 1 1
ip -br link | grep -iE 'wlan|p2p'
nmcli -f IN-USE,SSID,SIGNAL device wifi list --rescan yes
```

`regdb.bin` is **not** required (firmware comes up without it; stock BDF is
`/vendor/etc/wifi/NA_ALL/bdwlan.bin`), and the `wlfwd` userspace fallback is unused. `pm-service`
registers on `vndbinder` then exits 0 and `pm-proxy` exits 1 — both are genuinely optional for WiFi.

Configuring a network: write a keyfile by hand (`/etc/NetworkManager/system-connections/…`,
`chmod 600`, `interface-name=wlan0` — `wlan1`/`p2p0` exist too, `route-metric=600` to keep ethernet
preferred) then `systemctl restart NetworkManager`; NM migrates it into
`/data/etc/netplan/90-NM-<uuid>.yaml`, which lives on `/data` and persists. Expect ~25–30 s to
associate. **Do not use `nmcli connection add`/`device wifi connect` on this image** — see the landmine:

> `/etc/netplan` symlinks to `/data/etc/netplan/`, and that directory was missing ⇒ NM aborts
> (`yaml_emitter_set_output_file: Assertion 'file' failed`) at every `startup complete`, i.e. right
> after a successful wlan0 activation. `sudo mkdir -p /data/etc/netplan` fixes it. WiFi *appears*
> to work during the crash loop (wpa_supplicant holds the association) — that is what hides it.

`iw` is not installed and `iwconfig` reports "no wireless extensions" — **normal** for cfg80211, use
`nmcli` / `wpa_cli -i wlan0 status`. Interfaces use the fallback MAC `00:0a:f5:…` (the kernel's
`wlan_mac.bin` read times out, `rc=-2`) — cosmetic. Full write-up:
`24-github/lg-g8-flowpilot/g8/network/README.md`.

## Panda over USB (proven recipe, 2026-12-02)

Full evidence: `~/Projects/lg-g8-flowpilot/22-usbhost/RESULT.md`.

**The kernel is not the problem.** AGNOS's LG 4.14 kernel has no `usb_device` sysfs class, no usbfs, and no
`CONFIG_USB_DEVICE_CLASS`, so **nothing ever creates the char node libusb opens** — but the kernel *does* serve
the dev_t (raw `open()` on `189:*` completes real URBs). `CONFIG_MODULE_SIG_FORCE=y` rules out a module fix, so
the fix is a userspace node-keeper:

```sh
/data/g8-persistent/g8-panda-usbnode.sh      # polls sysfs, mknod /dev/bus/usb/%03d/%03d, chmod 666
/etc/systemd/system/g8-panda-usbnode.service # After=local-fs Before=g8-openpilot, Restart=always
```

Non-obvious requirements, each learned the hard way:

* Path must be **zero-padded** (`001/002`) — that is the string libusb builds. `/dev/bus/usb/1/2` is invisible
  to it (`LIBUSB_ERROR_NO_DEVICE`), which is how a "kernel wall" conclusion got published by mistake.
* Match **`idVendor` only** (`bbaa|3801`), never `idProduct`: after `enter_bootstub` the panda re-enumerates at a
  **new bus address** and `Panda.flash()` reconnects through the new node. Matching the PID strands the flash
  halfway (green blinking forever, chip untouched).
* Delete a node only after **two** consecutive absent polls (grace against re-enumeration churn).
* `PANDA_USB_SYSFS=` overrides the sysfs root, so the loop is unit-testable against a fake tree (do this — the
  two bugs above are list-membership bugs and were invisible in real use).
* Shell membership tests on appended space-lists: pad the **haystack**, `case " $HAVE " in *" $n "*)`, because the
  first element has no leading space.

**OTG role flips both ways on hotplug** (verified 2026-12-02, keeper trace below). The phone goes
`peripheral → host` when a panda is plugged in **while running**, and back on unplug — **no power cycle is
needed to attach a panda**, and `pandad` re-detects it by itself (`pandad <serial>` reappears):

```
23:07:01 created 001/003 (boot) → 23:09:08 removed → 23:10:11 created 001/019 → 23:11:28 created 001/016
→ 23:16:47 removed → 23:25:48 created 001/003      ← all in one boot, no reboot
```

My earlier "role is decided only at boot / attach before power-on" rule was **the same missing-node bug**:
the device was enumerating each time, there was just no char node, so silence looked like "nothing happened".
In host mode there is no gadget, so adb is dead while the panda is attached — use ssh over USB ethernet
(see "Network access") or a USB stick (`CONFIG_USB_STORAGE=y`). Plain OTG gives **no charging** — in the car
use a USB-C hub with PD passthrough. Live role knob for experiments:
`/sys/bus/platform/devices/a600000.ssusb/mode` (`peripheral`↔`host`, root-writable; untested by hand).

**Panda LED meaning** (from fork source): slow blue = `power_save_enabled` (app idle) · steady green =
`controls_allowed` · fast green blink = bootstub flasher · solid green = ST system bootloader · brief green at
power-on = normal app init. A successful auto-flash looks like *a few seconds of fast green, then back to blue*.
Bench (USB power only, CAN floating) shows "vehicle online" for the **panda link**; no car will ever fingerprint
there — not a fault.

Verify a flash read-only from the PC: `22-usbhost/panda-raw-read.py` (needs `sudo`; reads version + the two
0xd3/0xd4 signature halves; never resets). Fork firmware stamps VID `0x3801` (`panda/board/config.h:19`) vs
`bbaa` upstream, and version reads `DEV-unknown-DEBUG` because an on-device scons build has no `.git` — so the
**signature**, not the version string, is the provenance.

Since **2026-12-04 WiFi also works**, so the hub's ethernet adapter is optional for ssh: `wlan0` takes
DHCP on the lab LAN (`192.168.1.161`) and `ssh comma@<wifi-ip>` works with the same key. The
fingerprint-resolving proxy below still resolves the **ethernet** address (`192.168.1.129`); with the
hub cable unplugged, use the WiFi address from `nmcli -f DEVICE,IP4.ADDRESS device`
(or the router's lease table).

## Network access — ssh while the panda owns the USB port (2026-12-02, proven)

Wiring: USB-C hub with **PD passthrough + USB ethernet** on the phone, panda also on the hub. The phone hosts
the hub, the adapter takes a DHCP lease, and ssh works **while the panda is attached** — this closes the
"adb dies in host mode" gap without putting unauthenticated adb on the LAN (adb-over-TCP deliberately **not**
enabled; ssh+sudo gives root with key auth).

**Use the alias: `ssh g8` / `scp g8:<path> .`** — the address only exists while the adapter is attached and
both the interface name and the lease change, so `Host g8` in `~/.ssh/config` runs a `ProxyCommand` that
**identifies the phone by its ed25519 host-key fingerprint**, not by IP:

| piece | location |
|---|---|
| resolver (stdlib python; no `nc`/`socat` on this box) | `~/.local/bin/g8-ssh-proxy` — `--find` prints the IP; cached address is instant, cold sweep ≈ 10 s |
| trusted fingerprint | `~/.config/g8/hostkey.fp` — **re-seed after any reflash**: `ssh-keyscan -t ed25519 <ip> \| ssh-keygen -lf - > ~/.config/g8/hostkey.fp` |
| last seen address | `~/.config/g8/last-ip` (a hint, not trusted — the fingerprint still has to match) |
| per-alias known_hosts | `~/.config/g8/known_hosts` (`StrictHostKeyChecking no` scoped to this host only) |

* Interface name is MAC-derived — `enx803f5df817fa` = adapter MAC `80:3f:5d:f8:17:fa` (Winstars-made Realtek
  `0bda:8156`). Never hardcode the name or the IP; discover them — that is exactly why the alias exists.
* **Login user is `comma`** (uid 1000, `sudo` = `(ALL) NOPASSWD: ALL` → root). There is **no `u_a314`** on this
  image and ssh is **key-only** (`PasswordAuthentication no`) — any "ssh password" note is wrong.
* sshd reads keys from **sunnypilot's param**, not from `~/.ssh`: `AuthorizedKeysFile /data/params/d/GithubSshKeys
  /tmp/authorized_keys`. Install a key by appending one line to that file (`chmod 644`); `/tmp/authorized_keys`
  is the throwaway test slot.
* Host keys are in `/data/etc/ssh` and are **regenerated by a fresh AGNOS install** → after any reflash expect a
  host-key mismatch and `ssh-keygen -R <ip>` first.
* Python deps live in **`/usr/local/venv`** (on `PATH`), not in a `pyenv` dir. Plain `python3` has no `usb1`.
  This is the interpreter for all panda/UDS work, including the SecOC extraction:
  ```sh
  cd /data/openpilot && PYTHONPATH=/data/openpilot sudo -n /usr/local/venv/bin/python3 \
    -c 'from panda import Panda; p=Panda(); print(p.get_uid(), p.get_version(), len(p.health()))'
  # → 15001a000c51303436323838  DEV-unknown-DEBUG  28
  ```

## Camera bring-up test (proven recipe, 2026-12-02)

Both cameras **work** — measured, not inferred. He wrote the G8 sensor drivers himself:
`system/camerad/sensors/imx363_g8.cc` (rear wide = **ROAD**, 2016×1136, the `_g8_config` match),
`imx520_g8.cc` (front ToF = **DRIVER**, 1640×924), `imx351_g8.cc` (wide, opt-in via `G8_CAMERA_TARGET_WIDE`).
Register init is transcribed from LG's own driver ("LG donor mode") with his debug markers layered on
(`G8_IMX363_AE_SEED_V1`, `Stage 6B`, `publish #60`).

`camerad` is built but the manager gates it on `driverview` (started car), so on the bench start it by hand:

```sh
sudo -n -u comma bash -c "cd /data/openpilot/system/camerad && \
  G8_AGNOS=1 G8_DYNAMIC_AWB_ROAD=1 LD_PRELOAD=/usr/comma/libg8_ion_compat.so \
  PYTHONPATH=/data/openpilot setsid nohup ./camerad > /tmp/cc.log 2>&1 < /dev/null &"
sleep 7   # then grab frames with the VisionIpcClient script; afterwards:
sudo -n pkill -f "system/camerad/camerad"
```

Frame capture/inspection: `23-camera/grab-frames.py` (VisionIpcClient — prints width/stride/**uv_offset**/
frame_id) and `23-camera/yuv2png.py` (NV12→PNG). Proof images: `23-camera/{road-imx363,driver-imx520}.png`.
**Raw NV12 ISP frames are archived in `23-camera/raw/`** with the analysis scripts in `23-camera/analysis/` —
re-decode those offline instead of re-capturing on the phone (phone `/tmp` is tmpfs and dies on reboot).
Evidence you get: `G8_SENSOR_PROBE_RET=0`, focus VCM chip ID `0xA5` @ reg `0xF0` over CCI (`slave=0xE4`),
continuous frame_ids, and Y mean jumping 21 → 77 when the lens is uncovered (exposure is live).

Camera landmines:

* Run camerad as **`comma`**, never root — root fails `bind PubSocket … visionipc_camerad_0: Permission denied`
  (`/dev/shm/msgq_*` are comma-owned). `comma` already has the `video` + `gpu` groups the nodes need.
* **One `camerad` at a time**: a second instance dies at `spectra.cc:219 Assertion 'video0_fd >= 0' failed`.
  `setsid` instances outlive the ssh session — `pkill -f system/camerad/camerad` before rerunning.
* Decoding NV12: **`uv_offset = stride × ceil(height/16)`** (2016→2048 stride, 1136→1152 padded height).
  Assuming `stride × height` shifts chroma by 16 rows → green band on top and a broken colour cast. Always
  take `uv_offset` from the buffer.
* `VIDIOC_CAM_CONTROL error: op_code 260 - errno 22` (`spectra.cc:2690`) is `CAM_REQ_MGR_LINK` being rejected
  by LG's req-mgr. **Benign** — frames still flow — but it means ROAD and DRIVER are not hardware-synchronised.
* Road colour is not neutral (U 126.8 / V 118.0 in daylight): IMX363 AWB/CCM is untuned in this image
  (his `G8_COLOR_CAL_V1` work covers IMX520 only).

## SecOC extraction screen UI (2026-12-02) — `~/Projects/lg-g8-flowpilot/26-secoc/`

The upstream extractor (`Bk2ol/tsk_extraction_by_can_log`) is terminal-only, so at the car the panel
would simply go black. A pyray front end now drives all six steps from the panel; it is written as
**new files only** inside the upstream tree so it stays PR-able, with device glue kept outside it:

```
26-secoc/tool/       screen_setup.py, ui/{model,app}.py, tests/   (pushed to /data/toyota_dataflash_secoc_setup/)
26-secoc/tools/      g8-secoc-screen.sh (launcher), g8-secoc-screen-bg.sh (detached wrapper)
```

Launch (stops the sunnypilot stack, restores it on exit; `g8-magic` stays up — it brokers the DRM FD):

```sh
ssh g8 'sudo -n TIMEOUT=180 /data/g8-persistent/g8-secoc-screen-bg.sh --preview plain'   # or no --preview to work for real
```

`--preview plain|modal|fail|done` renders a scripted state into a throwaway `state-preview.json`, so
you can rehearse or show the layout without endangering a live extraction.

### pyray / fork traps (each cost real time)

* **`end_scissor_mode()` does not restore the clip** in this pyray build: everything drawn *later in
  the same frame* silently disappears (it deleted the whole button bar while the widgets above it
  rendered normally). Never open a scissor; clip by skipping the overflowing lines instead.
* `gui_app.width/height` is always **2340×1080** — the fork's logical UI space, upscaled by
  `SCALE=1.333333333333` and rotated onto the 1440×3120 panel. Layout math is landscape.
* No `get_screen_texture()` — use `load_image_from_screen()` + `export_image()`. `draw_rectangle_lines()`
  has no thickness argument (5 args). `init_window(title, fps=60)`; frame loop `for _ in gui_app.render()`.
* Screen captures are unreliable (async present → occasional all-background frames, ~6 fps): **the panel
  is ground truth**, so prefer a `--preview` run viewed in person over `--shot`.
* `g8-openpilot.service` has no `Restart=`: if it dies, `systemctl reset-failed g8-openpilot.service
  g8-magic.service && systemctl start …` (the launcher does this).

## Model artifacts for the G8's camera resolutions (2026-12-04, proven recipe)

`modeld` and `dmonitoringmodeld` were crash-looping, and neither artifact is **downloadable** — the
sunnypilot model index has zero `dm_warp_*` entries; these are locally compiled tinygrad JIT caches
specific to GPU + kernel + resolution. The G8's sensor resolutions were simply never compiled.

Two failure shapes to recognise:

* `dmonitoringmodeld` → `FileNotFoundError: dm_warp_1640x924_tinygrad.pkl` (it loads the warp path
  directly, `dmonitoringmodeld.py:47`).
* `modeld` → `TypeError: 'dict' object is not callable`. **`compile_modeld.py` returns a
  `defaultdict(dict)`** keyed `(cam_w, cam_h)`, so `jits[(2016, 1136)]` (`modeld.py:131`) creates and
  returns `{}` instead of raising `KeyError`. A missing key disguised as a type error — check for that
  pattern in any tinygrad load failure at an odd resolution.

Recipe (on-device; env recovered from the device's own compile log — it must match):

```sh
PY=/usr/local/venv/bin/python          # /usr/bin/python3 has NO numpy/tinygrad
cd /data/openpilot
ENV="DEV=QCOM IMAGE=1 FLOAT16=1 NOLOCALS=1 JIT_BATCH_SIZE=0 OPENPILOT_HACKS=1 CACHEDB=/data/tinygrad-cache/cache.db"
PYTHONPATH=/data/openpilot $ENV $PY selfdrive/modeld/compile_dm_warp.py \
    --camera-resolution 1640x924 --warp-to 1440x960 \
    --output selfdrive/modeld/models/dm_warp_1640x924_tinygrad.pkl
PYTHONPATH=/data/openpilot $ENV $PY selfdrive/modeld/compile_modeld.py \
    --camera-resolutions 1928x1208 1344x760 2016x1136 --frame-skip 4
```

* The DM warp target is **1440×960**, not 1280×1080 — the model's input is 1280×1080 *pixels*
  (`1382400`), which is what the warp output is reshaped to. ~30 s to compile.
* `compile_modeld.py` replaces the output file **wholesale**, so list every resolution you need.
  G8 resolutions: road `2016×1136`, driver `1640×924`.
* The shipped `driving_tinygrad.pkl` is **chunked**: installing a single pkl means deleting
  `driving_tinygrad.pkl.chunk01of02`, `.chunk02of02`, `.chunkmanifest` — `read_file_chunked()`
  (`common/file_chunker.py:48`) prefers chunks whenever a manifest exists.
* `compile_jit` self-verifies (eager vs JIT bit-exact), so a clean compile is also a correctness proof.
* Cost once warm: road 19.8 ms, DM 13.7 ms (budget 50 ms @ 20 Hz). First-call 250/280 ms is cold JIT
  dispatch — don't quote it. Both processes are `only_onroad`, so runtime confirmation needs a drive.
* **Landmine:** do not switch the model runner. `ModelRunnerTypeCache=2` = the stock/Python path. The
  native `modeld_tinygrad` runs `sunnypilot/modeld_v2/`, which has **no `models/` directory** on this
  device and expects differently-named warps (`warp_{w}x{h}_tinygrad.pkl`).
* Stability: nothing in the tree writes into `selfdrive/modeld/models/` (fetched bundles go to
  `Paths.model_root()`), and the patch guard has no model references — so no boot unit is needed.
  Artifacts + retired originals: `/data/g8-persistent/model-artifacts/`.

## Sienna SecOC key: extracted 2026-12-03, and what still blocks driving

**Status 2026-12-04:** the software blockers listed below are cleared — clock synced at boot, WiFi up,
`modeld`/`dmonitoringmodeld` fixed. The one remaining question is **SecOC acceptance under torque**: a
stationary session commands no LTA, so protected-message acceptance has never been observed under load.
Needs a short drive in a marked lane above ~40 km/h to reach calibration → LTA. **Do not press SET**
(`openpilotLongitudinalControl=True` on this SecOC car) — lateral only.

Key is on the device (`/cache/params/SecOCKey` + `/data/params/d/SecOCKey`) and in `~/secrets.sh`
as `SIENNA_SECOC_KEY`; the 18 MB evidence pack (dump, CAN captures, transcripts, hashes) is in
`26-secoc/session-2026-12-03-car/` with the key itself quarantined in `private/`. The in-car run was
one pass: EPS `8965B4514000`, 32 KB DataFlash in a single attempt, verifier 405/405 sync +
743/750 protected MACs. Ignore the filenames' `2026-07-29` stamps — the G8 clock is ~127 days
behind (no RTC), which is also why model downloads now fail `certificate is not yet valid`.

**Extracting the key did not make the car drivable.** `CarParams` is still absent, i.e. `card.py`
has never fingerprinted this car, and matching is AND-semantics over every ECU that answers, so one
unknown part number ends the run with "car not supported". Read the real firmware before patching:

```
sudo -n /data/g8-persistent/g8-fw-probe.sh            # at the car, IG-ON; stops then restores the stack
sudo -n /data/g8-persistent/g8-fw-probe.sh --check    # imports + table only; safe with the stack up
```

`26-secoc/tools/g8-fw-probe.py` calls the same production path `card.py` uses (`get_vin` →
`get_present_ecus` → `get_fw_versions_ordered` → `match_fw_to_car`) and prints ready-to-paste
fingerprints lines for anything the fork lacks. Known state of this fork's table: EPS `8965B4514000`
and ABS `F15260823000` are **already present**; ECM `896630862000` is **missing**.

opendbc import facts that cost time (this fork is not stock-shaped): `/data/openpilot/opendbc` is a
symlink to `opendbc_repo/opendbc`; the FW table is `opendbc.car.fingerprints.FW_VERSIONS` (there is
no public `FINGERPRINTS`; `_FINGERPRINTS` is the unrelated message-pattern table); and there is no
aggregate `CAR` enum — `opendbc.car.values` exports `BRANDS`, so import `CAR` from
`opendbc.car.toyota.values`.

`card.py`'s SecOC key parse is hardened here (`try/except ValueError` around `bytes.fromhex`, so a
mistyped key is ignored rather than crashing all of driving). **The patch guard does not cover
`card.py`** — it only patches `sensord` and the UI — so this edit vanishes on a re-seed; verify with
`grep -A3 'secoc_key = self.params.get' /data/openpilot/selfdrive/car/card.py`.

## Recovery access

- **`fastboot boot` (ephemeral)** only ever works with the *original* TWRP image
  (header_version=0, no AVB footer). Repacking it with AVB/test-keys gets **rejected**. With AGNOS in
  **both** boot slots even the pristine image is refused (`Failed to load/authenticate boot image:
  Load Error`), so do not count on this route once the device runs AGNOS.
  ```sh
  fastboot boot 11-twrp/TWRP-3.7-alphaplus-touchfixed.img   # only while slots hold stock-ish images
  ```
- **Permanent TWRP** = flash it into a boot slot (`fastboot flash boot_a <twrp.img>`) — this *does* work
  when `fastboot boot` is refused. G8 has **no `recovery` partition** (only `laf_a/b`), so a
  recovery-as-boot swap is the only permanent option, and it costs that slot's Android boot.
  Current arrangement: **AGNOS in `boot_a` and `boot_b`**, no TWRP installed. Treat `boot_a` as a **switch** —
  both images are local and `fastboot flash boot_a <img>` takes ~1.5 s:
  AGNOS `06-sunnypilot/boot_a.img` sha256 `147a18e5…` (also staged on the phone at `/data/local/g8-stage/boot_a.img`)
  ↔ TWRP `11-twrp/TWRP-3.7-alphaplus-touchfixed.img` sha256 `40f0f7d0…`. Recovery from a bad boot slot is then:
  flash TWRP → `dd` AGNOS back with `conv=fsync` → read-back sha256 verify → power off → hold Power 20 s → on
  (~90 s total, no EDL, `/data` untouched so sunnypilot survives). TWRP mounts the AGNOS rootfs rw at
  `/system_root`, and `/dev/block/by-name/*` is fully populated there — so `dd` from a TWRP shell is the most
  reliable way to write any partition (no ABL cooperation needed).

### When a reboot wedges instead of rebooting

AGNOS's LG 4.14 kernel can hang in the restart path *after* systemd finished shutting down cleanly
(`reboot.target` reached, `Journal stopped` in the journal, no panic/OOM). The device then looks dead.

- **Do not hold the power button.** If adb still answers, bypass `device_shutdown()`/restart notifiers:
  `adb shell 'sync; echo b > /proc/sysrq-trigger'`
- **If you did force a power-cut and ABL then drops to the fastboot menu, that is not a broken boot
  chain.** The first boot attempt after a hard cut often fails back to fastboot; power fully off,
  wait, power on again (or boot any other image to force a real cycle) and retry. Same `boot_a.img`
  booted in 24 s after one such cycle. Verify partition/FS state before believing the boot chain broke:
  `misc` should be all zeros and `tune2fs -l` should report `state: clean`.
- Where to look for the truth: journald on the rootfs (`/var/log/journal/<machine-id>/*.journal`) —
  pull it off and read with `journalctl --file=`. `/data/g8-kmsg-wifi.log` is useless (it is `dmesg -w`,
  blanked by LG's printk format) and `/sys/fs/pstore` is empty whenever power was cut.
  Full write-up: `~/Projects/lg-g8-flowpilot/21-freeze/RESULT.md`.
- `fastboot reboot recovery` is *accepted* by ABL (OKAY) but still lands in fastboot — don't trust the OKAY.
- ABL fastboot (`18d1:d00d`) has **no** `--set-active`, no `set_active`, no `continue`, no `reboot edl`;
  `getvar current-slot` has been seen returning `b` *and* returning nothing (unreliable — do not script on it),
  and `getvar all` works. `getvar` calls can also hang: always wrap them in `timeout` and
  `pkill -9 -x fastboot` before retrying. TWRP fastbootd (`twrpfastboot=1` in boot_a cmdline) may
  support `--set-active` — **untested**, that's the open question for slot switching.

## Flashing infrastructure

- EDL driver: `tools/edl-venv/bin/edl`; firehose `02-unlock/firehose.elf` (sha256 `caca45707b5dad61c2e6bd6de27a377a28ac1197cc3c809401684485a0991947`).
- Name-based write: `edl --loader=02-unlock/firehose.elf --memory=ufs --lun=N w <name> INFILE`
  (`r` to read). `edl` resolves rawprogram/patch XML names **relative to the image dir** → run from inside
  that dir with bare filenames and `--loader` as an absolute path. `rs` takes **decimal** start/length.
- Flash XMLs kept in `01-stock-firmware/xml/` (`stock-a12-complete.xml`, `a12-flash-lun0.xml`,
  `a12-flash-lun4.xml`, `los-boot.xml`, `los-sys*.xml`, `a10-bringback.xml`, `xbl-fix.xml`, `multiimgoem.xml`,
  `edl_config.json`). Their `.s2`/`.los` symlink targets were deleted — geometry reference only, not directly flashable.
- **LUN map**: LUN 0 = OS + identity (`vendor_a/b`, `system_a/b`, `product_a/b`, `OP_a/b`, `userdata`,
  `metadata`, `mpt`, `ftm`, `persist`, `drm`, …). LUN 4 = bootchain (`boot`, `dtbo`, `vbmeta`, `aop`, `tz`,
  `hyp`, `modem`, `dsp`, `keymaster`, `cmnlib(64)`, `devcfg`, `qupfw`, `uefisecapp`, `imagefv`,
  `raw_resources`, `laf`, `multiimgoem`, `akmu`, `storsec`, `apdp`, `msadp`, `devinfo`, `dip`, `logfs`,
  `secdata`, `spunvm`, `toolsfv`, `limits`). **XBL lives on LUN 1/2** (`xbl_a` LUN1, `xbl_b` LUN2).
- **No dynamic partitions / no `super`** on G8 — legacy raw block devices only.
- Speeds: fastboot ≈51 MB/s vs EDL ≈34 MB/s. `OP`, `product_a/b` are write-protected in fastboot-unlocked
  state → EDL only, **or `dd` as root from TWRP**, which can write them.
- GPT: sector size **4096** (header at byte 4096); entry-array offset at byte 56, count at 64, entry size at 68.

## Rollback kit (all present locally)

| What | Where |
|---|---|
| Working A17 boot chain (`boot_b` sha `b2eb136e…`, `dtbo_b`, `vbmeta_b`) | `18-a17/working-backup/` |
| Donor A10 `boot_a/b` pair | `12-gpt/backup/donor_boot_{a,b}.img` |
| Original (pre-unlock) ABL + boot + vbmeta | `02-unlock/backup/` |
| **Donor bootchain subset, 42 partitions + manifest w/ sha256+LUN+sector** | `07-donor/bootchain/` |
| Genuine identity dumps (`sid_a/b` sha1 `e8e8f3db`, `persist`, `modemst1/2`, `secdata`, `devinfo`, …) | `15-identity/` |
| Pristine `totc.cfg` (SPR_US) originals | `17-op/totc.cfg.{a,b}.SPR_US.orig` |
| TWRP image | `~/Downloads/TWRP-3.7-alphaplus-touchfixed.img` |
| Firehose + unlock procedure | `02-unlock/` (`UNLOCK-GUIDE.md`) |
| sunnypilot/AGNOS rootfs + boot images | `06-sunnypilot/` (`system_a.img`, `boot_{a,b}.img`) |

## Donor backup — what we deleted and how to re-get it

The 8.19 GB `07-donor/lg-g8-boost-qfil-backup.zip` is **deleted** (it never produced a booting stock
Android — see below). The bootchain firmware subset was salvaged first into `07-donor/bootchain/`
(42 images, 758 MB, `manifest.json` has sha256 + LUN + start sector for each).

Deliberately **not** salvaged: donor `persist` (device-specific calibration), donor
`sid_a/sid_b/carrier/els` (donor identity), donor `OP` (SPR_US), and donor `system/vendor/product`.
If any of that is ever needed, re-download from the AFH fid above and extract with the map in
`09-a12-fresh/donor-flash-map.json` (name → `COMPORT_6/ReadData_ufs_Lun<L>_0x<start>_Len<sectors>_DT_*.bin`,
size = `Len × 4096`).

Still on disk from the donor set: `09-a10-restore/chain/` (18 images: `cmnlib(64)`, `hyp`, `dsp`,
`uefisecapp`, `drm`, `els`, `xbl`, `tz`) and loose dumps in `07-donor/COMPORT_6/`
(`abl_a`, `aop_a`, `tz_a`, `vbmeta_a`, `xbl_a`, `xbl_config_a`, `boot_a`, `multiimgoem`, `raw_resources_a`).
**Not** available locally any more: `modem`, `laf`, `devcfg`, `keymaster`, `qupfw`, `imagefv`, `storsec`,
`akmu` at donor-original size — except via `07-donor/bootchain/`, which does contain all of them (modem 220 MB ×2,
laf 48 MB ×2, devcfg, keymaster, qupfw, imagefv, storsec, akmu).

## Backup repositories

- **`avarakin/lg-g8-flowpilot`** (private) — ours. Docs + scripts only: `RUNBOOK` / `REBUILD` /
  `PITFALLS` / `NEXT-SIENNA` / `unlock`, plus `tools/`, the usb-host node keeper, camera capture and
  analysis scripts, the persistence layer (scripts + systemd drop-ins) and the ssh helper. No images,
  photos, binaries or LFS. Working copy: `24-github/lg-g8-flowpilot/`; push over HTTPS with `gh auth setup-git`
  (this machine has no GitHub SSH key registered).
- **`avarakin/sunnypilot-G8`** (private fork of jefranc15, full ~99 MB copy incl. all his branches) —
  a **read-only mirror: we push nothing into it.** GitHub temporarily disabled git transport on it
  ("Your repository is disabled", API still fine); it works again and its `staging-tici` is `dc0a31ce6…`.
  GitHub forks do **not** carry LFS storage, so cloning it still needs his LFS endpoint.
- Provenance of his code: **branch `staging-tici`, pinned to `dc0a31ce6740e3ec980edd2ff9ec814f41ac910c`**
  (see the seed recipe above); submodule SHAs are recorded in `24-github/lg-g8-flowpilot/UPSTREAM`.

## Deployment backup on Google Drive (2026-12-02) — `gdrive:lg-g8-flowpilot-backup`

Purpose: reproduce **this exact machine on another working LM-G820 with no downloads, no seed, no
build step** — flash the boot chain, `mkfs.ext4` userdata, write `system_a`, expand `app-state.tar.zst`.
Staged by `tools/stage-backup.sh` into `25-backup/` (5.4 GB, zstd-15), manifest by
`tools/make-manifest.sh`. Layout: `MANIFEST.txt`, `deploy.md`, `rebuild-kit/` (16 `.zst` + `SHA256SUMS`,
verify with `cd rebuild-kit && sha256sum -c SHA256SUMS`). Uploaded with rclone; the `gdrive:` remote uses
rclone's **shared client_id, which Google is retiring during 2026** — make a personal client_id if auth
starts failing (the stored data is unaffected).

**Slot `_b` donor record — it was undocumented for a whole session, so it is written down here.**

| partition | live sha256 (all verified byte-identical both ways) | role for AGNOS |
|---|---|---|
| `system_b` | `ab7e3741796765a3e34b029bddabb26539942ba838bb6bcdb67f5d99c8e02f30` | **required** — APEX `linker64` + VNDK (91 libs); 6 mounts incl. the wifi-chroot binds |
| `vendor_b` | `1f37341abde1586a97defd124ae7fbefe24007d58c48f6bd60cfacc5623d526f` | **required** — donor daemons *and* `/vendor/firmware/ipa_fws.elf`; without it, IPA PIL failure → kernel BUG → 90 s boot loop |
| `product_b` | `7454d0eb24531e4a84b4360b099ad1eeaf05dff046789f4a1eb34834c6dbb552` | **not a dependency** — `mount_part_ro()` returns 0 when a partition is missing and only WARNs on mount failure; sole consumer is the wifi chroot bind |
| `modem_b` | `ca773a79fd20814f1bf9f1855a17033507f537298d59464ad530f02b72fe767e` | **required** — mounted twice (`/opt/lg-android/modem`, `/vendor/firmware_mnt`), 469 PIL chunks (adsp/cdsp/aop/modem) |
| `dsp_b` | not dumped | **not a dependency** — 0 mounts, 0 references in `/usr/comma/g8-*` or `g8-*` units |

- `system_b`/`vendor_b`/`product_b` **were flashed by us** from `05-a12-stock/slices/{system,vendor,product}_a`
  (build `G820UM40b_00_OPEN_CA_OP_1129`, Canada OPEN). They ship in the kit as a **set** — the daemons in
  `vendor_b` link against the VNDK in `system_b`, so mixing builds is an ABI risk.
- `modem_b` and `dsp_b` were **never written by us**: factory/stock content. `modem_b/verinfo` reads
  `apps: LA.UM.8.1.r1-09400-sm8150.0-1`, `ADSP.HT.5.0-00681` → **A10-era**. So the verified machine is
  *A12 vendor on A10 DSP firmware*; a target sitting on stock A12 has A12-era modem images, an untested
  combo — hence `modem_b.zst` in the kit.
- Hypothesis, now **settled (2026-12-04)**: `vndservicemanager` references `BpBinder::handle()`, renamed
  `binderHandle()` in Android 12, so it cannot link the `vndk.current` libbinder of an A12 donor — but no
  A10 donor is needed: the donor already ships the older **vndk v30** `libbinder.so` exporting the old
  symbol, and prepending `/system/system_ext/apex/com.android.vndk.v30/lib64` to VSM's `LD_LIBRARY_PATH`
  makes WiFi come up. See "WiFi: it works".

Deliberately **not** in the kit, with reasons in `MANIFEST.txt`: device identity (`persist`, `modemst*`,
`spunvm`, `sid_*`, `OP_*` …) — those belong to the phone that made them and would break another unit's
radio; the signed chain (`xbl*`, `tz*`, `hyp*`, `keymaster*`, `devcfg*`, `qupfw*`, `abl*`) — anti-rollback,
keep the target's own; pristine `system_a` (superseded by the live rootfs); and the 19 GB KDZ/DZ, whose
full re-acquisition provenance (AFH fid, MD5s, header offset, `dz-slice-extract.py`) is recorded in the
MANIFEST REACQUISITION block because that download route cost the most to find.

## Landmines (each learned the expensive way)

- **`09-a12-fresh/donor-flash-map.json` contains `sid_a`, `sid_b`, `carrier`, `els`.**
  Never run that map naively — it would overwrite the phone's genuine provisioned `sid` with the donor's and
  can destroy modem identity. Always skip-list those four. Genuine `sid` = `15-identity/sid_a.bin`; donor's =
  `09-a10-restore/chain/sid_a.img`. (`modemst1/2` were never in the map, so IMEI/calibration survived.)
- **Never `e userdata` / full erase**: the 108 GB UNMAP wedges firehose ("USB Overflow", "Mode detected: error").
  Invalidate the FS instead: bounded zero-write (e.g. 64 MB) or `mke2fs`.
- **EDL needs a direct motherboard USB port.** A VIA USB 2.0 hub (`2109:2822`) causes an indefinite
  `HELLO_RESP` loop in Sahara.
- **`rmmod qcserial` is not enough** — it auto-reloads via modalias. Use
  `/etc/modprobe.d/blacklist-qcserial.conf` with `blacklist qcserial` + `install qcserial /bin/false`.
- **A USB hub / aborted large read can permanently wedge an EDL session** → full power cycle (hold Power
  20–30 s unplugged). Guard large reads with `ulimit -f` via `preexec_fn`.
- **ABL cannot be flashed while unlocked** (`Cannot flash this partition in unlocked state`).
- Every EDL round-trip needs a **manual** EDL entry: hold Vol− + Power, then tap Vol+ at Download Mode
  (`1004:633a` → `05c6:9008`).
- Host isn't in `dialout` → `sudo` for `/dev/ttyACM0`; `sudo` password piped carefully, `faillock --user alex --reset` after 3 failures.
- `pkill` self-kill hazard: bracket patterns (`'opi[d].py'`, `'edl[-]venv'`); zombie fastboot holds the USB
  interface → `pkill -9 -x fastboot`.
- Stock A10/A12 **cannot** boot on this phone as configured: stock first-stage `init`
  (`system/core/init/laop_util.cpp:375`, function entry `0xa14d8` in `system/bin/init`) compares
  `ro.boot.vendor.lge.opid` against the first line of `<OP>/totc.cfg` and logs `OPID Mismatched!`
  — a **warning**, but a caller treats it as fatal. AGNOS/sunnypilot/LineageOS ship their own init and
  never run the check, so **OPID is irrelevant for non-stock Android**. Two code bypasses exist: empty
  `ro.boot.vendor.lge.opid`, or `ro.boot.veritymode=disabled`.
- `OP_a/b` are modified on-device (header @0x1A and `totc.cfg` both patched `SPR_US`→`ATT_US`) → **OP
  dm-verity is broken** against donor vbmeta. Irrelevant under A17 (its vbmeta has Flags=3), fatal for any
  stock-boot attempt unless pristine OP is restored.
- `avbtool`: algorithm names are UPPERCASE (`SHA256_RSA2048`); `add_hash_footer` has no `--description`
  and needs `partition_size ≥ image + 262144`; hash is `SHA256(salt || data)`.
- TWRP bootimg here uses **pagesize 4096** (not 2048).
- LG stock kernel labels its ADB USB interface protocol `03`, not `01`.
- **Never conclude "the kernel blocks it" from a probe failure** on this device — twice in a row the fault was
  my own probe (a non-zero-padded device path, then a space-list membership test that missed its first element).
  Prove the kernel side with a raw `os.open()` + URB round-trip before believing any userspace-level verdict.
- **Never `reset(enter_bootloader=True)` on an external panda** — it jumps to the ST system bootloader, which
  never enumerates USB without BOOT0, so the device vanishes until a power cycle. `enter_bootstub=True` is the
  safe door and it keeps USB alive.
- Disk before this cleanup was 94% full — chunked extraction only; A17 flash streams from `/data`, so host
  disk isn't a constraint for the flash itself.
- **AGNOS `system_a` ships 100% full (0 bytes free)** — 2.8 GB `/usr` + 370 MB journald. Any write to `/`
  (systemd drop-in, `.pyc`, calibration file) fails `No space left on device` and `cat >` leaves a **0-byte
  file**. `journalctl --vacuum-size=32M` freed 360 MB; cap it in `/etc/systemd/journald.conf.d/90-cap.conf`
  (`SystemMaxUse=32M`). Check `df /` before writing anything to the rootfs.
- **systemd strips quotes inside `ExecStart`/`ExecStartPost`** — `sed -i "s/a/\"b\"/"` parses to
  `s/a/b/` with the path glued into the expression. Put logic in a script under `/data/g8-persistent/` and
  call `ExecStartPost=/bin/bash /path/script.sh`; confirm with `systemctl show <unit> -p ExecStartPost`.
- **`setproctitle` makes `/proc/<pid>/environ` read back empty** for openpilot's renamed processes
  (`selfdrive.ui.ui`, …). Inspect the **manager** pid instead; enumerate workers with
  `ps -u comma -o args` (`pgrep -f /data/openpilot` finds nothing).
- **`dmesg` is broken on this kernel** (LG custom printk header → ~3200 blank lines). Use `cat /dev/kmsg`,
  stopping `g8-kmsg-capture.service` first — it holds `/dev/kmsg` exclusively.
- **`fastboot` calls with no `timeout` wedge the session** — a hung `getvar` leaves a zombie holding the
  USB interface. `timeout 15 fastboot …` + `pkill -9 -x fastboot` between attempts, and never poll USB
  identity in the same command as a `fastboot`/`adb` call you can't bound.
- **Shutdown on AGNOS is dirty but completes**: `/data`, `/opt/lg-android/*` and `/tmp/g8-wifi-android/*`
  bind mounts fail to unmount (busy — the `g8-lg-vsm`/`pm`/`cnss` wrappers keep re-establishing them) and
  `g8-rescue-console.service` is SIGKILLed after its stop timeout. Harmless, but it is the likely trigger
  for the kernel restart hang above.
- **Clock is ~126 days behind** (`g8-time-sync.service` fails: its script exists nowhere in repo or image).
  Symptom: `tar: time stamp … is in the future`, `account comma has password changed in future`, scons
  treating targets as stale. Fix ad hoc: `adb shell "date -u -s @$(date +%s)"`.
- `/data/openpilot/openpilot/…` doubled paths are **normal** (symlink farm); `BASEDIR` still resolves to
  `/data/openpilot` via `os.path.realpath` in `common/basedir.py`.

## Open questions / next steps

* ~~Cameras~~ **DONE** — both sensors stream real images (see "Camera bring-up test"). Remaining camera work
  is tuning (IMX363 AWB/CCM) and confirming frame orientation/mirroring matches the model's expectation.
- **Slot switching** (FlowPilot on `_a`, A17 on `_b`): untested. Try TWRP fastbootd
  `fastboot --set-active=a` first; fallback is writing the AOSP `bootloader_message`
  (`struct { char command[32]; char status[32]; … }`) into `misc`. ABL itself rejects `set_active`.
- **SIM test under A17** — the real identity proof, since `sid`/`persist`/`modemst1/2` were never touched.
- **FlowPilot route** (`github.com/jefranc15/sunnypilot-G8`): **DONE** — AGNOS 18.2 + sunnypilot 2026.002.002
  built and running, camera + display + models all live. (The old 90 s loop was `ipa_fws` PIL failure →
  kernel BUG → watchdog; the pristine image does not need any units masked. Camera hack = his `msgq_repo` ION
  buffers + `libg8_ion_compat.so` preload, already in the tree.)
- **Panda / CAN hardware for the 2024 Sienna** — **DONE**: panda enumerated, auto-flashed and driven from the
  phone (see "Panda over USB"). This fork supports `TOYOTA_SIENNA_4TH_GEN`, but the 2021-26 US Sienna needs a
  The **SecOC key is extracted and installed** (2026-12-03 — see "Sienna SecOC key"). All US Siennas work
  (VIN position 1 = `5`); only China-built (`L`) fail. EPS `8965B4514000` is the only US EPS. Remaining
  gate for a first drive: run `g8-fw-probe.sh` at the car, then patch `toyota/fingerprints.py` from what
  the car actually reports (guessing is fatal — matching ANDs every ECU that answers).
- Author the missing **`g8-time-sync.sh`**, or leave that unit failed.
- FlowPilot install write-up + XDA reply (thread #4810598).
