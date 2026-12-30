> **LEGACY / SUNSET — AGNOS route.** This is the original `lg-g8-flowpilot` skill content
> (moved 2026-12-29 when the skill was rewritten UT-first). It documents the **AGNOS 18.2
> G8-R2** build on the AT&T **LM-G820UM1** phone — a sunset configuration kept for reference
> and for rescuing/controlling the legacy AGNOS device. The **primary, current** system is the
> Ubuntu Touch port on the T-Mobile **LM-G820TM** — see `../SKILL.md`.
>
> Device-specific facts that still apply to the UT phone (SM8150 hardware family, USB IDs,
> EDL/flashing surface, panda details, partition hazards) are carried into the new skill;
> everything AGNOS-specific (rootfs layout, donor-slot mounts, `/data/g8-persistent` patch
> guard, AGNOS access quirks) lives only here.


# LG G8 ThinQ (alphaplus) — FlowPilot device

This file is the whole system picture: **§1** what the machine is, **§2** how to operate it,
**§3** deploy from images, **§4** build from a blank phone (every fix applied), **§5** hard rules,
**§6** artifacts/registries, **§7** not working yet.

Target build: sunnypilot 2026.002.002 (jfrank `staging-tici` @ tag `AGNOS-18.2-G8-R2`) on AGNOS 18.2
**G8-R2**, driving a **2024 Toyota Sienna**
with its SecOC key extracted and installed.

---

## 1. What the system is

### 1.1 Device

| | |
|---|---|
| model | `LM-G820UM1` (AT&T), vendor device `alphalm`, SoC board `msmnile` (SM8150) |
| serial | `LMG820UM399f2197` |
| kernel | **R2**: `4.14.299-Perf` (#4 SMP PREEMPT, built 2022-12-04, clang/LLD 14) = **community/LineageOS-ecosystem CAF build, NOT LG stock** (provenanced 2026-12-05: `nobody@android-build`, 4.14.299 merged into LOS 4.14 trees 2022-11-17, config ≡ `sm8150-perf_defconfig`; LG stock A12 would be `4.14.190-perf+ lgmobile@ clang8`). vendor_b is genuine LG A12 — the kernel is the odd one out. LOS-21 prebuilts + swap prototype in `29-loskernel/` (Pre-R2 was 4.14.357-perf.) `CONFIG_MODULE_SIG_FORCE` on the R2 build unverified — but see §7 audio row: the real blocker is vermagic, not signing |
| storage | UFS, LUN 0/1/2/4/5, GPT sector size **4096**, **no dynamic partitions / no `super`** |
| panel | 1440×3120; UI logical space **2340×1080** upscaled by `SCALE=1.333333333333` |
| recovery | **no `recovery` partition** (only `laf_a/b`) — recovery = a boot slot holding TWRP |
| usbfs | **absent** (`/dev/bus/usb` does not exist) → see the panda node keeper, §2.6 |
| RTC | driver `qcom,qpnp-rtc` **probed and sysfs-readable**, but `/dev/rtc0` is absent (mknod 248:0 needed) and **every standard ioctl `ENOTTY`** (LG-patched `rtc_dev_ioctl`) → effectively no RTC API; clock owned by the epoch-mark scheme, §2.4/§1.10 |

USB IDs: EDL `05c6:9008` · LG Download Mode `1004:633a` (tap Vol+ → real EDL) · ABL fastboot `18d1:d00d` ·
TWRP fastboot `18d1:4ee0` · AGNOS/openpilot gadget `18d1:d001` · Android 17 `18d1:4ee7` ·
panda app `bbaa:ddcc`/`3801:ddcc`, bootstub `…:ddee`, DFU `…:df11`. `lsusb` is not installed; read
`/sys/bus/usb/devices/*/idVendor` (**no `0x` prefix** on this kernel).

### 1.2 Software layout

- **Rootfs** = AGNOS 18.2 **G8-R2** (Android-12-based, glibc) on `system_a` (3.6 GB ext4, ~81 % full),
  mounted **rw** at `/` — the Ubuntu rootfs physically *is* LG's system slot. `system_b`
  is the untouched A12 donor. AGNOS rootfs ships ~100 % full — check `df /` before any write.
- **Vendor side** = stock **Android 12** donor in slot `_b`, mounted read-only at `/opt/lg-android`.
  `/usr/comma/*` wrappers exec the LG daemons through the donor linker:
  `/opt/lg-android/system/system/apex/com.android.runtime/bin/linker64`.
  A12 specifically because it is the last release with `com.android.vndk.current` (91 libs), the
  `com.android.wifi`/`tethering` apex dirs, and matching firmware blobs.
- **App tree** = `/data/openpilot` — sunnypilot 2026.002.002 on jfrank's `staging-tici` base
  (`dc0a31ce6` = tag `AGNOS-18.2-G8-R2`), **now a git worktree** (changed post-R2): remote `origin` →
  `avarakin/sunnypilot-G8-tracking`, branch **`g8-local`** (tip `db0c6cb1b`, our delta = exactly 6
  files, table in `27-r2upgrade/UPGRADE-NOTES.md`). The old "no `.git`, tarball-seeded" state is
  pre-R2 history. `build.json` present (manager aborts without it). `/data/openpilot/openpilot/…`
  doubled paths are the normal symlink farm. **Updater still disabled — never let it update.**
- **Persistence layer** = `/data/g8-persistent/` (survives any flash) + rootfs copies under
  `/etc/systemd/system/…` and `/usr/comma/` (lost on a `system_a` reflash).
- **Launch chain**: `g8-init` (mounts `/data`, donor slot) → `g8-time-sync` → `g8-panda-usbnode` →
  `g8-openpilot` (`launch_g8.sh` → `build.py` (plain scons, no network) → `manager.py`) → processes
  incl. `selfdrive.ui.ui` and `magic` (g207) drawing on DRM. The display is modeset by
  `g8_drm_bootstrap.py`; there is no framebuffer device.

### 1.3 Partitions that matter

| partition | role | sha256 |
|---|---|---|
| `boot_a` | **AGNOS R2** kernel+ramdisk (flashed 2026-12-05; the pre-R2 hash `147a18e5…` is retired — current hashes live in `27-r2upgrade/` `SHA256SUMS.txt` + `UPGRADE-NOTES.md`) | R2-live |
| `boot_b` | AGNOS copy | `424e772b04f9178efe78d4143c94e01a8641fe7a76745bdade5e4f12d959bf83` |
| `boot_b` (A17 option) | Android 17 chain, still on disk | `b2eb136efa4bc4d0a27c1a13a272cff5057946ecafab35db11a313d6cf1af683` |
| `dtbo_a`/`dtbo_b` | AGNOS | `437a913f28f95829720f2958975ae312af8343801a282df9f388daa2a845048d` |
| `vbmeta_a`/`vbmeta_b` | flags = 3 (hashtree + verification **disabled**) | `62073173ba87611e7928e039dad27c48331bfac43a06c5cc7e1fcd668fde48c4` |
| `system_a` | AGNOS rootfs, **modified on-device** — no pristine copy | live |
| `system_b` | **required** donor: APEX `linker64` + VNDK, 6 mounts | `ab7e3741796765a3e34b029bddabb26539942ba838bb6bcdb67f5d99c8e02f30` |
| `vendor_a` | spare vendor slot (LG A10-era; `/vendor/lib/modules` = 30 `.ko`s, vermagic `4.14.117-perf+`) — not mounted | — |
| `vendor_b` | **required** donor daemons (A12) + `/vendor/firmware/ipa_fws.elf` + **33 orphaned `.ko`s** in `/vendor/lib/modules` — full audio chain (`audio_apr/q6/q6_pdr/notifier/wcd934x/wcd9360/tfa9872/mbhc/swr/hdli…machine_msmnile`), vermagic `4.14.190-perf+` → load nobody, see §7 | `1f37341abde1586a97defd124ae7fbefe24007d58c48f6bd60cfacc5623d526f` |
| `product_b` | not load-bearing (wifi chroot bind only) | `7454d0eb24531e4a84b4360b099ad1eeaf05dff046789f4a1eb34834c6dbb552` |
| `modem_b` | **required**: mounted `/opt/lg-android/modem` + `/vendor/firmware_mnt`, 469 PIL blobs. A10-era (`apps: LA.UM.8.1.r1-09400`, `ADSP.HT.5.0-00681`) | `ca773a79fd20814f1bf9f1855a17033507f537298d59464ad530f02b72fe767e` |
| `dsp_b` | never mounted, 0 references → not a dependency | — |
| `userdata` | **must be ext4** (`g8-init.sh` hardcodes it, `exit 20` otherwise) | — |

Verified machine = **A12 vendor on A10 modem/DSP firmware**. The A12 `.kdz` set came from LG's own
`G820UM40b_00_OPEN_CA_OP_1129` (Canada OPEN). `system_b`/`vendor_b`/`product_b` must move as a **set**
(daemons in `vendor_b` link against the VNDK in `system_b`).

**Never write**: `xbl*`, `tz*`, `hyp*`, `keymaster*`, `devcfg*`, `qupfw*`, `abl*`, `stealth*`,
`multiimgoem*`, `spu*`, and identity partitions (`sid_*`, `persist`, `modemst1/2`, `secdata`,
`devinfo`, `dip`, `ftm`, `efs2`, `op2`, `elabel`, `dcmd`, ` IMS`, `catodiv`, `ssd`, `tombstone*`,
`reserve*`, `logfs`, `toolsfv`, `limits`). ABL cannot be flashed while unlocked anyway.
`OP_a/b` are patched on-device (`SPR_US`→`ATT_US`) → OP dm-verity is broken vs donor vbmeta; irrelevant
under AGNOS/A17, fatal for any stock-Android boot attempt.

### 1.4 Flashing surface (reality of this device)

- Unlocked bootloader + stock ABL ⇒ `fastboot boot <img>` is **rejected** ("Load Error") and there is
  **no fastbootd**. Recovery path = flash TWRP into a **boot slot** and boot it (`adb reboot bootloader`
  → hold Vol− through LG Download Mode → TWRP).
- ABL fastboot has no `--set-active`/`set_active`/`continue`/`reboot edl`; `getvar current-slot` is
  unreliable (returned `b` on an `_a` boot, and nothing at another time) — never script on it.
  `getvar all` works. `fastboot reboot recovery` returns OKAY and still lands in fastboot.
- EDL/firehose: `edl --loader 02-unlock/firehose.elf --memory=ufs --lun=N r|w <name> <file>`, run from
  the image dir with bare filenames. `printgpt` before any write. LUN map: **0** = OS + identity,
  **4** = bootchain (`boot`, `dtbo`, `vbmeta`, `aop`, `tz`, `hyp`, `modem`, `dsp`, `keymaster`,
  `devcfg`, `qupfw`, `laf`, …), **1/2** = `xbl_a`/`xbl_b`.
- Speeds: `dd` from TWRP/AGNOS ≈ 51 MB/s, EDL ≈ 34 MB/s. `OP`/`product_a/b` are write-protected in
  fastboot-unlocked state — EDL or `dd` from TWRP.
- After unlock + stock ABL restore, **re-entering EDL is manual**: hold **Vol− + Power** → LG Download
  Mode (`1004:633a`) → **tap Vol+** → `05c6:9008`.
- `fastboot boot` (ephemeral) only ever worked with the *pristine* TWRP image while the boot slots held
  stock-ish images; with AGNOS in both slots even the pristine image is refused. Keep TWRP flashed in a
  spare slot if you want recovery without EDL.

### 1.5 Access

| | |
|---|---|
| ssh | user **`comma`** (uid 1000), port 22, **key-only** (`PasswordAuthentication no`); `sudo` = `(ALL) NOPASSWD: ALL` → root. No root password, no `u_a314`. |
| authorized keys | `AuthorizedKeysFile /data/params/d/GithubSshKeys /tmp/authorized_keys` — **`~/.ssh/authorized_keys` is never read**. Append one line, `chmod 644`, `systemctl restart sshd`. |
| host keys | `/data/etc/ssh`, **regenerated on every fresh AGNOS install** → `ssh-keygen -R <ip>` after any reflash. Trusted fingerprint: `~/.config/g8/hostkey.fp`. |
| alias | `ssh g8` / `scp g8:<path> .` via `ProxyCommand ~/.local/bin/g8-ssh-proxy` (matches by host-key fingerprint, never by IP). |
| interfaces | ethernet `enx<adapter-mac>` (route metric 100, currently `.129`) · `wlan0` (metric 600, currently `.161`) · `wlan1`/`p2p0` also exist. Interface names are MAC-derived — discover, never hardcode. **WiFi client config survives flashes**: `OpenWrt_bgn` auto-connects straight from the netplan passthrough `/data/etc/netplan/90-NM-<uuid>.yaml` on `/data` — no NM system-connections keyfile exists or is needed; R2 boots already-associated (verify with `nmcli device status`). |
| python | `/usr/local/venv/bin/python3` (has `usb1`, numpy, tinygrad). `/usr/bin/python3` has none of it. |
| UI | logical 2340×1080, `SCALE=1.333333333333`; DRM FD brokered by `g8-magic` over `/tmp/drmfd.sock`. Standalone apps need `LD_PRELOAD=/usr/comma/libg8_pageflip_trace_v2.so:/usr/comma/libg8_ion_compat.so` and `g8-magic` running. |
| logs | `/data/g8-openpilot.log` (**cumulative across boots — read the tail**), `/data/g8-seed.log`, `/data/g8-openpilot-patches.log`, journald capped at 32 MB, kernel via `sudo timeout 8 cat /dev/kmsg` — **`dmesg` is USELESS on this kernel** (syslog syscall returns only empty records; confirmed 2026-12-06: ring full of newlines while /dev/kmsg replays the whole real ring; LG printk timestamp rewrite format `[ss.ms MM-DD hh:mm:ss.fff] [cpu: proc: pid]`). |
| processes | `setproctitle` renames make `/proc/<pid>/environ` empty and `pgrep -f /data/openpilot` find nothing — inspect the manager pid, list with `ps -u comma -o args`. |

### 1.6 Cameras

| role | sensor | frame | notes |
|---|---|---|---|
| ROAD | Sony IMX363 (`system/camerad/sensors/imx363_g8.cc`) | 2016×1136, stride 2048, padded 1152 | phone **rear** lens; `focal_len` overridden 4.23 mm |
| DRIVER | Sony IMX520 (`imx520_g8.cc`) | 1640×924, stride 1664, padded 928 | phone **front** lens; BGGR, black level 64, LG gain ladder `reg = 1024 − 1024/gain` |
| WIDE_ROAD | Sony IMX351 (`imx351_g8.cc`) | 2328×1312 | **not launched**: config keeps comma's `camera_num=0`/`PHY_0`, colliding with ROAD — needs `PHY_1` |

- Raw NV12 **`uv_offset = stride × ceil(height/16)`** — *not* `stride × height`. Road 2 359 296
  (frame 4 608 000 B), driver 1 544 192 (frame 3 387 392 B). Always take `uv_offset` from the buffer.
- Intrinsics need `G8_AGNOS=1`: `fx=1550.9, cx=1008, cy=568` (`_g8_config = CameraConfig(2016,1136,1550.943)`).
  Without it you silently get comma AR/OX `fx=2648` — wrong FOV, no error.
- Both sensors stream real images (`G8_SENSOR_PROBE_RET=0`, focus VCM id `0xA5` @ reg `0xF0`, exposure
  responds live).
- Known deviations: driver image presents ~180° from road (all three sensors set `0x0101=0x03`, LG
  compensates per module) — if `dmonitoringmodeld` sees an upside-down face it degrades silently;
  sensor-side fix would be IMX520 `0x0101=0x00`. Road colour has a real green cast (IMX363 AWB/CCM
  untuned; `G8_COLOR_CAL_V1` covers IMX520 only). `VIDIOC_CAM_CONTROL … errno 22` (`spectra.cc:2690`)
  is benign but means ROAD/DRIVER are not hardware-synchronised.

### 1.7 Model artifacts (compiled, not downloadable)

`modeld` runs **`modeld.py`** (stock python path) here, not the C++ `modeld_tinygrad`. Its JIT caches
are compiled per GPU+kernel+resolution and are **not** in any model index — the G8's resolutions simply
had never been compiled.

| file (`/data/openpilot/selfdrive/modeld/models/`) | contains |
|---|---|
| `driving_tinygrad.pkl` (80 752 416 B) | `run_policy` + warp/run keys `(1344,760)`, `(1928,1208)`, **`(2016,1136)`** |
| `dm_warp_1640x924_tinygrad.pkl` (1 406 158 B) | warp `(1640,924) → 1440×960` → `(1,1382400)` = 1280×1080 |
| `driving_model_small.tiny`, `supervisordrivermodel.tiny`, `superhighwaymodel.tiny` | models, downloaded |
| `dm_model.tiny`, `dm_encoding_full.tiny`, `dm_encoding_tiny.tiny` | **dead** — native-runner names, unused by `modeld.py` |

Compile env (must match; recovered from the device's own compile log):
`DEV=QCOM IMAGE=1 FLOAT16=1 NOLOCALS=1 JIT_BATCH_SIZE=0 OPENPILOT_HACKS=1 CACHEDB=/data/tinygrad-cache/cache.db`.
Bench (warm, synced): road warp+`run_policy` **19.8 ms**, DM warp+model **13.7 ms** — both inside the
50 ms budget. Retire the old `chunkNNofNN`+`chunkmanifest` trio when replacing the driving pkl.
Don't switch the model runner via Settings: `sunnypilot/modeld_v2/models/` does not exist.

**The chunk hijack (caused the 2026-12-04 0 %-calibration drive — two independent re-polluters):**
`common/file_chunker.read_file_chunked` **prefers `…chunkmanifest` + chunks over the monolithic pkl**,
and `MODELS_DIR` is *the same directory* for all of: our hand-compiled pkl, the seeded
`dmonitoring_model_tinygrad.pkl.chunk01of01` pair (legit, single-chunk — never touch it), the
sunnypilot **models_manager** downloader (bundles land here via `_download_chunked`), and the **boot
scons build** (`selfdrive/modeld/SConscript` registers the chunk trio as build targets; if they're
missing it recompiles stock ONNX at boot, chunks the result, and `chunk_file` deletes the monolithic —
the `tinygrad_repo/**` glob dep makes it re-run often). A stock bundle has no warp key for `(2016,1136)`
→ `modeld` `TypeError` crash-loop → `calibrationd` collects nothing → **calibration pinned at 0 %**,
while cameras/CAN look perfectly healthy.

**Defences installed 2026-12-04 (all verified):**
1. `models_manager` removed from `process_config.py` (no downloader; UI Models page inert).
2. `SConscript` sentinel `G8_MODEL_PKL_SKIP`: skips the compile target when the pkl or its manifest
   exists — boot build logs `[G8] prebuilt model pkl found, skipping modeld compile`.
3. These patches are re-applied every boot by `/data/g8-persistent/g8-openpilot-patches.py`
   (`g8-openpilot-patches.service`, runs before `g8-openpilot`) — survive tree reseeds.
   It now carries 12 patches: sensord, UI fullbleed, UI aspect-fill, `LOCATIOND_IMU_FRAME` (§1.13),
   `G8GPSD` (§1.12), `LOCATIOND_GPS_OFFSET` (§1.12, rebuilds `locationd`), `MODELS_MANAGER`,
   `MODEL_SCONSCRIPT`,
   plus `AUDIO` (disables `micd`/`soundd` — no ALSA card exists, see §7), `BATTERY_WIDGET`,
   `WIDE_CAM` (selfdrived must ignore the nonexistent `wideRoadCameraState`) and `DMS_RATE`
   (`cereal/services.py`: driverMonitoringState 20→13 Hz — dm model runs 13.4 fps, SubMaster band
   [16,24] would soft-disable engagement forever); both commIssue killers, see §2.2b + §7.
4. `/data/g8-persistent/g8-model-dir-guard.sh` as `ExecStartPre` of `g8-openpilot.service`
   (drop-in `50-g8-model-dir-guard.conf`, out of tree): if a driving chunk trio appears while a
   sha-valid monolithic exists, it deletes the trio and logs to `/data/g8-persistent/logs/model-guard.log`.
   Host mirror of all of it: `19-g8revival/persistent/` (incl. the pkl, sha256 `286392ee…`).
   Patch-guard gotcha: after pushing an updated guard, `chown root:root` + `chmod 755` and
   **run it manually once** — a 644 push silently no-ops behind the service's `[ -x ]` check.

Troubleshooting recipe: if calibration sits at 0 % again, first
`adb shell ls /data/openpilot/selfdrive/modeld/models | grep driving_tinygrad` — a `chunkmanifest`
next to the monolithic is the signature; `rm driving_tinygrad.pkl.chunk*` + restart the stack, then
run `test-model-chains.py` (needs `sudo -n env PYTHONPATH=/data/openpilot DEV=QCOM IMAGE=1 FLOAT16=1
NOLOCALS=1 JIT_BATCH_SIZE=0 OPENPILOT_HACKS=1 CACHEDB=/data/tinygrad-cache/cache.db
/usr/local/venv/bin/python3`, plain `python3 script.py` — the shebang interpreter isn't on sudo's PATH).

### 1.8 Panda / CAN

| item | value |
|---|---|
| live firmware | `/data/openpilot/panda/board/obj/panda_h7.bin.signed`, 98 912 B, sha256 `ffe6110b9f502066e0c54e6d58feff5d1a98a397f24a04835b2f9b5a80d1cfb8` |
| persistent copy | `/data/g8-persistent/panda-fw/{panda_h7.bin.signed,bootstub.panda_h7.bin}` |
| embedded signature | `6b02597c50dfd4d94603c08969a599e0…` (RSA-1024) — accepted because this tree's `debug` key + `ALLOW_DEBUG` match the installed bootstub. `get_version()` reads `DEV-unknown-DEBUG` (no `.git`) → **signature is the provenance, not the version string** |
| fork VID | `0x3801` (`panda/board/config.h:19`) vs `bbaa` upstream |
| pairing | `panda/` and `opendbc_repo/` are one build unit (`CAN_PACKET_VERSION_HASH` over `opendbc/safety/can.h`, checked at runtime) |
| build | `cd /data/openpilot && scons -j4 panda` — the image ships `/usr/local/venv/bin/arm-none-eabi-gcc` (13.2.1) |
| flash route | pandad auto-flash: stop stack → pandad opens the panda → compares signature → flashes via the panda's own bootstub |
| LED codes | slow blue blink = app idle (`power_save_enabled`) · brief green then off = normal init · steady green = controls allowed · fast green blink = bootstub flasher · **solid green = ST system bootloader (needs BOOT0 — never reachable over USB)** |
| car power | USB powered from OBD-II pin 16 |

### 1.9 Car: 2024 Toyota Sienna

| | |
|---|---|
| supports | `TOYOTA_SIENNA_4TH_GEN` (2021–26) in this fork. US `5`-VIN works; China-built (`L`) fails on `op_type` |
| EPS | `8965B4514000` is the only US EPS (≥4.11.00 → LTA + `LTA_SET_ANGLE_SUPPORT`) |
| fingerprinting | `selfdrive/car/card.py` is patched (`CarPlatformBundle`, `use_fingerprint = FW_FINGERPRINT`, `manualFingerprint`), so the **manual selection overrides FW fingerprinting** — a failed probe cannot block engagement; it only loses a safetyConfigs cross-check |
| params | `HWType=9`, `CarPlatformBundle='{"carPlatform":{"carName":"toyota","fingerprint":"TOYOTA_SIENNA_4TH_GEN","fingerprints":["TOYOTA_SIENNA_4TH_GEN"]}}'`, `SecOCFeatureConfig='{"secoc_gates":["eps"],"secoc_eps_blocker":"none"}'`, `SecOCMalfunctionMode='{"eps":"ignore"}'` |
| SecOC key | installed in `/data/params/d/SecOCKey` (+ `/cache/params/SecOCKey`). Source: 2024 Sienna **EPS DataFlash `0xff206e14`**. Extracted 2026-12-03; verified `sync 405/405`, `protected 743/750`, 13 dropped = ignition-window artifact |
| longitudinal | `openpilotLongitudinalControl = True` on this car |
| not yet proven | LTA engaging, and **SecOC MAC acceptance under torque** (needs a real drive) |

### 1.10 Update / clock / power behaviour

- **Updater is disabled and cannot work**: `/data/openpilot` has no `.git`, `updated` would crash-loop on
  every git call and nag the UI. `DisableUpdates=1` in `/data/params/d/DisableUpdates`. Any future update
  would clobber the device port — never update.
- **No usable RTC interface.** `qcom,qpnp-rtc` is probed (`/sys/class/rtc/rtc0/`, `since_epoch` never
  written ≈ 1970) and the mknod'ed 248:0 node is provably the real class device (double-open → `EBUSY`),
  yet `RTC_RD_TIME`/`RTC_SET_TIME` return `ENOTTY` — LG patched `rtc_dev_ioctl` or uses vendor numbers;
  cracking it needs the LG kernel source. A `-`-prefixed hook (`g8-time-sync.service.d/20-rtc.conf` →
  `/data/g8-persistent/g8-rtc-sync.sh`) is staged and harmlessly inert. The epoch-mark scheme below owns
  the clock. Cold boot lands the clock in 1970–2021. `g8-time-sync.service` (image-shipped,
  `Before=g8-openpilot.service`, script `/data/g8-persistent/g8-time-sync.sh`) runs
  `save → offline floor → verified NTP → DNS-only fallback → boot-verified save`.
  State files `/data/g8-persistent/time-sync/{last-epoch,last-verified}`: `last-epoch` is a monotonic
  high-water mark (never decreases, offline boot opens at mark−3600 s); `last-verified` records the
  *verified* value with a 48 h trust window. A 128-day-stale-but-plausible clock is the **normal**
  state and is healed, not refused. A cold boot self-heals to ±3 s given internet.
- **Self-powerdown ~5 min after ignition off** — *suppressed 2026-12-05 by `DisablePowerDown=1`*
  (gates all auto-shutdown paths incl. low-voltage; `ForcePowerDown` manual off still works; params
  survive reseeds; **set params as `comma`** — a sudo-created file is root-owned and read false).
  Side effect: phone now runs indefinitely after IG-off — power it off manually before long absences.
  `should_shutdown()` returned true because
  `car_voltage = 0` (the panda's car-battery read is dead on this fork/harness) ⇒
  `low_voltage_shutdown` is trivially true. `IgnitionOff` itself is not a trigger; `powerdown()` runs
  the safe shutdown, the 5-min boot timer is the panda's own ignition relay. Bench workaround:
  `carVoltageHoldV` 20000, or `DisablePowerDown=1`.

### 1.11 GPU / Adreno ("GSP") — verified 2026-12-05

| item | state |
|---|---|
| kernel | `kgsl-3d0` = **Adreno 640v2**, `/dev/dri/card0` + `renderD128`, full kgsl sysfs; `a640_zap` subsys ONLINE |
| userspace | **proprietary Qualcomm blobs installed in the Ubuntu rootfs** (`/lib/aarch64-linux-gnu`): `libEGL_adreno.so`, `libGLESv2_adreno.so`, `libadreno_utils.so`, **`libOpenCL.so`** — deliberate R2 image content |
| UI | already GPU-rendered: `ui` process maps `libEGL_adreno.so` + `/dev/kgsl-3d0` |
| tinygrad | first-class `QCOM` backend (comma-3 path): `Device["QCOM"]` initializes and executes matmul on-device (670 ms cold incl JIT). Gotcha: legacy `CL=1` env is **deprecated → `DEV=CL`** (old compile logs used the old spelling) |
| model inference | **GPU-vs-CPU unresolved** — compile env recorded `DEV=QCOM`, road 19.8 ms fits either. Settle onroad: `sudo grep -c kgsl /proc/$(pidof modeld)/maps` + `cat /sys/class/kgsl/kgsl-3d0/gpu_busy_percent` (modeld is only-onroad; probing offroad hits dead PIDs) |

### 1.12 Modem / GNSS — solved 2026-12-06

- Subsystems (`/sys/bus/msm_subsys/devices/*/state`): **modem ONLINE**, slpi ONLINE, ipa_fws ONLINE,
  a640_zap ONLINE; adsp/cdsp/venus/spss OFFLINING (that dead ADSP is also why audio is silent —
  the Qualcomm audio stack needs ADSP + AGM/audioreach userspace orchestration that Android init
  normally performs).
- The modem's **QMI Location service (svc 16 v2) is published** — visible via jfrank's
  `qrtr-lookup` trick: Android chroot `/tmp/g8-wifi-android` (provisioned by
  `g8-persistent/g8-sensor-stack-prepare.sh`) + `LD_PRELOAD=/data/local/tmp/libg8selinuxallow.so`
  (which is just a `selinux_check_access`→true stub — pure genius) + vendor `LD_LIBRARY_PATH`.
- **CORRECTION 2026-12-06: QRTR IS exposed — on family 42, not 45!** LG's kernel registers the
  `QIPCRTR` protocol (visible in `/proc/net/protocols`) under **AF 42**; `socket(42, SOCK_DGRAM)`
  creates fine and `sendto((0, 1))` (name service) succeeds. `socket(AF_QIPCRTR=45)` → EAFNOSUPPORT
  misled every earlier probe (python's constant = 45; the family scan missed 42 because bind on 42
  gives EINVAL while CREATE itself works). QRTR-over-MHI to the modem is live (kmsg:
  `qrtr: Modem QMI Readiness RX cmd:0x2 node[0x0]`). Any homegrown QMI client must use 42.
  (Supersedes the pre-R2 note, which claimed no userspace QRTR door existed — the old scan treated
  every non-`EAFNOSUPPORT` errno as failure.) Note that the working `qrtr-lookup` talks through
  **`sscrpcd`** (Android vendor daemon, FASTRPC over `/dev/adsprpc-smd`), *not* a QRTR socket — never
  treat `qrtr-lookup` success as proof of QRTR availability for your own code. Conversely, a direct
  `AF_QIPCRTR(42)` socket from the **host rootfs** needs neither the Android chroot nor `sscrpcd`.
- `qcomgpsd` **is launched onroad by manager** (green in the process status line; condition
  `started and not ublox_available()`), but its first act is `wait_for_modem()` → sleeps forever on
  `/dev/modem_at0`, the **comma 3's** internal Quectel port. Zero G8 porting commits exist in his
  branch. jfrank's "GPS supported" = this upstream plumbing, nothing device-specific.
- **SOLVED 2026-12-06 — internal GNSS is a working openpilot source.** No kernel work, no Android
  chroot; the earlier "engine ON but no fix" runs were talking to the wrong QRTR node.
  - **The modem is QRTR node 0, not 1.** `qrtr-lookup` lists svc 16 (Location v2) on node 0. Opening
    node 1 reaches CTL only and *every* `ALLOCATE_CID` returns `QMI protocol error (3): 'Internal'`
    — a red herring that looks like modem state. Debug recipe: run `gloc 0`; allocation succeeds.
  - **The default libqmi cannot do QRTR.** `libqmi-glib.so.5` → `5.11.0` has **0** QRTR symbols;
    `5.10.0` has `qmi_device_new_from_node`. A copy lives at
    `/data/g8-persistent/g8lib/libqmi-glib.so.5`, and `g8gpsd` sets `LD_LIBRARY_PATH` to it
    (`LD_PRELOAD` also works). Runs as `comma`; no root.
  - **Stack.** `/data/g8-persistent/g8-qmi-loc` (C, libqmi 5.10.0 + libqrtr-glib) allocates LOC,
    registers position/SV/engine events, sets STANDALONE + 1 s periodic fixes, and prints
    `READY/STATE/SV/FIX` lines. `system/g8gpsd/g8gpsd.py` parses them and publishes `gpsLocation`
    (`source=qcomdiag`, `hasFix`, vNED from horizontal speed/heading/vertical speed, positive
    accuracies, satelliteCount) plus a 1 Hz no-fix heartbeat; it restarts the helper on death and
    never exits. Position reports without altitude/uncertainty are dropped (`SKIP`) so a bogus
    `alt=0` never reaches the filter.
  - **Manager wiring.** `process_config.py` gains `g8_gps()` (marker: `/opt/lg-android/vendor`) and
    `PythonProcess("g8gpsd", "system.g8gpsd.g8gpsd", g8gps)`; `qcomgps` is gated
    `and not g8_gps()` so the broken Quectel path can never own the socket. Onroad only, like stock.
  - **Bench-verified.** 1 Hz fixes indoors, `hacc` ≈ 3.5 m, `vacc` ≈ 5 m, `alt` ≈ 25 m, 9–13 sats,
    `hasFix=True`, all `handle_gps` sanity gates pass (hacc/vacc/sacc/bacc > 0, hypot < 1500 m).
    Manager-launched process publishes correctly; patch guard is idempotent. Host mirror:
    `~/Projects/lg-g8-flowpilot/19-g8revival/persistent/{g8-qmi-loc.c,g8-qmi-loc,g8gpsd.py}`.
  - **`gpsOK` was flickering — fixed.** `is_gps_ok()` allows 2.0 s against
    `last_gps_msg = logMonoTime - offset`; reusing `GPS_QUECTEL_SENSOR_TIME_OFFSET = 0.630` shrank
    the effective 1 Hz window to ~1.37 s and dropped `gpsOK` on ~19% of `liveLocationKalman`
    samples (real `locationd_llk` showed it at ~1.4 s after each fix). The integrated QMI modem has
    no NMEA sensor lag, so `patch_locationd_gps_offset()` adds `GPS_QMI_SENSOR_TIME_OFFSET = 0.0`
    and uses it on the `gpsLocation` path (marker `G8_QMI_GPS_OFFSET_PATCH_v1` in both source and
    binary). `locationd` is compiled C++, so the guard **rebuilds it with scons** — and first
    deletes the stale object/binary, because SCons is content-addressed and would otherwise keep
    the stock binary after a reseed re-creates the identical patched source. Verified on the real
    binary: `gpsOK` true on 413/418 samples, the only false samples are before first fix;
    `status=valid`, `ttff≈1 s`, modem UTC, `inputsOK/sensorsOK=True`.
  - **Still needs a drive.** Outdoors first-fix/TTFF, sustained `gpsOK=True`, heading and
    vertical-speed sign while moving, and mapd `valid`. With the 0.0 QMI offset there is no 0.63 s
    NMEA lag term; re-check `mapd_sp_send.valid` if the fix cadence ever drops below ~1 Hz.
    Optional: feed modem GPS-UTC into `timed`/§1.10.
- Fallbacks: **USB u-blox stick → native `gpsd`** remains the guaranteed 30-min alternative (and a
  second GPS-UTC source); Android network-location NMEA is useless to `locationd` (accuracy/cadence).

### 1.13 IMU frame (G8 SSC sensord) — fixed 2026-12-06

**Symptom.** `liveParameters.valid = False` → `paramsdTemporaryError` soft-disable bursts
("TAKE CONTROL IMMEDIATELY"). `livePose.orientationNED` pitch pinned at **84–89°** for a whole drive
while the raw accelerometer read `(0, 0, -9.8)` (device level); roll wanders ±180° and the pitch
ramps 0→85° in the first seconds of a drive with gyro ≈ 0 and `cameraOdometry` ≈ 0.

**Root cause: the IMU axis remap was applied twice.**
- `system/sensord/g8_ssc.py` already publishes `accelerometer`/`gyroscope` in the openpilot device
  frame via `_phone_to_openpilot(v) = [-z, -y, -x]`.
- Stock `selfdrive/locationd/locationd.py` remaps **again** in both sensor branches
  (`meas = np.array([-v[2], -v[1], -v[0]])`).
- That transform is an **involution** (`T∘T = I`), so `locationd` was really running on the raw SSC
  frame, where the landscape-mounted phone has gravity on **+X** → pitch ≈ 90° → gimbal lock →
  Euler roll/yaw meaningless. `calibrationd` doesn't consume the IMU (camera + `carState` only), so
  `rpyCalib` stayed ~5° and hid the fault.

**Fix (`LOCATIOND_IMU_FRAME` patch, 2 lines).** Skip the second remap on this device only:

```python
G8_IMU_ALREADY_OPENPILOT = os.path.isdir("/opt/lg-android/vendor")
...
meas = np.array(v) if G8_IMU_ALREADY_OPENPILOT else np.array([-v[2], -v[1], -v[0]])   # accel
meas = np.array(v) if G8_IMU_ALREADY_OPENPILOT else np.array([-v[2], -v[1], -v[0]])   # gyro
```

Durable via `/data/g8-persistent/g8-openpilot-patches.py` → `patch_locationd_imu_frame()` (idempotent,
marker `G8_IMU_ALREADY_OPENPILOT`); backup `locationd.py.G8_PERSIST_BACKUP_20261205`. Takes effect at
the next onroad start — `locationd` is spawned per drive, no restart needed while offroad.

**Measured on route `00000019--595bceda20` (911 s) by replaying the real `LocationEstimator` +
`VehicleParamsLearner`:**

| metric | before | after |
|---|---|---|
| localizer pitch p50 / max | 85.6° / 90.0° | −3.4° / +2.7° |
| localizer roll std p50 / p95 | 4.56° / 20.8° | 0.43° / 0.47° |
| paramsd accepts localizer roll | 0.2 % | 100 % |
| paramsd `ROAD_ROLL` range | −24.8…+21.0° | −3.6…+3.2° |
| `liveParameters.valid = False` | 1845 / 18221 (10.1 %) | 0 |
| soft-disable bursts / max | 37 / 10.7 s | 0 / 0 s |

The residual pitch p50 of −3.4° is the phone's real mounting pitch — a good sanity signature.

**Do NOT "fix" this by raising `ROLL_STD_MAX`** (1.5° → 4°): replayed with the real learner, the
invalid count is byte-identical at 1.5/2/3/4/5/6/10°, because the failing term is the `self.roll_valid`
hysteresis in `paramsd.py` (±10° enter / ±8° exit) on a state that wanders ±25°, not the std gate
(which peaked at 1.481°, just under the 1.5° limit). Widening that hysteresis to 20/18° only gets
10.1 % → 1.1 % and leaves `lp.roll` garbage for torque roll compensation. The frame fix makes the std
gate comfortable (0.42°) instead.

**Also corrected by the same change:** `torqued` lateral-accel points (`sin(roll)` term),
`selfdrived.helpers` excessive-actuation check (`accel_calibrated`), and
`controlsd`/`lib/latcontrol_torque` roll compensation + `calc_curvature(..., lp.roll)`. Nothing else
subscribes to the raw IMU topics directly, so the published frame contract is intact.

### 1.14 Sister device — the Ubuntu Touch port phone (flowpilot_os)

A second G8 runs the **sunnypilot-on-Ubuntu-Touch port** (not AGNOS): Ubuntu 24.04 rootfs,
openela `4.14.355` kernel, tree at `/userdata/openpilot` (branch `lg_g8_port`), runtime in
`/userdata/g8-work`. Access: `ssh comma@<ip>` (currently `192.168.1.249`, DHCP; sudo password
`1234`; `phablet` is the UT-image default user, still present for the Lomiri UI autologin).
Since 2026-12-19 it boots into the **`g8-chooser` boot menu** (panel menu: Ubuntu Touch /
sunnypilot / Shutdown / Reboot, 5 s timeout → previous selection in `/userdata/g8-work/last-session`)
instead of straight into sunny; the UI's Power Off button returns to that menu. Full record:
`COMMA_PORT.md` §57 (port project dir `lg-g8-ubuntu`).

---

## 2. Operating the device

### 2.1 Get in

```sh
ssh g8                                  # resolves by host-key fingerprint (ethernet adapter)
ssh comma@<wifi-ip>                     # cable-free; nmcli -f DEVICE,IP4.ADDRESS device, or router leases
sudo -n <cmd>                           # passwordless root
```
Cold-boot UI appears in ~105 s (systemd's `local-fs` target is gated by `dev-sdaXX.device` units at
~36 s). A hard power-cut often drops the next boot back to the fastboot menu — if it lands there,
flash immediately (recovery below); a plain `fastboot reboot` or power-cycle retry only loops back.

**Stuck-in-fastboot recovery (easiest known fix, verified 2026-12-05, re-verified 2026-12-19).** When the phone lands on the
ABL fastboot menu, fix it from the host — no TWRP/EDL needed. **A plain `fastboot reboot` is useless —
the phone loops straight back to the fastboot menu; flash immediately, don't bother rebooting first.**
**Rescue stations: ws AND q530** (both Arch, `android-tools` installed). One-command version on
either machine: `g8-fastboot-rescue.sh` (dot repo `dms/scripts/`; auto-verifies md5, flashes
immediately). q530 image copy: `~/g8-recovery/boot_a_AGNOS-R2.img` (outside git; md5-checked). Manual:

```sh
fastboot devices                                   # ABL fastboot = USB 18d1:d00d
timeout 120 fastboot flash boot_a ~/.agents/skills/lg-g8-flowpilot/assets/boot_a_AGNOS-R2.img
timeout 15 fastboot reboot                         # boots AGNOS normally, UI in ~105 s
```

The bundled image is the AGNOS 18.2 G8-R2 boot (`md5 9e3808afdb7fb6804f7447c127f38f19`, 100,663,296 B)
— bit-identical to the phone's `boot_a` since the R2 upgrade (same file as
`25-backup/r2-pre-loskernel/boot_a_20261205.img` / `27-r2upgrade/boot_a.AGNOS.img` on the host).
Stock ABL rejects `fastboot boot` (ephemeral), so flashing the slot is the only fastboot path.

### 2.2 Status one-liners

```sh
ssh g8 'systemctl is-active g8-openpilot g8-magic g8-time-sync g8-panda-usbnode NetworkManager; \
       systemctl is-failed "*" | sed -n "2p"; uptime; df -h / /data | tail -3'
ssh g8 'sudo -n /data/g8-persistent/g8-time-sync.sh status'
ssh g8 'tail -40 /data/g8-openpilot.log'                       # cumulative — tail only
ssh g8 'systemctl status selfdrive.ui.ui --no-pager | head -6' # UI alive = engaged-able
ssh g8 'ps -u comma -o args | grep -E "modeld|dmonitoringmodeld|pandad|camerad"'
```

### 2.2b Drive-log forensics (alerts, rates, engagements)

Segments live at **`/data/media/0/realdata/<boot>--<hash>--<seg>/`** (`Paths.log_root()` in
`system/hardware/hw.py` — sunnypilot 2026 removed `common/paths.py`). Files per segment:
`qlog.zst` `rlog.zst` `fcamera.hevc` `qcamera.ts`. **Qlogs subsample cameraState at exactly
1 Hz — never infer camera fps from qlogs**; true rates need `rlog.zst` (~10 MB/seg).
Alert popups map to `onroadEvents` entries (snnpyilot cereal: field is `name`, not `eventName`);
the cause of comm-issue alerts is in the cloudlog JSON payloads: `grep '"event": "commIssue"'
/data/g8-openpilot.log` — the `not_alive`/`not_freq_ok` lists name the starved services
(those on selfdrived's `ignore` list in the payload are informational noise only).
Ready-made scan scripts (mirror: `19-g8revival/persistent/logtools/`, on-device copies
`/data/local/tmp/g8-*.py`) — run as root with the tree on PYTHONPATH:

```sh
ssh g8 'sudo -n env PYTHONPATH=/data/openpilot /usr/local/venv/bin/python3 \
  /data/local/tmp/g8-logscan.py /data/media/0/realdata/<bootdir>--*'   # events+engages
ssh g8 'sudo -n env PYTHONPATH=/data/openpilot /usr/local/venv/bin/python3 \
  /data/local/tmp/g8-rates.py'  # per-service Hz from the rlog path inside the script
```

msgq live-probe API in this fork: `sm.sub_sock("name")` (single str) → `sock.setTimeout(ms)`
→ `sock.receive()` (`None` = timeout); no `can_read`, no list arg, run as `comma`.
`manager.py` normally appears twice (parent + working child holding the stack) — not a bug.

### 2.3 Reboot / recover

```sh
ssh g8 'sudo -n systemctl reboot'                       # normal
adb shell 'sync; echo b > /proc/sysrq-trigger'          # if the restart path hangs (AGNOS kernel bug)
```
Never hold the power button first — sysrq bypasses `device_shutdown()` and is the clean way out.
Shutdown is dirty but harmless (the LG wifi bind mounts refuse to unmount; `g8-rescue-console` gets
SIGKILLed). `/data/g8-kmsg-wifi.log` and `g8-kmsg-capture.service` output are useless (LG printk
format) — stop that unit and read `/dev/kmsg`. Kernel logs of a past boot: journald files on the
rootfs, `journalctl --file=`.

### 2.4 Clock

```sh
ssh g8 'sudo -n /data/g8-persistent/g8-time-sync.sh status'      # epoch, offset vs SNTP, mark, stamp
ssh g8 'sudo -n /data/g8-persistent/g8-time-sync.sh --dry-run'   # offline-safe: refuses to save a bogus time
```
Symptoms of a bad clock: `SSL: NO_CERTS_VALID_FOR_USER (12581452)` crash-looping `updated`/
`softwareManagerD`, `tar: time stamp … is in the future`, `account comma has password changed in
future`, scons rebuilding everything, UI timestamp wrong. `g8-time-sync.service` already runs it at
boot; after any install, set your own key + WiFi first so it has internet.

### 2.5 WiFi

Chain: `g8-lg-vsm → g8-lg-cnss (cnss-daemon) → FW_READY → wlan0 → g8-lg-qcwlan-on → g8-lg-wifi-layout → NetworkManager`.

```sh
ssh g8 'systemctl is-active g8-lg-vsm g8-lg-cnss g8-lg-qcwlan-on; sudo -n grep FW_READY /sys/kernel/debug/icnss/stats'
ssh g8 'nmcli -f SSID,SIGNAL device wifi list --rescan yes'
ssh g8 'wpa_cli -i wlan0 status | grep -E "^wpa_state=|^ip_address="'
```
Healthy = `FW_READY 1 1`, `wlan0/wlan1/p2p0` present, `g8-lg-vsm` `NRestarts=0`. `iw` is not installed
and `iwconfig` says "no wireless extensions" — normal for cfg80211; use `nmcli`/`wpa_cli`. Association
takes ~25–30 s. MAC is the fallback `00:0a:f5:…` (cosmetic).

Add a network **by keyfile only** (see §5: `nmcli connection add` can abort NM):

```sh
cat > /etc/NetworkManager/system-connections/net.nmconnection <<'EOF'
[connection]
id=<SSID>
uuid=$(uuidgen)
type=wifi
interface-name=wlan0
autoconnect-priority=-50
[wifi]
mode=infrastructure
[wifi-security]
key-mgmt=wpa-psk
psk=<pass>
[ipv4]
method=auto
route-metric=600
[ipv6]
addr-gen-mode=stable-privacy
method=auto
route-metric=600
EOF
chmod 600 … && systemctl restart NetworkManager
```
NM migrates it to `/data/etc/netplan/90-NM-<uuid>.yaml` (persists on `/data`). The real PSK is in
`~/secrets.sh` → `OPENWRT_24G_SSID` / `OPENWRT_24G_PASS` — never write it into a tracked file or echo
it over ssh.

### 2.6 Panda on the bench / in the car

Wiring: phone → USB-C hub with **PD passthrough** → panda (+ optional USB-ethernet). A passive
USB-A→USB-C cable cannot work; the OTG adapter's 56 kΩ `Rd` is what makes the phone host. The OTG role
flips **both directions on hotplug** — no power cycle needed. In host mode there is no gadget, so **adb
is dead**; use WiFi, ssh-over-ethernet, or a USB stick. The hub's OTG port cannot host and charge at
once — that is what PD passthrough is for.

```sh
ssh g8 'cat /sys/bus/platform/devices/*/mode'        # "host" when attached
ssh g8 'ls /dev/bus/usb/*/'                          # keeper-created nodes
ssh g8 'cd /data/openpilot && PYTHONPATH=/data/openpilot sudo -n /usr/local/venv/bin/python3 \
        -c "from panda import Panda; p=Panda(); print(p.get_uid(), p.get_version(), len(p.health()))"'
```

Headless **full on-road stack** bench (no car, panda attached, real fingerprint) — verified
2026-12-05 with `TOYOTA_SIENNA_4TH_GEN`: set `CarPlatformBundle` (fixed fingerprint; `card.py`
otherwise blocks on `recv_one_retry` and `can_fingerprint()` needs 201 CAN frames), run **without**
`NOBOARD=1` (it makes manager ignore `pandad`), and remember the panda enumerates on the USB **2.1**
hub port (`05e3:0610`), not the 3.1 one. Result should be all ~24 processes green incl. `modeld` 20 Hz.

### 2.7 Cameras on the bench (no car)

`camerad` is gated on `driverview`, so start it by hand — **as `comma`**, one instance only:

```sh
ssh g8 'sudo -n -u comma bash -c "cd /data/openpilot/system/camerad && \
  G8_AGNOS=1 G8_DYNAMIC_AWB_ROAD=1 G8_DYNAMIC_AWB_DRIVER=1 \
  G8_IMX520_AWB_MAINLIKE=1 G8_IMX520_NATIVE_CCM=1 \
  LD_PRELOAD=/usr/comma/libg8_pageflip_trace_v2.so:/usr/comma/libg8_ion_compat.so \
  PYTHONPATH=/data/openpilot setsid nohup ./camerad >/tmp/cc.log 2>&1 </dev/null &"'
sleep 7   # capture within the window; camerad exits when no car is present
ssh g8 'sudo -n pkill -f "system/camerad/camerad"'
```
Capture/decode: `g8/camera/grab-frames-v3.py` (prints width/stride/**uv_offset**/frame_id) then
`yuv2png-exact.py`. `/tmp` is tmpfs — pull artifacts off the phone immediately.

### 2.8 Standalone on-screen apps (SecOC wizard, etc.)

`gui_app` takes the DRM FD from the `g8-magic` broker, so **leave `g8-openpilot` and `g8-magic` up**;
stop only the CAN/car processes. Launcher `g8-secoc-screen.sh` stops the openpilot stack, restores it
on exit, and never touches the display server.

```sh
ssh g8 'sudo -n /data/g8-persistent/g8-secoc-screen-bg.sh --preview plain'   # rehearse; drop --preview to work for real
```
pyray/fork traps: never call `end_scissor_mode()` (clip is not restored — later draws vanish);
`gui_app.width/height` is always 2340×1080 landscape; no `get_screen_texture()` (use
`load_image_from_screen()` + `export_image()`); `draw_rectangle_lines()` takes 5 args (no thickness);
`init_window(title, fps=60)`, loop `for _ in gui_app.render()`. Screenshots are unreliable (~6 fps,
occasional blank frames) — the **panel is ground truth**. If the stack died:
`systemctl reset-failed g8-openpilot.service g8-magic.service && systemctl start …` (no `Restart=`).

### 2.9 Stopping the stack for CAN work

`Bk2ol`'s extractor uses `systemctl stop comma`, which does not exist here:
**`sudo systemctl stop g8-openpilot` first**, then run it.

### 2.10 Model rebuild / model perf

```sh
ssh g8 'sudo -n /data/g8-persistent/bench-model-chains.py'        # re-measure both chains
# recompile (only if resolutions change): see §4 step 8
```

### 2.11 Driving the car

1. Ignition ON, **pedal and brake off**. Panda USB powered from OBD pin 16.
2. Expect a fingerprint row in the log: `grep '"event": "fingerprinted"' /data/g8-openpilot.log | tail -1`.
3. **Do not press SET on the first drive** — `openpilotLongitudinalControl` is `True`, so a lateral-only
   test still needs a safe plan for throttle.
4. Drive 1–2 min in a clearly marked lane ≥ ~40 km/h until calibration completes, then engage and watch
   LTA torque.
5. Keep ignition ON: after it goes off, the device powers down within ~5 min (§1.10).
6. Post-session: decoded `safetyConfigs` (the real `secOCMALfunction` / `ltaActive` / `lateralTuning`
   view), `liveCalibration.status`, `grep -i 'secoc' /data/g8-openpilot.log | tail -30`, and confirm
   `modeld`/`dmonitoringmodeld` grew `etimes` without respawning.

Before any drive: **run the fingerprint probe** (§4 step 14) and patch
`selfdrive/car/toyota/fingerprints.py` with what the car actually reports. Matching ANDs every ECU that
answers, so a single guessed wrong FW version blocks all engagement — no partial credit. The manual
`CarPlatformBundle` selection means engagement can still proceed with a failed probe.

---

## 3. Deployment A — from images (reproduce this exact machine)

Kit: `gdrive:lg-g8-flowpilot-backup` (~5.4 GB, zstd-15), staged by `tools/stage-backup.sh`, manifest by
`tools/make-manifest.sh`. **No downloads, no seed, no build step.** Hands-on ≈ 40–60 min plus ~25 min of
unattended writes.

```
MANIFEST.txt · deploy.md · rebuild-kit/  (16 × .zst + SHA256SUMS: boot/dtbo/vbmeta a+b, system_a,
              donor_{system,vendor,product}_b, modem_b, app-state.tar.zst, unlock-docs/)
```

The kit was staged 2026-12-02, so it **predates** the WiFi fix, the clock script, the model artifacts
and the updater flag. `app-state.tar.zst` carries `data/openpilot` (with `.g8_patched` + `build.json`),
`data/g8-persistent`, `data/params` (incl. `GithubSshKeys`), `data/tinygrad-cache` and
`etc/systemd/system` drop-ins — so after §3.4 you **must still apply §4 steps 9–12 and 14**.

1. **Verify first**: `cd rebuild-kit && sha256sum -c SHA256SUMS` — every one of the 16 lines must be
   `OK`. Several images cannot be re-downloaded.
2. **Unlock** if the target is locked (see §4 step 1 — its own `abl_a/b` dump is mandatory).
3. **Write in this order** (TWRP-in-a-boot-slot shell or EDL):
   1. boot chain → `boot_a boot_b dtbo_a dtbo_b vbmeta_a vbmeta_b`
   2. `mkfs.ext4 -F /dev/block/by-name/userdata` (never EDL-erase it)
   3. rootfs → `system_a`
   4. boot AGNOS once, then expand state:
      `adb push app-state.tar.zst /data/local/tmp && adb root && adb shell 'cd /data/local/tmp && unzstd -q app-state.tar.zst && tar -C / -xf app-state.tar && rm app-state.tar*'`
      then `systemctl daemon-reload && systemctl restart g8-openpilot`
   5. donor trio → `system_b vendor_b product_b` **as a set** (check `sha256sum /dev/block/by-name/vendor_b`
      vs `1f37341a…` first — skip if identical). Sanity check the file whose absence caused a 90 s boot
      loop: `/mnt/v/firmware/ipa_fws.elf`
   6. `modem_b` **if the target is on stock A12** (it ships A12-era modem images; the verified combo is
      A12 vendor + A10 modem — untested otherwise)
4. **First boot**: ~60 s gadget, ~90 s UI drawn, ≤ 180 s all 16 processes green.
   `sh /data/g8-persistent/verify-after-reboot.sh`.
5. **Post-install**: install your SSH key (§4 step 13), then §4 steps 9–12 (WiFi, clock, models,
   updater) and 14 (SecOC key + fingerprint probe), then the bench test below.

Bench test before the car: cameras stream (§2.7), `pandad` reports `health()`, both model chains pass
(§1.7), clock correct after a cold reboot, WiFi associates, and a cold reboot reproduces the §4-step-15
checklist.

---

## 4. Deployment B — blank phone, every fix applied

Host prereqs: Linux, `python3`, `zstd`, `sha256sum`, `adb`, `fastboot`, `edl`/`qdl`
(`pip install docopt pyusb pyserial pycryptodome`), **no USB hub anywhere in an EDL path**, and the
artifacts in §6. `<...>` = placeholder you fill.

### 1. Unlock the bootloader
- Stock **Android 10** is required to unlock. Toggle **"Enable OEM unlock" in the Android UI** —
  `settings put secure oem_unlock_enabled 1` does *not* set the PDB flag the stock aboot checks.
- **Dump this phone's own `abl_a`/`abl_b` and keep them.** The unlock route writes
  `abl-engineering.bin`; restore the phone's originals afterwards (ABL from another device can brick
  it; anti-rollback).
- `fastboot oem unlock` answers `OKAY` instantly but waits for the on-screen confirmation.
- After unlock + stock ABL restore: `fastboot flash` works, `fastboot boot` does not, no fastbootd.

### 2. Flash the AGNOS release set (7 images)
From jefranc15's release (`AGNOS_v18.2.0_MINI.zip`, see §6): `boot_a/b`, `dtbo_a/b`, `vbmeta_a/b`,
`system_a`. `vbmeta` already carries flags = 3. Flashing only `_a` boots fine (ABL picks it).
Fastboot path or `edl … w <name>`. Verify by read-back sha256.

### 3. Put the Android 12 donor on slot `_b`
```sh
unkdz.py -f <file>.kdz -s 0 -o ./out          # → .dz (KDZ is DZ + 4096 B header, tables native-endian)
g8/tools/dz-slice-extract.py ...               # block-addressed slices, MD5 + CRC32 verified
```
Push `system_a`/`vendor_a`/`product_a` slices to the phone, verify sha256 **on-device**, then
`dd conv=fsync` into `system_b`/`vendor_b`/`product_b` and re-hash the read-back. Never stream a
partition write from the host — stage on-device. `e2fsck` the extracted `system_a` as a sanity check.
Check the mount-critical file: `/vendor/firmware/ipa_fws.elf` (missing ⇒ IPA PIL failure → kernel BUG →
90 s boot loop). `product_b` is optional; `modem_b` stays as the phone has it (A10-era is the verified
combo).

### 4. userdata must be ext4
```sh
mkfs.ext4 -F /dev/block/by-name/userdata
```
`g8-init.sh` hardcodes `mount -t ext4 … userdata /data` and exits 20 otherwise. This `mke2fs` (1.46.2)
does not understand `^feature` exclusion syntax. Never `e userdata` from EDL (108 GB UNMAP wedges the
session).

### 5. First boot
AGNOS boots to a root shell over ADB (`g8-adb.service` flips the gadget to ADB after boot; the LG kernel
labels the ADB interface protocol `03`, not `01`). Check `systemctl status g8-init` (mounts `/data` and
slot `_b` at `/opt/lg-android`), `systemctl --failed`. The pre-seed screen is intentionally dark.
`ssh` is not configured yet — expect `Permission denied (publickey)` until step 13.

### 6. Install the persistence layer
Copy `/data/g8-persistent` + `/usr/comma` scripts and the systemd drop-ins from
`avarakin/lg-g8-flowpilot` exactly as named, `chmod 755` the scripts, `systemctl daemon-reload`.
Everything here must be **idempotent** — `g8-openpilot-patches.service` runs `g8-fix-device-type.sh` on
every `g8-seed-sunnypilot` start.

### 7. Seed sunnypilot from source
```sh
git clone -b staging-tici https://github.com/jefranc15/sunnypilot-G8 sp
cd sp && git checkout dc0a31ce6740e3ec980edd2ff9ec814f41ac910c    # pinned; the branch moves
git submodule update --init          # then pin submodules to the SHAs in the repo's UPSTREAM file
git lfs install --local && git lfs pull                            # 263 assets, BEFORE anything else
git apply --check g8-snapshot/submodule-patches/*.patch && git apply ...   # msgq (ION), tinygrad (Adreno)
tar --zstd --exclude-vcs --exclude=__pycache__ --exclude=.sconsign.dblite --exclude=.pytest_cache \
    -cf /data/local/tmp/sunnypilot-v2026.002.002-g8.tar.zst .      # flat at archive root, ~394 MB
```
`git lfs pull` first or `scons` dies in `selfdrive/assets/fonts/process.py` (`load_font_data` → NULL)
and it looks like a raylib bug. `rm -rf /data/openpilot` **before every reseed** — the seeder
short-circuits on `launch_g8.sh` + `.g8_patched`. Then:
```sh
systemctl restart g8-seed-sunnypilot.service     # prints G8_SUNNYPILOT_SEED=PASS
```
Write `/data/openpilot/build.json` (chown `comma:comma`) or the manager dies with
`Exception("invalid build metadata")`:
```json
{"channel": "staging-tici", "openpilot": {"version": "2026.002.002",
  "release_notes": "<first para of CHANGELOG.md>", "git_commit": "<full sha>",
  "git_origin": "https://github.com/jefranc15/sunnypilot-G8",
  "git_commit_date": "2026-11-18T03:37:34+08:00", "build_style": "local"}}
```
Use **`staging-tici`**, not `master-tici` (47 commits behind, no recent G8 camera work).

### 8. The deviceType fix (do this before judging anything)
`system/hardware/g8/hardware.py` → `get_device_type()` must **`return "tici"`**, not `"g8"`.
Otherwise cereal's `DeviceType` enum (stops at `mici @7`) kills `hardwared`
(`capnp/schema.c++:566: enum has no such enumerant`) **and** the UI shrinks to 536×240, because
`big_ui()` = `get_device_type() in ('tici','tizi') or BIG_UI`. One value fixes both.
**Do not add `g8` to the schema** — `modeld` does `DEVICE_CAMERAS[(str(deviceType), str(sensor))]` and
would `KeyError`, and `DEVICE_CAMERAS[("tici","unknown")] = _g8_config` (IMX520 intrinsics, gated on
`G8_AGNOS=1`) would stop applying. Durable via `/data/g8-persistent/g8-fix-device-type.sh` +
`ExecStartPost` on `g8-seed-sunnypilot.service`.

### 9. WiFi — the four edits (all in rootfs `/usr/comma` + `/etc/systemd/system`)
1. `/usr/comma/g8-lg-vsm-run.sh` — prepend `/system/system_ext/apex/com.android.vndk.v30/lib64` to
   `LD_LIBRARY_PATH` (before the `vndk.current` copy). This is the fix: `vndservicemanager` needs
   `BpBinder::handle()`, renamed `binderHandle()` in A12, and the donor ships the older **vndk v30**
   `libbinder.so` that still exports it.
2. `/usr/comma/g8-lg-qcwlan-on.sh` — `printf "ON\000" > /dev/wlan` (the driver's `copy_from_user` wants
   3 bytes; a bare `printf ON` silently no-ops). Use `/dev/wlan` (char 492:0).
3. `/usr/comma/comma-init.sh` — guard `echo 1 > /sys/kernel/boot_wlan/boot_wlan`; that node does not
   exist on this kernel (an unguarded line aborts the boot script).
4. `/etc/systemd/system/g8-lg-cnss.service` — repoint `Requires=`/`After=` from
   `g8-lg-pm-proxy.service` to `g8-lg-vsm.service`, then `systemctl disable g8-lg-pm-proxy`.
   **A drop-in with empty `Requires=`/`After=` does not clear a dependency on systemd 255** — edit the
   unit file and confirm with `systemctl show -p Requires -p After`.

Then create `/data/etc/netplan` (`mkdir -p`, `chmod 755`) — `/etc/netplan` symlinks there and NetworkManager
`SIGABRT`s at `yaml_emitter_set_output_file: Assertion 'file' failed` on every startup if it is missing.
`g8-lg-pm`/`pm-proxy` staying down is correct; they are genuinely optional. Verify per §2.5.
These four edits are **lost on a `system_a` reflash** (a `/data/openpilot` re-seed does not remove them).

### 10. Clock — install the script
`/data/g8-persistent/g8-time-sync.sh` + the `20-save-on-stop.conf` drop-in on `g8-time-sync.service`
(the unit is image-shipped but ships with **no script**, so it had always failed). Semantics:
high-water mark never decreases; `--dry-run` never writes; unverified boot floor = mark − 3600 s.
Verify: reboot, then `date -u` vs the host within ±3 s and zero SSL errors in the fresh log tail.

### 11. Updater
`p.put_bool("DisableUpdates", True)` (check `/data/params/d/DisableUpdates`, not `get_bool` in the same
process — `Params` caches). `/data/openpilot` has no `.git`, so `updated` otherwise crash-loops and
nags. `/data/safe_staging` (if present from an old run) is inert — retire it out of the way.

### 12. Model artifacts (compile on-device — nothing to download)
```sh
PY=/usr/local/venv/bin/python; cd /data/openpilot
ENV="DEV=QCOM IMAGE=1 FLOAT16=1 NOLOCALS=1 JIT_BATCH_SIZE=0 OPENPILOT_HACKS=1 CACHEDB=/data/tinygrad-cache/cache.db"
PYTHONPATH=/data/openpilot $ENV $PY selfdrive/modeld/compile_dm_warp.py \
  --camera-resolution 1640x924 --warp-to 1440x960
PYTHONPATH=/data/openpilot $ENV $PY selfdrive/modeld/compile_modeld.py \
  --camera-resolutions 1928x1208 1344x760 2016x1136
```
`1640x924` is the driver sensor's **nominal** size (its buffers pad to stride 1664 / height 928) —
`modeld.py`'s `nv12_to_ext` maps nominal → padded, so it never asks for a `1664x928` warp.
`compile_dm_warp.py` is **not** in any build path (`SConstruct`'s `compile_cmd()` targets only
`compile_modeld.py` and only when the pkl is missing), so a plain `scons` build of a new camera
resolution silently produces no warp. Symptom shapes: `dmonitoringmodeld` →
`FileNotFoundError: dm_warp_1640x924_tinygrad.pkl`; `modeld` → `TypeError: 'dict' object is not
callable` because `compile_modeld.py` returns a **`defaultdict(dict)`**, so a missing key yields `{}`
instead of `KeyError`. Install the new pkl as a **single file** (delete `chunkmanifest` + both chunks or
the reader keeps re-joining stale chunks) and run `sudo -n /data/g8-persistent/test-model-chains.py` —
both chains must print OK.

### 13. SSH access
Append your key as one line to `/data/params/d/GithubSshKeys` (`chmod 644`), `systemctl restart sshd`.
Re-seed `~/.config/g8/hostkey.fp` from the new host key (`ssh-keygen -R` any stale address first).
Host keys live in `/data/etc/ssh` and change on every AGNOS install.

### 14. SecOC key + car fingerprint
Install the extracted key (`secoc_extract.py` in `26-secoc/tool/`, on-screen version
`screen_setup.py`):
```sh
ssh g8 'sudo -n python3 /data/toyota_dataflash_secoc_setup.py --step install_key --key <KEY> --reboot'
```
Then probe the car's firmware versions before any drive:
```sh
ssh g8 'sudo -n /data/g8-persistent/g8-fw-probe.sh'
```
It stops the stack, runs `pandad`, parses `carParams` and `carState` out of `sendcan`, prints the
fingerprint hit/miss against `toyota/fingerprints.py` (which versions match / mismatch / are absent per
ECU), and leaves `/data/g8-persistent/fp/` artifacts (filtered CAN log, parsed FW response table). It
refuses to run if `pandad` isn't alive. Patch `fingerprints.py` from what the car reports — guessing is
fatal. Confirm `openpilotLongitudinalControl` intent before the first engage (§2.11).

### 15. Verification checklist (cold reboot, then)

| check | pass |
|---|---|
| units | `g8-openpilot`, `g8-magic`, `g8-time-sync`, `g8-panda-usbnode`, `NetworkManager` all `active`, `g8-lg-vsm` `NRestarts=0` |
| clock | `date -u` within ±3 s of host; 0 SSL errors in the new log tail |
| WiFi | `wpa_state=COMPLETED`, DHCP lease, association survives reboot |
| models | no `Traceback` in fresh `/data/g8-openpilot.log`; `test-model-chains.py` both OK |
| cameras | road + driver frames decode (§2.7); `G8_AGNOS=1` intrinsics in the log |
| panda | `health()` returns ~28 fields; auto-flash LED sequence clean |
| disk | `df /` has rootfs headroom (journald capped at 32 MB), `/data` ~15 % |
| car | `carParams` shows `TOYOTA_SIENNA_4TH_GEN`; SecOC `sync`/`protected` counters climb |

---

## 5. Hard rules

1. **"Power on first, plug second."** Plug the OTG/charging cable into a *powered-off* G8 while it is
   docked → the ABL shows the **fastboot menu and nothing else**. It is an ABL input-selection rule, not
   corruption. Exit: unplug, long-press Power, power back on. This single condition caused both
   "fastboot lockout" scares.
2. **Never EDL-erase / `e userdata`.** The 108 GB UNMAP wedges firehose ("USB Overflow",
   "Mode detected: error"). Invalidate the FS with a bounded zero-write or `mke2fs`.
3. **EDL needs a direct motherboard USB port.** A VIA USB 2.0 hub (`2109:2822`) causes an indefinite
   Sahara `HELLO_RESP` loop. An aborted large read also wedges the session → full power cycle (hold
   Power 20–30 s unplugged). Guard large reads with `ulimit -f` via `preexec_fn`.
4. **Never flash another phone's `abl`** and never touch `xbl/tz/hyp/keymaster/devcfg/qupfw` or identity
   partitions (`sid_*`, `persist`, `modemst*`, `secdata`, `devinfo`, …). ABL is unflashable unlocked.
5. **`09-a12-fresh/donor-flash-map.json` contains `sid_a`, `sid_b`, `carrier`, `els`** — never run that
   map naively; it would overwrite the phone's provisioned identity.
6. **`fastboot` without `timeout` wedges the session** — a hung `getvar` leaves a zombie holding the USB
   interface. `timeout 15 fastboot …` + `pkill -9 -x fastboot` between attempts; never poll USB identity
   in the same command as an unbounded fastboot/adb call.
7. **`rmmod qcserial` is not enough** — it auto-reloads via modalias:
   `/etc/modprobe.d/blacklist-qcserial.conf` with `blacklist qcserial` + `install qcserial /bin/false`.
8. **Fastboot-menu loop** → flash `assets/boot_a_AGNOS-R2.img` (this skill dir) to `boot_a` and reboot
   (§2.1 "Stuck-in-fastboot recovery"). Do NOT try `fastboot boot`, EDL, or TWRP for this — the
   known-good boot image alone fixes it in ~1 min.
8. **Never `reset(enter_bootloader=True)` on an external panda** — the ST system bootloader never
   enumerates USB without BOOT0 and the device is gone until a power cycle. `enter_bootstub=True` is the
   safe door.
9. **Check `df /` before writing to the rootfs** — AGNOS `system_a` ships ~100 % full; `cat >` leaves a
   0-byte file. Cap journald (`/etc/systemd/journald.conf.d/90-cap.conf`, `SystemMaxUse=32M`).
10. **systemd strips quotes inside `ExecStart`/`ExecStartPost`** — put logic in a script under
    `/data/g8-persistent/` and call `ExecStartPost=/bin/bash /path.sh`; confirm with `systemctl show`.
11. **NetworkManager**: configure WiFi by keyfile + `restart NetworkManager`. `nmcli connection add` /
    `device wifi connect` have aborted NM on this image (the abort happens *after* the keyfile is
    written, leaving a half-adopted connection). Missing `/data/etc/netplan` ⇒ SIGABRT every boot, and
    WiFi *appears* fine during the loop because `wpa_supplicant` holds the association.
12. **`pkill -f` matches its own ssh command line** — use bracket patterns (`'opi[d].py'`). Same class of
    bug: shell membership tests on appended space-lists need the **haystack** padded
    (`case " $HAVE " in *" $n "*)`), and sysfs `idVendor` has **no `0x`**.
13. **libusb node paths must be zero-padded** (`/dev/bus/usb/%03d/%03d`) and the keeper must match
    **`idVendor` only** — after `enter_bootstub` the panda re-enumerates at a new bus/device address
    mid-flash. Delete nodes only after two consecutive absent polls.
14. Run `camerad` as **`comma`**, one instance; a second dies at `spectra.cc:219 Assertion 'video0_fd >= 0'`,
    root fails the PubSocket bind on `/dev/shm/msgq_*`. `setsid` instances outlive ssh — `pkill` first.
15. **Never conclude "the kernel blocks it" from a probe failure** on this device — twice the fault was
    the probe (non-padded path; a space-list membership test missing its first element). Prove the
    kernel side with a raw `os.open()` + URB round-trip first.
16. Stock A10/A12 **cannot boot** here: stock first-stage `init` compares `ro.boot.vendor.lge.opid`
    against `<OP>/totc.cfg` (`OPID Mismatched!`) and a caller treats it as fatal. AGNOS/A17 ship their
    own init, so **OPID is irrelevant for non-stock Android** — don't chase it.
17. `avbtool`: algorithm names UPPERCASE (`SHA256_RSA2048`); `add_hash_footer` has no `--description`
    and needs `partition_size ≥ image + 262144`; hash is `SHA256(salt || data)`. TWRP bootimg here uses
    **pagesize 4096** (not 2048).
18. CLI download blocks are environmental, not bugs: SourceForge and mega.nz hard-block this host
    (Cloudflare), XDA attachments sit behind bunny-shield JS, `lgrom.com` is captcha-gated. AndroidFileHost
    works from CLI **with a `fid`**; large Drive files need `gdown` (plain curl hits the virus-scan page).
19. Do not run `adb kill-server`/`adb start-server` while the device is in EDL — it wedges `usbmon`
    capture and fake EDL devices.
20. `sudo` here: pipe the password carefully (pam_faillock locks `alex` after 3 failures;
    `faillock --user alex --reset`), host is not in `dialout` so `/dev/ttyACM0` needs sudo.
    (adb shell on AGNOS is already root — don't `sudo` from adb, it just truncates files via stray `tee`.)
21. **Never select a model bundle in the sunnypilot Models UI on the G8** (and don't delete the driving
    chunk trio as a permanent fix — the boot scons build puts it back). The stock chunks hijack
    `read_file_chunked` and crash-loop `modeld` (0 % calibration). Protections: §1.7 defences 1–4.
    The seeded `dmonitoring_model_tinygrad.pkl.chunk01of01` pair is **legitimate** — only `driving_*`
    chunks are pollution.
22. The 4-digit year in `ls` output means the clock is wrong, not the file. Verify with
    `g8-time-sync.sh status` before doing clock-dependent forensics (mtime sleuthing on a drifted clock
    is worthless — it cost a long detour on 2026-12-04).

---

## 6. Artifacts, repos, registries

**Host working dir**: `~/Projects/lg-g8-flowpilot/` (numbers are the order things happened):
`01-stock-firmware` (A12 images + XMLs) · `02-unlock` (`UNLOCK-GUIDE.md`, `firehose.elf`, original
ABL/boot/vbmeta) · `05-a12-stock/slices` · `06-sunnypilot` (`system_a.img`, `boot_{a,b}.img`, flash
XMLs) · `07-donor/bootchain` (42 bootchain images, manifest w/ sha256+LUN+sector) · `09-a10-restore/chain` ·
`11-twrp` · `12-gpt` · `15-identity` (genuine `sid_a/b`, `persist`, `modemst1/2`) · `17-op/totc.cfg.*.orig` ·
`18-a17/working-backup` · `19-g8revival/sp` (the clone) · `22-usbhost` · `23-camera` (+ `raw/`, `analysis/`) ·
`25-backup` (kit staging) · `26-secoc` (tool + session logs) · `27-r2upgrade` (R2 flash kit:
`r2/{system_a.img,SHA256SUMS.txt,g8-persistent.tar.gz}`, `boot_a.AGNOS.img`, `backup/` pre-R2 dumps,
`phone-tree/` mirror, **`UPGRADE-NOTES.md`** = R2 changelog incl. our 6-file delta table) · `19-g8revival/persistent/` (host mirror of
the out-of-tree protections: `g8-model-dir-guard.sh`, `g8-openpilot-patches.py`, GPS
`g8-qmi-loc.c`/`g8-qmi-loc`/`g8gpsd.py` (§1.12), `g8-openpilot.service.d-50-model-dir-guard.conf`,
`model-artifacts/driving_tinygrad.pkl` 80 752 416 B
sha256 `286392ee77e08cbe5d93f509502652f3cbe565698c69838b3822bdf4f5d8ba60`) · `tools/` (scripts below) · `tools/HASHES.txt`
(62 lines: all image hashes + EDL/Sahara log provenance).

**On-device**: `/data/g8-persistent/` (scripts: `g8-time-sync.sh`, `g8-secoc-screen*.sh`,
`test-model-chains.py`, `bench-model-chains.py`, `g8-fw-probe.sh`, `restore-panda-fw.sh`,
`g8-fix-device-type.sh`, `verify-after-reboot.sh`, `g8-model-dir-guard.sh` (model-chain guard, §1.7),
`g8-openpilot-patches.py` (patch guard, 12 patches: sensord, UI×2, `LOCATIOND_IMU_FRAME` (§1.13),
`G8GPSD` (§1.12), `LOCATIOND_GPS_OFFSET` (§1.12, rebuilds `locationd`), `MODELS_MANAGER`, `MODEL_SCONSCRIPT`, `AUDIO`, `BATTERY_WIDGET`, `WIDE_CAM`, `DMS_RATE`;
§1.7+§2.2b+§7) + `logtools/` (drive-log scan scripts), `battery_status.py` (sidecar source for the on-road battery pill —
the guard copies it into `selfdrive/ui/onroad/`; newer sunnypilot UI is **Python + pyray**, patchable
without compiling: `selfdrive/ui/onroad/`, the old `selfdrive/ui/qt` C++ tree is gone),
`panda-fw/`, `time-sync/`, `fp/`, `model-artifacts/`, `logs/`, backups) · `/data/g8-wifi-fix-backup/` (pre-fix WiFi scripts) · `/data/local/g8-stage/boot_a.img`.

**Scripts in `tools/`**: `flash-sp.sh` (7 image writes + verify), `flash-a12.sh` (vendor set to `_b`),
`dz-slice-extract.py`, `dz-extract.py`, `gpt-scan.py`, `mk-twrp-boot.py`, `opid.py`, `restore-a10*.py`,
`edl-clearlog.sh`/`edl-readlog.sh` (Sahara log), `g8-time-sync.sh`, `g8-fw-probe.py`/`.sh`,
`gen_fontdata.py`, `make-manifest.sh`, `stage-backup.sh`, `donor-abi-check.py`,
`kdzutils-py3/` (py3 port), `gdown-venv/`, `edl-venv/`.

**Secrets** — never in git, all in `~/secrets.sh` (chmod 600): `SIENNA_SECOC_KEY`, `OPENWRT_24G_SSID`,
`OPENWRT_24G_PASS`, `ROUTER_ROOT_PASS`, `GDRIVE_SHEET_CREDENTIAL`, `HF_TOKEN`.

**Downloads registry**

| file | Drive ID | sha256 |
|---|---|---|
| Android 17 ROM (TWRP-flashable ZIP) | `1ZiLUTsWKC3QzpMobgaOVD8t7y-EesXjv` | `79be571cab02ed09fbe71b63cf051bc59700d392604c45b71674e639f6f0b757` |
| MindTheGapps 17.0.0 | `1jpV80h-r5KmVCI3JCuk65AyIVPA8AO3M` | `dcc32c5f34d14e8e11fed2862f40de1cd7cfc0c31d72de25e143f1c8c1112078` |
| TWRP-3.7-alphaplus-touchfixed.img (47 820 800 B) | `1AjNvMBLu1cJrW1vojYmRDXjTSSLDiUZB` | `40f0f7d0f77a7a847621c1d82fafa6430f8a469c98cb6b8ab87c373696b84c62` |
| microG Installer Revived v4.2.0 (KSU/Magisk) | `1Kg4bx_UEyRhCCCJwuaeO0XmeG-Jdh-gh` | — |
| microG Aurora/Companion pack | `19jz-wUjX60UDjZZB3imKcHHEA_p-HbzV` | — |
| microG PlayStore variant | `1ABENjOK0l5WnKKnMPuwkuKoaor-rpgJm` | — |

Fetch: `tools/gdown-venv/bin/gdown 'https://drive.google.com/uc?id=<ID>'`.

Other sources: AGNOS/sunnypilot releases
<https://github.com/jefranc15/sunnypilot-G8/releases> (`AGNOS_v18.2.0_MINI.zip` ≈ 2.1 GB +
`AGNOS_v18.2.0_MINI.tar` ≈ 16.8 MB — the **tar** is what `g8-seed-sunnypilot.service` expects at
`/data/local/tmp/AGNOS_v18.2.0_MINI.tar`; the release is `v18.2.0` with no `-g8` suffix, unlike the
service's default path) · donor QFIL sector backup, 8.19 GB ZIP / 16.56 GB of dumps (Boost/LAO A10 G8),
AndroidFileHost stable fid `14655340768118473749` (the `?action=download&download_id=…` form is a
one-shot token) · Android 17 ROM XDA thread #4810598 (author *LongBelVL*, tagged `[UNTESTED]` — our
flash is the first successful data point) · LineageOS 21 for alphaplus (maintained route, superseded
here) · LG stock KDZ index <https://lgrom.com> (browser only).

**Repos**
- `avarakin/lg-g8-flowpilot` (private) — our docs + scripts; push over HTTPS (`gh auth setup-git`, no
  GitHub SSH key on this box).
- `avarakin/sunnypilot-G8-tracking` (**public**) — our openpilot-tracking fork of jfrank's tree; the
  phone's `/data/openpilot` worktree pushes to branch `g8-local` (tip `db0c6cb1b`). Merge policy
  (analysis 2026-12): do **not** merge upstream sunnypilot `master-tici` into jfrank's branch.
- **R2 system source**: https://github.com/jefranc15/sunnypilot-G8 — releases page
  https://github.com/jefranc15/sunnypilot-G8/releases, tag **`AGNOS-18.2-G8-R2`** (= `dc0a31ce6`,
  `staging-tici` tip). R2 assets: `system_a.img`(+`.zip`), `boot_a.AGNOS.img`,
  `g8-persistent.tar.gz` — the copies we flashed are in `27-r2upgrade/` with `SHA256SUMS.txt`.
- `avarakin/sunnypilot-G8` (private mirror of jefranc15) — **read-only, we push nothing into it**.
  Provenance: branch `staging-tici` pinned `dc0a31ce6740e3ec980edd2ff9ec814f41ac910c`; submodule SHAs in
  the repo's `UPSTREAM` file. GitHub forks do not carry LFS storage — cloning still needs his endpoint.
  It supports **tici only** and needs AGNOS: `openpilot/common/prefixes.py` resolves
  `OPENPILOT_PREFIX == "tici"` ⇒ `/usr`/`/data`.
- `Bk2ol/tsk_extraction_by_can_log` — SecOC extractor (terminal-only upstream; our pyray front end is
  new-files-only in `26-secoc/tool/` so it stays PR-able).

**Android 17 side** (installed on `boot_b`, kept as the phone's Android half): the ROM ZIP is a TWRP
`update-binary`, not an A/B OTA — it writes the **active slot only** (from `ro.boot.slot_suffix`, falling
back to `/proc/cmdline`) except `vbmeta`/`dtbo` which go to **both** slots; hardcoded G8 sizes; zero-fills
then writes ≤64 MiB segments; does not touch identity partitions or wipe userdata.
`can't create /proc/self/fd/3` during install is cosmetic (toybox sh lacks `/proc/self/fd/N`).
This build is `userdebug` + test-keys + permissive SELinux ⇒ **not** Play-Integrity clean (banking apps
complain; fixable only with Magisk/Zygisk or a signed build). To install: push the ZIPs to `/data/media/0/`,
unpack only `META-INF`, then `sh META-INF/com/google/android/update-binary 3 1 <zip>`, then verify
**by read-back sha256**, not by log output. Slot switching (`_a` FlowPilot ↔ `_b` A17) is still untested:
try TWRP fastbootd `fastboot --set-active=a`, else write the AOSP `bootloader_message` into `misc`.

---

## 7. Not working / still open

| item | state | next step |
|---|---|---|
| `paramsdTemporaryError` / soft-disables from bad roll | **fixed 2026-12-06** — double IMU axis remap (G8 sensord `[-z,-y,-x]` + stock `locationd`, an involution) left `locationd` on the raw SSC frame: pitch ≈ 85–90° ⇒ gimbal-locked roll ⇒ `liveParameters.valid=False` for 10 % of a drive. `LOCATIOND_IMU_FRAME` patch skips the second remap (§1.13); route-19 replay → 0 invalid frames, 0 bursts | confirm on the next drive: `livePose` pitch ≈ −3°, `liveParameters.valid` never false, no `paramsdTemporaryError` |
| LTA + SecOC under torque | key installed and verified with the car awake; **never proven under load** | the drive in §2.11 |
| `fingerprints.py` for this car | probe tool ready, not run | `g8-fw-probe.sh` at the car |
| GPS/GNSS | **working 2026-12-06**: `g8gpsd` → QMI LOC (svc 16) over QRTR **node 0** → `gpsLocation`, consumed by `locationd_llk`. Source is `/data/g8-persistent/{g8-qmi-loc.c,g8-qmi-loc,g8gpsd.py,g8lib/libqmi-glib.so.5}`; installed into the tree by the patch guard, manager entry `PythonProcess("g8gpsd", ..., g8gps)`, and `qcomgps` disabled on G8. Bench: 1 Hz fixes, hacc ≈ 3.5 m, 9–13 sats, all LLK sanity gates pass; real `locationd_llk` consumes it with `status=valid`, `ttff≈1 s` and **steady `gpsOK`** (413/418 samples, only startup false) via a G8-only 0.0 s QMI sensor-time offset (`LOCATIOND_GPS_OFFSET`, rebuilds `locationd`). Pitfalls: **node 0 not 1** (`Internal` on every allocation = wrong node), the image's default libqmi `5.11.0` has no QRTR symbols (use the persisted `5.10.0`), and the boot guard must force-relink `locationd` because SCons is content-addressed. Still needs a drive: TTFF, heading/vertical-speed sign, mapd `valid` | no known blocker; USB u-blox remains the fallback. RTC unchanged: qpnp-rtc ioctl ENOTTY stands, `g8-time-sync.service` covers it |
| `car_voltage` | always `0.00`; auto-power-off since suppressed (`DisablePowerDown=1`, §1.10 note) — phone stays live after IG-off, power off manually before long absences | fix the panda battery read (then reconsider re-enabling power-down) |
| `micd` / `soundd` (audio) | **root-caused 2026-12-05**: AGNOS kernel exposes **no ALSA card** (`/dev/snd` absent, `/proc/asound/cards` empty) — the SM8150 audio path needs ADSP + AGM/audioreach userspace orchestration that Android init performs and the chroot never starts (ADSP is even OFFLINING). The vendor **`.ko`s (33 in `vendor_b:/vendor/lib/modules`) are irrelevant**: verified 2026-12-05 that the running kernel Image **already has the full audio stack built-in `=y`** (`wcd934x`/`tfa9872`/AFE/APR/`msm_asoc_machine_probe`; same in LOS-21's kernel — see `29-loskernel/`), and the LG dtbo has the machine nodes too. `lsmod` empty & vermagic skew are red herrings. `CONFIG_SND_USB_AUDIO=y` built-in. Disabled via patch guard (`G8_AUDIO_DISABLED` in `process_config.py`); engagement no longer blocked. **Alerts are visual-only now.** | cheap: USB speaker/DAC dongle (card appears on plug-in, `aplay -l`, then re-enable the sound path); experimental: `echo 1 > /sys/bus/msm_subsys/devices/subsys<N>/restart` for adsp then re-check `/proc/asound/cards` (zero-flash bench poke); module rebuild NOT needed |
| "Openpilot Unavailable / Low Communication Rate" popups | **fixed 2026-12-05, TWO causes** — (1) selfdrived required never-published `wideRoadCameraState` (2-camera device) → guard patch `WIDE_CAM` ignores it; (2) the real survivor: tinygrad dm model HW-capped at 13.37 fps — **`driverStateV2` AND
`driverMonitoringState`** both declared 20 Hz (band [16,24]) → dms published `valid=False`
forever (dmonitoringd stamps its own `all_checks()` incl. driverStateV2) → `all_valid` fail in
selfdrived. Guard patch `DMS_RATE` sets **both** services.py entries to 13 (band [10.4,15.6],
watchdogs intact). **Live proof recipe**: `with log.Event.from_bytes(sock.receive()) as m:
m.valid` → must be True; msgq `receive()` returns raw bytes in this fork. **SubMaster trap**: valid band = nominal `[0.8x, 1.2x]`, not nominal-tolerance; a service publishing *below 0.8x its services.py frequency soft-disables engagement forever.* | confirm on next drive: no popup + actual ENGAGE (scan recipe §2.2b); if dm model ever exceeds 15.6 fps avg, bump the 13 again |
| IMX363 colour | real green cast (AWB/CCM untuned; IMX520 covered by `G8_COLOR_CAL_V1`) | white-paper neutral point, AWB on/off A-B |
| Driver camera orientation | road + driver both mode-select `0x0101=0x03`, ~180° apart; DM may see upside-down faces | IMX520 `0x0101=0x00`, or rotate in warp |
| Third camera (IMX351) | code complete, never launched (`camera_num=0`/`PHY_0` collides with ROAD) | needs `PHY_1` |
| Boot time | ~105 s to UI; `local-fs` gated by `dev-sdaXX.device` units at ~36 s; wlan prestart burns 20 s on `dev-wlan.device` | fast-fail the wlan units; investigate UFS device-unit settle |
| SIM / cellular under A17 | never tested | the real identity proof (`sid`/`persist`/`modemst*` untouched) |
| lateral quality / paramsd | **every drive so far: night + unmarked residential roads** — model emits phantom lanes, paramsd angle offset oscillating (−2.35°…+1.31°, stiffness 1.00→0.93, zero valid learning windows); controller tracks model within 0.007 g → **not a steering-tuning fault, do not touch torque params yet** | one daytime drive on a marked road, then re-measure paramsd trend before any lateral change |
| modeld GPU vs CPU | unresolved (§1.11) — GPU inference would free CPU headroom (e.g. DM model at full rate) | onroad probe recipe in §1.11 |
| `encoderd` / "camera" encoders fail, `/dev/video33` open → **ENOMEM**, subsys6 stuck OFFLINING | **FULLY SOLVED 2026-12-06 — NOT the kernel.** Root cause: kernel firmware_class search path is set (`/sys/module/firmware_class/parameters/path` = `/data/g8-firmware-merged-static`) but jfrank's R2 image never STAGES venus files there. kmsg: `subsys-pil-tz aae0000.qcom,venus: venus: Failed to locate venus.mdt(rc:-11)` + `firmware venus.mdt: _request_firmware_load: state wait timeout rc=-2` (each open attempt = 30 s stall then `msm_vidc_open()` returns NULL → v4l2 layer maps to -ENOMEM). Discovery required reading `/dev/kmsg` directly — `dmesg` on this kernel returns ONLY blank records (syslog syscall broken; see §1.5 logs row). Fix: `sudo cp /vendor/firmware_mnt/image/venus.mdt /vendor/firmware_mnt/image/venus.b0[0-4] /data/g8-firmware-merged-static/` → open OK in 0.1 s, venus ONLINE, HFI PM handshaking. Persists (=/data). Encoderd re-enabled (commit `69cdc9418`, delta back to 6 files). Only venus was locate-starved in ring. NOTE kernel driver = LG `msm_vidc.c`/`msm_v4l2_vidc.c` (source mirror: github LineageOS/android_kernel_lge_sm8150, nodes: video32=venus_dec 33=enc 34=cvp via sysfs `link_name` attr — `name` is empty by design; video35 unnamed) | **Fixed-then-field-test 2026-12-06.** BENCH VERDICT (dummy onroad, no panda): segment 0 encoded fully — 74 MB `fcamera.hevc` 2016×1136 (~10 Mbps) + `qcamera.ts`, venus pil-booted live; BUT at segment rotation the encoder wedges: kernel storm `msm_vidc: err: qbuf cache ops failed: OUTPUT:` (~2000/s), encoder stops progressing, loggerd logs `roadEncodeData: dropping frame, queue is too large` (graceful — no popup, driving unaffected). Wedge is kernel-side; recovery = `echo aae0000.qcom,venus > /sys/bus/platform/drivers/subsys-pil-tz/{unbind,bind}` (works as root; after unbind the subsysN index renumbers — re-read `name`). Frames were black (dark bench) — content quality TBD in daylight. DECISION: accept + field-test in car; if it wedges after ~1 min that's cosmetic (dashcam-only). Teardown recipe that fully cleared bench state: stop `g8-bench-pandastates` unit, rm drop-in `90-bench-dummy.conf` + `/data/local/tmp/g8_dummy_panda_states.py`, `p.remove('CarPlatformBundle')`, restart openpilot. P2 LOS boot swap no longer needed for encoder. If a reflash of jfrank's rootfs wipes /data/g8-firmware-merged-static, re-copy the 6 venus files. For future audio work: `adsp.mdt` (+b*) also sits on firmware_mnt and is NOT staged — expect the same fix pattern if audio needs ADSP |
| "Camera Malfunction / driverCamera → Reboot Your Device" (engage blocked) | **fixed 2026-12-06 (P1)**: R2 rootfs baked `g8-openpilot.service.d/main-wide-only.conf` with `DISABLE_DRIVER=1` (absent in R1) → `hw.h .enabled=!getenv(...)` → camerad never opens IMX520 → `driverCameraState`+`driverMonitoringState` starve → hard alert every onroad (also root cause of old `driverMonitoringState` commIssue alerts). Fix: line commented out in drop-in (marker `G8_DRIVER_CAM_REENABLED`, original saved as sibling `.G8_DRIVER_CAM_REENABLED`); verified 300 driverCameraState/10s offroad. NO boot-restore re-creates it (baked in image) — but re-flashing jfrank's rootfs reintroduces it | on next drive: no popup, DMS engaged; add to jfrank bug list |
| kernel-source project | **demoted 2026-12-05 — building not needed.** Audio drivers already built into running kernel (blocker = ADSP startup). Remaining kernel upside (RTC ioctl, QRTR/GPS) obtainable by **borrowing LOS-21 prebuilts** (`download.lineage.microg.org/alphaplus/` serves boot/dtbo/zip; kernel `4.14.355-openela-perf+`, maintained, sha256-verified copies in `29-loskernel/`) | prototype repack (LOS kernel + AGNOS ramdisk/dtb, pure-python v2 repack recipe in `29-loskernel/README.md`) built offline, **NOT flashed** — camera-HAL risk demands full bench triage; USB audio + USB GNSS remain the pragmatic paths; one-shot `fastboot boot` signature-blocked, flash `boot_a` only (boot backups held) |
| `avarakin/sunnypilot-G8` GitHub transport | was disabled once ("Your repository is disabled"), works now | — |
| Public write-up | XDA reply in thread #4810598 pending | — |

## 8. Model + bench state (2026-12-05 late night)

- **POP Model v2 is the ACTIVE driving model.** `models/driving_tinygrad.pkl`
  = POPv2 (md5 `117c401f9946bddeca52fb2fed1b34cd`); old G8 pkl preserved as
  `driving_tinygrad.pkl.G8_BACKUP`. Road sensor runs **1928x1208** via
  drop-in `road-1928.conf` (`G8_ROAD_1928=1`). modeld adapter tag
  `G8_COMMUNITY_PKL_V1` (fork commit `613c42829`) handles the community
  dict-pkl interface (`jits[(w,h)] = {warp_enqueue, run_policy}`,
  metadata key `policy`; both jits need the FULL kwarg set or
  `JitError: args mismatch`). Revert recipe: `28-models/POPV2-DEPLOY.md`.
- **The phone pushes `g8-local` directly now**: deploy key `g8-phone-deploy`
  (repo key id 172248497, write), private key
  `/data/g8-persistent/g8-phone-deploy`, wired via
  `git config core.sshCommand` (UserKnownHostsFile=/data/g8-persistent/known_hosts,
  StrictHostKeyChecking=accept-new). No more git-bundle relay.
- **Host project dir is a git repo**: `avarakin/lg-g8-flowpilot` (private),
  deny-all `.gitignore` + explicit text allow-list; all images/pkls/cpios
  (≈19 GB) intentionally off-remote.
- modeld with no car CAN sits blocked at `params.get("CarParams", block=True)`
  — looks dead, is idle. `pip install py-spy` into `/usr/local/venv`,
  `sudo py-spy dump --pid` distinguishes hang vs crash-loop instantly.
- camerad/modeld only run **onroad**; onroad switch = manager reading
  pandaStates. Bench: `scripts/dummy/g8_dummy_onroad.py` (drop-in MUST be
  `zz-dummy-honda-e.conf` — drop-ins merge in filename order so `block-…`
  would override `90-…`; sets `BLOCK=pandad` so a parked real panda can't
  veto onroad).
- Dummy publisher capnp facts (this fork): union member `can` (not
  canMessages), payload field `dat`, list unions need
  `new_message('can', size=N)` (elements preallocated, no `.add()`),
  `CanData.src` not `.bus`, PandaState has no `safetyState`, `faults` is a
  List. Publisher persisted at `/data/g8-persistent/g8_dummy_honda_e_publishers_v3.py`.
- Bench validated: 1928x1208 @ 20 Hz under the unit, zero stall-watchdog
  events, POP pkl + adapter load clean (py-spy confirmed line 236 wait).
  modelV2 first output pending first real-car connect (card → CarParams).
- **Params ownership bomb**: any root-side `params.put*` (e.g. dummy-onroad
  restoring `AlphaLongitudinalEnabled`) leaves the file root:root 600 →
  manager's `save_bootlog` copytree Errno-13 crash-loops the WHOLE stack
  (symptom: onroad processes start then everything dies). Fixed in
  `4e9773aea` (dummy chowns back). Diagnose: `sudo find /data/params/d -user root`.
- Old-vs-POPv2 live bench: identical 20 fps/0 drops; exec 21.7 vs 22.5 ms —
  POPv2 effectively free (`28-models/POPV2-vs-OLD-BENCH.md`).

## 9. qlog analysis schema gotchas (this fork; learned 2026-12-06)
- Onroad events are a top-level qlog **message type `onroadEvents`**
  (`m.onroadEvents` = `List(OnroadEvent)`, use `e.which()`). They do NOT
  exist on `selfdriveState` or `controlsState` (no `events` field there).
- `carState.steeringPressed` — NOT `steerPressed`.
- `driverMonitoringState`: no `isDistracted`; use `alertLevel != "none"`.
- `selfdriveState`: has `state/enabled/active/engageable/alertText1/2` only.
- `controlsState` exists but carries no events list in this schema.
- `/dev/null` on this phone can get replaced by a root-owned regular file
  (observed: 275 KB file). Symptom: every `2>/dev/null` in ssh bash prints
  `bash: /dev/null: Permission denied` and fills. Fix:
  `sudo rm /dev/null && sudo mknod /dev/null c 1 3 && sudo chmod 666 /dev/null`.
