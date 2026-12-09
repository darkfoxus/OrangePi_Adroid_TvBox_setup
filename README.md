# opi-hdmi-fix

Force a working HDMI mode on an Allwinner Android box (tested on Orange Pi 4 Pro,
Android 13 userdebug for a Samsung TV) when the TV rejects the default mode. It overrides the EDID
the driver sees, and installs an init service that does it early in boot.

## Requirements
- `adb`, `bash`, `xxd`-free: only coreutils, `od`, `awk`, `dd`
- Box on the network with adb over TCP (port 5555) and a rootable image
- TV connected and on while capturing

## Usage
```bash
export OPI_HOST=192.168.2.30
./opi-hdmi.sh capture          # save the TV's EDID
./opi-hdmi.sh build 1080p60    # create patched EDID
./opi-hdmi.sh apply 1080p60    # test live (lost on reboot)
./opi-hdmi.sh install 1080p60  # make permanent (reboots the box)
./opi-hdmi.sh status
./opi-hdmi.sh uninstall
```

## Notes
- Cropped edges are TV overscan: enable "Ajustar pantalla"/Fit to Screen on the TV.
- If the screen stays blank, the box is still reachable by adb: run `apply 720p60`
  or `uninstall`. Reserve a fixed IP for the box in your router.
- The first seconds of boot (logo) are set by the bootloader and are not affected.
- Paths (`card0-HDMI-A-1`, `/sys/class/hdmi/hdmi`) are specific to this SoC.