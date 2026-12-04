---
name: ha-lab
description: >-
  Manage the Home Assistant automation stack running on the "lab" machine
  (HA, zigbee2mqtt, mosquitto, Frigate). Use when asked to check, restart,
  debug, or reconfigure the smart-home stack, Zigbee devices, MQTT, camera
  feeds, HA config/entity issues, or the lab router/APs. Covers SSH access,
  container operations, config paths, Zigbee mesh facts, and troubleshooting
  recipes. Credentials come from ~/secrets.sh — never hardcode them.
---

# ha-lab — Home Assistant stack on "lab"

All commands run **from this machine (ws)** against the remote `lab` host.
Before anything, load credentials (they live in `~/secrets.sh`, chmod 600,
scp-synced by the syncdot skill, **never in git**):

```sh
source ~/secrets.sh   # provides LAB_SSH_PASS, ROUTER_ROOT_PASS, AP_ROOT_PASS, MQTT_USER, MQTT_PASS
```

## Access

| Host | Address | Auth |
|---|---|---|
| lab (the stack host) | `lab` (Tailscale) → fallback `192.168.1.150` (LAN) | `alex` / `$LAB_SSH_PASS` |
| WAX206 main router (OpenWrt 24.10.2) | `192.168.1.1` | `root` / `$ROUTER_ROOT_PASS` |
| R6220 AP (OpenWrt 24.10.2) | `192.168.1.4` | `root` / **`$AP_ROOT_PASS`** (different!) |

```sh
SSH="sshpass -p $LAB_SSH_PASS ssh -o StrictHostKeyChecking=no alex@lab"
```

**Critical SSH quirks:**
- lab's login shell is **fish** — always run multi-line scripts as `ssh ... 'sh -s' <<'EOF' ... EOF`.
- Tailscale hostnames break after incidents ("node key has expired" / logout). If `ssh alex@lab` times out but `tailscale ping lab` works, use LAN IP `192.168.1.150`. Check `tailscale status` on both ends; a logout needs interactive `tailscale up` (ask the user).
- Routers run dropbear: password auth only (`sshpass -p $ROUTER_ROOT_PASS ssh -o PreferredAuthentications=password -o PubkeyAuthentication=no root@192.168.1.1`). BusyBox on R6220 lacks `paste` — use `awk`.
- lab sudo: `echo "$LAB_SSH_PASS" | sudo -S <cmd>` (passwordless not configured).

## The stack (all Docker on lab, network `docker_default`)

| Container | Notes |
|---|---|
| `homeassistant` | **host networking** → talk to peers via `127.0.0.1` or container DNS, never hardcoded LAN IPs |
| `zigbee2mqtt` (2.10.1) | ConBee II coordinator via USB extension |
| `mosquitto` | MQTT broker :1883, creds `$MQTT_USER` / `$MQTT_PASS` |
| `frigate` | 6 cameras; recordings on `/data2tb/frigate` (btrfs, UUID-mounted) |

Containers reach each other by **service name** (`mosquitto`, ...). HA reaches them via `127.0.0.1` (host net). This plumbing is IP-agnostic by design — keep it that way; never reintroduce hardcoded `192.168.x.x` into container or HA config.

### Config & data paths (on lab)
- z2m: `/home/alex/docker/zigbee2mqtt/data/configuration.yaml`, logs `/home/alex/docker/zigbee2mqtt/data/log/` (+ `docker logs zigbee2mqtt`)
- HA: `/home/alex/docker/ha/config/.storage/` (`core.config_entries`, `core.state`, ...). Back up before editing: `cp X X.bak-$(date +%Y%m%d)`. Restart HA to apply `.storage` edits.
- Frigate: `/home/alex/docker/frigate/config.yml` (mqtt host = `mosquitto`), recordings `/data2tb/frigate/` (device UUID `c8e133a1-cf36-4509-96fd-90d0a79f727e`, fstab mounts by UUID — keep it)
- Backups: z2m `backup-pre-channel-*.tar.gz` in the z2m dir; `core.config_entries.bak-*` in `.storage/`

## Common recipes

```sh
# status / restart a service (restarts only that container, safe)
$SSH 'docker ps --format "{{.Names}} {{.Status}}"; docker restart zigbee2mqtt'

# live z2m log for a device (replace topic/pattern)
$SSH 'docker logs -f zigbee2mqtt 2>&1 | grep --line-buffered -viE health | grep --line-buffered pir_1'

# MQTT snapshot (runs inside broker container)
$SSH 'docker exec mosquitto timeout 10 mosquitto_sub -u $MQTT_USER -P $MQTT_PASS -v -t "zigbee2mqtt/#" -x 10 | head -40'

# use z2m's official MQTT bridge API instead of any WebSocket hack:
$SSH 'docker exec -i mosquitto sh -c "
  timeout 5 mosquitto_sub -u $MQTT_USER -P $MQTT_PASS -v -t zigbee2mqtt/bridge/response/device/get -C 1 &
  sleep 1
  mosquitto_pub -u $MQTT_USER -P $MQTT_PASS -t zigbee2mqtt/bridge/request/device/get -m {\"id\":\"pir_1\"}
  sleep 3"'

# frigate camera liveness
$SSH 'docker exec frigate python -u -c "from frigate.camera import Camera" 2>/dev/null; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:5000/api/stats'

# HA restart after .storage edits (config check first)
$SSH 'docker restart homeassistant && sleep 20 && docker logs homeassistant --since 1min 2>&1 | grep -iE "error|fail" | head'
```

## Zigbee network facts

- Channel **15**, PAN 56517. Coordinator `0x00212effff078042` (ConBee II).
- Routers: `light.kitchen` (0x90fd9ffffe648178), `light.office` (0x000d6ffffe5f1d3d), `power.amp` (0x00124b0022eb03ec). Dead since Jun 1: `power.fan` (0x00124b0022e92f5c) — pending remove/re-pair decision.
- End devices: `pir_1` = 0x00158d0006c3901e, `pir_2` = 0x00158d000704f887 (Aqara RTCGQ11LM). **Change-only reporters: silence ≠ offline.** Availability `passive` timeout is 1440 min; `last_seen` is ISO_8601.
- Re-pair flow: z2m UI/API permit_join → short-press device button (or 5 s hold to factory-reset) → watch `docker logs zigbee2mqtt` for `interview`.
- **HARD RULE: never open ad-hoc WebSockets to z2m.** Malformed WS messages kill the process (crash-looped z2m 3× in the past). Bridge API over MQTT or the frontend only.

## Networking / Wi-Fi (lab context)

- lab is on Wi-Fi `OpenWrt_bgn` (WAX206, 2.4G ch 1) at `192.168.1.150/24`. NM autoconnect-priority: `OpenWrt`/`OpenWrt_bgn`=50, `OptOnline`=0 (locked so OptOnline 192.168.2.x can never be grabbed).
- Channel plan: WAX206 2.4G=ch1 / 5G=ch36 (HE80, country US); R6220 2.4G=ch11 / 5G=ch149 (VHT80, country US — country code is mandatory or 5G becomes an association-incapable zombie).
- WAX206 has an mt7915e hang watchdog: `/usr/local/bin/mt7915-watchdog.sh` (cron */5). Symptom of hang: 5G SSID vanishes or "MCU timeout" in `dmesg`; PCI reset fails (`Failed to get patch semaphore`) → physical power cycle needed.
- lab **cannot sleep** (suspend/hibernate targets masked, logind hardened 2026-11-29) — do not unmask.

## Do NOT

- Do not write literal passwords into any file under `~/.agents` (it is a git repo pushed to GitHub). Secrets only from `~/secrets.sh`.
- No ad-hoc WS to z2m (see HARD RULE).
- No hardcoded LAN IPs in compose/HA configs.
- Never scan `/` recursively (AGENTS.md rule).
- Don't reboot lab before verifying configs are IP-agnostic (a reboot mid-drift makes a degraded system fully dead).
