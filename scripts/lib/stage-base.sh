#!/bin/sh
# Stage 1 (runs in chroot, cached): packages and generic system setup shared by all displays.
apk update -q
apk add -q $PACKAGES >/dev/null
# Phosh and the GNOME apps of the image; after the add above, so what the kiosk needs stays
DEL="$(for p in $PACKAGES_REMOVE; do if grep -qx "$p" /etc/apk/world; then echo "$p"; fi; done)"
[ -z "$DEL" ] || apk del -q $DEL >/dev/null

# Unprivileged user that runs the browser
id kiosk >/dev/null 2>&1 || adduser -D -s /sbin/nologin kiosk
for g in video input audio render seat; do
  getent group "$g" >/dev/null && addgroup kiosk "$g" || true
done

# Disable phosh/greetd; the kiosk service takes over tty1
rm -f /etc/systemd/system/display-manager.service
systemctl mask greetd.service   # disable is not enough: it is pulled in by a vendor .wants link
systemctl set-default graphical.target
systemctl enable sshd.service

# SSH: keys only (10- sorts before the distribution's 50- snippet, first match wins)
mkdir -p /etc/ssh/sshd_config.d
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\n' \
  > /etc/ssh/sshd_config.d/10-kiosk.conf

# Lock the default "user" account of the prebuilt image (known default password, member of wheel)
if id user >/dev/null 2>&1; then
  passwd -l user >/dev/null 2>&1 || sed -i 's/^user:[^:]*:/user:!:/' /etc/shadow
  delgroup user wheel 2>/dev/null || true
fi
