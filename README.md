# ThinkSmart View kiosk on Nura (postmarketOS)

Turn a Lenovo ThinkSmart View (CD-18781Y) into a Home Assistant wall display running mainline Linux instead of Android.

- [Nura](https://nura.eco) (formerly postmarketOS) with a mainline kernel
- Kiosk: [sway](https://swaywm.org) + Firefox ESR, no desktop shell
- On-screen keyboard ([squeekboard](https://gitlab.gnome.org/World/Phosh/squeekboard)): it opens when you tap a text field and closes when you leave it. The page shrinks to make room. The layout is US English. Its keys are sent as key presses, because Firefox ESR crashes on text that the keyboard sends through the Wayland input method.
- Wi-Fi, SSH key and hostname configured before first boot
- `tsv-agent`: a small MQTT agent that shows up in Home Assistant via MQTT discovery
- A Wi-Fi watchdog (`tsv-wifi-watchdog`): when the gateway stops answering it restarts the connection after 1 minute, reloads the Wi-Fi driver after 5 minutes and reboots after 15 minutes (only when the display has been up for more than an hour). Check it with `journalctl -u tsv-wifi-watchdog`.
- A web interface on each display (`http://<display>:8080`) with optional login
- An info page at every browser start (hostname, IP, MAC, Wi-Fi, MQTT status) for `BOOT_INFO_SECONDS`. Tap to skip it.

## Home Assistant entities

| Entity | Function |
|---|---|
| `light.<id>_screen` | Backlight on/off and brightness |
| `number.<id>_screen_off_timeout` | Turn the screen off after N minutes without touch (0 = never) |
| `switch.<id>_wake_on_touch` | Touching the screen while it is off turns it on |
| `text.<id>_url` | Dashboard URL, loaded without restarting the browser |
| `button.<id>_reload_page` / `button.<id>_dashboard` | Reload the current page / go back to the dashboard URL |
| `button.<id>_restart_browser` / `button.<id>_reboot` | Restart the browser or the device |
| `update.<id>_software` / `update.<id>_system` | Install a new release of this project / upgrade the OS packages (see [Updates](#updates)) |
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

Hold **volume up and volume down together** on the device itself:

- 3 seconds, then release: restart the browser
- 10 seconds: reboot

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

A new device ID removes the old entities from Home Assistant and creates new ones, so automations and dashboards that use the old IDs stop working.

Settings in `config.env` or the device file:

| Variable | Default | |
|---|---|---|
| `WEB_PORT` | `8080` | `0` turns the web interface off |
| `WEB_USER` | `admin` | |
| `WEB_PASSWORD` | empty | Empty means no login: anyone on your network can control the display and read its logs |

On a display that is already installed, add these lines to `/etc/tsv-agent.env` and run `systemctl restart tsv-agent`.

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

### Nura image

Prebuilt images are at https://images.nura.eco/bpo/ under `<release>/qcom-msm8953/`. The scripts were tested with `v26.06/qcom-msm8953/phosh` (systemd based). Use the image without the `-lk2nd` suffix:

```bash
mkdir -p nura && cd nura
curl -LO https://images.nura.eco/bpo/v26.06/qcom-msm8953/phosh/<build>/<build>-nura-v26.06-phosh-qcom-msm8953.img.xz
curl -LO <same URL>.sha256 && shasum -a 256 -c *.sha256
xz -dk *.img.xz
```

Phosh and the GNOME apps of the image are removed (`packages-remove.txt`), which frees about 750 MB. The kiosk service takes over tty1.

## Updates

- **Kiosk software** (`update.<id>_software`) checks the GitHub releases of `UPDATE_REPO` every 6 hours. Install downloads the release, copies `overlay/` onto the device, installs the packages in `packages.txt` and restarts the agent and the browser. Per-display settings (Wi-Fi, URL, rotation, MQTT) are kept. Set `UPDATE_REPO=""` to turn it off, or point it at your fork.
- **System packages** (`update.<id>_system`) shows pending `apk` upgrades. Install runs `apk upgrade` and reboots. Keep the backup from the install: a broken kernel upgrade means reflashing over EDL.
- **Push from your computer**: `scripts/04-update.sh office` sends the current checkout to a running display over SSH and installs it the same way. Set `DEVICE_HOST` in the device file if `HOSTNAME` does not resolve. Use this to test changes before tagging a release.

A release is a git tag plus a GitHub release:

```bash
git tag v0.2.0 && git push origin v0.2.0
gh release create v0.2.0 --generate-notes
```

## Log in to Home Assistant automatically

The kiosk has no on-screen keyboard. Use the `trusted_networks` auth provider with a dedicated, non-admin user and fixed IPs for the displays:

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
- Firefox with GPU WebRender on freedreno flickers and shows stale frames, under cage and under sway, so the kiosk uses software WebRender (`overlay/etc/kiosk/user.js`). An idle dashboard leaves the CPU above 90% idle.

## Credits

- [msm8953-mainline](https://github.com/msm8953-mainline) and the Nura/postmarketOS community for mainline support of this device
- [lk2nd](https://github.com/msm8916-mainline/lk2nd)
- [bkerler/edl](https://github.com/bkerler/edl)
