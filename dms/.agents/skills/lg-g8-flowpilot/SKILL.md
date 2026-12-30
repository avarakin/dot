---
name: lg-g8-flowpilot
description: Operate the LG G8 ThinQ (LM-G820TM, codename alphaplus/alphalm, Snapdragon 855) running the sunnypilot/openpilot Ubuntu Touch port (flowpilot_os), and bring a blank G8 up to that state. The AGNOS route is sunset — legacy reference in references/LEGACY-AGNOS.md. Use when asked about this phone — UT system layout, partitions, ssh access, g8-chooser boot menu, operating the device (clock, WiFi, cameras, panda/CAN, models, locationd), drive-log forensics, deploying from the image kit, or building a device from scratch (bootloader unlock, UT flash, vendor donor, seeding sunnypilot, deviceType fix, boot clock, tinygrad model artifacts, SecOC key).
---

# LG G8 ThinQ (alphaplus) — flowpilot on Ubuntu Touch

This file is the whole system picture: **§1** what the machine is, **§2** how to operate it,
**§3** the fix inventory (G8_* markers → doc sections), **§4** hard rules, **§5**
artifacts/repos, **§6** current state & open items, **§7** reference index.

Target build: sunnypilot on **Ubuntu Touch** (Halium 13, Ubuntu 24.04 rootfs), tree at
`/userdata/openpilot` branch `lg_g8_port`, OS glue versioned in the `flowpilot_os` branch,
driving a **2024 Toyota Sienna** with its SecOC key extracted and installed.
The old AGNOS route (AT&T LM-G820UM1) is **sunset** — `references/LEGACY-AGNOS.md`.

Deep history lives in `references/COMMA_PORT.md` (§1–§60 + addenda, ~4 500 lines) — this skill
points into it instead of duplicating it.

---

## 1. What the system is

### 1.1 Device

| | |
|---|---|
| model | `LM-G820TM` (T-Mobile), vendor device `alphaplus`, SoC board `msmnile` (SM8150 / Snapdragon 855) |
| serial | `LMG820TM3955c4e0` |
| hostname | `lg8tm` |
| OS | Ubuntu Touch (Halium 13), rootfs **Ubuntu 24.04.5 LTS (noble)** on `system_a` |
| kernel | `4.14.355-openela-perf+` (openela community build — not LG stock) |
| storage | UFS, GPT sector size **4096**, **no dynamic partitions / no `super`** |
| panel | 1440×3120 (portrait panel; UI scaling history in COMMA_PORT §8) |
| RTC | `qcom,qpnp-rtc` probed but **every ioctl `ENOTTY`** → no RTC API; the clock is owned by the epoch-mark scheme (§2.4, COMMA_PORT §22) |

USB IDs (family-wide; `lsusb` is not installed — read `/sys/bus/usb/devices/*/idVendor`,
**no `0x` prefix** on this kernel): EDL `05c6:9008` · LG Download Mode `1004:633a`
(tap Vol+ → real EDL) · ABL fastboot `18d1:d00d` · TWRP fastboot `18d1:4ee0` ·
panda app `3801:ddcc`, bootstub `…:ddee`, DFU `…:df11`.

`dmesg` is USELESS on this kernel (LG printk timestamp rewrite) — read kernel logs with
`sudo timeout 8 cat /dev/kmsg`.

### 1.2 Software layout

| path | what |
|---|---|
| `/` (`system_a`) | UT rootfs, 3.6 GB, **~96 % full** — check `df /` before any write |
| `/userdata/openpilot` | sunnypilot tree, branch **`lg_g8_port`** (base = master pin `3c60e59e06` = v2026.003.000; tip `186dcddf45` on 2026-12-29, ~8 dirty files). In-tree G8 fixes live here (COMMA_PORT §51) |
| `/userdata/g8-work` | runtime: `venv/` (Python 3.12.13, capnp 2.1.0), `imu/g8_ssc.py` (SSC IMU bridge), `pandad-shim/`, `battlog/`, `dotcomma/media/0/realdata/` (rlogs), `sunny-boot.log`, `last-session` |
| `/userdata/data` | comma data dir |
| `/userdata/user-data/phablet` | UT UI account snapshot |

Host-side glue working copy: `~/Projects/lg-g8-ubuntu/lg-g8-alphaplus/flowpilot_os`
(branch `flowpilot_os`, tip `32500f3`, clean on 2026-12-29) — OS-side scripts, systemd units,
`docs/` (COMMA_PORT.md et al.), `patches/` (diffs of in-tree changes).

Launch chain: **g8-chooser** boot menu (§1.3) → `g8-sunny.service` → `manager.py` → openpilot
processes. Supporting units: `g8-drm-broker` (root — the only root-running piece after de-root
§58), `g8-audio-up`, `g8-battlog`, `g8-clock-restore` / `g8-clock-save.timer`, `g8-usb-host`,
`g8-return-to-dm.path`/`.service`, `g8-wifi-watchdog.timer`, `g8-logind-bind`.

### 1.3 Boot flow (g8-chooser)

Since 2026-12-19 (COMMA_PORT §57) the phone boots to a panel boot menu —
**Ubuntu Touch / sunnypilot / Shutdown / Reboot** — 5 s timeout, previous selection remembered
in `/userdata/g8-work/last-session`. The UT session's Power Off button returns to the menu
(`g8-return-to-dm.path`). The 2026-12-25 session (§59, second one bearing that number)
integrated the nova LXC astro session into the chooser and proved cold-boot.

### 1.4 Access

| | |
|---|---|
| ssh | `ssh comma@192.168.1.249` — IP is DHCP from the `OpenWrt_bgn` router; if it moved, find it via router leases or `nmcli -t device status`. sudo password `1234` |
| sudo pattern | `echo 1234 \| sudo -S -p '' bash -c "..."` |
| quoting | for anything non-trivial, send a base64-encoded script: `base64 -w0 script.sh \| ssh … 'base64 -d \| bash'` |
| users | `comma` (uid 1002, groups sudo/adm/dialout/plugdev) runs the stack (de-root §58); `phablet` (uid 32011) is the UT-image default account for the Lomiri UI |
| logs | journald; `/userdata/g8-work/sunny-boot.log` (**tail-only — unbounded, 273 MB+ on 2026-12-29**); `/userdata/g8-work/battlog/battery.csv` |
| processes | `ps -u comma -o args`; the manager pid is the anchor (children are setproctitle-renamed, `pgrep -f <path>` finds nothing) |

### 1.5 Cameras

ROAD = IMX363 (rear lens), DRIVER = IMX520 (front lens) — native port with stall watchdog and
cabin camera enabled (COMMA_PORT §14, §24). Sensor quirks, intrinsics and colour notes are in
those sections.

### 1.6 Models / tinygrad

`modeld.py` runs tinygrad JIT-compiled per GPU+kernel+resolution (compile env
`DEV=QCOM IMAGE=1 FLOAT16=1 NOLOCALS=1 JIT_BATCH_SIZE=0 OPENPILOT_HACKS=1`). Compiled pkls are
device artifacts, **not downloadable**. The chunk-manifest hijack hazard (models_manager /
boot-scons re-chunking destroying a hand-built pkl → calibration pinned at 0 %) is documented in
LEGACY-AGNOS.md §1.7 and COMMA_PORT §34 — the defences apply family-wide.

### 1.7 Panda / CAN

No built-in panda — an **external USB panda** (fork VID `3801`, serial
`15001a000c51303436323838`). The tree's pandad binary is SPI-only upstream, so an out-of-tree
C++ pandad with a libusb handle is used (COMMA_PORT §33); stuck-handle reconnect loop fixed in
§37; UT-vs-AGNOS USB hosting comparison §56; 1-hour idle stability §46.

### 1.8 Car: 2024 Toyota Sienna

`TOYOTA_SIENNA_4TH_GEN`, US 5-VIN; only US EPS `8965B4514000` (≥4.11.00 → LTA). SecOC key
extracted from EPS DataFlash `0xff206e14` and installed (COMMA_PORT §21). Manual fingerprint
overrides FW fingerprinting. `DisablePowerDown=1` (§45) — the phone stays powered after IG-off.

---

## 2. Operating the device

### 2.1 Get in / status one-liners

```sh
ssh comma@192.168.1.249                        # or the current DHCP IP
systemctl status g8-sunny.service              # stack health
nmcli -t device status                         # wlan0 → OpenWrt_bgn
df -h / /userdata                              # rootfs is ~96 % — watch it
ps -u comma -o pid,args | head -30             # process tree
```

### 2.2 Restarting the stack

```sh
ssh comma@192.168.1.249 "echo 1234 | sudo -S -p '' systemctl restart g8-sunny.service"
```

Never `disable`/`mask` g8-* or UT system units (hard rule 6). A reboot restores normal
behaviour.

### 2.3 Drive-log forensics

- rlogs: `/userdata/g8-work/dotcomma/media/0/realdata/<route>--<segment>` (capnp).
- Parse with the device venv: `/userdata/g8-work/venv/bin/python3` (capnp 2.1.0). Every
  invocation prints a harmless `[g8-shim] pandad shim INACTIVE` line — ignore it.
- Gotchas: `carState` has **no `.valid`** field; locationd patch markers arrive as `logMessage`
  records (e.g. `G8_YAW_AVG_V1 init samples=7 cap=limit+1` — proof the patched build ran);
  `deviceMotion.inputsOK` plus absence of `Observation gyroscope ignored due to failed sanity
  check` are the in-flight proof for the yaw-rate fix (§60).
- `sunny-boot.log`: **tail-only** (`tail -n 200`) — unbounded growth.
- IMU clock health: the `g8_ssc` status file under `/userdata/g8-work/` (windowed-fit state,
  stamp drift vs budget).
- Battery/thermal: `/userdata/g8-work/battlog/battery.csv`.
- The Dec-29 locationd analysis scripts (`/tmp/opencode/loc_*.py`: capnp parse, mount check,
  turn-vs-spike decomposition) are the reusable starting point; they live in scratch and may be
  gone — recreate from COMMA_PORT §60's description.

### 2.4 Clock

No usable RTC (§1.1). The epoch-mark scheme (COMMA_PORT §22) + `g8-clock-restore` /
`g8-clock-save.timer` own the clock; a cold boot lands in 1970–2021 until NTP heals it (±3 s
given internet). **Clock-jump warning**: a large jump — especially backwards — poisons IMU
stamps; that caused the §47 locationd incident. Don't judge timing behaviour right after boot
until the clock has settled.

### 2.5 WiFi

`wlan0` → `OpenWrt_bgn` (WPA2; the PSK lives in the persistent NM keyfile — **never record it**).
Root cause + fix history in COMMA_PORT §19 (missing Qualcomm modem support stack, NOT a kernel
gap; `/dev/wlan` wants the 3-byte `ON\n` form). `g8-wifi-watchdog.timer` watches the link.

### 2.6 Panda in the car

For USB reconnect trouble: toggle the **role node** only. **Never `dwc3` unbind/rebind** — that
panicked the kernel. LED codes: slow blue blink = app idle · brief green then off = normal init
· steady green = controls allowed · fast green blink = bootstub flasher · solid green = ST system
bootloader (never reachable over USB).

### 2.7 Audio / DMS / encoderd

Real speaker audio = TFA9872 via `g8-audio-up.service` (§29; the dummy backend §20 is an opt-in
fallback). DMS runs out-of-tree on the GPU (§35); its shim crash-loop fix is §48; unified
on/off switch §50. `encoderd` is disabled — ~1.5 cores reclaimed (§36).

### 2.8 Power / thermal

`DisablePowerDown=1` (§45); thermal findings §49; stray power-key-press guard (§54); service
hygiene masks (§55). Measured numbers: `references/POWER-BASELINE.md`.

### 2.9 Bench (no car)

Camera/sensor bench probes and the sim verification route are documented in LEGACY-AGNOS.md
§2.6–2.7 and COMMA_PORT §18 (simJ/simM). Manager-spawned processes are onroad-only; offroad you
get warmup daemons + pandad only.

---

## 3. Fix inventory — G8_* markers → where they live

| marker / fix | what | COMMA_PORT § / artifact |
|---|---|---|
| `G8_YAW_AVG_V1` + `G8_INVALID_CAP_V1` | locationdTemporaryError storms: 7-sample gyro-yaw running mean for the gyro↔camodo cross-check (notches ~18 Hz mount vibration) + invalid-counter cap bounding recovery to ~29 s. Deployed 2026-12-29, replay-validated, field verification pending | §60; `patches/locationd-yawrate.diff` |
| `G8_MSGQ_PUBINIT_V1` | msgq publisher restart no longer orphans subscribers (superseded `G8_MSGQ_RESYNC_V1` of 2026-12-23) | msgq addenda; `patches/msgq-pubinit.diff` |
| IMU clock discipline | windowed linear fit replaces the frozen running-minimum offset (§42); stale-clock-fit stamp poisoning fixed (§47); starvation re-warm/refit in `g8_ssc.py` | §42, §47; `/userdata/g8-work/imu/g8_ssc.py` |
| GPS | AGNOS QMI-LOC recipe ported — modem is QRTR node **0**, libqmi 5.10 QRTR copy, 1 Hz STANDALONE fixes | §27 |
| Panda | out-of-tree C++ pandad with libusb handle (§33); stuck-handle reconnect fix (§37); USB hosting UT↔AGNOS (§56); 1 h idle clean (§46) | §33, §37, §46, §56 |
| Audio | TFA9872 bring-up + sounddevice, user-confirmed audible | §29 |
| DMS | GPU DMS out-of-tree (§35); shim crash-loop fix (§48); unified switch + engage-safe stub (§50) | §35, §48, §50 |
| Display | backlight saga (§6); touch input (§7); UI scaling full-panel (§8); road-view fps DMA staging (§16); screen-blank parity (§31) | §6–§8, §16, §31 |
| WiFi | modem support stack, not kernel gap | §19 |
| System shape | de-root — stack runs as `comma`, root keeps only the DRM broker (§58); g8-chooser boot menu + Power-Off→return-to-DM (§57); astro/nova LXC integration + cold-boot proof (§59, 2026-12-25); USB host mode + sunny autostart (§28) | §28, §57–§59 |
| Power | DisablePowerDown (§45); thermal profile + hot-spin fix (§30, §49); stray-press guard (§54); hygiene masks (§55); battery flight recorder (§32) | §30, §32, §45, §49, §54, §55 |
| Repo policy | in-tree fixes on `lg_g8_port` (§51); OS glue versioned as `flowpilot_os` (§52) | §51, §52 |

Convention: every in-tree change is a separate commit on `lg_g8_port`, saved as a diff under
`flowpilot_os/patches/`, and documented in COMMA_PORT.md with date + verification data.

---

## 4. Hard rules

1. **"Power on first, plug second."** Plugging a powered-off G8 into a docked host → the ABL
   shows the fastboot menu and nothing else (input-selection rule, not corruption). Exit:
   unplug, long-press Power.
2. **Never EDL-erase / `e userdata`.** The 108 GB UNMAP wedges firehose ("USB Overflow").
   Invalidate the FS with a bounded zero-write or `mke2fs`.
3. **EDL needs a direct motherboard USB port.** A VIA hub causes an indefinite Sahara
   `HELLO_RESP` loop; guard large reads with `ulimit -f`.
4. **Never flash another phone's `abl`**, and never touch `xbl/tz/hyp/keymaster/devcfg/qupfw`
   or identity partitions (`sid_*`, `persist`, `modemst*`, `secdata`, `devinfo`, …).
5. **Panda: role-node toggle only. Never `dwc3` unbind/rebind** — that panicked the kernel.
6. **Never disable/delete AGNOS or UT systemd units.** A reboot restores normal behaviour.
7. **Tree policy**: in-tree fixes → `lg_g8_port` branch + a diff in `flowpilot_os/patches/`;
   OS glue → `flowpilot_os`. Nothing is edited without being recorded (COMMA_PORT §1).
8. **Secrets never on disk / in argv / in the repo** (WiFi PSK, `SIENNA_SECOC_KEY`):
   stdin-pipe discipline only.
9. **Never update the tree** — pinned sunnypilot; an upstream update would clobber the port.
10. **Cold-boot clock is wrong until healed** — don't script on timing right after boot.

---

## 5. Artifacts & repos

| repo / path | role |
|---|---|
| `~/Projects/lg-g8-ubuntu/lg-g8-alphaplus/flowpilot_os` (branch `flowpilot_os`) | OS glue working copy: `docs/`, `patches/`, `imu/`, `systemd/`, `runtime/`, `models/`, … Remotes: `origin` = gitlab.com/linkz-group/lg-g8-alphaplus (writable); `github` = linkz1201/device-lge-alphaplus (**push 403 — read-only mirror**) |
| device `/userdata/openpilot` (branch `lg_g8_port`) | sunnypilot tree; push home `avarakin/sunnypilot-G8-tracking` via repo-scoped deploy key (COMMA_PORT §51) |
| `~/dot` (branch `main`, remote github.com/avarakin/dot) | dotfiles repo — this skill lives at `dms/.agents/skills/lg-g8-flowpilot/` |
| `assets/boot_a_AGNOS-R2.img` | **legacy AT&T phone rescue only** — the AGNOS boot image; the UT phone does not use it. Gitignored (exists on ws only — a dot-repo clone will not have it) |

Device paths: `/userdata/openpilot` (tree), `/userdata/g8-work` (runtime/venv/rlogs/battlog),
`/userdata/data` (comma data). AGNOS artifacts (image kit, partition hashes, patch guard,
flash recipes) → LEGACY-AGNOS.md §6.

---

## 6. Current state & open items (2026-12-29)

- **locationd storm fix deployed** (`G8_YAW_AVG_V1` + `G8_INVALID_CAP_V1`, §60) — replay-validated
  across all Dec-29 rlogs (8 routes / 173 segments, 0 cross-check rejects at N=7); **field
  verification on the next drive pending** (look for the `G8_YAW_AVG_V1 init` logMessage).
- Open follow-ups: **P4** `g8_ssc` startup stamp warm-up (boot TIMING_INVALID rejects);
  **P5** tinygrad `rotStd` overconfidence vs the upstream model; **mount damping** (soft pad /
  stiffer clamp) to reduce the ~18 Hz idle excitation itself.
- **Dec-27/29 sudden-downs unexplained** (journald dies early, no ramoops).
- `sunny-boot.log` unbounded (273 MB+) — needs rotation/trimming.
- `system_a` rootfs **~96 % full** — check `df /` before writing.
- Tree had ~8 dirty files on 2026-12-29 — commit or stash before any tree operation.
- The AGNOS phone (LM-G820UM1) is the **sunset control device**; its ssh was timing out as of
  2026-12-29.

---

## 7. Reference index

Everything under `references/` (see `references/README.md` for provenance + refresh):

| file | what it is | read when |
|---|---|---|
| `COMMA_PORT.md` | the full work log, §1–§60 + msgq addenda (~4 500 lines, as of 2026-12-29) | any deep dive — quick map below |
| `POWER-BASELINE.md` | power/thermal measurements | power/thermal questions |
| `HANDOFF-820tm-UT.md` | bring-up handoff for the UT phone | rebuilding / flashing from scratch |
| `PORT-NOTES-820tm.md` | UT port status notes | quick orientation |
| `LEGACY-AGNOS.md` | the original AGNOS skill (sunset route, AT&T phone) | AGNOS device, image kit, partition hashes, flash/EDL recipes, camera bench |

COMMA_PORT.md quick map: §1–§13 bring-up (ground rules, display/backlight/touch/scaling,
diagnostics, first verified results) · §14–§18 cameras, GPU spike, road fps, CPU audit, PMV2 ·
§19–§27 connectivity (WiFi, SecOC, clock, battery widget, IMU, GPS) · §28–§37 system (USB host,
audio, thermals, screen blank, battery recorder, panda, modeld, DMS, encoderd) · §38–§46 GPU UI
phases, branching strategy, IMU clock drift, calibration, panda stability, powerdown ·
§47–§50 incidents & fixes (IMU stamp poisoning, post-fix drive, thermal, DMS switch) ·
§51–§56 repo/branch policy, chill mode, power-key guard, USB hosting · §57–§60 chooser,
de-root, post-de-root + astro, locationd storms.
**Note**: two different sections both carry the number §59 (2026-12-19 post-de-root
verification; 2026-12-25 astro mode) — navigate by date.