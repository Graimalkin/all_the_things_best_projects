#!/usr/bin/env bash
# Audio and memory setup for a Pi Zero 2 W with a reSpeaker 2-Mics HAT (WM8960).
#
# Run it after the first reboot that follows install.sh: the seeed-voicecard
# overlay has to be active before the mixer settings can be applied.
# Changing the CMA size below takes another reboot.
#
# Usage: sudo ./configure-audio.sh
set -euo pipefail

# -------- settings you may tweak --------
CARD_NAME="wm8960soundcard"
CARD_INDEX="0"            # fallback if the name lookup fails
MASTER_VOL="90%"
PCM_VOL="90%"
SPEAKER_VOL="90%"
# ----------------------------------------

log() { echo "[$(date +'%F %T')] $*"; }

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Please run as root: sudo $0"
    exit 1
  fi
}

disable_wifi_powersave() {
  # The Pi Zero 2 W's Wi-Fi chip can drop off the network for good after long
  # uptimes. Turning power save off stops the sleep and wake cycles that set it off.
  log "Disabling Wi-Fi power save..."
  mkdir -p /etc/NetworkManager/conf.d
  cat > /etc/NetworkManager/conf.d/wifi-powersave.conf <<'EOF'
[connection]
wifi.powersave = 2
EOF
  systemctl reload NetworkManager 2>/dev/null || true
  log "Wi-Fi power save disabled."
}

configure_pulseaudio() {
  # Full-duplex fix for the WM8960 HAT: the driver refuses to reopen playback
  # while capture is already running, so the PulseAudio sink stays SUSPENDED
  # while the voice assistant listens, and replies never play.
  # - Turn off suspend-on-idle so the sink and source stay open
  # - Pin the sample rate to 48 kHz so both directions always match
  log "Configuring PulseAudio for full duplex..."
  sed -i 's/^load-module module-suspend-on-idle/#load-module module-suspend-on-idle/' /etc/pulse/default.pa
  sed -i 's/^;[[:space:]]*default-sample-rate.*/default-sample-rate = 48000/' /etc/pulse/daemon.conf
  sed -i 's/^;[[:space:]]*alternate-sample-rate.*/alternate-sample-rate = 48000/' /etc/pulse/daemon.conf
  sudo -u "${SUDO_USER:-$USER}" pulseaudio -k 2>/dev/null || true
  log "PulseAudio configured."
}

shrink_cma() {
  # Stock Raspberry Pi OS gives the graphics driver a 256 MB CMA pool. On a Pi
  # Zero 2 W with about 416 MB usable, that leaves very little for the kernel,
  # so the Pi swaps to the SD card early and can eventually hang. A headless
  # audio box needs far less, so drop it to 64 MB. Keep the driver itself:
  # removing it renumbers the ALSA cards. Takes a reboot.
  local cfg=/boot/firmware/config.txt
  log "Shrinking CMA to 64 MB and turning off camera auto-detect..."
  sed -i -e 's/^dtoverlay=vc4-kms-v3d$/dtoverlay=vc4-kms-v3d,cma-64/' \
         -e 's/^camera_auto_detect=1$/camera_auto_detect=0/' "$cfg"
}

amix() {
  local card="$1"; shift
  amixer -q -c "$card" "$@"
}

detect_card() {
  if aplay -l 2>/dev/null | grep -qiE "card .*: ${CARD_NAME}\b"; then
    echo "$CARD_NAME"
    return 0
  fi
  if aplay -l 2>/dev/null | grep -qE "^card ${CARD_INDEX}:"; then
    echo "$CARD_INDEX"
    return 0
  fi
  local guess
  guess="$(aplay -l 2>/dev/null | awk -F'[:\\[\\]]' '/wm8960/ {print $2; exit}' | xargs || true)"
  if [[ -n "$guess" ]]; then
    echo "$guess"
    return 0
  fi
  return 1
}

set_wm8960_mixer() {
  local card
  if ! card="$(detect_card)"; then
    echo "Could not find the WM8960 card. Reboot first so the driver overlay is active, then run this again."
    exit 1
  fi

  log "Using ALSA card: $card"

  set_switch_if_exists() {
    local control="$1"
    if amixer -c "$card" scontrols | grep -Fqi " '${control}'"; then
      amix "$card" sset "$control" on
      log "Enabled switch: $control"
    fi
  }

  set_switch_if_exists "Speaker Playback ZC"
  set_switch_if_exists "Left Output Mixer PCM"
  set_switch_if_exists "Right Output Mixer PCM"

  # Fallbacks for slightly different control names
  fuzzy_on() {
    local pattern="$1"
    local ctl
    ctl="$(amixer -c "$card" scontrols | sed -n "s/.*'\(.*\)'.*/\1/p" | grep -i "$pattern" | head -n 1 || true)"
    if [[ -n "$ctl" ]]; then
      amix "$card" sset "$ctl" on
      log "Enabled (fuzzy): $ctl"
    fi
  }

  fuzzy_on "speaker.*playback.*zc"
  fuzzy_on "left output mixer.*pcm"
  fuzzy_on "right output mixer.*pcm"

  set_vol_if_exists() {
    local control="$1" vol="$2"
    if amixer -c "$card" scontrols | grep -Fqi " '${control}'"; then
      amix "$card" sset "$control" "$vol"
      log "Set volume: $control -> $vol"
    fi
  }

  set_vol_if_exists "Master" "$MASTER_VOL"
  set_vol_if_exists "PCM" "$PCM_VOL"
  set_vol_if_exists "PCM Play" "$PCM_VOL"
  set_vol_if_exists "Speaker" "$SPEAKER_VOL"
  set_vol_if_exists "Speaker Playback Volume" "$SPEAKER_VOL"
  set_vol_if_exists "Playback" "$MASTER_VOL"

  alsactl store
  log "Saved ALSA state (alsactl store)"
}

main() {
  require_root
  disable_wifi_powersave
  shrink_cma
  configure_pulseaudio
  set_wm8960_mixer
  log "Done. Reboot once more for the CMA change to take effect."
}

main "$@"
