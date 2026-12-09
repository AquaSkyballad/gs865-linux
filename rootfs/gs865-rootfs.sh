#!/bin/bash
# gs865-rootfs.sh - build or refresh the Debian root filesystem on the GS865.
#
# Stages: bootstrap | packages | config | payload | net | boot | verify | all
# Data:   rootfs/payload (text only, no binaries)
# Usage:  --apply refreshes the running root; --target builds into a new one.
# Recipe and caveats: docs/en/rootfs.md, docs/zh/rootfs.md
set -Eeuo pipefail

VERSION="2.0"
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Everything the script writes stays inside the repository (build/ is git-ignored).
WORKDIR="${GS865_BUILD_DIR:-$(cd "$SELF_DIR/.." && pwd)/build}"
mkdir -p "$WORKDIR" 2>/dev/null || WORKDIR=/mnt

MIRROR="${GS865_MIRROR:-http://mirrors.aliyun.com/debian/}"
SUITE="${GS865_SUITE:-trixie}"
NEW_HOSTNAME="${GS865_HOSTNAME:-gs865}"
NEW_TIMEZONE="${GS865_TIMEZONE:-UTC}"
ROOT_PASSWORD="${GS865_ROOTPW:-gs865}"
WIFI_SSID="${GS865_WIFI_SSID:-}"
WIFI_PSK="${GS865_WIFI_PSK:-}"
WIFI_IFACE="${GS865_WIFI_IFACE:-wlp1s0}"
STAGES=""
TARGET=""
TARGET_IS_DEV=0
MOUNTPOINT=""
DO_MKFS=0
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
declare -a EXTRA_PKGS=()

# ------------------------------------------------------- package lists ------
# base system
PKGS_BASE=(systemd systemd-sysv udev kmod iproute2 procps dbus locales
           man-db manpages manpages-dev)
# networking
PKGS_NET=(network-manager wpasupplicant iw rfkill wireless-regdb
          curl wget ca-certificates openssh-server
          ethtool dnsutils traceroute mtr-tiny iperf3 netcat-openbsd socat screen
          net-tools nftables)
# filesystems
PKGS_FS=(dosfstools e2fsprogs exfatprogs rsync parted gdisk)
# storage
PKGS_STORAGE=(nvme-cli smartmontools lvm2 mdadm cryptsetup)
# multimedia / bluetooth
PKGS_MEDIA=(bluez pipewire pipewire-pulse pipewire-alsa wireplumber
            libspa-0.2-bluetooth mpv mpv-mpris playerctl
            python3-dbus python3-gi alsa-utils alsa-ucm-conf pulseaudio-utils)
# firmware (from apt; the repository ships no binaries)
PKGS_FW=(firmware-atheros firmware-qcom-soc)
# admin / security
PKGS_ADMIN=(sudo gnupg acl attr logrotate unattended-upgrades needrestart
            apt-listchanges watchdog fake-hwclock)
# observability / debugging
PKGS_OBS=(pciutils usbutils lm-sensors sysstat lsof psmisc file jq bc tree
          i2c-tools evtest gpiod device-tree-compiler tcpdump strace)
# boot (initramfs tools)
PKGS_BOOT=(initramfs-tools cpio zstd)
# optional (experimental, not installed by default)
PKGS_OPTIONAL=(cron rsyslog linux-cpupower zram-tools)

# board-specific bits with no standard replacement; must come from the payload
REQUIRED_FILES=(
  usr/local/sbin/gs865-usb-gadget
  usr/local/sbin/gs865-bt-address
  usr/local/bin/gs865-audio.sh
  etc/systemd/system/gs865-usb-gadget.service
  etc/systemd/system/gs865-wifi-rebind.service
  etc/systemd/system/gs865-bt-address.service
  etc/systemd/system/gs865-bt-bondable.service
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
  ssh
  NetworkManager
  wpa_supplicant
  gs865-wifi-rebind
  gs865-usb-gadget
  gs865-bt-address
  bluetooth
  gs865-bt-bondable
  gs865-audio
  fake-hwclock
  fake-hwclock-save.timer
  serial-getty@ttyGS0
  serial-getty@ttyMSM0
)
# root's user units
USER_ENABLE_UNITS=(pipewire.socket pipewire.service wireplumber.service
                   pipewire-pulse.socket pipewire-pulse.service mpris-proxy.service)

REQUIRED_FW=(
  usr/lib/firmware/ath11k/QCA6390/hw2.0/amss.bin
  usr/lib/firmware/qca/htbtfw20.tlv
  usr/lib/firmware/qcom/a650_gmu.bin
)

c_r=$'\e[31m'; c_g=$'\e[32m'; c_y=$'\e[33m'; c_b=$'\e[1m'; c_0=$'\e[0m'
log()  { printf '%s==>%s %s\n' "$c_g" "$c_0" "$*"; }
step() { printf '%s--%s %s\n' "$c_b" "$c_0" "$*"; }
warn() { printf '%s!!%s %s\n' "$c_y" "$c_0" "$*" >&2; }
die()  { printf '%sEE%s %s\n' "$c_r" "$c_0" "$*" >&2; exit 1; }
run()  { if [ "$DRY_RUN" = 1 ]; then printf '   [dry] %s\n' "$*"; else "$@"; fi; }
usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"; exit 0; }

# ------------------------------------------------------------ arguments ------
while [ $# -gt 0 ]; do
  case "$1" in
    --target)        TARGET="${2:?}"; shift 2 ;;
    --mkfs)          DO_MKFS=1; shift ;;
    --mountpoint)    MOUNTPOINT="${2:?}"; shift 2 ;;
    --apply)         APPLY=1; TARGET="/"; shift ;;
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
    --mirror)        MIRROR="${2:?}"; shift 2 ;;
    --suite)         SUITE="${2:?}"; shift 2 ;;
    --extra)         IFS=',' read -r -a _x <<<"${2:?}"; EXTRA_PKGS+=("${_x[@]}"); shift 2 ;;
    --with-optional) WITH_OPTIONAL=1; shift ;;
    --no-apt-update) APT_UPDATE=0; shift ;;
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

# ------------------------------------------------------- resolve target root ----
if [ "$APPLY" = 1 ]; then
  ROOT=""; TARGET_IS_DEV=0
elif [ -n "${TARGET:-}" ] && [ -b "$TARGET" ]; then
  TARGET_IS_DEV=1
  [ "$(id -u)" = 0 ] || die "mounting requires root"
  TARGET="$(readlink -f "$TARGET")"
  [ "$(lsblk -ndo TYPE "$TARGET" 2>/dev/null)" = "part" ] || \
    die "$TARGET is not a partition; name one (e.g. /dev/disk/by-partlabel/userdata), whole disks are refused"
  cur_root="$(readlink -f "$(findmnt -rno SOURCE / 2>/dev/null)" 2>/dev/null)"
  [ -z "$cur_root" ] || [ "$cur_root" != "$TARGET" ] || \
    die "$TARGET is the running root, refusing to touch it"
  tgt_bytes="$(blockdev --getsize64 "$TARGET" 2>/dev/null || echo 0)"
  [ "$tgt_bytes" -ge 4294967296 ] || die "$TARGET is only $((tgt_bytes/1024/1024)) MiB; at least 4 GiB is required"
  log "target $TARGET: $(lsblk -ndo SIZE,FSTYPE,LABEL,PARTLABEL "$TARGET" 2>/dev/null | tr -s ' ')"
  MOUNTPOINT="${MOUNTPOINT:-$WORKDIR/rootfs-mnt}"
  mkdir -p "$MOUNTPOINT"; ROOT="$MOUNTPOINT"
  if ! mountpoint -q "$ROOT"; then
    if [ "$DO_MKFS" = 1 ]; then
      log "formatting $TARGET as ext4"; run mkfs.ext4 -q -L gs865-root -F "$TARGET"; DO_MKFS=0
    fi
    run mount "$TARGET" "$ROOT"
  fi
elif [ -n "${TARGET:-}" ] && [ -d "$TARGET" ]; then
  ROOT="$TARGET"
else
  die "either --apply or --target <device|dir> is required"
fi
R() { if [ "$APPLY" = 1 ]; then echo "/$1"; else echo "$ROOT/$1"; fi; }
have_stage() { case ",$STAGES," in *",$1,"*|*",all,"*) return 0 ;; esac; return 1; }

# ------------------------------------------------------------- 0. preflight --
preflight() {
  step "preflight"
  [ "$(id -u)" = 0 ] || die "run this as root"
  [ -d "$PAYLOAD" ] || die "payload directory not found: $PAYLOAD (use --payload)"
  log "payload = $PAYLOAD (text only, no binaries)"
  [ "$APPLY" = 1 ] && log "mode = refresh the running root (/)" || log "target root = $ROOT"
  [ "$WITH_OPTIONAL" = 1 ] && log "including optional packages: ${PKGS_OPTIONAL[*]}"
}

# ----------------------------------------------------------- 1. bootstrap --
stage_bootstrap() {
  step "bootstrap: $SUITE -> $ROOT"
  command -v debootstrap >/dev/null || { run apt-get update -qq; run apt-get install -y -qq debootstrap; }
  [ -z "$(ls -A "$ROOT" 2>/dev/null)" ] || die "$ROOT is not empty, refusing to bootstrap"
  run debootstrap --variant=minbase --arch=arm64 "$SUITE" "$ROOT" "$MIRROR"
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
  local pkgs; pkgs="$(pkg_list | tr '\n' ' ')"
  if [ "$APPLY" = 1 ]; then
    [ "$APT_UPDATE" = 1 ] && run apt-get update -qq
    run env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $pkgs
    return
  fi
  mount_chroot_fs
  chroot "$ROOT" /bin/bash -c "export DEBIAN_FRONTEND=noninteractive
    [ $APT_UPDATE = 1 ] && apt-get update -qq
    apt-get install -y -qq --no-install-recommends $pkgs"
}
mount_chroot_fs() {
  [ "$APPLY" = 1 ] && return 0
  for d in dev dev/pts proc sys; do mkdir -p "$ROOT/$d"; done
  mountpoint -q "$ROOT/dev"     || mount --bind /dev "$ROOT/dev"
  mountpoint -q "$ROOT/dev/pts" || mount --bind /dev/pts "$ROOT/dev/pts"
  mountpoint -q "$ROOT/proc"    || mount -t proc proc "$ROOT/proc"
  mountpoint -q "$ROOT/sys"     || mount -t sysfs sys "$ROOT/sys"
}
umount_chroot_fs() {
  [ "$APPLY" = 1 ] && return 0
  for d in sys proc dev/pts dev; do mountpoint -q "$ROOT/$d" && umount -l "$ROOT/$d" || true; done
}

# -------------------------------------------------------------- 3. config --
stage_config() {
  step "config: hostname / hosts / fstab / apt / ssh / timezone"
  if [ "$APPLY" = 1 ]; then
    warn "--apply skips the fstab/hostname rewrite so the running root is not broken"
  else
    echo "$NEW_HOSTNAME" > "$ROOT/etc/hostname"
    printf '127.0.0.1\tlocalhost\n127.0.1.1\t%s\n::1\t\tlocalhost ip6-localhost ip6-loopback\n' \
      "$NEW_HOSTNAME" > "$ROOT/etc/hosts"
    cat > "$ROOT/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main contrib non-free non-free-firmware
deb $MIRROR ${SUITE}-updates main contrib non-free non-free-firmware
deb http://mirrors.aliyun.com/debian-security/ ${SUITE}-security main contrib non-free non-free-firmware
EOF
    local puuid=""
    [ "$TARGET_IS_DEV" = 1 ] && puuid="$(blkid -s PARTUUID -o value "$TARGET" 2>/dev/null || true)"
    if [ -n "$puuid" ]; then
      printf 'PARTUUID=%s\t/\text4\tnoatime,errors=remount-ro\t0 1\n' "$puuid" > "$ROOT/etc/fstab"
      log "fstab: PARTUUID=$puuid"
    else
      warn "no PARTUUID available; fill in the fstab entry by hand"
      printf '# PARTUUID=<target> / ext4 noatime,errors=remount-ro 0 1\n' > "$ROOT/etc/fstab"
    fi
    ln -sf "/usr/share/zoneinfo/$NEW_TIMEZONE" "$ROOT/etc/localtime"
    echo "$NEW_TIMEZONE" > "$ROOT/etc/timezone" 2>/dev/null || true
    printf 'PermitRootLogin yes\nPasswordAuthentication yes\n' > "$ROOT/etc/ssh/sshd_config.d/10-gs865.conf" 2>/dev/null || {
      mkdir -p "$ROOT/etc/ssh/sshd_config.d";
      printf 'PermitRootLogin yes\nPasswordAuthentication yes\n' > "$ROOT/etc/ssh/sshd_config.d/10-gs865.conf"; }
    command -v openssl >/dev/null && printf 'root:%s\n' "$(openssl passwd -6 "$ROOT_PASSWORD")" > "$ROOT/etc/shadow.tmp" && \
      awk -F: 'NR==FNR{h[$1]=$2;next} $1=="root"{$2=h["root"]}1' OFS=: "$ROOT/etc/shadow.tmp" "$ROOT/etc/shadow" > "$ROOT/etc/shadow.new" && \
      mv "$ROOT/etc/shadow.new" "$ROOT/etc/shadow" && rm -f "$ROOT/etc/shadow.tmp"
# Force a password change at first login: set the shadow last-changed day to 0 (1970-01-01).
    if command -v chage >/dev/null && chage -R "$ROOT" -d 0 root 2>/dev/null; then
      log "root password set to the default; it must be changed at first login"
    else
      awk -F: 'BEGIN{OFS=":"} $1=="root"{$3=0} {print}' "$ROOT/etc/shadow" > "$ROOT/etc/shadow.new" && \
        mv "$ROOT/etc/shadow.new" "$ROOT/etc/shadow"
      log "root password set to the default; it must be changed at first login (shadow edit)"
    fi
  fi
}

# ------------------------------------------------------------- 4. payload --
stage_payload() {
  step "payload: board glue (text)"
  ( cd "$PAYLOAD" && find . -type f -print ) | while read -r rel; do
    src="$PAYLOAD/${rel#./}"; dst="$(R "${rel#./}")"
    mkdir -p "$(dirname "$dst")"; install -m 0644 "$src" "$dst"
  done
  local f
  for f in gs865-usb-gadget gs865-bt-address gs865-avrcp-volume gs865-baud-rollback; do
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
  for u in "${ENABLE_UNITS[@]}"; do
    if [ "$APPLY" = 1 ]; then run systemctl enable "$u" >/dev/null 2>&1 || warn "failed to enable: $u"
    else run systemctl --root="$ROOT" enable "$u" >/dev/null 2>&1 || warn "failed to enable: $u"; fi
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
    run systemctl daemon-reload
    run systemctl --user daemon-reload >/dev/null 2>&1 || true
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
        run systemctl disable --now "$old" >/dev/null 2>&1 || true
        case "$old" in gs865-dhcp) run rm -f /etc/systemd/system/gs865-dhcp.service ;; esac
      fi
    done
    run systemctl restart NetworkManager || warn "restarting NetworkManager failed"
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
stage_boot() {
  [ -n "$BOOT_DEV" ] || { warn "--boot not given, skipping"; return 0; }
  [ -b "$BOOT_DEV" ] || die "not a block device: $BOOT_DEV"
  BOOT_DEV="$(readlink -f "$BOOT_DEV")"
  [ "$(lsblk -ndo TYPE "$BOOT_DEV" 2>/dev/null)" = "part" ] || \
    die "$BOOT_DEV is not a partition; name one (e.g. /dev/disk/by-partlabel/vm-system_a), whole disks are refused"
  boot_bytes="$(blockdev --getsize64 "$BOOT_DEV" 2>/dev/null || echo 0)"
  [ "$boot_bytes" -ge 67108864 ] || die "$BOOT_DEV is only $((boot_bytes/1024/1024)) MiB; the boot partition needs at least 64 MiB"
  step "boot: $BOOT_DEV"
  log "target $BOOT_DEV: $(lsblk -ndo SIZE,FSTYPE,LABEL,PARTLABEL "$BOOT_DEV" 2>/dev/null | tr -s ' ')"
  # Inputs default to the artifacts of scripts/build-kernel.sh (build/ in the repo).
  KERNEL_IMG="${KERNEL_IMG:-$WORKDIR/kernel/artifacts/Image}"
  DTB_IMG="${DTB_IMG:-$WORKDIR/kernel/artifacts/gs865.dtb}"
  if [ -z "$INITRD_IMG" ]; then
    for cand in "$WORKDIR/initrd-init-ufs.gz" "$WORKDIR"/initrd-*.gz; do
      [ -f "$cand" ] && { INITRD_IMG="$cand"; break; }
    done
  fi
  [ -f "$KERNEL_IMG" ] || die "kernel Image not found (pass --kernel)"
  [ -f "$INITRD_IMG" ] || die "initrd.gz not found (pass --initrd)"
  [ -f "$DTB_IMG" ]    || die "dtb not found (pass --dtb)"
  local mp="${MOUNTPOINT:-$WORKDIR/boot-mnt}"; mkdir -p "$mp"
  if [ "$BOOT_MKFS" = 1 ]; then
    # UFS reports 4K logical blocks: ABL only reads FAT16 with 4096-byte logical sectors
    log "formatting $BOOT_DEV as FAT16 with 4096-byte logical sectors"
    run umount "$mp" 2>/dev/null || true
    run mkfs.vfat -F 16 -S 4096 -n GS865UF "$BOOT_DEV"
  fi
  mountpoint -q "$mp" || run mount "$BOOT_DEV" "$mp"
  run mkdir -p "$mp/extlinux" "$mp/loader"
  run install -m 0755 "$KERNEL_IMG" "$mp/Image"
  run install -m 0755 "$INITRD_IMG" "$mp/initrd.gz"
  run install -m 0755 "$DTB_IMG"    "$mp/$(basename "$DTB_IMG")"
  cat > "$mp/extlinux/extlinux.conf" <<EOF
DEFAULT gs865
LABEL gs865
    LINUX Image
    INITRD initrd.gz
    FDT $(basename "$DTB_IMG")
    APPEND console=tty0 console=ttyMSM0,115200n8 root=/dev/ram0 rw
EOF
  printf 'default gs865\ntimeout 5\n' > "$mp/loader/loader.conf"
  run sync; ls -l "$mp" | sed 's/^/   /'
  run umount "$mp" 2>/dev/null || true
}

# -------------------------------------------------------------- 7. verify --
stage_verify() {
  step "verify: health check"
  local fail=0
  chk() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then printf '   %s[ok]%s %s\n' "$c_g" "$c_0" "$d"
          else printf '   %s[--]%s %s\n' "$c_r" "$c_0" "$d"; fail=$((fail+1)); fi; }
  step "packages"
  local p
  while read -r p; do
    if [ "$APPLY" = 1 ]; then
      dpkg -s "$p" >/dev/null 2>&1 || { printf '   %s[--]%s missing package: %s\n' "$c_r" "$c_0" "$p"; fail=$((fail+1)); }
    else
      [ -e "$ROOT/var/lib/dpkg/info/$p.list" ] || { printf '   %s[--]%s missing package: %s\n' "$c_r" "$c_0" "$p"; fail=$((fail+1)); }
    fi
  done < <(pkg_list)
  step "board files"
  local f
  for f in "${REQUIRED_FILES[@]}"; do
    [ -e "$(R "$f")" ] || { printf '   %s[--]%s missing file: %s\n' "$c_r" "$c_0" "$f"; fail=$((fail+1)); }
  done
  step "firmware (from apt)"
  for f in "${REQUIRED_FW[@]}"; do
    [ -e "$(R "$f")" ] || { printf '   %s[--]%s missing firmware: %s\n' "$c_r" "$c_0" "$f"; fail=$((fail+1)); }
  done
  step "unit enabled"
  local u
  for u in "${ENABLE_UNITS[@]}"; do
    if [ "$APPLY" = 1 ]; then
      systemctl is-enabled "$u" >/dev/null 2>&1 || { printf '   %s[--]%s not enabled: %s\n' "$c_r" "$c_0" "$u"; fail=$((fail+1)); }
    else
      ls "$ROOT"/etc/systemd/system/*.wants/"$u" >/dev/null 2>&1 || \
        printf '   %s[--]%s possibly not enabled: %s\n' "$c_y" "$c_0" "$u"
    fi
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
    chk "watchdog device"            test -e /dev/watchdog0
    chk "NVMe tools available"            command -v nvme
  fi
  echo
  if [ "$fail" -eq 0 ]; then log "health check passed: nothing missing"; else warn "health check found $fail problem(s), see above"; return 1; fi
}

# ------------------------------------------------------------- main flow ----
preflight
have_stage bootstrap && stage_bootstrap
have_stage packages  && stage_packages
have_stage config    && stage_config
have_stage payload   && stage_payload
have_stage net       && stage_net
have_stage boot      && stage_boot
have_stage verify    && { set +e; stage_verify; rc=$?; set -e; }
umount_chroot_fs
[ "$TARGET_IS_DEV" = 1 ] && log "target $TARGET is still mounted at $ROOT"
log "done: $VERSION"
exit ${rc:-0}
