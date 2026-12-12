# OrangePi Android TV Box setup

<p align="center">
  <img src="assets/banner.png" alt="Orange Pi Android TV Box Automation" width="100%">
</p>

Boot-time fixes for an Allwinner Android box (tested on Orange Pi 4 Pro, Android 13
userdebug) connected to a Samsung TV. Each fix is a separate module, run through one
script, `opi.sh`:

- **hdmi**: forces a working HDMI mode (720p60 or 1080p60) when the TV rejects the
  default one. It overrides the EDID the driver sees and installs an init service that
  applies it early in boot.
- **wol**: sends a Wake-on-LAN packet at boot so the TV turns on with the box. This
  Android build has no HDMI-CEC, so this is how the box wakes the TV.
- **obtainium**: installs Obtainium on the box and stages your app list (launcher, YouTube
  client, Jellyfin, Moonlight...) for import. It runs once with `setup`, not at boot.

## Requirements

- On the PC: `bash`, `adb` and coreutils (`od`, `awk`, `dd`, `stat`). No `xxd` needed.
- The box on the same network, with adb over TCP (port 5555) and a userdebug/rootable
  image (`adb root` must work).
- A fixed IP for the box (reserve it in your router).
- The TV connected and on while capturing its EDID.
- For `wol`: the TV connected by Ethernet, with "Power On with Mobile" enabled
  (Settings > General > Network > Expert Settings). It has to be in standby, not unplugged.
- For `obtainium`: the Obtainium APK and an export of your app list (see below).

## Layout

```
opi.sh                  # entry point: ./opi.sh <hdmi|wol|obtainium|all> <command> [args]
.env.example            # settings template (copy to .env)
lib/common.sh           # shared helpers: adb, connect, remount
modules/hdmi/           # HDMI fix: hdmi.sh, device/opi-edid.sh, device/opi-edid.rc
modules/hdmi/edid/      # captured and generated EDIDs
modules/wol/            # Wake-on-LAN: wol.sh, device/opi-wol.sh, device/opi-wol.rc
modules/obtainium/      # Obtainium: obtainium.sh, files/ (APK and export, not in git)
```

## Setup

```bash
chmod +x opi.sh
cp .env.example .env
```

Edit `.env`:

```bash
OPI_HOST=192.168.1.100         # the box's IP
OPI_PORT=5555
HDMI_MODE=1080p60              # 720p60 or 1080p60: the mode installed at boot
CONNECTOR=card0-HDMI-A-1
TV_MAC=aa:bb:cc:dd:ee:ff       # the TV's wired MAC (for wol)
OBT_APK="$DIR/modules/obtainium/files/obtainium.apk"        # Obtainium APK
OBT_CONFIG="$DIR/modules/obtainium/files/obtainium-export.json"   # your app list
```

`opi.sh` reads `.env` and nothing else, so every setting lives there. Keep `.env` out of git
(`echo .env >> .gitignore`). To manage another box, use `ENV_FILE=other.env ./opi.sh ...`.

Also ignore `modules/obtainium/files/`: the Obtainium export can contain API tokens.

## HDMI: first use

**1. Capture the TV's EDID** (TV on and connected):

```bash
./opi.sh hdmi capture
```

This saves `modules/hdmi/edid/original.edid`. You only need to do it once per TV.
If this fix is already installed on the box (`./opi.sh hdmi status` says `installed`),
the capture may read the overridden EDID instead of the real one. Run
`./opi.sh hdmi uninstall` first (it reboots), then capture.

**2. Test a mode live** (not persistent, a reboot undoes it):

```bash
./opi.sh hdmi apply 1080p60
```

**3. Make it permanent.** Set the mode you tested in `.env`, then install (reboots the box):

```bash
# .env
HDMI_MODE=1080p60
```

```bash
./opi.sh hdmi install
```

> **`apply` does not change what `install` uses.** `apply 1080p60` is only a live test.
> `install` with no mode always uses `HDMI_MODE` from `.env`. So after testing a mode,
> either set it as `HDMI_MODE` in `.env` or pass it explicitly: `./opi.sh hdmi install 1080p60`.
> The line `hdmi: installed (<mode>)` in the output confirms which mode was installed.

After the reboot, `./opi.sh hdmi status` should show the installed resolution.

## HDMI: commands

| Command | What it does |
|---|---|
| `./opi.sh hdmi capture` | Save the TV's EDID |
| `./opi.sh hdmi build [mode]` | Create the patched EDID only (offline) |
| `./opi.sh hdmi apply [mode]` | Push and apply now, lost on reboot |
| `./opi.sh hdmi install [mode]` | Apply at every boot, reboots |
| `./opi.sh hdmi uninstall` | Remove the boot service, reboots |
| `./opi.sh hdmi status` | Show the active mode and whether it's installed |

`mode` is `720p60` or `1080p60`. When you leave it out, `HDMI_MODE` from `.env` is used,
for every command. A mode passed on the command line applies to that run only and is
not saved anywhere. To switch the boot mode, change `HDMI_MODE` and run `install` again;
you don't need to uninstall first.

## Wake-on-LAN

Before you start:
1. Connect the TV by Ethernet and enable "Power On with Mobile".
2. Get the TV's wired MAC (TV: Settings > General > Network > Network Status, or from your
   PC: `ping -c1 <tv-ip>` then `ip neigh show <tv-ip>`) and put it in `.env` as `TV_MAC`.
3. Test from your PC with the TV in standby: `wol <MAC>`. If this doesn't wake it,
   the box can't either.

```bash
./opi.sh wol apply        # send the packet now (TV in standby)
./opi.sh wol install      # send it at every boot, reboots
./opi.sh wol uninstall
./opi.sh wol status
```

At boot the service waits until the box has an address, then sends the packet 3 times
(the TV may miss one while settling).

> The device script assumes a `192.168.2.x` network and broadcasts to `192.168.2.255`.
> If yours is different, edit `BCAST` and the `grep` in `modules/wol/device/opi-wol.sh`.

## Obtainium

1. Put the Obtainium APK in `modules/obtainium/files/obtainium.apk`.
2. Export your app list from an Obtainium you already use (Import/Export > Export) and save
   it as `modules/obtainium/files/obtainium-export.json`.
3. Run:

```bash
./opi.sh obtainium setup     # installs the APK, copies the export, opens the app
./opi.sh obtainium status
```

4. On the box: Import/Export > Import, then pick `Download/obtainium-export.json`.
   Obtainium has no command-line import, so this step is manual.

`setup` installs and opens the app; `all install` installs it without opening it. Neither
remounts or reboots by itself. Only list apps in the export that Obtainium can install on
its own (GitHub or F-Droid sources). APKMirror sources are track-only, so they won't install.

## Everything at once

```bash
./opi.sh all install      # fix the resolution, set up the TV wake-up, install Obtainium; one reboot
./opi.sh all uninstall    # removes the hdmi and wol services; leaves Obtainium installed
./opi.sh all status
```

Before `all install`, `.env` must be complete and the Obtainium files must exist
(`modules/obtainium/files/`). After the reboot, import your app list inside Obtainium
(Import/Export > Import): that step can't be automated.

## Troubleshooting

- **`Permission denied`**: run `chmod +x opi.sh`.
- **`cannot reach ...`**: check `OPI_HOST` in `.env` and that the box is on the network.
- **`run './opi.sh hdmi capture' first`**: no `original.edid` yet; see step 1.
- **`unknown mode`**: only `720p60` and `1080p60` are supported