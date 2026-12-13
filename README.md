# ThinkSmart View kiosk on Nura (postmarketOS)

Turn a Lenovo ThinkSmart View (CD-18781Y) into a Home Assistant wall display running mainline Linux instead of Android.

- [Nura](https://nura.eco) (formerly postmarketOS) with a mainline kernel
- Kiosk: [sway](https://swaywm.org) + Firefox ESR, no desktop shell
- On-screen keyboard ([squeekboard](https://gitlab.gnome.org/World/Phosh/squeekboard)): it opens when you tap a text field and closes when you leave it. The page shrinks to make room. The layout is US English. Its keys are sent as key presses, because Firefox ESR crashes on text that the keyboard sends through the Wayland input method.
- Wi-Fi, SSH key and hostname configured before first boot, or one [generic image](#generic-image) for every display, with Wi-Fi set up from your phone
- A [Wi-Fi setup network](#wi-fi-setup) to connect a display to a (new) network without SSH
- Reloads the page when the network comes back after an outage
- `tsv-agent`: a small MQTT agent that shows up in Home Assistant via MQTT discovery
- A Wi-Fi watchdog (`tsv-wifi-watchdog`): when the gateway stops answering it restarts the connection after 1 minute, reloads the Wi-Fi driver after 5 minutes and reboots after 15 minutes (only when the display has been up for more than an hour). Check it with `journalctl -u tsv-wifi-watchdog`.
- A web interface on each display (`http://<display>:8080`) with optional login
- An info page at every browser start (hostname, IP, MAC, Wi-Fi, MQTT status) for `BOOT_INFO_SECONDS`. Tap to skip it.

## Home Assistant entities

| Entity | Function |
|---|---|
| `light.<id>_screen` | Backlight on/off and brightness; kept across restarts and reboots |
| `number.<id>_screen_off_timeout` | Turn the screen off after N minutes without touch (0 = never) |
| `switch.<id>_wake_on_touch` | Touching the screen while it is off turns it on |
| `text.<id>_url` | Dashboard URL, loaded without restarting the browser |
| `button.<id>_reload_page` / `button.<id>_dashboard` | Reload the current page / go back to the dashboard URL |
| `button.<id>_restart_browser` / `button.<id>_reboot` | Restart the browser or the device |
| `update.<id>_software` / `update.<id>_system` | Install a new release of this project / upgrade the OS packages (see [Updates](#updates)) |
| `select.<id>_auto_update` / `text.<id>_auto_update_time` | Install updates automatically once a day at a set time (HH:MM) |
| `binary_sensor.<id>_touch` | On for 30 s after the last touch |
| `sensor.<id>_current_page` | Page the browser is showing |
| `sensor.<id>_wifi_*` | Wi-Fi signal (dBm), SSID, access point, frequency, link speed |
| `sensor.<id>_ip_address`, `_mac_address` | Network |
| `sensor.<id>_cpu_*`, `_gpu_temperature` | CPU usage, load and temperature; GPU temperature |
| `sensor.<id>_memory_free`, `_disk_free` | Free memory and disk space |
| `sensor.<id>_last_boot`, `_browser_started` | When the device booted and the browser last started |

<img src="docs/ha-device.png" alt="The device page in Home Assistant: Device info, Controls, Sensors, Configuration and Diagnostic cards" width="720">

### Show a page temporarily

Publish a URL to `tsv/<id>/navigate` to show another page, for example a camera view when the doorbell rings. The "Back to dashboard" button (or a later automation step) returns to the dashboard URL:

```yaml
- action: mqtt.publish
  data:
    topic: tsv/entrance_display/navigate
    payload: http://homeassistant:8123/dashboard-displays/doorbell?kiosk
- delay: 60
- action: button.press
  target:
    entity_id: button.entrance_display_dashboard
```

The agent drives Firefox through its Marionette port, which listens on 127.0.0.1 only.

With wake on touch enabled, touching the screen while it is off turns it back on. That touch is not passed to the browser.

Buttons on the device itself:

- **Volume up and volume down together**, 3 seconds then release: restart the browser
- **Volume up and volume down together**, 10 seconds: reboot
- **Volume up**, 5 seconds: start or leave the [Wi-Fi setup network](#wi-fi-setup)

## Web interface

Every display serves a page at `http://<display>:8080` with the same controls as Home Assistant, plus a few that otherwise need SSH. It works without Home Assistant or MQTT, so you can use it when those are down. The device page in Home Assistant links to it ("Visit").

![Control tab: screenshot of the display, reload, screen and brightness](docs/web-control.png)

- **Control**: a screenshot of what the browser shows, reload, back to dashboard, screen on/off, brightness, show a page now
- **Settings**: dashboard URL, rotation, screen off after, wake on touch, info page duration, device name and ID, a login for the page, MQTT broker (tested before it is saved)
- **System**: both updates, restart browser, reboot, diagnostics
- **Logs**: agent, browser, Wi-Fi watchdog, NetworkManager and software updates

| Settings | System |
|---|---|
| ![Settings tab](docs/web-settings.png) | ![System tab](docs/web-system.png) |

A new device ID removes the old entities from Home Assistant and creates new ones, so automations and dashboards that use the old IDs stop working. The hostname follows the ID (`office_display` becomes `office-display`).

## Wi-Fi setup

When a display has no Wi-Fi network (a fresh [generic image](#generic-image)), or when you hold **volume up for 5 seconds**, it starts an open network `tsv-setup-xxxxxx`. The screen shows how to connect:

1. Join `tsv-setup-xxxxxx` with your phone (scan the QR code on the screen). It has no password.
2. Open `http://10.42.0.1:8080`.
3. Enter the 6-digit code from the screen. After 5 wrong codes the screen shows a new one.
4. Under Settings → Wi-Fi, choose the network and enter its password.

The display then connects to that network and shows the dashboard. When it cannot connect, the setup network comes back with an error on the screen. Without changes it goes back to the saved network after 15 minutes; a display without a saved network keeps the setup network on.

The setup network is open because the Wi-Fi firmware of the ThinkSmart View cannot install WPA keys in access point mode. The code on the screen makes sure only someone at the display can change settings. A login set for the web interface is asked as well.

You can also change the network under Settings → Wi-Fi while the display is connected. When the new network does not work, the display starts its setup network.

Settings in `config.env` or the device file:

| Variable | Default | |
|---|---|---|
| `WEB_PORT` | `8080` | `0` turns the web interface off |
| `WEB_USER` | `admin` | |
| `WEB_PASSWORD` | empty | Empty means no login: anyone on your network can control the display and read its logs |

On a display that is already installed, add these lines to `/etc/tsv-agent.env` and run `systemctl restart tsv-agent`.

## Quick start with the release image

Every [release](https://github.com/casdr/thinksmart-view-kiosk/releases) has a ready-made image for any display, built by GitHub Actions (`.github/workflows/image.yaml`): `generic-rootfs.img.xz` and `lk2nd-tsv-signed.img`. It contains no settings or keys of anyone; you set everything up on the display:

1. Download both files and `SHA256SUMS` into `build/`, check them with `cd build && shasum -a 256 -c SHA256SUMS`, and decompress: `xz -d generic-rootfs.img.xz`.
2. Run `scripts/00-setup-edl.sh` once, put the display in EDL mode (see [Install](#install)), make a backup and flash: `BACKUP=backup-hallway scripts/03-flash.sh generic`.
3. On first boot the display starts its [Wi-Fi setup network](#wi-fi-setup). Connect it to your Wi-Fi from your phone.
4. Open the web interface (`http://<display>:8080`, the address is on the screen) and set under Settings:
   - the dashboard URL
   - the MQTT broker, so the display shows up in Home Assistant
   - a login for the web interface: until you set one, anyone on your network can use it
   - your SSH public key, if you want SSH: until you set one, SSH is closed
   - rotation and time zone (the image starts in landscape, UTC)

The image is Nura with the packages of this project added and phosh removed; see [Licenses](#licenses).

## Requirements

- macOS or Linux with Docker. On an arm64 host (Apple Silicon) the image is prepared natively. On x86_64 you need qemu-user binfmt for arm64.
- Python 3.11, git and libusb (macOS: `brew install libusb`)
- A USB-C data cable. Use a USB 2.0 port or hub, because EDL often fails on USB 3 ports.
- An MQTT broker connected to Home Assistant

## Configuration

Settings are loaded in this order (later files override earlier ones):

1. `config.env`: shared settings and secrets. Copy it from `config.env.example`.
2. `devices/<name>.env`: per display. Copy it from `devices/example.env`.
3. Any extra env files passed as arguments: `scripts/02-prepare-image.sh office extra.env`

`config.env` and `devices/*.env` are ignored by git.

## Install

```bash
scripts/00-setup-edl.sh            # once: install bkerler/edl
scripts/01-build-lk2nd.sh          # once: build signed lk2nd
# download a Nura image for qcom-msm8953 into nura/ and decompress it (see below)
scripts/02-prepare-image.sh office # -> build/office-rootfs.img
```

Put the display in EDL mode: unplug power, hold **both volume keys**, and plug power back in. The screen stays black. Then:

```bash
edl/.venv/bin/edl rl backup-office --genxml   # full backup, about 7 GB
scripts/03-flash.sh office
```

The first boot takes a few minutes. After that the display connects to Wi-Fi and appears in Home Assistant. SSH in with `ssh <ADMIN_USER>@<HOSTNAME>`.

### Generic image

One image for every display: build it with `generic` instead of a device name. It uses only `config.env` (set `KIOSK_URL` and `ROTATION` there), and leave out `WIFI_SSID` to set up Wi-Fi from your phone ([Wi-Fi setup](#wi-fi-setup)). Everything else may be left out too, as in the release image: without `SSH_PUBKEY_FILE`, `MQTT_HOST` or `KIOSK_URL` you set those in the web interface.

```bash
scripts/02-prepare-image.sh generic               # -> build/generic-rootfs.img
BACKUP=backup-hallway scripts/03-flash.sh generic  # one backup per display
```

On first boot each display names itself after its MAC address: ID `tsv_a1b2c3`, name "ThinkSmart a1b2c3", hostname `tsv-a1b2c3`. Change the name and ID in the web interface. Its SSH host keys and machine ID are created on first boot, so they differ per display.

### Nura image

Prebuilt images are at https://images.nura.eco/bpo/ under `<release>/qcom-msm8953/`. The scripts were tested with `v26.06/qcom-msm8953/phosh` (systemd based). Use the image without the `-lk2nd` suffix:

```bash
mkdir -p nura && cd nura
curl -LO https://images.nura.eco/bpo/v26.06/qcom-msm8953/phosh/<build>/<build>-nura-v26.06-phosh-qcom-msm8953.img.xz
curl -LO <same URL>.sha256 && shasum -a 256 -c *.sha256
xz -dk *.img.xz
```

Nura keeps only its latest builds (about two weeks). The build the release image is made from is also kept, unmodified, as the prerelease `nura-base-<build>` of this repository (see `NURA_BUILD` and `NURA_SHA256` in `.github/workflows/image.yaml`):

```bash
gh release download nura-base-<build> -R casdr/thinksmart-view-kiosk -D nura
```

A newer build needs kernel `7.0.9-msm8953`, the kernel of the patched Wi-Fi module in `overlay/usr/lib/modules/`; for another kernel, rerun `scripts/05-build-ath10k.sh` first. The workflow comment lists the steps.

Phosh and the GNOME apps of the image are removed (`packages-remove.txt`), which frees about 750 MB. The kiosk service takes over tty1.

## Updates

- **Kiosk software** (`update.<id>_software`) checks the GitHub releases of `UPDATE_REPO` every 6 hours. Install downloads the release, copies `overlay/` onto the device, installs the packages in `packages.txt` and restarts the agent and the browser. Per-display settings (Wi-Fi, URL, rotation, MQTT) are kept. Set `UPDATE_REPO=""` to turn it off, or point it at your fork.
- **System packages** (`update.<id>_system`) shows pending `apk` upgrades. Install runs `apk upgrade` and reboots. Keep the backup from the install: a broken kernel upgrade means reflashing over EDL.
- **Automatically** (`select.<id>_auto_update`, also in the web interface): *Kiosk software* or *Kiosk software and system packages* are installed once a day at `text.<id>_auto_update_time` (default 03:00, the display's time zone), or within the hour after it if the display was off at that time. Off by default. The screen keeps its state: a screen that was off stays off through the update and the reboot, apart from a few seconds early in boot.
- **Push from your computer**: `scripts/04-update.sh office` sends the current checkout to a running display over SSH and installs it the same way. Set `DEVICE_HOST` in the device file if `HOSTNAME` does not resolve. Use this to test changes before tagging a release.

A release is a git tag plus a GitHub release:

```bash
git tag v0.2.0 && git push origin v0.2.0
gh release create v0.2.0 --generate-notes
```

## Log in to Home Assistant automatically

Typing a password on the on-screen keyboard every time is no fun. Use the `trusted_networks` auth provider with a dedicated, non-admin user and fixed IPs for the displays:

```yaml
homeassistant:
  auth_providers:
    - type: trusted_networks       # must be first: the login page uses the first provider
      trusted_networks:
        - 192.168.1.50/32
      trusted_users:
        192.168.1.50/32: <user id of the display user>
      allow_bypass_login: true
    - type: homeassistant          # keep this too, or you lock yourself out
```

Putting `trusted_networks` first does not affect other clients. Home Assistant only offers that provider to requests from the listed networks, so everyone else still gets the normal login.

Set `WIFI_MAC` in the device file so the display keeps a stable MAC address, and with it its DHCP reservation.

## Screen rotation

The panel is natively portrait. `ROTATION` rotates the output in sway, and sway rotates touch input with it. Change the rotation of an installed display in the web interface, or with `kiosk-rotation 90 && systemctl restart kiosk`.

## Why lk2nd must be signed

The stock bootloader is locked with secure boot. When it is unlocked, the device does not boot at all. The bootloader does accept AVB1-signed boot images, so `01-build-lk2nd.sh` builds lk2nd with `SIGN_BOOTIMG=1`. Everything is flashed over EDL. The bkerler/edl loader collection includes a working firehose loader for this device.

## Restore Android

Only `boot` and `userdata` are overwritten. Restore both from your backup:

```bash
edl/.venv/bin/edl w boot backup-office/boot.bin
edl/.venv/bin/edl w userdata backup-office/userdata.bin
```

## Known limitations

Hardware support status is taken from the Nura wiki:

- The speaker does not work: the TAS5782M amplifier driver is a work in progress. So there is no TTS or media playback.
- The camera and the ambient light sensor are not supported.
- Bluetooth works for HID devices, but not for audio.
- The Wi-Fi firmware (QCA9379 SDIO) never confirms a group key replacement or a key removal, and the stock ath10k driver drops the connection after waiting 3 s for that confirmation (`failed to set key ... (-110)` in `dmesg`). Some access point firmware triggers this on every connection. The image therefore ships `ath10k_core.ko` with [Jetha Chan's patch](kernel/patches/0001-ath10k-qca9379-sdio-no-sec-ind.patch), built for the image's kernel by `scripts/05-build-ath10k.sh` into `overlay/usr/lib/modules/<release>/updates/`. After a kernel update the stock module loads again until that script is rerun for the new kernel.
- Firefox with GPU WebRender on freedreno flickers and shows stale frames, under cage and under sway, so the kiosk uses software WebRender (`overlay/etc/kiosk/user.js`). An idle dashboard leaves the CPU above 90% idle.

## Licenses

This project is MIT licensed (`LICENSE`). The release image also contains software under other licenses:

- [Nura](https://nura.eco) (postmarketOS) and the Alpine packages in it, each under its own license (GPL, LGPL, MIT, MPL and others). The image is built from Nura build `20261211-0901` (`v26.06/qcom-msm8953/phosh`, see the workflow for the checksum) plus the packages in `packages.txt`. That Nura image is redistributed unmodified as the prerelease [`nura-base-20261211-0901`](https://github.com/casdr/thinksmart-view-kiosk/releases/tag/nura-base-20261211-0901), because images.nura.eco keeps only its latest builds. The source of every package is in [Alpine aports](https://gitlab.alpinelinux.org/alpine/aports) and [postmarketOS pmaports](https://gitlab.postmarketos.org/postmarketOS/pmaports); `apk info -a <package>` on the display shows its version, license and project page.
- Firmware from linux-firmware (`firmware-qcom-msm8953`, `firmware-qcom-adreno-a530`), under the redistribution terms of linux-firmware. The Wi-Fi and modem firmware is not in the image: the display loads it from its own partitions.
- [lk2nd](https://github.com/msm8916-mainline/lk2nd) (BSD/GPL), built from tag `23.1` by `scripts/01-build-lk2nd.sh`.
- `ath10k_core.ko` (GPL-2.0-only), built by `scripts/05-build-ath10k.sh` from [msm8953-mainline/linux](https://github.com/msm8953-mainline/linux) tag `v7.0.9-r0` with the kernel config in `kernel/` and the patches in `kernel/patches/`.

Firefox is the unmodified Alpine package. This project is not affiliated with Nura, postmarketOS, Mozilla or Lenovo.

## Credits

- [msm8953-mainline](https://github.com/msm8953-mainline) and the Nura/postmarketOS community for mainline support of this device
- [lk2nd](https://github.com/msm8916-mainline/lk2nd)
- [bkerler/edl](https://github.com/bkerler/edl)
