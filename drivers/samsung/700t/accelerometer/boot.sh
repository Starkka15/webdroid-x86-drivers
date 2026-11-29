#!/system/bin/sh
# Samsung Series 7 Slate (700T) accelerometer: an ST LIS331DLH at 0x18 on the i801 SMBus.
#
# The 700T's DSDT declares it as \_SB.PCI0.A_CC, _HID "SMO8620", with ICID() = 0x18 and
# ICBS() = 0 (the i801 SMBus), but its _CRS is an empty end tag: with no I2cSerialBus
# resource, ACPI creates no i2c client, and no driver lists SMO8620 anyway. st_accel_i2c
# drives the part once a client exists, so this creates one by hand. Android's IIO sensors
# HAL (sensors.iio, inside system_server) then finds it when it starts, which is why
# webdroid-hwd runs this before zygote and why installing it takes a restart.
#
# The chip is mounted turned 180 degrees about z (Fedora on this tablet needs the mount
# matrix "-1,0,0; 0,-1,0; 0,0,1"), so x and y are negated for the HAL.
#
# Run by webdroid-hwd as root: boot.sh install|boot|remove.

case "$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)/$(cat /sys/class/dmi/id/product_name 2>/dev/null)" in
    "SAMSUNG ELECTRONICS CO., LTD./700T") ;;
    *) echo "not a Samsung 700T, nothing to do"; exit 0 ;;
esac

bound() { grep -qs lis331dlh /sys/bus/iio/devices/iio:device*/name; }

smbus() {
    for a in /sys/bus/i2c/devices/i2c-*; do
        case "$(cat "$a/name" 2>/dev/null)" in
            *I801*|*i801*) echo "$a"; return 0 ;;
        esac
    done
    return 1
}

case "$1" in
    boot|install)
        # The HAL reads these once, as it starts. ro. properties can only be set once.
        [ -z "$(getprop ro.iio.accel.x.opt_scale)" ] && setprop ro.iio.accel.x.opt_scale -1
        [ -z "$(getprop ro.iio.accel.y.opt_scale)" ] && setprop ro.iio.accel.y.opt_scale -1
        bound && exit 0
        modprobe i2c_i801 2>/dev/null
        modprobe st_accel_i2c || { echo "st_accel_i2c won't load"; exit 1; }
        bus=$(smbus) || { echo "no i801 SMBus adapter"; exit 1; }
        echo "lis331dlh 0x18" > "$bus/new_device"
        for i in 1 2 3 4 5 6 7 8 9 10; do
            bound && { echo "accelerometer bound on ${bus##*/}"; exit 0; }
            sleep 0.2
        done
        echo "the accelerometer didn't answer on ${bus##*/}"
        echo 0x18 > "$bus/delete_device" 2>/dev/null
        exit 1
        ;;
    remove)
        bus=$(smbus) && echo 0x18 > "$bus/delete_device" 2>/dev/null
        exit 0
        ;;
esac
