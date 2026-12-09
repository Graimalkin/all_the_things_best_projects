#!/usr/bin/env bash
# First-time setup for a Raspberry Pi Zero 2 W voice satellite running
# Linux Voice Assistant (LVA) in Docker, with a reSpeaker 2-Mics HAT.
#
# Run it on a fresh Raspberry Pi OS Lite (64-bit) install that is already on
# Wi-Fi, from inside this folder. Then log out and back in (for the docker
# group), reboot, and run: sudo ./configure-audio.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

echo "Kernel: $(uname -r)"

sudo apt update && sudo apt upgrade -y

# Expand the file system to fill the SD card
sudo raspi-config --expand-rootfs

# Build tools for the HAT driver, plus jq and git.
# No desktop or remote-desktop packages: satellites are reached over SSH,
# and a Pi Zero 2 W only has about 416 MB of usable RAM.
sudo apt install -y build-essential jq git

# Keep the clock in sync
sudo timedatectl set-ntp true

# Persistent journal, so crash logs survive a reboot...
sudo sed -i 's/^#*Storage=.*/Storage=persistent/' /etc/systemd/journald.conf
sudo mkdir -p /var/log/journal
sudo chown root:systemd-journal /var/log/journal
sudo chmod 2755 /var/log/journal
# ...but capped. An uncapped multi-GB journal can thrash a 416 MB Pi into a
# hang whenever journalctl walks it. See journald/50-satellite-limits.conf.
sudo mkdir -p /etc/systemd/journald.conf.d
sudo install -m 644 "$HERE/journald/50-satellite-limits.conf" /etc/systemd/journald.conf.d/
sudo systemctl restart systemd-journald

# --- Wi-Fi stability ---
# The Pi Zero 2 W's Wi-Fi chip with the default wpa_supplicant background scan
# can drop and rejoin the network every few minutes, and occasionally ends up
# unreachable until a reboot. These settings stop it:
#   1. Turn off Wi-Fi power save (NetworkManager config + a boot-time oneshot)
#   2. Pin the connection to the access point it is on now, so NetworkManager
#      doesn't run exploratory scans
#   3. Turn off MAC randomization (a new MAC per scan forces a full rejoin)
# A satellite sits in one place near one access point, so pinning is fine.
# If you move the satellite or replace your access point, re-run this section.

sudo tee /etc/NetworkManager/conf.d/wifi-powersave.conf >/dev/null <<'EOF'
[connection]
wifi.powersave = 2
EOF

sudo tee /etc/systemd/system/wifi-powersave-off.service >/dev/null <<'EOF'
[Unit]
Description=Disable WiFi power save
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/sbin/iw dev wlan0 set power_save off
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now wifi-powersave-off.service

WIFI_PROFILE=$(nmcli -t -f NAME,DEVICE,TYPE connection show --active | awk -F: '$3 == "802-11-wireless" {print $1; exit}')
WIFI_BSSID=$(iw dev wlan0 link | awk '/Connected to/ {print toupper($3)}')
if [ -n "$WIFI_PROFILE" ] && [ -n "$WIFI_BSSID" ]; then
  sudo nmcli connection modify "$WIFI_PROFILE" 802-11-wireless.bssid "$WIFI_BSSID"
  sudo nmcli connection modify "$WIFI_PROFILE" 802-11-wireless.mac-address-randomization never
  sudo nmcli connection modify "$WIFI_PROFILE" 802-11-wireless.powersave 2
  echo "Wi-Fi profile '$WIFI_PROFILE' pinned to its current access point"
else
  echo "WARNING: could not find the active Wi-Fi connection; skipping the access point pin"
fi

# --- Docker ---
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
sudo usermod -aG docker "$USER"
# Docker commands work without sudo after you log out and back in.

# --- reSpeaker 2-Mics HAT driver ---
"$HERE/install-voicecard.sh"

# PulseAudio tools. LVA reaches the sound card through the host's PulseAudio
# socket (configure-audio.sh sets PulseAudio up for this HAT).
sudo apt install -y paprefs pavucontrol

# Let user services (including PulseAudio) start at boot without a login.
# Without this, audio stops when you close your SSH session.
sudo loginctl enable-linger "$USER"

# --- Linux Voice Assistant ---
# Use LVA's own compose file, and copy this folder's lva.env.example over as .env.
mkdir -p "$HOME/linux-voice-assistant"
cd "$HOME/linux-voice-assistant"
LVA_VERSION=$(curl -s https://api.github.com/repos/ohf-voice/linux-voice-assistant/releases/latest | jq -r .tag_name)
echo "LVA version: $LVA_VERSION"
curl -fsSL -o docker-compose.yml "https://raw.githubusercontent.com/ohf-voice/linux-voice-assistant/refs/tags/$LVA_VERSION/docker-compose.yml"
cp "$HERE/lva.env.example" .env
cp "$HERE/Makefile" Makefile

echo
echo "Next:"
echo "  1. Edit ~/linux-voice-assistant/.env (at least CLIENT_NAME)"
echo "  2. Log out and back in, then reboot"
echo "  3. Run: sudo $HERE/configure-audio.sh"
echo "  4. Then: cd ~/linux-voice-assistant && make up"
