#!/bin/bash

set -euo pipefail
# buildroots uboot-tools are ancient. Use the one from our uboot build.
# Not the glob alone: the target uboot-tools package (dumpimage, for the kexec
# reboot) builds in uboot-tools-<version>/, which uboot-*/ matches too. Two
# matches made the second mkimage an argument of the first, which then wrote
# neither boot.scr.uimg nor the FIT and still exited 0: an image with an
# empty /boot.
mkimage=
for m in "$BUILD_DIR"/uboot-*/tools/mkimage; do
	case "$m" in "$BUILD_DIR"/uboot-tools-*) continue ;; esac
	[ -z "$mkimage" ] || { echo "post_build.sh: more than one U-Boot build: $mkimage $m" >&2; exit 1; }
	mkimage=$m
done
[ -x "$mkimage" ] || { echo "post_build.sh: no mkimage in the U-Boot build" >&2; exit 1; }

cd "${0%/*}"
mkdir -p $TARGET_DIR/boot/
"$mkimage" -A arm -T script -d boot.scr $TARGET_DIR/boot/boot.scr.uimg

cp $PWD/*.its "$BINARIES_DIR/"
cd "$BINARIES_DIR"
"$mkimage" -E -f "turing-pi2.its" "$TARGET_DIR/boot/turing-pi2.itb"
for f in boot.scr.uimg turing-pi2.itb; do
	[ -s "$TARGET_DIR/boot/$f" ] || { echo "post_build.sh: $TARGET_DIR/boot/$f was not written" >&2; exit 1; }
done

if [ -e ${TARGET_DIR}/etc/inittab ]; then
	grep -qE '^GS0::' ${TARGET_DIR}/etc/inittab || \
    sed -i '/GENERIC_SERIAL/a\
GS0::respawn:/sbin/getty -L ttyGS0 115200 vt100 # BMC-USB-OTG' ${TARGET_DIR}/etc/inittab
fi

# The kexec reboot (/sbin/kexec-reboot), runlevel 6 only, so poweroff and halt
# never kexec: load after rcK, exec before `umount -a -r`, while every
# filesystem is still mounted and its log can be written. When the inittab
# still has swapoff, exec stays after that line. A later post-build script
# may delete swapoff; a rebuild then finds no swapoff line, and exec still
# has to land before umount. exec runs umount -a -r itself before kexec -e;
# when it returns (nothing loaded, or kexec -e failed) the inittab's own
# umount and /sbin/reboot follow.
# sysvinit runs the entries of a runlevel in file order. A changed Buildroot
# inittab without these anchors, or with the hook out of order, fails the
# build instead of dropping or misplacing the hook. Old kx lines are dropped
# first, so a rebuild into the same target puts them where they belong now.
inittab="${TARGET_DIR}/etc/inittab"
grep -q '^shd0:06:wait:/etc/init.d/rcK$' "$inittab" &&
	grep -q '^shd2:06:wait:/bin/umount -a -r$' "$inittab" &&
	grep -q '^reb0:6:wait:/sbin/reboot$' "$inittab" ||
	{ echo "post_build.sh: inittab has no rcK/umount/reboot entries for the kexec hook" >&2; exit 1; }
#
# close-storage goes right before umount -a -r, runlevels 0 and 6: without it
# the persistent storage is not marked clean (see /sbin/close-storage).
sed -i -e '/^kx[le]:/d' -e '/^shdc:/d' "$inittab"
sed -i -e '/^shd0:06:wait:\/etc\/init.d\/rcK$/a\
kxl:6:wait:/sbin/kexec-reboot load' \
	-e '/^shd2:06:wait:\/bin\/umount -a -r$/i\
kxe:6:wait:/sbin/kexec-reboot exec\
shdc:06:wait:/sbin/close-storage' "$inittab"
order=$(grep -E '^(shd0|kxl|shd1|kxe|shdc|shd2|reb0):' "$inittab" | cut -d: -f1 | tr '\n' ' ')
if grep -q '^shd1:06:wait:/sbin/swapoff -a$' "$inittab"; then
	want="shd0 kxl shd1 kxe shdc shd2 reb0 "
else
	want="shd0 kxl kxe shdc shd2 reb0 "
fi
[ "$order" = "$want" ] ||
	{ echo "post_build.sh: kexec hook or close-storage out of order in inittab: $order" >&2; exit 1; }
chmod 755 "${TARGET_DIR}/sbin/kexec-reboot" "${TARGET_DIR}/sbin/close-storage" \
	"${TARGET_DIR}/etc/init.d/S95kexec-status"


# tries to retrieve the official firmware version and print it into
# /etc/os-release
overwrite_os_release() {
    # ${VAR:-} not $VAR: this file runs under `set -u`, so an unset
    # BUILD_VERSION is a hard error rather than falling through to the
    # git-describe branch three lines down that exists to handle exactly that.
    if [[ -n "${BUILD_VERSION:-}" ]]; then
        build_version="$BUILD_VERSION"
    else
        build_version=$(git describe --tags)
        if [[ $? -ne 0 ]]; then
            echo "Error: Failed to get version from git describe"
            build_version="v2-unknown"
        fi
    fi

    # ${TARGET_DIR}, not the build host: with the absolute path this function
    # rewrote the CI container's own /etc/os-release and shipped Buildroot's
    # (VERSION=2024.05.1), so `tpi info` on hive.1 reported the wrong version.
    os_release_file="${TARGET_DIR}/etc/os-release"

    # Buildroot generates this same file with its own release in it, and this
    # block overwrites the lot -- so on a finished image nothing recorded which
    # Buildroot the firmware was built from. bmcd reported PRETTY_NAME as the
    # "Buildroot release" on the web interface's About page instead, which is
    # why a board built on 2025.02.17 claimed to be running "Turing Pi v2.2.0".
    # Buildroot's own Makefile exports BR2_VERSION to every recipe, post-build
    # scripts included, so BUILDROOT_VERSION puts it back under its own key.
    {
        echo "NAME=turingpi"
        echo "PRETTY_NAME=Turing Pi ${build_version%%-*}"
        echo "VERSION=${build_version}"
        echo "BUILDROOT_VERSION=${BR2_VERSION:-unknown}"
    } > "$os_release_file"

    echo "Firmware version set to ${build_version}, built on Buildroot ${BR2_VERSION:-unknown}"
}

overwrite_os_release

# Node MSD: /dev/disk/by-tpi/nodeN. '*' runs the helper on add and on remove.
# '@' would skip remove, so a link would survive RockUSB teardown until another disk appeared.
mdev_script="mdev-tpi-msd-symlink"
mconf="${TARGET_DIR}/etc/mdev.conf"
chmod 755 "${TARGET_DIR}/usr/bin/${mdev_script}" 2>/dev/null || true
if [ -f "${mconf}" ]; then
	sed -i '\|tp2bmc/board.*mdev-tpi-msd-symlink|d' "${mconf}"
	sed -i 's/root:usb/root:root/g' "${mconf}"
	sed -i '/# mdev-tpi-msd-symlink (#225)/d' "${mconf}"
	sed -i '/# mdev-tpi-msd-usb (#225)/d' "${mconf}"
	sed -i '/sd\[a-z\].*mdev-tpi-msd-symlink/d' "${mconf}"
	sed -i '/^[12]-1.*mdev-tpi-msd-symlink/d' "${mconf}"
	if ! grep -q '\*/usr/bin/mdev-tpi-msd-symlink' "${mconf}"; then
		printf '\n# mdev-tpi-msd-symlink (#225)\nsd[a-z]\troot:disk\t660\t*/usr/bin/%s\n' \
			"${mdev_script}" >>"${mconf}"
		printf '# mdev-tpi-msd-usb (#225) — stale by-tpi on hub port disconnect\n' >>"${mconf}"
		# root:root — there is no "usb" group in Buildroot; root:usb breaks mdev -s.
		# 1-1 and 2-1 alone are the root port of a board without a hub (v2.4);
		# the helper ignores them elsewhere.
		printf '1-1(\\.[1-4])?(:.*)?\troot:root\t660\t*/usr/bin/%s\n' "${mdev_script}" >>"${mconf}"
		printf '2-1(\\.[1-4])?(:.*)?\troot:root\t660\t*/usr/bin/%s\n' "${mdev_script}" >>"${mconf}"
	fi
fi

# /var/log is a symlink to /tmp in the sysv skeleton. A mount on that symlink
# would cover /tmp. Replace it with a real directory in the image; S00varlog
# mounts the tmpfs on it at boot.
if [ -L "${TARGET_DIR}/var/log" ]; then
	rm -f "${TARGET_DIR}/var/log"
fi
mkdir -p "${TARGET_DIR}/var/log"
[ -d "${TARGET_DIR}/var/log" ] && [ ! -L "${TARGET_DIR}/var/log" ] ||
	{ echo "post_build.sh: /var/log is not a real directory" >&2; exit 1; }

# rsyslog replaces BusyBox syslogd and klogd. Leaving those init scripts in
# the image would start a second logger.
[ ! -e "${TARGET_DIR}/etc/init.d/S01syslogd" ] ||
	{ echo "post_build.sh: S01syslogd is still in the image" >&2; exit 1; }
[ ! -e "${TARGET_DIR}/etc/init.d/S02klogd" ] ||
	{ echo "post_build.sh: S02klogd is still in the image" >&2; exit 1; }
[ -x "${TARGET_DIR}/etc/init.d/S01rsyslogd" ] ||
	{ echo "post_build.sh: S01rsyslogd is missing" >&2; exit 1; }
[ -x "${TARGET_DIR}/etc/init.d/S00varlog" ] ||
	{ echo "post_build.sh: S00varlog is missing" >&2; exit 1; }
[ -x "${TARGET_DIR}/usr/sbin/import-syslog-collector" ] ||
	{ echo "post_build.sh: import-syslog-collector is missing" >&2; exit 1; }

# Without it a factory card keeps an overlay of 32 MiB. Buildroot does not
# build it by default, and nothing else in the image would miss it.
[ -x "${TARGET_DIR}/sbin/resize2fs" ] || [ -x "${TARGET_DIR}/usr/sbin/resize2fs" ] ||
	{ echo "post_build.sh: resize2fs is missing" >&2; exit 1; }
