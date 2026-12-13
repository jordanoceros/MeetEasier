FROM debian:trixie-slim
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    chromium chromium-sandbox xserver-xorg-core xserver-xorg-input-libinput \
    x11-xserver-utils xinput xauth libgl1-mesa-dri udev curl ca-certificates \
    fonts-liberation fonts-dejavu-core tzdata tini util-linux dbus-x11 \
    && rm -rf /var/lib/apt/lists/* && useradd -m -s /bin/sh kiosk
COPY start.sh /usr/local/bin/start-kiosk
ENTRYPOINT ["/usr/bin/tini","-g","--","/bin/sh","/usr/local/bin/start-kiosk"]
