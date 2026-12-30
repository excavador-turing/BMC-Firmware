#!/bin/sh
#
# /var/log at boot: /etc/init.d/S00varlog.
#
# The skeleton ships /var/log as a symlink to /tmp. This suite checks that
# the script turns that into a directory, mounts a tmpfs, falls back to a
# bind of /tmp, and writes the boot mark. It also checks the image
# configuration that makes rsyslog the logger.
#
# Run:  sh tests/varlog.sh
#
set -u

SCRIPT=${SCRIPT:-tp2bmc/board/tp2bmc/overlay/etc/init.d/S00varlog}
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$*"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$*"; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT INT TERM
bin="$work/bin"
trace="$work/trace"
mkdir -p "$bin" "$work/tmp"

cat > "$bin/mount" <<'STUB'
#!/bin/sh
echo "mount $*" >> "$STUB_TRACE"
if [ "${STUB_TMPFS_FAIL:-0}" = 1 ]; then
	case " $* " in
		*" tmpfs "*) exit 1 ;;
	esac
fi
# Record a successful mount so mountpoint can see it.
: > "$STUB_MOUNTED"
exit 0
STUB
cat > "$bin/mountpoint" <<'STUB'
#!/bin/sh
[ -f "$STUB_MOUNTED" ]
STUB
cat > "$bin/blkid" <<'STUB'
#!/bin/sh
want=
for arg in "$@"; do
	case "$arg" in
		"${STUB_LOG_PART:-none}") want=log ;;
		PARTUUID=*) want=uuid ;;
	esac
done
case "$want" in
	log)
		echo log
		;;
	uuid)
		[ "${STUB_ROOT_PART:-}" ] || exit 1
		printf '%s\n' "$STUB_ROOT_PART"
		;;
	*) exit 1 ;;
esac
STUB
chmod +x "$bin"/*

export STUB_TRACE="$trace" STUB_MOUNTED="$work/mounted"
export MOUNT_BIN="$bin/mount" MOUNTPOINT_BIN="$bin/mountpoint"
export TMP="$work/tmp" BOOT_ID_FILE="$work/boot_id"
export BLKID_BIN="$bin/blkid" ROOT_DEV="$work/no-disk"
export PROC_MOUNTS="$work/mounts" PROC_CMDLINE="$work/cmdline"
echo 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' > "$BOOT_ID_FILE"
: > "$PROC_MOUNTS"
: > "$PROC_CMDLINE"

reset() {
	rm -rf "$work/varlog" "$trace" "$work/mounted"
	: > "$trace"
	STUB_TMPFS_FAIL=0
	STUB_LOG_PART=
	STUB_ROOT_PART=
	export STUB_TMPFS_FAIL STUB_LOG_PART STUB_ROOT_PART
	ROOT_DEV="$work/no-disk"
	export ROOT_DEV
	: > "$PROC_MOUNTS"
	: > "$PROC_CMDLINE"
}

run() {
	VARLOG="$work/varlog" "$SCRIPT" start > "$work/out" 2>&1
}

# The skeleton layout: /var/log is a symlink.
reset
ln -s ../tmp "$work/varlog"
if run && [ -d "$work/varlog" ] && [ ! -L "$work/varlog" ]; then
	ok "a symlink becomes a real directory"
else
	bad "a symlink becomes a real directory: $(cat "$work/out")"
fi

reset
mkdir "$work/varlog"
if run && grep -q 'tmpfs' "$trace" && grep -q 'size=8M' "$trace"; then
	ok "an 8 MiB tmpfs is mounted on /var/log"
else
	bad "an 8 MiB tmpfs is mounted on /var/log: $(cat "$trace")"
fi

reset
mkdir "$work/varlog"
STUB_LOG_PART=/dev/mmcblk0p3
ROOT_DEV=/dev/mmcblk0
export STUB_LOG_PART ROOT_DEV
if run && grep -q '/dev/mmcblk0p3' "$trace" && ! grep -q 'tmpfs' "$trace"; then
	ok "a log partition on the root disk is mounted"
else
	bad "a log partition on the root disk is mounted: $(cat "$trace")"
fi

reset
mkdir "$work/varlog"
STUB_LOG_PART=/dev/mmcblk1p3
ROOT_DEV=/dev/mmcblk0
export STUB_LOG_PART ROOT_DEV
if run && grep -q 'tmpfs' "$trace" && ! grep -q '/dev/mmcblk1' "$trace"; then
	ok "a log partition on another disk is not mounted"
else
	bad "a log partition on another disk is not mounted: $(cat "$trace")"
fi

reset
mkdir "$work/varlog"
STUB_LOG_PART=/dev/mmcblk0p3
ROOT_DEV=
export STUB_LOG_PART ROOT_DEV
cat > "$PROC_MOUNTS" <<'EOF'
overlay / overlay rw 0 0
/dev/mmcblk0p2 /mnt/rom erofs ro 0 0
EOF
if run && grep -q '/dev/mmcblk0p3' "$trace" && ! grep -q 'tmpfs' "$trace"; then
	ok "a card boot finds the log partition from /mnt/rom"
else
	bad "a card boot finds the log partition from /mnt/rom: $(cat "$trace")"
fi

reset
mkdir "$work/varlog"
STUB_LOG_PART=/dev/mmcblk0p3
STUB_ROOT_PART=/dev/mmcblk0p2
ROOT_DEV=
export STUB_LOG_PART STUB_ROOT_PART ROOT_DEV
cat > "$PROC_MOUNTS" <<'EOF'
overlay / overlay rw 0 0
/dev/root /mnt/rom erofs ro 0 0
EOF
printf '%s\n' 'loglevel=4 root=PARTUUID=c400c0fa-94ad-4134-8340-a591ce8213c3 rootfstype=erofs' > "$PROC_CMDLINE"
if run && grep -q '/dev/mmcblk0p3' "$trace" && ! grep -q 'tmpfs' "$trace"; then
	ok "a card boot resolves /dev/root through PARTUUID"
else
	bad "a card boot resolves /dev/root through PARTUUID: $(cat "$trace")"
fi

reset
mkdir "$work/varlog"
ROOT_DEV=
export ROOT_DEV
cat > "$PROC_MOUNTS" <<'EOF'
overlay / overlay rw 0 0
/dev/ubiblock0_1 /mnt/rom erofs ro 0 0
EOF
printf '%s\n' 'loglevel=4 ubi.mtd=ubi ubi.block=0,rootfs root=254:0' > "$PROC_CMDLINE"
if run && grep -q 'tmpfs' "$trace" && ! grep -q '/dev/mmcblk' "$trace"; then
	ok "a NAND boot keeps /var/log on the tmpfs"
else
	bad "a NAND boot keeps /var/log on the tmpfs: $(cat "$trace")"
fi

reset
mkdir "$work/varlog"
STUB_TMPFS_FAIL=1
export STUB_TMPFS_FAIL
if run && grep -q -- '--bind' "$trace"; then
	ok "a failed tmpfs mount bind-mounts /tmp"
else
	bad "a failed tmpfs mount bind-mounts /tmp: $(cat "$trace") $(cat "$work/out")"
fi

reset
mkdir "$work/varlog"
if run && grep -q 'boot mark boot_id=aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee' "$work/varlog/syslog"; then
	ok "the boot mark carries the kernel boot id"
else
	bad "the boot mark carries the kernel boot id: $(cat "$work/varlog/syslog" 2>/dev/null)"
fi

reset
mkdir "$work/varlog"
: > "$work/mounted"
if run && [ ! -s "$trace" ]; then
	ok "an already mounted /var/log is left alone"
else
	bad "an already mounted /var/log is left alone: $(cat "$trace")"
fi

defconfig=tp2bmc/configs/tp2bmc_defconfig
fragment=tp2bmc/board/tp2bmc/busybox.fragment
if grep -q '^BR2_PACKAGE_RSYSLOG=y$' "$defconfig" &&
	grep -q '^BR2_PACKAGE_BUSYBOX_SHOW_OTHERS=y$' "$defconfig" &&
	grep -q '^# BR2_PACKAGE_RSYSLOG_EXTRA_PLUGINS is not set$' "$defconfig"; then
	ok "the defconfig builds rsyslog without extra plugins"
else
	bad "the defconfig builds rsyslog without extra plugins"
fi
if grep -q '^# CONFIG_SYSLOGD is not set$' "$fragment" &&
	grep -q '^# CONFIG_KLOGD is not set$' "$fragment" &&
	! grep -q '^# CONFIG_LOGGER is not set$' "$fragment"; then
	ok "BusyBox syslogd and klogd are off, logger stays"
else
	bad "BusyBox syslogd and klogd are off, logger stays"
fi

conf=tp2bmc/board/tp2bmc/overlay/etc/rsyslog.conf
if grep -q '/var/log/syslog' "$conf" &&
	grep -q '/var/log/auth.log' "$conf" &&
	grep -q '/var/log/kern.log' "$conf" &&
	grep -q '/var/log/bmcd.log' "$conf" &&
	grep -q 'PermitNonKernelFacility="on"' "$conf" &&
	grep -q 'KeepKernelTimestamp="on"' "$conf" &&
	grep -q 'workDirectory="/run/rsyslog"' "$conf" &&
	grep -q 'rotation.sizeLimitCommand="/usr/sbin/rotate-log /var/log/auth.log"' "$conf" &&
	grep -q 'rotation.sizeLimitCommand="/usr/sbin/rotate-log /var/log/bmcd.log"' "$conf" &&
	grep -q 'rotation.sizeLimitCommand="/usr/sbin/rotate-log /var/log/kern.log"' "$conf" &&
	grep -q 'rotation.sizeLimitCommand="/usr/sbin/rotate-log /var/log/syslog"' "$conf"; then
	ok "rsyslog.conf writes the four Debian-style files"
else
	bad "rsyslog.conf writes the four Debian-style files"
fi

if [ -e tp2bmc/board/tp2bmc/overlay/etc/default/syslogd ]; then
	ok "the hand-set collector file is kept"
else
	bad "the hand-set collector file is kept"
fi

printf '%s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
