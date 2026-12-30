#!/bin/sh
# ==============================================================================
# Extract U60 Pro (MU5250) factory WCN7850 firmware/calibration files while the
# device is running the OpenWrt userspace takeover (openwrt-Mu5250), then pack
# them into /tmp/u60-fw.tar.gz for the Mwrt GitHub Actions build.
#
# Usage on the router (OpenWrt SSH / WebSSH):
#   sh extract-fw-on-openwrt.sh
#
# The files come from the read-only stock modem/firmware partition (vfat, often
# /dev/mmcblk0p1, mounted read-only below); OpenWrt's own files are not touched.
# ==============================================================================
set -eu

OUT=/tmp/u60-fw.tar.gz
STAGE="/tmp/.u60-fw-stage.$$"
MNT="/tmp/.u60-fw-mnt.$$"
KIWI=""
MOUNTED=""

mkdir -p "$STAGE" "$MNT"
cleanup() {
  if [ -n "$MOUNTED" ]; then umount "$MNT" 2>/dev/null || true; fi
  rm -rf "$STAGE" "$MNT" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Check a directory that contains image/kiwi (mounted partition layout) or
# firmware/image/kiwi (stock rootfs layout).
check_dir() {
  for d in "$1/image/kiwi" "$1/firmware/image/kiwi"; do
    if [ -s "$d/amss20.bin" ] || [ -s "$d/amss.bin" ]; then
      echo "$d"
      return 0
    fi
  done
  return 1
}

echo "==> Looking for factory image/kiwi directory ..."

# 1) Partitions already mounted (visible in this mount namespace)
for mp in $(awk '$1 ~ /mmcblk0p/ {print $2}' /proc/mounts 2>/dev/null); do
  if d="$(check_dir "$mp")"; then KIWI="$d"; break; fi
done

# 2) Well-known stock paths (if the stock root is visible from here)
if [ -z "$KIWI" ]; then
  for base in /firmware /vendor/firmware /proc/1/root /proc/1/root/firmware; do
    if d="$(check_dir "$base" 2>/dev/null)"; then KIWI="$d"; break; fi
  done
fi

# 3) Mount candidate vfat partitions read-only (modem firmware lives on vfat)
if [ -z "$KIWI" ]; then
  for dev in /dev/mmcblk0p1 /dev/mmcblk0p2 /dev/mmcblk0p3 /dev/mmcblk0p4 \
             /dev/mmcblk0p5 /dev/mmcblk0p6 /dev/mmcblk0p7 /dev/mmcblk0p8 \
             /dev/block/by-name/modem /dev/block/bootdevice/by-name/modem; do
    [ -b "$dev" ] || continue
    if mount -t vfat -o ro "$dev" "$MNT" 2>/dev/null; then
      if d="$(check_dir "$MNT")"; then
        KIWI="$d"; MOUNTED=1
        echo "    found on $dev"
        break
      fi
      umount "$MNT" 2>/dev/null || true
    fi
  done
fi

if [ -z "$KIWI" ]; then
  echo "ERROR: 找不到原厂 image/kiwi 目录（amss20.bin 等）。" >&2
  echo "       可切回原厂系统后按 README 的 WebSSH tar 命令打包；或检查 /dev/mmcblk0p1 是否存在。" >&2
  exit 1
fi
echo "==> KIWI dir: $KIWI"

# Copy the four required files (keep original names; upstream extractor matches by name)
for n in amss20.bin amss.bin phy_ucode20.elf m3.bin bdwlan.elf regdb.bin; do
  if [ -s "$KIWI/$n" ]; then
    cp -f "$KIWI/$n" "$STAGE/$n"
    echo "    + $n ($(wc -c < "$KIWI/$n") bytes)"
  fi
done

# regulatory.db is optional: the kernel build script downloads it from kernel.org if absent
for r in /proc/1/root/lib/firmware/regulatory.db /lib/firmware/regulatory.db; do
  if [ -s "$r" ] && [ ! -s "$STAGE/regulatory.db" ]; then
    cp -f "$r" "$STAGE/regulatory.db"
    echo "    + regulatory.db from $r ($(wc -c < "$r") bytes)"
    break
  fi
done

# Validate required files
missing=""
if [ ! -s "$STAGE/amss20.bin" ] && [ ! -s "$STAGE/amss.bin" ]; then missing="$missing amss20.bin"; fi
if [ ! -s "$STAGE/phy_ucode20.elf" ] && [ ! -s "$STAGE/m3.bin" ]; then missing="$missing phy_ucode20.elf"; fi
if [ ! -s "$STAGE/bdwlan.elf" ]; then missing="$missing bdwlan.elf"; fi
if [ ! -s "$STAGE/regdb.bin" ]; then missing="$missing regdb.bin"; fi
if [ -n "$missing" ]; then
  echo "ERROR: 缺少必需固件文件:$missing（目录 $KIWI 下的现有文件如下）" >&2
  ls -l "$KIWI" >&2 || true
  exit 1
fi

echo "==> Packing $OUT ..."
rm -f "$OUT"
( cd "$STAGE" && tar -cf - . ) | gzip -9 > "$OUT"
[ -s "$OUT" ] || { echo "ERROR: 打包失败" >&2; exit 1; }

echo "==> Done:"
ls -l "$OUT"
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "$OUT"
fi
echo
echo "Next steps on your PC (same LAN):"
echo "  scp root@192.168.0.1:$OUT ."
echo "then upload u60-fw.tar.gz as an asset of the 'fw' tag Release in the GitHub repo."
