#!/bin/bash
# Builds every driver under drivers/ into a signed bundle wrapped in a Preware package, and
# writes the feed (feed/Packages, feed/Packages.gz) that Preware on WebDroid x86 reads.
#
#   tools/build.sh                         all drivers
#   tools/build.sh samsung/700t/accelerometer ...   only these (the feed still lists every built package)
#
# Drivers live in drivers/<make>/<model>/<driver>/ or drivers/generic/<driver>/. Preware files
# each one under the category "<make> <model>", or "Generic".
#
# The signing key is the private half of the WebDroid drivers key, kept out of this repo:
# WEBDROID_DRIVERS_KEY (default /mnt/h/webdroid-keys/drivers-ed25519.pem). Its public half
# is in the ROM (lunacy-rom, hwd/drivers.pub); webdroid-hwd installs only bundles it
# verifies. Needs GNU tar, OpenSSL 3, ar, gzip and python3 (run it in WSL).
set -euo pipefail

HERE=$(cd "$(dirname "$0")/.." && pwd)
KEY=${WEBDROID_DRIVERS_KEY:-/mnt/h/webdroid-keys/drivers-ed25519.pem}
FEED="$HERE/feed"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

[ -r "$KEY" ] || { echo "no signing key at $KEY (set WEBDROID_DRIVERS_KEY)" >&2; exit 1; }
mkdir -p "$FEED"

field() { sed -n "s/^$2=//p" "$1/manifest" | head -1 | tr -d '\r'; }

# A tar that comes out the same each time for the same files.
tarball() { tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 --format=ustar "$@"; }

json() { python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"; }
html() { python3 -c 'import html,sys; print(html.escape(sys.argv[1]))' "$1"; }

die() { echo "$1" >&2; exit 1; }

build() {
    local rel=${1%/}
    local src="$HERE/drivers/$rel"
    [ -f "$src/manifest" ] && [ -f "$src/boot.sh" ] || die "$rel: needs a manifest and a boot.sh"
    local id version make model name hardware devices checks desc full reboot category
    id=$(field "$src" id); version=$(field "$src" version)
    make=$(field "$src" make); model=$(field "$src" model); name=$(field "$src" name)
    hardware=$(field "$src" hardware); devices=$(field "$src" devices); checks=$(field "$src" checks)
    desc=$(field "$src" description); full=$(field "$src" full); reboot=$(field "$src" reboot)

    [[ "$id" =~ ^org\.webdroid\.driver\.[a-z0-9][a-z0-9.+-]*$ ]] || die "$rel: bad id '$id' (org.webdroid.driver.<name>)"
    [[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || die "$rel: bad version '$version'"
    local f
    for f in make name hardware devices checks description full; do
        [ -n "$(field "$src" $f)" ] || die "$rel: the manifest needs $f="
    done
    # Where it sits has to agree with what it says it is for.
    case "$rel" in
        generic/*/*) die "$rel: generic drivers go in drivers/generic/<driver>/" ;;
        generic/*) [ "$make" = Generic ] || die "$rel: drivers/generic/ needs make=Generic"
                   [ -z "$model" ] || die "$rel: a generic driver has no model="
                   category=Generic ;;
        */*/*/*) die "$rel: drivers go in drivers/<make>/<model>/<driver>/" ;;
        */*/*) [ "$make" != Generic ] || die "$rel: make=Generic belongs in drivers/generic/"
               [ -n "$model" ] || die "$rel: the manifest needs model="
               [ "${rel%%/*}" = "$(echo "$make" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9\n' '-')" ] ||
                   die "$rel: its folder should be named after make=$make"
               category="$make $model" ;;
        *) die "$rel: drivers go in drivers/<make>/<model>/<driver>/ or drivers/generic/<driver>/" ;;
    esac

    local w="$WORK/$id" out
    out="$w/data/usr/lib/webdroid/drivers"
    mkdir -p "$w/bundle" "$out" "$w/control"
    cp -r "$src/." "$w/bundle/"
    chmod 0755 "$w/bundle/boot.sh"
    (cd "$w/bundle" && tarball -cf "$out/$id.wdd" .)
    openssl pkeyutl -sign -rawin -inkey "$KEY" -in "$out/$id.wdd" -out "$out/$id.wdd.sig"
    # Check it against the public half, as webdroid-hwd will.
    openssl pkey -in "$KEY" -pubout -out "$w/pub.pem"
    openssl pkeyutl -verify -pubin -inkey "$w/pub.pem" -rawin -in "$out/$id.wdd" -sigfile "$out/$id.wdd.sig" >/dev/null
    # What Lunacy x86's Buttons shows for it, kept even after the driver is removed.
    printf 'name=%s\ncategory=%s\nhardware=%s\ndevices=%s\n' "$name" "$category" "$hardware" "$devices" > "$out/$id.info"

    local flags=""
    [ "$reboot" = yes ] && flags=', "PostInstallFlags": "RestartDevice", "PostUpdateFlags": "RestartDevice", "PostRemoveFlags": "RestartDevice"'
    local restart=""
    [ "$reboot" = yes ] && restart="<br><br>Restart the device after installing or removing it."
    local long
    long="<b>For:</b> $(html "$devices")<br><b>Hardware:</b> $(html "$hardware")<br><b>Checks first:</b> $(html "$checks")<br><br>$(html "$full")$restart"
    local source
    source="{\"Title\": $(json "$name"), \"Type\": \"Linux Daemon\", \"Category\": $(json "$category"), \"Feed\": \"WebDroid x86 Drivers\", \"Source\": \"https://github.com/Starkka15/webdroid-x86-drivers/tree/main/drivers/$rel\", \"License\": \"GPL-3.0\", \"FullDescription\": $(json "$long")$flags}"
    cat > "$w/control/control" <<CONTROL
Package: $id
Version: $version
Section: $category
Priority: optional
Architecture: all
Maintainer: WebDroid x86
Description: $name
Source: $source
CONTROL
    (cd "$w/control" && tarball -czf "$w/control.tar.gz" ./control)
    (cd "$w/data" && tarball -czf "$w/data.tar.gz" ./usr)
    echo "2.0" > "$w/debian-binary"
    local ipk="$FEED/${id}_${version}_all.ipk"
    rm -f "$FEED/${id}_"*_all.ipk
    (cd "$w" && ar rc "$ipk" debian-binary control.tar.gz data.tar.gz)
    echo "built $(basename "$ipk")  [$category]"
}

if [ $# -gt 0 ]; then
    names=("$@")
else
    names=()
    while IFS= read -r m; do
        d=${m%/manifest}; names+=("${d#"$HERE/drivers/"}")
    done < <(find "$HERE/drivers" -name manifest | sort)
fi
[ ${#names[@]} -gt 0 ] || die "no drivers under drivers/"
ids=()
for n in "${names[@]}"; do
    build "$n"
    ids+=("$(field "$HERE/drivers/${n%/}" id)")
done
dupe=$(printf '%s\n' "${ids[@]}" | sort | uniq -d)
[ -z "$dupe" ] || die "more than one driver has the id $dupe"

# Drop packages whose driver is gone from drivers/ (only when building everything).
if [ $# -eq 0 ]; then
    for ipk in "$FEED"/*.ipk; do
        [ -e "$ipk" ] || continue
        b=$(basename "$ipk"); keep=no
        for i in "${ids[@]}"; do [[ "$b" == "${i}_"* ]] && keep=yes; done
        [ $keep = yes ] || { rm -f "$ipk"; echo "dropped $b"; }
    done
fi

# The feed index: each package's control, with where it is and its size and checksum.
: > "$FEED/Packages"
for ipk in "$FEED"/*.ipk; do
    [ -e "$ipk" ] || continue
    ar p "$ipk" control.tar.gz | tar -xzO ./control >> "$FEED/Packages"
    {
        echo "Filename: $(basename "$ipk")"
        echo "Size: $(stat -c %s "$ipk")"
        echo "MD5Sum: $(md5sum "$ipk" | cut -d' ' -f1)"
        echo
    } >> "$FEED/Packages"
done
gzip -9n < "$FEED/Packages" > "$FEED/Packages.gz"
echo "feed: $(grep -c '^Package:' "$FEED/Packages") package(s)"
