#!/usr/bin/env bash
# g8-fastboot-rescue.sh — fix the LG G8 fastboot-menu loop (verified 2026-12-05).
# Usage: g8-fastboot-rescue.sh [--flash]
# Default mode: detect + try plain reboot. --flash also flashes the known-good boot_a.
set -u

IMAGES=(
  "$HOME/g8-recovery/boot_a_AGNOS-R2.img"
  "$HOME/dot/dms/.agents/skills/lg-g8-flowpilot/assets/boot_a_AGNOS-R2.img"
)
MD5_GOOD="9e3808afdb7fb6804f7447c127f38f19"

BOOT_IMG=""
for f in "${IMAGES[@]}"; do
  [ -f "$f" ] && BOOT_IMG="$f" && break
done

list_devs() { timeout 8 fastboot devices 2>/dev/null; }

DEVS="$(list_devs)"
if [ -z "$DEVS" ]; then
  echo "No fastboot device visible."
  echo "If the phone is on the ABL fastboot menu and nothing shows here,"
  echo "reseat the USB cable (direct port, not the hub)."
  exit 1
fi
echo "fastboot devices:"; echo "$DEVS"

if [ "${1:-}" != "--flash" ]; then
  echo; echo "Trying plain reboot first (accidental entry is common)..."
  timeout 15 fastboot reboot && echo "reboot sent — if it loops back to the fastboot menu,"
  echo "re-run with: g8-fastboot-rescue.sh --flash"
  exit 0
fi

if [ -z "$BOOT_IMG" ]; then
  echo "ERROR: known-good boot image not found (looked in ~/g8-recovery and skill assets)."
  exit 1
fi
ACTUAL="$(md5sum "$BOOT_IMG" | awk '{print $1}')"
if [ "$ACTUAL" != "$MD5_GOOD" ]; then
  echo "ERROR: md5 mismatch on $BOOT_IMG ($ACTUAL)."
  echo "Expected $MD5_GOOD — refusing to flash."
  exit 1
fi

echo "Flashing $BOOT_IMG"
time timeout 120 fastboot flash boot_a "$BOOT_IMG" || {
  echo "flash failed; if the device vanished mid-write, reseat and re-run"
  exit 1
}
timeout 15 fastboot reboot
echo "Rebooting — AGNOS UI should appear in ~105 s."
