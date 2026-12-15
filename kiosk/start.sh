#!/bin/sh
set -eu
export DISPLAY=:0 XAUTHORITY=/tmp/kiosk.Xauthority
rotation=${DISPLAY_ROTATION:-left}
case "$rotation" in left|right|normal|inverted) ;; *) echo "Invalid DISPLAY_ROTATION"; exit 1;; esac
alias=${ROOM_ALIAS:-}
case "$alias" in
  '') path=/; echo "ROOM_ALIAS unset, showing flightboard" ;;
  *[!a-zA-Z0-9_.-]*|.|..) echo "Invalid ROOM_ALIAS"; exit 1 ;;
  *) path=/single-room/$alias ;;
esac
url=http://127.0.0.1:8080$path
/usr/lib/systemd/systemd-udevd --daemon
udevadm trigger --action=add
udevadm settle --timeout=15 || true
# Pi 5 can enumerate the rendering GPU before the DSI display controller.
card=''
for connector in /sys/class/drm/card*-DSI-*/status; do
  [ -r "$connector" ] && [ "$(cat "$connector")" = connected ] || continue
  name=$(basename "$(dirname "$connector")")
  card=/dev/dri/${name%%-*}
  output=${name#*-}
  break
done
if [ -z "$card" ]; then
  echo "No connected DSI panel. Check host overlays, ribbon and display power."
  sleep 15
  exit 1
fi
cat >/etc/X11/xorg.conf <<EOF
Section "Device"
 Identifier "Panel"
 Driver "modesetting"
 Option "kmsdev" "$card"
EndSection
EOF
touch "$XAUTHORITY"
chmod 600 "$XAUTHORITY"
xauth add :0 . "$(mcookie)"
chown kiosk:kiosk "$XAUTHORITY"
/usr/lib/xorg/Xorg :0 -auth "$XAUTHORITY" -nolisten tcp -nocursor -noreset -s 0 -dpms -logfile /tmp/Xorg.log &
xp=$!
trap 'kill "$xp" 2>/dev/null || true' EXIT
for i in $(seq 1 30); do
  if xrandr --query 2>/dev/null | grep -q "^$output connected"; then break; fi
  sleep 1
done
xrandr --output "$output" --mode 720x1280 --rotate "$rotation" --primary || { tail -50 /tmp/Xorg.log; exit 1; }
xrandr --current
# No window manager runs on this X server. Give Chromium the rotated
# panel size explicitly so it cannot fall back to a 1050x700 window.
case "$rotation" in
  left|right) window_size=1280,720 ;;
  normal|inverted) window_size=720,1280 ;;
esac
echo "Kiosk window: $window_size at 0,0"
xinput list --short
# Touch rotation is applied once, by the firmware overlay.
ready() {
  curl -fsSI --max-time 4 http://127.0.0.1:8080/api/health >/dev/null &&
  curl -fsS --max-time 6 "$url" | grep -q '/assets/.*\.js'
}
while ! ready; do kill -0 "$xp"; echo "Waiting for MeetEasier"; sleep 3; done
echo "Opening $path"
export HOME=/home/kiosk
# Restore the DietPi site's 150% page zoom (log(1.5)/log(1.2)).
# The browser window stays at native pixel size. Seed only a fresh room
# profile, using the loopback address that this kiosk actually opens.
if [ -n "$alias" ] && [ ! -e "$HOME/profile/Default/Preferences" ]; then
  install -d -m 700 -o kiosk -g kiosk "$HOME/profile" "$HOME/profile/Default"
  pref=$(mktemp "$HOME/profile/Default/Preferences.XXXXXX")
  printf '%s\n' '{"partition":{"per_host_zoom_levels":{"x":{"127.0.0.1":{"zoom_level":2.223901085741545}}}}}' > "$pref"
  chown kiosk:kiosk "$pref"
  mv "$pref" "$HOME/profile/Default/Preferences"
  echo "Initialized single-room Chromium zoom at 150%"
fi
setpriv --reuid=kiosk --regid=kiosk --init-groups dbus-run-session -- chromium \
  --window-position=0,0 --window-size="$window_size" --force-device-scale-factor=1 \
  --kiosk --no-first-run --no-default-browser-check --disable-dev-shm-usage \
  --disable-pinch --disable-session-crashed-bubble --ozone-platform=x11 \
  --user-data-dir=/home/kiosk/profile "$url" &
browser=$!
# Restart the session after a local server outage, including a failed first load.
while kill -0 "$browser" && kill -0 "$xp"; do
  sleep 15
  if ! ready; then sleep 5; ready || exit 1; fi
done
exit 1
