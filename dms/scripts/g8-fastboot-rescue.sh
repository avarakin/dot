#!/usr/bin/env bash
# g8-fastboot-rescue.sh — fix the LG G8 fastboot-menu loop by flashing known-good boot_a.
# A plain `fastboot reboot` is USELESS — the phone loops straight back to the fastboot menu.
# So: flash immediately (md5-gated). Verified 2026-12-19. Usage: g8-fastboot-rescue.sh
set -u

IMAGES=(
  "$HOME/g8-recovery/boot_a_AGNOS-R2.img"
  "$HOME/.agents/skills/lg-g8-flowpilot/assets/boot_a_AGNOS-R2.img"
  "$HOME/dot/dms/.agents/skills/lg-g8-flowpilot/assets/boot_a_AGNOS-R2.img"
)
MD5_GOOD="9e3808afdb7fb6804f7447c127f38f19"

BOOT_IMG=""
for f in "${IMAGES[@]}"; do
  [ -f "$f" ] && BOOT_IMG="$f" && break
done

echo "fastboot devices:"
DEVS="$(timeout 8 fastboot devices 2>/dev/null)"
echo "${DEVS:-none}"
if [ -z "$DEVS" ]; then
  echo "No fastboot device visible."
  echo "If the phone is on the ABL fastboot menu and nothing shows here,"
  echo "reseat the USB cable (direct port, not the hub)."
  exit 1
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

echo "Flashing $BOOT_IMG (md5 verified: $ACTUAL)"
time timeout 120 fastboot flash boot_a "$BOOT_IMG" || {
  echo "flash failed; if the device vanished mid-write, reseat and re-run"
  exit 1
}
timeout 15 fastboot reboot
echo "Rebooting — AGNOS UI should appear in ~105 s."