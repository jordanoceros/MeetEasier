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

# The original DietPi cron entries used bl_power 0 at 07:00 and 1 at 18:00.
# Check the current period, so a reboot or clock correction never skips a change.
room_backlight_target() {
  case "$1" in
    [1-5]0[7-9]|[1-5]1[0-7]) echo 0 ;;
    [1-7]0[0-6]|[1-7]1[89]|[1-7]2[0-3]|[67]0[7-9]|[67]1[0-7]) echo 1 ;;
    *) return 1 ;;
  esac
}

apply_room_backlight() {
  target=$(room_backlight_target "$1") || return 1
  for panel in /sys/class/backlight/*-0045; do
    [ -d "$panel" ] || continue
    [ "$(readlink -f "$panel/device/driver")" = /sys/bus/i2c/drivers/rpi_touchscreen_v2 ] || continue
    power="$panel/bl_power"
    current=$(cat "$power") || return 1
    if [ "$current" != "$target" ]; then
      printf '%s\n' "$target" > "$power" || return 1
      [ "$(cat "$power")" = "$target" ] || return 1
      echo "Room backlight changed to bl_power=$target at $(date '+%a %H:%M %Z')"
    fi
    # Set 75% of the hardware range (23/31 on Touch Display 2). Keep
    # the scheduled power state independent of the daytime level.
    maximum=$(cat "$panel/max_brightness") || return 1
    case "$maximum" in ''|0|*[!0-9]*) return 1 ;; esac
    level=$(( (maximum * 75 + 50) / 100 ))
    current_level=$(cat "$panel/brightness") || return 1
    if [ "$current_level" != "$level" ]; then
      printf '%s\n' "$level" > "$panel/brightness" || return 1
      [ "$(cat "$panel/brightness")" = "$level" ] || return 1
      echo "Room brightness set to $level/$maximum"
    fi
    return 0
  done
  return 1
}

run_room_schedule() {
  export TZ=America/New_York
  echo "Room backlight schedule: Mon-Fri 07:00-18:00 $TZ"
  failed=0
  while :; do
    if apply_room_backlight "$(date +%u%H)"; then
      if [ "$failed" = 1 ]; then echo "Room backlight control restored"; fi
      failed=0
    else
      if [ "$failed" = 0 ]; then echo "Room backlight unavailable, retrying each minute" >&2; fi
      failed=1
    fi
    sleep "$((60 - $(date +%s) % 60))"
  done
}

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
case "$alias" in
  conference-room|small-conference-room)
    run_room_schedule &
    schedule_pid=$!
    trap 'kill "$schedule_pid" "$xp" 2>/dev/null || true' EXIT
    ;;
esac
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
