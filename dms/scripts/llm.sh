#!/usr/bin/env bash
# Toggle the Basalt inference service (user unit basalt.service):
# stop it when running, start it when not.
# Bound to Super+L in mango wm (~/.config/mango/config.conf) and
# Hyprland (~/.config/hypr/local.lua).
set -euo pipefail

if systemctl --user is-active --quiet basalt.service; then
    systemctl --user stop --no-block basalt.service
    echo "basalt: stopping"
    notify-send "Basalt" "inference server stopping"
else
    systemctl --user start --no-block basalt.service
    echo "basalt: starting"
    notify-send "Basalt" "inference server starting"
fi
