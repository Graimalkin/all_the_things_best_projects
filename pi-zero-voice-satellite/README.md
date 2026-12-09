# Pi Zero 2 W Voice Satellite (Linux Voice Assistant, reSpeaker 2-Mics HAT)

A room satellite for Home Assistant's Assist: a Raspberry Pi Zero 2 W, a reSpeaker 2-Mics HAT and a small speaker in a 3D-printed case. It listens for the wake word, streams the request to Home Assistant and plays the reply. It runs [Linux Voice Assistant](https://github.com/OHF-Voice/linux-voice-assistant) (LVA) in Docker, which replaced the archived Wyoming Satellite.

These are the scripts I use to set up the satellites in my house, cleaned up for sharing.

**Full write-up:** _link added when the post is published_
**Related:** [Linux Voice Assistant 2.2 Brings Second Wake Word Check](https://www.allthethings.best/linux-voice-assistant-2-2-brings-second-wake-word-check/)

![The finished satellite in its printed case](images/satellite-case.jpg)

## What's in this folder

| Path | What it is |
|---|---|
| [`install.sh`](install.sh) | First-time setup: updates, capped persistent journal, Wi-Fi stability fixes, Docker, the HAT driver, linger, and LVA's compose file |
| [`install-voicecard.sh`](install-voicecard.sh) | Builds the reSpeaker driver for the running kernel. Run it again after a kernel update |
| [`configure-audio.sh`](configure-audio.sh) | After the first reboot: PulseAudio full-duplex fix, WM8960 mixer levels, smaller CMA pool |
| [`journald/50-satellite-limits.conf`](journald/50-satellite-limits.conf) | Caps the journal so `journalctl` can't push a 416 MB Pi into swap |
| [`lva.env.example`](lva.env.example) | LVA settings for this hardware, used as `.env` next to LVA's own `docker-compose.yml` |
| [`Makefile`](Makefile) | `make up`, `make update`, `make logs` and friends |

## Parts

- **Raspberry Pi Zero 2 W with a soldered header** (the "WH"). The original Zero W won't work: LVA's images are 64-bit ARM, 32-bit ARMv7 and x86-64, and the Zero W is ARMv6.
- **Seeed Studio reSpeaker 2-Mics Pi HAT**, the WM8960 version.
- **A small 3 W speaker** with a JST-PH2.0 plug, about 70 x 30 mm.
- **microSD card** and a **micro USB power supply**.
- **3D printed case** (optional). I used ["Voice Assistant - Wyoming Satellite" by Lajoix](https://makerworld.com/en/models/1232745-voice-assistant-wyoming-satellite) on MakerWorld. It has a version with a cutout for the HAT's 3.5 mm jack.
- **Home Assistant** with an Assist voice pipeline (speech-to-text and text-to-speech) already set up.

The post has links to the exact parts I bought.

![The Pi and HAT in the case's inner box](images/satellite-inside.jpg)

## Quick start

1. Flash **Raspberry Pi OS Lite (64-bit)** with Raspberry Pi Imager. Set a hostname, user, Wi-Fi and SSH in the Imager settings.
2. SSH in, then get this folder onto the Pi:
   ```sh
   sudo apt update && sudo apt install -y git
   git clone https://github.com/Graimalkin/all_the_things_best_projects.git
   cd all_the_things_best_projects/pi-zero-voice-satellite
   chmod +x *.sh
   ./install.sh
   ```
3. Edit `~/linux-voice-assistant/.env`. At least set `CLIENT_NAME`, one per satellite.
4. Log out and back in (for the docker group), then `sudo reboot`.
5. Run `sudo ./configure-audio.sh` from this folder, then `sudo reboot` once more.
6. Start LVA:
   ```sh
   cd ~/linux-voice-assistant
   make up
   make logs
   ```
7. In Home Assistant, the satellite shows up under **Settings > Devices & services** as a discovered ESPHome device. Add it, then pick the wake word on its device page. If it isn't discovered, add the ESPHome integration with the Pi's IP and port 6053.

To update LVA later: `cd ~/linux-voice-assistant && make update`.

## The reSpeaker driver and kernel versions

Seeed's own `seeed-voicecard` repo hasn't been updated since 2023 and doesn't build on current kernels. [HinTak's fork](https://github.com/HinTak/seeed-voicecard) keeps a branch per kernel version, up to `v6.14`. Current Raspberry Pi OS updates install kernel 6.18, which needs the open pull request [HinTak/seeed-voicecard#48](https://github.com/HinTak/seeed-voicecard/pull/48) from trnila's `v6.15` branch. LVA's lead maintainer tested it on 6.18 and reports it works.

`install-voicecard.sh` picks the right one from `uname -r`. If the HAT disappears after a system update, run it again and reboot.

## Things these scripts fix

- **Replies never play.** The WM8960 driver won't reopen playback while capture is running, so PulseAudio's speaker output stays suspended while LVA listens. `configure-audio.sh` turns off suspend-on-idle and pins both directions to 48 kHz.
- **Wi-Fi drops.** The Zero 2 W's Wi-Fi can drop and rejoin every few minutes, and sometimes stays offline until a reboot. `install.sh` turns off power save, pins the connection to its current access point, and turns off MAC randomization. If you move the satellite or replace your access point, re-run that part.
- **Hangs on a 416 MB board.** A 256 MB graphics memory pool and an uncapped journal can push the Pi into swapping to the SD card until it freezes. The scripts shrink the pool to 64 MB and cap the journal at 100 MB.
- **Audio stops after you log out.** PulseAudio runs in your user session; `install.sh` turns on linger so it keeps running.

## Troubleshooting

| Problem | Fix |
|---|---|
| `arecord -l` doesn't list the HAT | The driver doesn't match the kernel. Run `./install-voicecard.sh` and reboot |
| Satellite hears the wake word but replies are silent | Run `sudo ./configure-audio.sh` and reboot |
| LVA uses the wrong mic or speaker | Set `LIST_DEVICES="1"` in `.env`, run `make up`, read the names in `make logs`, then set `AUDIO_INPUT_DEVICE` and `AUDIO_OUTPUT_DEVICE` |
| Home Assistant doesn't find the satellite | Check `make logs`, then add the ESPHome integration by hand with the Pi's IP and port 6053 |
| It doesn't hear well across the room | Raise Mic Volume or turn on Mic Auto Gain on the device page in Home Assistant |

## License

Scripts and configuration: [MIT](../LICENSE). Photos and this README: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
