# WebDroid x86 Drivers

Driver fixes for hardware that BlissOS doesn't set up by itself on WebDroid x86, as Preware
packages. WebDroid x86 adds this feed to Preware ("WebDroid x86 Drivers"). Install a driver
there, and restart when it asks.

The ROM holds nothing device-specific. Its helper, `webdroid-hwd`, installs a driver only if
the driver is signed with the WebDroid drivers key. It runs the driver's `boot.sh` as root at
every boot, before Android starts.

## Finding a driver in Preware

Drivers are filed by make and model. In Preware, open **Available Packages**, then
**Linux Daemon** (or switch to **Feeds** and pick **WebDroid x86 Drivers**). Then pick your
device, for example **Samsung Series 7 Slate (700T)**, or **Generic** for drivers that work on
many devices.

Every driver's page says:

- **For:** the exact devices it was made for;
- **Hardware:** the part it drives;
- **Checks first:** what it checks before doing anything. A driver does nothing on hardware
  it wasn't made for.

## Layout

```
drivers/
  <make>/<model>/<driver>/     a driver for one device, e.g. samsung/700t/accelerometer
  generic/<driver>/            a driver for any device with a given part
```

Preware files a driver under the category `<make> <model>` from its manifest, or `Generic`.
The build checks that the folder agrees with the manifest.

## A driver

Each driver folder holds:

- `manifest`, `key=value` lines:
  - `id`: the package id, `org.webdroid.driver.<name>`;
  - `version`: numbers and dots;
  - `make`: the maker as people know it (`Samsung`), or `Generic`;
  - `model`: the model as people know it, model number in brackets
    (`Series 7 Slate (700T)`). Leave it out for Generic;
  - `name`: Preware's title. For a device driver, start with the make and model
    (`Samsung 700T Accelerometer`), since the installed list doesn't show categories;
  - `hardware`: the exact part it drives (chip, bus, address, or PCI/USB/ACPI ids);
  - `devices`: the exact devices it was made for, and any close models it is *not* for.
    Only list devices that someone has actually checked;
  - `checks`: in plain words, what `boot.sh` checks before it does anything;
  - `description`: one line on what it fixes;
  - `full`: the longer story, for Preware's package page;
  - `reboot=yes` if Android has to restart before it takes effect. That covers anything the
    sensors HAL or input stack finds at boot.
- `boot.sh`, run as `sh boot.sh <action>` with a 20-second limit:
  - `boot`: at every boot;
  - `install`: just after it is installed;
  - `remove`: just before it is removed.

  It must check the hardware itself and exit quietly on anything else, since anyone can
  install any package. Device drivers check the firmware's DMI strings
  (`/sys/class/dmi/id/sys_vendor`, `product_name`) exactly. Generic drivers check the
  part's own PCI, USB or ACPI ids.
- Any other files it needs, beside `boot.sh`.

## Building the feed

In WSL:

```sh
tools/build.sh                              # every driver
tools/build.sh samsung/700t/accelerometer   # one driver
```

It signs each driver with `WEBDROID_DRIVERS_KEY` (default
`/mnt/h/webdroid-keys/drivers-ed25519.pem`), which never goes in this repository. It wraps each
one in an ipk and writes `feed/Packages` and `feed/Packages.gz`. Building everything also
drops packages whose driver folder is gone.

Commit the feed with the drivers. Preware reads it from
`https://raw.githubusercontent.com/Starkka15/webdroid-x86-drivers/main/feed`.

## Drivers

### Samsung Series 7 Slate (700T)

| Driver | Hardware | Fixes |
|---|---|---|
| [Accelerometer](drivers/samsung/700t/accelerometer) | ST LIS331DLH at 0x18 on the Intel SMBus | No auto-rotate. The firmware names the chip but not its bus, so no driver claims it. This binds it and turns its axes to match the screen. |

### Dell Venue 11 Pro (7140)

| Driver | Hardware | Fixes |
|---|---|---|
| [Cameras](drivers/dell/venue-11-pro-7140/cameras) | Front Integrated_Webcam_FHD (USB 0bda:5757), rear Integrated_Webcam_8M (USB 114d:1002) | Both cameras show as rear cameras. This marks the front one as front. Needs a WebDroid x86 build from December 2026 or later. |

### Generic

None yet.

## License

GPL-3.0.
