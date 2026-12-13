#!/bin/sh
# Stage 2 (runs in chroot, per display): accounts, Wi-Fi, hostname, kiosk and agent config.
# All values come from the environment; they are never re-evaluated by the shell.

# Admin account
id "$ADMIN_USER" >/dev/null 2>&1 || adduser -D -s /bin/sh "$ADMIN_USER"
addgroup "$ADMIN_USER" wheel
install -d -m 700 -o "$ADMIN_USER" -g "$ADMIN_USER" "/home/$ADMIN_USER/.ssh"
printf '%s\n' "$SSH_PUBKEY" > "/home/$ADMIN_USER/.ssh/authorized_keys"
chown "$ADMIN_USER:$ADMIN_USER" "/home/$ADMIN_USER/.ssh/authorized_keys"
chmod 600 "/home/$ADMIN_USER/.ssh/authorized_keys"
if [ -n "$ADMIN_PASSWORD" ]; then
  printf '%s:%s\n' "$ADMIN_USER" "$ADMIN_PASSWORD" | chpasswd
  echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/10-wheel
else
  # no password: unlock the account for key-based SSH, allow passwordless sudo
  sed -i "s/^$ADMIN_USER:!*:/$ADMIN_USER:*:/" /etc/shadow
  echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/10-wheel
fi
chmod 440 /etc/sudoers.d/10-wheel

# Wi-Fi (without WIFI_SSID the display starts its setup network, see tsv-agent)
mkdir -p /etc/NetworkManager/system-connections
NMC=/etc/NetworkManager/system-connections/wifi.nmconnection
if [ -n "$WIFI_SSID" ]; then
  {
    printf '[connection]\nid=wifi\ntype=wifi\nautoconnect=true\nautoconnect-retries=0\n\n'
    printf '[wifi]\nmode=infrastructure\nssid=%s\n' "$WIFI_SSID"
    [ -n "$WIFI_MAC" ] && printf 'cloned-mac-address=%s\n' "$WIFI_MAC"
    [ -n "$WIFI_PSK" ] && printf '\n[wifi-security]\nkey-mgmt=wpa-psk\npsk=%s\n' "$WIFI_PSK"
    printf '\n[ipv4]\nmethod=auto\n\n[ipv6]\nmethod=auto\n'
  } > $NMC
  chmod 600 $NMC
else
  rm -f $NMC
fi

# Hostname, timezone (without HOSTNAME, tsv-agent names the display after its MAC address)
# shellcheck disable=SC3028  # HOSTNAME is our own variable from the device file
printf '%s\n' "${HOSTNAME:-thinksmart}" > /etc/hostname
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime

# Kiosk
mkdir -p /etc/kiosk
printf "KIOSK_URL='%s'\nROTATION='%s'\nBOOT_INFO_SECONDS='%s'\n" "$KIOSK_URL" "$ROTATION" "$BOOT_INFO_SECONDS" \
  > /etc/kiosk/kiosk.env
printf '%s\n' "$KIOSK_URL" > /etc/kiosk/url

# Rotation: sway rotates the output and touch input from ROTATION in kiosk.env
/usr/local/bin/kiosk-rotation "$ROTATION"

# HA agent (systemd EnvironmentFile: no quoting needed, value runs to end of line)
{
  printf 'DEVICE_ID=%s\nDEVICE_NAME=%s\nKIOSK_URL=%s\n' "$DEVICE_ID" "$DEVICE_NAME" "$KIOSK_URL"
  printf 'MQTT_HOST=%s\nMQTT_PORT=%s\nMQTT_USER=%s\nMQTT_PASSWORD=%s\n' "$MQTT_HOST" "$MQTT_PORT" "$MQTT_USER" "$MQTT_PASSWORD"
  printf 'MQTT_DISCOVERY_PREFIX=%s\nUPDATE_REPO=%s\n' "$MQTT_DISCOVERY_PREFIX" "$UPDATE_REPO"
  printf 'WEB_PORT=%s\nWEB_USER=%s\nWEB_PASSWORD=%s\n' "$WEB_PORT" "$WEB_USER" "$WEB_PASSWORD"
  printf 'ADMIN_USER=%s\n' "$ADMIN_USER"   # the web interface sets this account's SSH keys
} > /etc/tsv-agent.env
chmod 600 /etc/tsv-agent.env

printf '%s\n' "$TSV_VERSION" > /etc/tsv-version

systemctl enable kiosk.service tsv-agent.service tsv-wifi-watchdog.service tsv-screen-restore.service

# Patched kernel modules from the overlay (usr/lib/modules/<release>/updates)
for d in /usr/lib/modules/*/; do
  if [ ! -d "$d/kernel" ]; then
    echo "patched modules for kernel $(basename "$d"), which this image does not have: rerun scripts/05-build-ath10k.sh" >&2
    exit 1
  fi
  depmod -a "$(basename "$d")"
done
