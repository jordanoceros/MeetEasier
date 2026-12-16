# MeetEasier on balenaOS

The server and Chromium run on each device. Use the same image for both rooms. The official 7-inch Raspberry Pi Touch Display 2 mounts in landscape. The default target is a Pi 3B+ running 64-bit balenaOS. The Pi 5 target is optional and untested.

## First release

1. Create a separate balenaCloud fleet such as `it71/meeteasier-pi3` with device type **Raspberry Pi 3 (using 64bit OS)** (`raspberrypi3-64`). For a Pi 5 use a separate `raspberrypi5` fleet. Never target a signage fleet.
2. In **Fleet configuration**, enter the values below before provisioning. An ordinary CLI push does not apply the host settings in balena.yml. Preserve both pairs of double quotes in the overlay value. These settings assume a dedicated kiosk without additional overlays.
3. In **GitHub → Settings → Secrets and variables → Actions**, add the repository secret `BALENA_TOKEN` and variable `MEETEASIER_FLEET_PI3` with the exact fleet slug. Leave `MEETEASIER_FLEET_PI5` empty unless provisioning Pi 5 units. Enable Actions in the fork, then run **MeetEasier balena deployment** on master. Later master pushes build automatically. Unset fleet targets are skipped. A successful validation alone does not create a release.
4. Set service variables below in balenaCloud. Flash a spare drive with the fleet's OS image and network settings. Keep the original DietPi drive for rollback. Power off before moving the display cable. On Pi 5 use CAM/DISP 1 with the appropriate cable.
5. Check the release and both service logs, open `http://DEVICE-IP:8080/admin` on the trusted LAN, and restore room branding and booking settings. Verify the room title, calendar time, four touch corners and booking dialog. Reboot once and confirm settings persist before migrating the second unit. To roll back, pin the previous release or power down and reinstall the original drive.

## Display configuration

| Fleet configuration variable | Value |
| --- | --- |
| BALENA_HOST_CONFIG_display_auto_detect | `0` |
| BALENA_HOST_CONFIG_dtoverlay | `"vc4-kms-v3d","vc4-kms-dsi-ili9881-7inch,swapxy,invy"` |

Xorg rotates the native 720×1280 DSI output left to 1280×720. The kernel overlay handles touch once. Do not add a second input matrix. For the opposite landscape mount set kiosk `DISPLAY_ROTATION=right` and replace `invy` with `invx`. For native portrait use `normal` and remove both touch flags. Reboot after changing host settings. A missing DSI connector causes retries instead of a cropped fallback. If the panel fails after a warm reboot, shut down and disconnect power from both the panel and Pi for 20 seconds. Check the ribbon and overlay before retrying.

## Service configuration

| Device | kiosk service variable ROOM_ALIAS |
| --- | --- |
| Main | `conference-room` |
| Small | `small-conference-room` |

An unset alias opens the full flightboard at `/`. The kiosk waits for the local health endpoint and built page before opening Chromium. It retries a lost backend or exited browser. It cannot detect every blank page or reset a failed panel electrically.

Set `OAUTH_CLIENT_ID`, `OAUTH_AUTHORITY`, `OAUTH_CLIENT_SECRET` and a strong `API_TOKEN` on the **meeteasier service only**. Use the existing Microsoft app registration and approved calendar permissions. Keep credentials, cached tokens and guest Wi-Fi details out of GitHub. The inherited custom build shows meeting subjects even for private events. Review visibility before placing a device in public. Both services default to America/New_York. Configure network Wi-Fi through balenaOS separately from the guest QR code.

Settings and token cache persist in the settings volume and uploaded artwork in uploads. The release icon does not override in-room branding. The cloud builder selects the fleet architecture. The workflow's Linux smoke test runs without physical display hardware.

## Release names

The balena dashboard uses the deployment month in Eastern time, for example `2026.12.0`. A January release uses `2027.1.0` so the month has no leading zero. Balena appends a revision such as `+rev1` for another push of the same monthly version. The npm version tracks the application separately.

The deployment workflow sets the date in its checkout before a configured push. For a manual release, run these commands from a clean checkout, replacing the fleet slug as needed.

```sh
node scripts/stamp-balena-release.cjs
balena push ORGANIZATION/FLEET
```
