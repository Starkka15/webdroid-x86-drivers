#!/system/bin/sh
# Dell Venue 11 Pro 7140 cameras: two UVC webcams on the xHCI controller.
#   Integrated_Webcam_FHD  USB 0bda:5757  front (video0/video1)
#   Integrated_Webcam_8M   USB 114d:1002  rear  (video2/video3, V4L2 name "Rear ...")
#
# BlissOS's external camera HAL (camera.device@3.4-external-impl) reports every USB camera as
# LENS_FACING_BACK. WebDroid's HAL reads ro.vendor.camera.external.facing.<vid>_<pid>
# (front | back | external) for each camera, so this names the front one. The provider reads it
# once as it starts, after webdroid-hwd runs this, which is why installing it takes a restart.
# Builds without that HAL change ignore the property.
#
# Run by webdroid-hwd as root: boot.sh install|boot|remove.

case "$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)/$(cat /sys/class/dmi/id/product_name 2>/dev/null)" in
    "Dell Inc./Venue 11 Pro 7140") ;;
    *) echo "not a Dell Venue 11 Pro 7140, nothing to do"; exit 0 ;;
esac

face() { # vid_pid facing
    p=ro.vendor.camera.external.facing.$1
    [ -z "$(getprop $p)" ] && setprop $p $2
    echo "$1 -> $(getprop $p)"
}

case "$1" in
    boot|install)
        face 0bda_5757 front
        face 114d_1002 back
        exit 0
        ;;
    remove)
        # ro. properties last until the next restart, which removing asks for.
        exit 0
        ;;
esac
