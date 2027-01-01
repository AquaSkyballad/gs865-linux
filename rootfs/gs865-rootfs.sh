#!/bin/bash
# gs865-rootfs.sh - build or refresh the Debian root filesystem on the GS865.
#
# Stages: bootstrap | packages | config | payload | net | boot | verify | all
# Data:   rootfs/payload (text only, no binaries)
# Usage:  --check-host checks bootstrap prerequisites without writing files.
#         --apply refreshes the running root; --target builds into a new one.
#         --verify-fresh checks first-login and machine identity defaults offline.
#         --medium sd|ufs selects the root mount policy, not the package set.
#         --stage boot --boot PARTITION writes only the UFS boot files.
#         --mkfs on userdata requires --erase-android (both boot and recovery slots).
#         --region cn (default) uses TUNA; --region global uses Debian.
#         --mirror and --security-mirror override the corresponding URLs.
#         --dry-run prints the selected stages without mounting or writing.
# Recipe and caveats: docs/en/installation/ufs.md, docs/zh/installation/ufs.md
set -Eeuo pipefail

VERSION="2.0"
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Build artifacts and temporary mount points live under build/ by default.
WORKDIR="${GS865_BUILD_DIR:-$(cd "$SELF_DIR/.." && pwd)/build}"

REGION="${GS865_REGION:-}"
MIRROR="${GS865_MIRROR:-}"
SECURITY_MIRROR="${GS865_SECURITY_MIRROR:-}"
SUITE="${GS865_SUITE:-}"
NEW_HOSTNAME="${GS865_HOSTNAME:-gs865}"
NEW_TIMEZONE="${GS865_TIMEZONE:-UTC}"
ROOT_PASSWORD="${GS865_ROOTPW:-root}"
MEDIUM=ufs
WIFI_SSID="${GS865_WIFI_SSID:-}"
WIFI_PSK="${GS865_WIFI_PSK:-}"
WIFI_IFACE="${GS865_WIFI_IFACE:-wlp1s0}"
STAGES=""
TARGET=""
TARGET_IS_DEV=0
MOUNTPOINT=""
DO_MKFS=0
ERASE_ANDROID=0
APPLY=0
BOOT_DEV=""
BOOT_MKFS=0
KERNEL_IMG=""
DTB_IMG=""
INITRD_IMG=""
PAYLOAD="${GS865_PAYLOAD:-}"
APT_UPDATE=1
DRY_RUN=0
WITH_OPTIONAL=0
FRESH_CHECK=0
declare -a EXTRA_PKGS=()

# ------------------------------------------------------- package lists ------
# One Server package set for both media. Keep the board audio stack headless.
PKGS_BASE=(systemd systemd-sysv systemd-timesyncd udev kmod procps dbus locales
           man-db manpages bash-completion less nano vim-tiny python3 apt-utils cron)
PKGS_NET=(network-manager wpasupplicant iw rfkill wireless-regdb iproute2 iputils-ping
          curl wget ca-certificates openssh-server openssh-client ethtool bind9-dnsutils
          traceroute netcat-openbsd socat nftables tmux tio)
PKGS_FS=(util-linux fdisk dosfstools e2fsprogs exfatprogs ntfs-3g rsync parted gdisk mtools)
PKGS_STORAGE=(nvme-cli smartmontools cryptsetup-bin lsscsi)
PKGS_MEDIA=(bluez pipewire pipewire-pulse pipewire-alsa wireplumber
            libspa-0.2-bluetooth python3-dbus python3-gi alsa-utils alsa-ucm-conf
            pulseaudio-utils v4l-utils)
PKGS_FW=(firmware-atheros firmware-qcom-soc firmware-realtek)
PKGS_ADMIN=(sudo gnupg acl attr logrotate unattended-upgrades needrestart
            debootstrap debian-archive-keyring)
PKGS_OBS=(pciutils usbutils lm-sensors lsof psmisc file jq bc linux-cpupower htop
          i2c-tools evtest gpiod device-tree-compiler tcpdump strace)
PKGS_BOOT=(cpio zstd xz-utils gzip)
PKGS_OPTIONAL=(rsyslog)

# board-specific bits with no standard replacement; must come from the payload
REQUIRED_FILES=(
  usr/local/sbin/gs865-grow-rootfs
  usr/local/sbin/gs865-usb-gadget
  usr/local/sbin/gs865-bt-address
  usr/local/bin/gs865-audio.sh
  etc/systemd/system/gs865-usb-gadget.service
  etc/systemd/system/gs865-wifi-rebind.service
  etc/systemd/system/gs865-bt-address.service
  usr/local/sbin/gs865-rtc-anchor
  etc/systemd/system/gs865-rtc-restore.service
  etc/systemd/system/gs865-rtc-save.service
  etc/systemd/system/gs865-rtc-save.timer
  etc/systemd/system/gs865-audio.service
  etc/systemd/system/bluetooth.service.d/10-gs865-bt-address.conf
  etc/systemd/system/serial-getty@ttyGS0.service.d/autologin.conf
  etc/systemd/system/serial-getty@ttyMSM0.service.d/autologin.conf
)
# optional board bits, off by default: removable once PipeWire handles AVRCP volume
OPTIONAL_FILES=(
  usr/local/sbin/gs865-avrcp-volume
  etc/systemd/system/gs865-avrcp-volume.service
)

ENABLE_UNITS=(
  systemd-timesyncd
  NetworkManager
  wpa_supplicant
  gs865-wifi-rebind
  gs865-usb-gadget
  # bluetooth.service pulls in the static gs865-bt-address service.
  bluetooth
  gs865-audio
  gs865-rtc-restore.service
  gs865-rtc-save.timer
  serial-getty@ttyGS0
  serial-getty@ttyMSM0
)
# root's user units
USER_ENABLE_UNITS=(pipewire.socket pipewire.service wireplumber.service
                   pipewire-pulse.socket pipewire-pulse.service mpris-proxy.service)

# The stock kernel has no built-in firmware or compressed firmware loader.
REQUIRED_FW=(
  usr/lib/firmware/ath11k/QCA6390/hw2.0/amss.bin
  usr/lib/firmware/ath11k/QCA6390/hw2.0/m3.bin
  usr/lib/firmware/ath11k/QCA6390/hw2.0/board-2.bin
  usr/lib/firmware/qca/htbtfw20.tlv
  usr/lib/firmware/qca/htnv20.bin
  usr/lib/firmware/qcom/a650_gmu.bin
  usr/lib/firmware/qcom/a650_sqe.fw
  usr/lib/firmware/qcom/sm8250/a650_zap.mbn
  usr/lib/firmware/qcom/sm8250/adsp.mbn
  usr/lib/firmware/qcom/sm8250/cdsp.mbn
  usr/lib/firmware/qcom/vpu/vpu20_p4.mbn
  usr/lib/firmware/rtl_nic/rtl8168h-2.fw
)

c_r=$'\e[31m'; c_g=$'\e[32m'; c_y=$'\e[33m'; c_b=$'\e[1m'; c_0=$'\e[0m'
log()  { printf '%s==>%s %s\n' "$c_g" "$c_0" "$*"; }
step() { printf '%s--%s %s\n' "$c_b" "$c_0" "$*"; }
warn() { printf '%s!!%s %s\n' "$c_y" "$c_0" "$*" >&2; }
die()  { printf '%sEE%s %s\n' "$c_r" "$c_0" "$*" >&2; exit 1; }
usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"; exit 0; }

# A chroot cannot see a host-only interpreter unless binfmt_misc pins it (F).
check_arm64() {
  case "$(uname -m)" in aarch64|arm64) return 0 ;; esac
  local dir=/proc/sys/fs/binfmt_misc entry
  if grep -qx enabled "$dir/status" 2>/dev/null; then
    for entry in "$dir"/qemu-aarch64 "$dir"/aarch64 "$dir"/qemu-arm64; do
      if grep -qx enabled "$entry" 2>/dev/null && grep -q '^flags:.*F' "$entry"; then
        return 0
      fi
    done
  fi
  warn "arm64 chroot needs an enabled qemu-aarch64 binfmt_misc handler with the F flag"
  warn "install qemu-user and qemu-user-binfmt (older hosts: qemu-user-static and binfmt-support)"
  return 1
}

check_bootstrap_host() {
  local missing=0
  if ! command -v debootstrap >/dev/null; then
    warn "install debootstrap on the build host"
    missing=1
  fi
  KEYRING=/usr/share/keyrings/debian-archive-keyring.gpg
  if [ ! -s "$KEYRING" ]; then KEYRING=/usr/share/keyrings/debian-archive-keyring.pgp; fi
  if [ ! -s "$KEYRING" ] || [ ! -r "$KEYRING" ]; then
    warn "install debian-archive-keyring on the build host to verify Debian Release signatures"
    missing=1
  fi
  check_arm64 || missing=1
  [ "$missing" = 0 ] || die "bootstrap prerequisites missing; see docs/en/installation/ufs.md or docs/zh/installation/ufs.md"
}

if [ "$#" = 1 ] && [ "$1" = --check-host ]; then
  check_bootstrap_host
  log "bootstrap prerequisites found"
  exit 0
fi

# ------------------------------------------------------------ arguments ------
while [ $# -gt 0 ]; do
  case "$1" in
    --medium)        MEDIUM="${2:?}"; shift 2 ;;
    --target)        TARGET="${2:?}"; shift 2 ;;
    --mkfs)          DO_MKFS=1; shift ;;
    --erase-android) ERASE_ANDROID=1; shift ;;
    --mountpoint)    MOUNTPOINT="${2:?}"; shift 2 ;;
    --apply)         APPLY=1; shift ;;
    --stage)         STAGES="${2:?}"; shift 2 ;;
    --boot)          BOOT_DEV="${2:?}"; shift 2 ;;
    --boot-mkfs)     BOOT_MKFS=1; shift ;;
    --kernel)        KERNEL_IMG="${2:?}"; shift 2 ;;
    --dtb)           DTB_IMG="${2:?}"; shift 2 ;;
    --initrd)        INITRD_IMG="${2:?}"; shift 2 ;;
    --payload)       PAYLOAD="${2:?}"; shift 2 ;;
    --wifi-iface)    WIFI_IFACE="${2:?}"; shift 2 ;;
    --wifi-ssid)     WIFI_SSID="${2:?}"; shift 2 ;;
    --wifi-psk)      WIFI_PSK="${2:?}"; shift 2 ;;
    --hostname)      NEW_HOSTNAME="${2:?}"; shift 2 ;;
    --timezone)      NEW_TIMEZONE="${2:?}"; shift 2 ;;
    --root-password) ROOT_PASSWORD="${2:?}"; shift 2 ;;
    --region)        REGION="${2:?}"; shift 2 ;;
    --mirror)        MIRROR="${2:?}"; shift 2 ;;
    --security-mirror) SECURITY_MIRROR="${2:?}"; shift 2 ;;
    --suite)         SUITE="${2:?}"; shift 2 ;;
    --extra)         IFS=',' read -r -a _x <<<"${2:?}"; EXTRA_PKGS+=("${_x[@]}"); shift 2 ;;
    --with-optional) WITH_OPTIONAL=1; shift ;;
    --no-apt-update) APT_UPDATE=0; shift ;;
    --verify-fresh)  FRESH_CHECK=1; shift ;;
    --dry-run)       DRY_RUN=1; shift ;;
    -h|--help)       usage ;;
    *) die "unknown argument: $1 (see --help)" ;;
  esac
done
[ -n "$STAGES" ] || STAGES="verify"

if [ -z "$PAYLOAD" ]; then
  for cand in "$SELF_DIR/payload" "$SELF_DIR/rootfs/payload" /root/gs865-payload ./rootfs/payload; do
    [ -d "$cand" ] && { PAYLOAD="$cand"; break; }
  done
fi
PAYLOAD="${PAYLOAD:-$SELF_DIR/rootfs-payload}"

have_stage() { case ",$STAGES," in *",$1,"*|*",all,"*) return 0 ;; esac; return 1; }

case $MEDIUM in
  sd) [[ $DO_MKFS == 0 && $APPLY == 0 && ! -b $TARGET && -z $BOOT_DEV ]] || die 'SD mode is for a mounted image directory only' ;;
  ufs) ;;
  *) die 'expected --medium sd or ufs' ;;
esac

# Resolve settings only for stages that use them, including standalone board builds.
if [ "$APPLY" = 0 ] && { have_stage bootstrap || have_stage config || have_stage packages; }; then
  values=$(python3 "$SELF_DIR/../scripts/build-config.py" \
    ${REGION:+--region "$REGION"} ${SUITE:+--suite "$SUITE"} \
    ${MIRROR:+--mirror "$MIRROR"} ${SECURITY_MIRROR:+--security-mirror "$SECURITY_MIRROR"} \
    region suite mirror security_mirror)
  mapfile -t cfg <<< "$values"
  REGION=${cfg[0]}; SUITE=${cfg[1]}; MIRROR=${cfg[2]}; SECURITY_MIRROR=${cfg[3]}
  APT_CACHE="${GS865_APT_CACHE:-$(realpath -m -- "$WORKDIR")/cache/apt/$SUITE-arm64}"
  if have_stage bootstrap || have_stage packages; then
    [[ $(realpath -m -- "$APT_CACHE") == "$APT_CACHE" ]] || die 'refusing a symlinked APT cache'
    if [[ $DRY_RUN == 0 && ( -e $WORKDIR/upstream-linux || -L $WORKDIR/upstream-linux || ( -d $WORKDIR/kernel/linux && ! -f $WORKDIR/kernel/.gs865-managed ) ) ]]; then
      die 'Legacy build/ detected. Unmount and back up images and UUIDs, then clear build/ manually.'
    fi
  fi
fi

# Validate the whole request before formatting or mounting either partition.
if [[ $FRESH_CHECK == 1 ]]; then
  [[ $APPLY == 0 ]] && have_stage verify || die '--verify-fresh requires offline verification'
fi
[[ $STAGES =~ ^(bootstrap|packages|config|payload|net|boot|verify|all)(,(bootstrap|packages|config|payload|net|boot|verify|all))*$ ]] || die "invalid stages: $STAGES"
if [ "$APPLY" = 1 ]; then
  [ -z "$TARGET" ] || die "--apply and --target are mutually exclusive"
  have_stage bootstrap && die "bootstrap needs a new --target, not --apply"
elif [ -z "$TARGET" ] && [ "$STAGES" != boot ]; then
  die "either --apply or --target <device|dir> is required"
fi
if [ "$DO_MKFS" = 1 ]; then
  [ -b "$TARGET" ] && have_stage bootstrap || die "--mkfs needs a partition and the bootstrap stage"
fi
if [ "$ERASE_ANDROID" = 1 ]; then
  [[ $DO_MKFS == 1 && $TARGET == /dev/disk/by-partlabel/userdata ]] ||
    die '--erase-android requires --target /dev/disk/by-partlabel/userdata --mkfs'
fi
if have_stage boot; then
  if [ "$DO_MKFS" = 1 ] && [ -n "$BOOT_DEV" ]; then
    die "create the root first, then rebuild init-ufs for its new UUID before writing boot files"
  fi
  if [ "$BOOT_MKFS" = 1 ]; then
    [ -n "$BOOT_DEV" ] || die "--boot-mkfs requires --boot <partition>"
  fi
  if [ -n "$BOOT_DEV" ] && [ -n "$TARGET" ] && [ "$BOOT_DEV" -ef "$TARGET" ]; then
    die "the root and boot partitions must be different"
  fi
elif [ "$BOOT_MKFS" = 1 ] || [ -n "$BOOT_DEV" ]; then
  die "select the boot stage to use --boot or --boot-mkfs"
fi
if [ "$STAGES" = boot ]; then
  [ -n "$BOOT_DEV" ] || die "specify --boot <partition>"
  [ "$APPLY" = 0 ] && [ -z "$TARGET" ] || die "use --boot alone for the boot stage"
fi
if have_stage payload; then
  [ -d "$PAYLOAD" ] || die "payload directory not found: $PAYLOAD (use --payload)"
fi
if [ "$DRY_RUN" = 1 ]; then
  log "[dry] profile=server medium=$MEDIUM stages=$STAGES target=${TARGET:-none} apply=$APPLY mkfs=$DO_MKFS erase-android=$ERASE_ANDROID boot=${BOOT_DEV:-none} boot-mkfs=$BOOT_MKFS"
  if [[ -n ${APT_CACHE:-} ]]; then
    log "[dry] mirror=$MIRROR security-mirror=$SECURITY_MIRROR cache=$APT_CACHE"
  fi
  exit 0
fi
[ "$(id -u)" = 0 ] || die "run this as root"
# Do not inherit a host locale that the new system has not generated.
if [[ $APPLY == 0 ]]; then
  unset LANGUAGE
  export LANG=C.UTF-8 LC_ALL=C.UTF-8
fi
if have_stage bootstrap; then
  check_bootstrap_host
elif [ "$APPLY" = 0 ] && have_stage packages; then
  check_arm64 || die "cannot run arm64 package scripts in the target"
fi

# Validate the entire write set before clearing either Android slot.
ufs_target() {
  local name=$1 mib=$2 dev sys
  dev=$(readlink -e "/dev/disk/by-partlabel/$name") || die "missing $name"
  sys=$(readlink -e "/sys/class/block/${dev##*/}") || die "unknown device: $dev"
  [[ -b $dev && -f $sys/partition && $sys == */1d84000.ufshc/* ]] || die "not onboard UFS: $dev"
  [[ $(lsblk -nrpo NAME,PARTLABEL | awk -v n="$name" '$2 == n {print $1}') == "$dev" ]] ||
    die "missing or ambiguous UFS partition: $name"
  [[ $(blockdev --getro "$dev") == 0 && $(blockdev --getss "$dev") == 4096 ]] || die "invalid target: $dev"
  if (( mib )); then
    [[ $(blockdev --getsize64 "$dev") == $((mib * 1024 * 1024)) ]] || die "unexpected size: $name"
  fi
  local mounts holders
  mounts=$(lsblk -dnro MOUNTPOINTS "$dev") || die "cannot inspect mounts: $dev"
  holders=$(ls -A "$sys/holders") || die "cannot inspect holders: $dev"
  [[ -z $mounts && -z $holders ]] || die "in use: $dev"
  printf '%s\n' "$dev"
}

erase_android_images() {
  local name dev reply
  local -a names=(boot_a boot_b recovery_a recovery_b)
  local -A devices sizes=([boot_a]=96 [boot_b]=96 [recovery_a]=100 [recovery_b]=100)
  for tool in dd cmp blockdev mkfs.ext4; do
    command -v "$tool" >/dev/null || die "missing tool: $tool"
  done
  grep -Fzxq 'aidlux,gs865' /proc/device-tree/compatible || die 'expected a GS865'
  [[ $(findmnt -nro SOURCE /) =~ ^/dev/loop[0-9]+$ &&
     $(findmnt -nro SOURCE -M /mnt/bootimg) =~ ^/dev/mmcblk0p[12]$ ]] || die 'boot the GS865 SD system first'
  [[ $(ufs_target userdata 0) == "$TARGET" ]] || die 'expected onboard userdata'
  ufs_target vm-system_a 128 >/dev/null
  for name in "${names[@]}"; do
    devices[$name]=$(ufs_target "$name" "${sizes[$name]}") || die "invalid $name"
    log "$name: ${devices[$name]} (${sizes[$name]} MiB)"
  done
  warn "Erase ${names[*]}, then format userdata ($TARGET). Android and user data will be lost."
  warn 'Confirm OpenABL slot a, verified backups and an independent recovery method.'
  [[ -t 0 ]] || die 'interactive terminal required'
  read -r -p 'Type ERASE AND FORMAT userdata to continue: ' reply || die 'cancelled'
  [[ $reply == 'ERASE AND FORMAT userdata' ]] || die 'cancelled'
  for name in "${names[@]}"; do
    dev=${devices[$name]}
    [[ $(ufs_target "$name" "${sizes[$name]}") == "$dev" ]] || die "target changed: $name"
    step "clearing $name"
    dd if=/dev/zero of="$dev" bs=1M count="${sizes[$name]}" conv=fsync,notrunc,nocreat status=none || die "write failed: $name"
    blockdev --flushbufs "$dev" || die "flush failed: $name"
    cmp -n "$((sizes[$name] * 1024 * 1024))" "$dev" /dev/zero || die "readback failed: $name"
  done
  [[ $(ufs_target userdata 0) == "$TARGET" ]] || die 'userdata changed'
}

# ------------------------------------------------------- resolve target root ----
ROOT=""
if [ "$STAGES" = boot ]; then
  log "mode = UFS boot files only"
elif [ "$APPLY" = 1 ]; then
  log "mode = refresh the running root (/)"
elif [ -n "${TARGET:-}" ] && [ -b "$TARGET" ]; then
  TARGET_IS_DEV=1
  TARGET="$(readlink -f "$TARGET")"
  [ "$(lsblk -ndo TYPE "$TARGET" 2>/dev/null)" = "part" ] || \
    die "$TARGET is not a partition; name one (e.g. /dev/disk/by-partlabel/userdata), whole disks are refused"
  cur_root="$(readlink -f "$(findmnt -rno SOURCE / 2>/dev/null)" 2>/dev/null)"
  [ -z "$cur_root" ] || [ "$cur_root" != "$TARGET" ] || \
    die "$TARGET is the running root, refusing to touch it"
  tgt_bytes="$(blockdev --getsize64 "$TARGET" 2>/dev/null || echo 0)"
  [ "$tgt_bytes" -ge 4294967296 ] || die "$TARGET is only $((tgt_bytes/1024/1024)) MiB; at least 4 GiB is required"
  log "target $TARGET: $(lsblk -ndo SIZE,FSTYPE,LABEL,PARTLABEL "$TARGET" 2>/dev/null | tr -s ' ')"
  ROOT="${MOUNTPOINT:-$WORKDIR/rootfs-mnt}"
  mkdir -p "$ROOT"
  if mountpoint -q "$ROOT"; then
    [ "$DO_MKFS" = 0 ] || die "unmount $ROOT before formatting"
    [ "$(findmnt -nr -o MAJ:MIN -M "$ROOT")" = "$(lsblk -dnro MAJ:MIN "$TARGET")" ] || die "$ROOT is mounted from another device"
  else
    if findmnt -rn -S "$TARGET" >/dev/null; then die "$TARGET is already mounted elsewhere"; fi
    if [ "$DO_MKFS" = 1 ]; then
      label=$(lsblk -dnro PARTLABEL "$TARGET") || die 'cannot determine target label'
      if [[ $label == userdata || $ERASE_ANDROID == 1 || $TARGET -ef /dev/disk/by-partlabel/userdata ]]; then
        [[ $ERASE_ANDROID == 1 ]] || die 'formatting userdata requires --erase-android; see the SD-to-UFS guide'
        erase_android_images
      fi
      log "formatting $TARGET as ext4"
      mkfs.ext4 -q -U random -L gs865-root -F "$TARGET"
    fi
    mount "$TARGET" "$ROOT"
  fi
elif [ -n "${TARGET:-}" ] && [ -d "$TARGET" ]; then
  ROOT="$(realpath -e -- "$TARGET")"
  [ "$ROOT" != / ] || die "use --apply for the running root"
else
  die "not a partition or directory: $TARGET"
fi
R() { echo "$ROOT/$1"; }

if [ "$WITH_OPTIONAL" = 1 ]; then
  log "including optional packages: ${PKGS_OPTIONAL[*]}"
fi

write_sources() {
  cat > "$ROOT/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main contrib non-free non-free-firmware
deb $MIRROR ${SUITE}-updates main contrib non-free non-free-firmware
deb $SECURITY_MIRROR ${SUITE}-security main contrib non-free non-free-firmware
EOF
}

# ----------------------------------------------------------- 1. bootstrap --
stage_bootstrap() {
  step "bootstrap: $SUITE -> $ROOT (cache: $APT_CACHE)"
  # mkfs.ext4 creates lost+found even on a fresh filesystem.
  local entry
  entry=$(find "$ROOT" -mindepth 1 -maxdepth 1 ! \( -type d -name lost+found \) -print -quit)
  if [ -z "$entry" ] && [ -d "$ROOT/lost+found" ]; then
    entry=$(find "$ROOT/lost+found" -mindepth 1 -print -quit)
  fi
  [ -z "$entry" ] || die "$ROOT is not empty, refusing to bootstrap"
  mkdir -p "$APT_CACHE"
  debootstrap --cache-dir="$APT_CACHE" --keyring="$KEYRING" --force-check-gpg \
    --variant=minbase --arch=arm64 --components=main,contrib,non-free,non-free-firmware \
    --include=ca-certificates "$SUITE" "$ROOT" "$MIRROR"
  write_sources
}

# ------------------------------------------------------------ 2. packages --
pkg_list() {
  local -a all=( "${PKGS_BASE[@]}" "${PKGS_NET[@]}" "${PKGS_FS[@]}" "${PKGS_STORAGE[@]}"
                 "${PKGS_MEDIA[@]}" "${PKGS_FW[@]}" "${PKGS_ADMIN[@]}" "${PKGS_OBS[@]}"
                 "${PKGS_BOOT[@]}" "${EXTRA_PKGS[@]}" )
  [ "$WITH_OPTIONAL" = 1 ] && all+=( "${PKGS_OPTIONAL[@]}" )
  printf '%s\n' "${all[@]}"
}
stage_packages() {
  step "packages: standard server set plus board dependencies (installed over apt)"
  local -a pkgs runner=()
  mapfile -t pkgs < <(pkg_list)
  if [ "$APPLY" = 0 ]; then
    mount_chroot_fs
    local archives="$ROOT/var/cache/apt/archives"
    mkdir -p "$APT_CACHE" "$archives"
    mountpoint -q "$archives" && die "already mounted: $archives"
    mount --bind "$APT_CACHE" "$archives"
    CHROOT_MOUNTS=("$archives" "${CHROOT_MOUNTS[@]}")
    runner=(chroot "$ROOT")
  fi
  install_packages
}

# Scope the temporary service policy to offline APT, including failure paths.
# The parent shell keeps its own EXIT trap for the chroot mounts.
install_packages() (
  if [[ $APPLY == 0 ]]; then
    local policy="$ROOT/usr/sbin/policy-rc.d" tmp
    tmp=$(mktemp -d "$ROOT/usr/sbin/.gs865-policy.XXXXXXXX")
    trap 'restore_policy' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    printf '#!/bin/sh\nexit 101\n' > "$tmp/new"
    chmod 0755 "$tmp/new"
    if [[ -f $policy || -L $policy ]]; then
      mv -T -- "$policy" "$tmp/original"
    elif [[ -e $policy ]]; then
      die "unexpected service policy: $policy"
    fi
    ln -T -- "$tmp/new" "$policy"
  fi
  if [ "$APT_UPDATE" = 1 ]; then
    "${runner[@]}" apt-get update -qq
  fi
  "${runner[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${pkgs[@]}"
)

restore_policy() {
  if [[ -e $tmp/original || -L $tmp/original ]]; then
    mv -fT -- "$tmp/original" "$policy" || exit 1
  elif [[ $policy -ef $tmp/new ]]; then
    rm -f -- "$policy" || exit 1
  fi
  rm -f -- "$tmp/new" || exit 1
  rmdir -- "$tmp" || exit 1
}
declare -a CHROOT_MOUNTS=()
mount_chroot_fs() {
  local d
  for d in dev dev/pts proc sys; do
    mkdir -p "$ROOT/$d"
    if ! mountpoint -q "$ROOT/$d"; then
      mount --bind "/$d" "$ROOT/$d"
      CHROOT_MOUNTS=("$ROOT/$d" "${CHROOT_MOUNTS[@]}")
    fi
  done
}
cleanup() {
  local mp
  for mp in "${CHROOT_MOUNTS[@]}"; do
    umount "$mp" || warn "could not unmount $mp"
  done
}

# -------------------------------------------------------------- 3. config --
# Only probe an exact mount point, never the filesystem containing a staging directory.
ext4_uuid() {
  local dev=$1 uuid
  [ "$(blkid -p -s TYPE -o value "$dev")" = ext4 ] || die "expected ext4 on $dev"
  uuid=$(blkid -p -s UUID -o value "$dev") || die "cannot read filesystem UUID on $dev"
  [[ $uuid =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ && ${uuid//[-0]/} ]] || die "invalid filesystem UUID on $dev"
  if [[ -v GS865_ROOTFS_UUID && ${GS865_ROOTFS_UUID,,} != "$uuid" ]]; then
    die "GS865_ROOTFS_UUID does not match $dev"
  fi
  printf '%s\n' "$uuid"
}

configure_root_uuid() {
  local dev uuid tmp
  if [ "$TARGET_IS_DEV" = 1 ]; then
    dev=$TARGET
  elif mountpoint -q "$ROOT"; then
    dev=$(findmnt -nro SOURCE -M "$ROOT")
    [ -b "$dev" ] || die "not a mounted block filesystem: $ROOT"
  else
    warn "plain directory: leaving fstab and rootfs.uuid unchanged; configure the final ext4 mount"
    return 0
  fi
  uuid=$(ext4_uuid "$dev")
  mkdir -p "$WORKDIR"
  tmp=$(mktemp "$WORKDIR/rootfs.uuid.XXXXXXXX")
  printf '%s\n' "$uuid" > "$tmp"
  chmod 0644 "$tmp"
  mv -fT -- "$tmp" "$WORKDIR/rootfs.uuid"
  printf 'UUID=%s\t/\text4\tnoatime,errors=remount-ro\t0 1\n' "$uuid" > "$ROOT/etc/fstab"
  log "root filesystem UUID: $uuid ($WORKDIR/rootfs.uuid)"
}

stage_config() {
  step "config: hostname / hosts / fstab / apt / ssh / timezone"
  if [ "$APPLY" = 1 ]; then
    warn "--apply skips the fstab/hostname rewrite so the running root is not broken"
  else
    echo "$NEW_HOSTNAME" > "$ROOT/etc/hostname"
    printf '127.0.0.1\tlocalhost\n127.0.1.1\t%s\n::1\t\tlocalhost ip6-localhost ip6-loopback\n' \
      "$NEW_HOSTNAME" > "$ROOT/etc/hosts"
    write_sources
    if [[ $MEDIUM == ufs ]]; then
      configure_root_uuid
    else
      # init-sd mounts the loop image before switch_root.
      printf '# Root mounted by init-sd.\n' > "$ROOT/etc/fstab"
    fi
    ln -sf "/usr/share/zoneinfo/$NEW_TIMEZONE" "$ROOT/etc/localtime"
    echo "$NEW_TIMEZONE" > "$ROOT/etc/timezone" 2>/dev/null || true
    mkdir -p "$ROOT/etc/default"
    printf 'LANG=C.UTF-8\n' > "$ROOT/etc/default/locale"
    mkdir -p "$ROOT/etc/ssh/sshd_config.d" "$ROOT/etc/apt/apt.conf.d"
    printf 'PermitRootLogin prohibit-password\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n' > "$ROOT/etc/ssh/sshd_config.d/10-gs865.conf"
    printf 'APT::Periodic::Unattended-Upgrade "0";\n' > "$ROOT/etc/apt/apt.conf.d/99-gs865-manual-upgrades"
    # Use target account tools so shadow ownership and permissions are preserved.
    local hash
    hash=$(printf '%s\n' "$ROOT_PASSWORD" | openssl passwd -6 -stdin)
    [[ $hash == '$6$'* ]] || die 'cannot hash initial password'
    printf 'root:%s\n' "$hash" | chroot "$ROOT" chpasswd -e
    chroot "$ROOT" chage -d 0 root
  fi
}

# Never reset host identities during --apply or a configuration refresh.
finalize_server() {
  [[ $APPLY == 0 && -n $ROOT && $ROOT != / ]] || die 'expected a fresh root'
  local unit
  for unit in ssh.service ssh.socket smartmontools.service; do
    if [[ -f $ROOT/usr/lib/systemd/system/$unit ]]; then
      systemctl --root="$ROOT" disable "$unit"
    fi
  done
  rm -f -- "$ROOT"/etc/ssh/ssh_host_*_key{,.pub}
  mkdir -p "$ROOT/var/lib/dbus"
  rm -f -- "$ROOT/etc/machine-id" "$ROOT/var/lib/dbus/machine-id"
  install -m 0444 /dev/null "$ROOT/etc/machine-id"
  ln -s /etc/machine-id "$ROOT/var/lib/dbus/machine-id"
}

# ------------------------------------------------------------- 4. payload --
stage_payload() {
  step "payload: board glue (text)"
  ( cd "$PAYLOAD" && find . -type f -print ) | while read -r rel; do
    src="$PAYLOAD/${rel#./}"; dst="$(R "${rel#./}")"
    mkdir -p "$(dirname "$dst")"; install -m 0644 "$src" "$dst"
  done
  local f
  for f in gs865-grow-rootfs gs865-rtc-anchor gs865-usb-gadget gs865-bt-address gs865-avrcp-volume gs865-baud-rollback; do
    [ -f "$(R usr/local/sbin/$f)" ] && chmod 0755 "$(R usr/local/sbin/$f)"
  done
  for f in gs865-audio.sh gs865-capture-on.sh; do
    [ -f "$(R usr/local/bin/$f)" ] && chmod 0755 "$(R usr/local/bin/$f)"
  done

  # BlueZ native reconnect policy
  local btmain; btmain="$(R etc/bluetooth/main.conf)"
  if [ -f "$btmain" ] && ! grep -q '^\[Policy\]' "$btmain"; then
    step "BlueZ: write the [Policy] reconnect settings"
    cat >> "$btmain" <<'EOF'

[Policy]
ReconnectAttempts=7
ReconnectIntervals=1,2,4,8,16,32,64
EOF
  fi

  step "enable units"
  local u
  local -a ctl=(systemctl)
  if [ "$APPLY" = 0 ]; then ctl+=(--root="$ROOT"); fi
  for u in "${ENABLE_UNITS[@]}"; do
    "${ctl[@]}" enable "$u" >/dev/null || warn "failed to enable: $u"
  done
  local base; if [ "$APPLY" = 1 ]; then base="/etc/systemd/user"; else base="$ROOT/etc/systemd/user"; fi
  mkdir -p "$base/default.target.wants" "$base/sockets.target.wants" "$base/pipewire.service.wants"
  for u in "${USER_ENABLE_UNITS[@]}"; do
    local tgt=default.target.wants; case "$u" in *.socket) tgt=sockets.target.wants ;; esac
    local src=/usr/lib/systemd/user/$u
    [ -e "$(R usr/lib/systemd/user/$u)" ] || [ "$APPLY" = 1 ] || { warn "no such user unit: $u"; continue; }
    ln -sf "/usr/lib/systemd/user/$u" "$base/$tgt/$u"
  done
  if [ "$APPLY" = 1 ]; then
    systemctl daemon-reload
    systemctl --user daemon-reload >/dev/null 2>&1 || true
  fi
}

# ---------------------------------------------------------------- 5. net ---
stage_net() {
  step "net: NetworkManager configuration"
  local dir; dir="$(R etc/NetworkManager)"
  mkdir -p "$dir/conf.d" "$dir/system-connections"
  cat > "$dir/conf.d/10-gs865.conf" <<'EOF'
[device]
# fixed Wi-Fi MAC: no random address on every scan
wifi.scan-rand-mac-address=no

[main]
# keep NM to Wi-Fi and Ethernet; leave other interfaces (usb0 of the gadget) alone
plugins=keyfile
EOF
  chmod 0644 "$dir/conf.d/10-gs865.conf"

  if [ -n "$WIFI_SSID" ] && [ -n "$WIFI_PSK" ]; then
    local uuid; uuid="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || echo 00000000-0000-4000-8000-000000000000)"
    cat > "$dir/system-connections/gs865-wifi.nmconnection" <<EOF
[connection]
id=gs865-wifi
uuid=$uuid
type=wifi
autoconnect=true
autoconnect-priority=10

[wifi]
mode=infrastructure
ssid=$WIFI_SSID

[wifi-security]
key-mgmt=wpa-psk
psk=$WIFI_PSK

[ipv4]
method=auto

[ipv6]
method=auto
EOF
    chmod 0600 "$dir/system-connections/gs865-wifi.nmconnection"
    log "wrote NM connection: $WIFI_SSID"
  else
    warn "--wifi-ssid/--wifi-psk not given; skipping the Wi-Fi connection (existing ones are kept)"
  fi

  if [ "$APPLY" = 1 ]; then
    # disable the legacy hand-rolled network units, otherwise they compete for the interface
    for old in gs865-dhcp "wpa_supplicant@$WIFI_IFACE"; do
      if systemctl is-enabled "$old" >/dev/null 2>&1 || [ -e "/etc/systemd/system/$old.service" ]; then
        warn "disabling the old network unit: $old"
        systemctl disable --now "$old" >/dev/null 2>&1 || true
        case "$old" in gs865-dhcp) rm -f /etc/systemd/system/gs865-dhcp.service ;; esac
      fi
    done
    systemctl restart NetworkManager || warn "restarting NetworkManager failed"
    sleep 3
    nmcli -t -f RUNNING general 2>/dev/null | sed 's/^/   NM running=/'
    nmcli -t -f DEVICE,STATE device 2>/dev/null | sed 's/^/   /' | head -5
  fi
  # note: the old gs865-dhcp.service is obsolete
  if [ -e "$(R etc/systemd/system/gs865-dhcp.service)" ]; then
    warn "old gs865-dhcp.service found; run: systemctl disable --now gs865-dhcp && rm /etc/systemd/system/gs865-dhcp.service"
  fi
}

# ---------------------------------------------------------------- 6. boot --
stage_boot() (
  [ -n "$BOOT_DEV" ] || { warn "--boot not given, skipping"; return 0; }
  [ -b "$BOOT_DEV" ] || die "not a block device: $BOOT_DEV"
  BOOT_DEV="$(readlink -f "$BOOT_DEV")"
  [ "$(lsblk -ndo TYPE "$BOOT_DEV" 2>/dev/null)" = "part" ] || \
    die "$BOOT_DEV is not a partition; name one (e.g. /dev/disk/by-partlabel/vm-system_a), whole disks are refused"
  boot_bytes="$(blockdev --getsize64 "$BOOT_DEV" 2>/dev/null || echo 0)"
  if [ "$BOOT_MKFS" = 1 ]; then
    [[ $(ufs_target vm-system_a 128) == "$BOOT_DEV" ]] || die 'expected onboard vm-system_a'
  fi
  [ "$boot_bytes" -ge 67108864 ] || die "$BOOT_DEV is only $((boot_bytes/1024/1024)) MiB; the boot partition needs at least 64 MiB"
  step "boot: $BOOT_DEV"
  log "target $BOOT_DEV: $(lsblk -ndo SIZE,FSTYPE,LABEL,PARTLABEL "$BOOT_DEV" 2>/dev/null | tr -s ' ')"
  # Inputs default to the artifacts of scripts/build-kernel.sh (build/ in the repo).
  KERNEL_IMG="${KERNEL_IMG:-$WORKDIR/kernel/artifacts/Image}"
  DTB_IMG="${DTB_IMG:-$WORKDIR/kernel/artifacts/gs865.dtb}"
  INITRD_IMG="${INITRD_IMG:-$WORKDIR/initrd-init-ufs.gz}"
  [ -f "$KERNEL_IMG" ] && [ -s "$KERNEL_IMG" ] || die "kernel Image missing or empty (pass --kernel)"
  [ -f "$INITRD_IMG" ] && [ -s "$INITRD_IMG" ] || die "UFS initramfs missing or empty (pass --initrd)"
  [ -f "$DTB_IMG" ] && [ -s "$DTB_IMG" ] || die "dtb missing or empty (pass --dtb)"
  # Verify the actual archive, not a cache that may belong to a newer root.
  local root_dev=/dev/disk/by-partlabel/userdata actual embedded
  [ -b "$root_dev" ] || die "cannot identify UFS userdata"
  [ ! "$root_dev" -ef "$BOOT_DEV" ] || die "refusing to use userdata as the boot partition"
  actual=$(ext4_uuid "$root_dev")
  embedded=$(gzip -dc -- "$INITRD_IMG" | cpio -i --quiet --to-stdout rootfs.uuid) || die "cannot read rootfs.uuid from $INITRD_IMG"
  [ "$embedded" = "$actual" ] || die "rebuild init-ufs for userdata UUID=$actual before writing boot files"
  local mp="$WORKDIR/boot-mnt"
  if [ "$STAGES" = boot ]; then mp="${MOUNTPOINT:-$mp}"; fi
  mkdir -p "$mp"
  if mountpoint -q "$mp" || findmnt -rn -S "$BOOT_DEV" >/dev/null; then
    die "unmount $BOOT_DEV and free $mp before writing the boot partition"
  fi
  if [ "$BOOT_MKFS" = 1 ]; then
    # UFS reports 4K logical blocks: ABL only reads FAT16 with 4096-byte logical sectors
    log "formatting $BOOT_DEV as FAT16 with 4096-byte logical sectors"
    mkfs.vfat -F 16 -S 4096 -n GS865UF "$BOOT_DEV"
  fi
  mount -t vfat "$BOOT_DEV" "$mp"
  trap 'umount "$mp"' EXIT
  mkdir -p "$mp/extlinux" "$mp/loader"
  install -m 0755 "$KERNEL_IMG" "$mp/Image"
  install -m 0755 "$INITRD_IMG" "$mp/initrd.gz"
  install -m 0755 "$DTB_IMG"    "$mp/$(basename "$DTB_IMG")"
  cat > "$mp/extlinux/extlinux.conf" <<EOF
DEFAULT gs865
LABEL gs865
    LINUX Image
    INITRD initrd.gz
    FDT $(basename "$DTB_IMG")
    APPEND console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw
EOF
  printf 'default gs865\ntimeout 5\n' > "$mp/loader/loader.conf"
  sync
  ls -l "$mp" | sed 's/^/   /'
  umount "$mp"
  trap - EXIT
)

# -------------------------------------------------------------- 7. verify --
stage_verify() {
  step "verify: health check"
  local fail=0
  chk() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then printf '   %s[ok]%s %s\n' "$c_g" "$c_0" "$d"
          else printf '   %s[--]%s %s\n' "$c_r" "$c_0" "$d"; fail=$((fail+1)); fi; }
  step "packages"
  local p admindir
  admindir=$(R var/lib/dpkg)
  while read -r p; do
    if [ "$(dpkg-query --admindir="$admindir" -W -f='${db:Status-Status}' "$p" 2>/dev/null)" != installed ]; then
      printf '   %s[--]%s missing package: %s\n' "$c_r" "$c_0" "$p"
      fail=$((fail+1))
    fi
  done < <(pkg_list)
  step "board files"
  local f
  for f in "${REQUIRED_FILES[@]}"; do
    [ -e "$(R "$f")" ] || { printf '   %s[--]%s missing file: %s\n' "$c_r" "$c_0" "$f"; fail=$((fail+1)); }
  done
  chk "RTC helper executable" test -x "$(R usr/local/sbin/gs865-rtc-anchor)"
  step "firmware (uncompressed files for the stock kernel)"
  local path
  for f in "${REQUIRED_FW[@]}"; do
    path=$(R "$f")
    if [ ! -f "$path" ] || [ ! -s "$path" ]; then
      printf '   %s[--]%s missing or empty firmware: %s\n' "$c_r" "$c_0" "$f"
      fail=$((fail+1))
    fi
  done
  if [[ $APPLY == 0 && $FRESH_CHECK == 1 ]]; then
    local unit
    chk 'root password change required' awk -F: '$1=="root" && $2 ~ /^\$/ && $3==0 {found=1} END {exit !found}' "$ROOT/etc/shadow"
    chk 'empty machine-id' test ! -s "$ROOT/etc/machine-id"
    chk 'no SSH host keys' sh -c 'for key in "$1"/etc/ssh/ssh_host_*_key; do [ ! -e "$key" ] || exit 1; done' sh "$ROOT"
    for unit in ssh.service ssh.socket smartmontools.service; do
      if [[ -f $ROOT/usr/lib/systemd/system/$unit ]]; then
        chk "disabled: $unit" test "$(systemctl --root="$ROOT" is-enabled "$unit" 2>/dev/null || :)" = disabled
      fi
    done
  fi
  step "unit enabled"
  local u
  local -a ctl=(systemctl)
  if [ "$APPLY" = 0 ]; then ctl+=(--root="$ROOT"); fi
  for u in "${ENABLE_UNITS[@]}"; do
    chk "enabled: $u" "${ctl[@]}" is-enabled "$u"
  done
  step "user units"
  local base="/etc/systemd/user"; [ "$APPLY" = 1 ] || base="$ROOT/etc/systemd/user"
  for u in "${USER_ENABLE_UNITS[@]}"; do
    ls "$base"/*.wants/"$u" >/dev/null 2>&1 || { printf '   %s[--]%s not linked: %s\n' "$c_r" "$c_0" "$u"; fail=$((fail+1)); }
  done
  if [ "$APPLY" = 1 ]; then
    step "runtime"
    chk "Wi-Fi interface $WIFI_IFACE"  test -e "/sys/class/net/$WIFI_IFACE"
    chk "NetworkManager running"  sh -c 'nmcli -t -f RUNNING general 2>/dev/null | grep -q running'
    chk "serial console ttyGS0"     test -e /dev/ttyGS0
    chk "HDMI DRM card0"          test -e /dev/dri/card0
    chk "sound card card0"              test -e /proc/asound/card0
    chk "BT controller visible"            sh -c 'command -v btmgmt >/dev/null && btmgmt info >/dev/null 2>&1'
    chk "NVMe tools available"            command -v nvme
  fi
  echo
  if [ "$fail" -eq 0 ]; then log "health check passed: nothing missing"; else warn "health check found $fail problem(s), see above"; return 1; fi
}

# ------------------------------------------------------------- main flow ----
trap cleanup EXIT
have_stage bootstrap && stage_bootstrap
have_stage packages  && stage_packages
have_stage config    && stage_config
have_stage payload   && stage_payload
have_stage net       && stage_net
if have_stage bootstrap && have_stage config; then finalize_server; fi
have_stage boot      && stage_boot
rc=0
if have_stage verify; then stage_verify || rc=$?; fi
[ "$TARGET_IS_DEV" = 1 ] && log "target $TARGET is still mounted at $ROOT"
log "done: $VERSION"
exit ${rc:-0}
