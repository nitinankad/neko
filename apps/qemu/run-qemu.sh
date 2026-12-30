#!/bin/sh
# Boots a virtual machine full screen on neko's display. supervisord starts
# this again whenever QEMU exits, for example when the guest shuts down; with
# -snapshot every start is a fresh boot of the clean disk.
#
# The machine is a "bundle" folder, mounted read-only at /vm:
#
#   /vm/disk.qcow2     the installed operating system
#   /vm/machine.conf   the virtual hardware it was installed on, as QEMU_*
#                      settings in shell syntax (see below). Windows only has
#                      drivers for the hardware it was installed on, so the
#                      disk and this file belong together.
#
# Settings, from the container's environment first, then machine.conf, then
# these defaults:
#
#   QEMU_CONF         the machine.conf to read, /vm/machine.conf by default
#   QEMU_DISK         the disk, disk.qcow2 next to QEMU_CONF by default
#   QEMU_NAME         the window title, "Virtual machine" by default
#   QEMU_ACCEL        kvm, tcg, or auto (default): kvm when /dev/kvm can be
#                     opened, else tcg, which is much slower
#   QEMU_MACHINE      the QEMU machine type, pc (default) or q35
#   QEMU_CPU          the CPU model, host with kvm and max with tcg by default
#   QEMU_SMP          virtual CPUs, 1 by default
#   QEMU_MEM          memory in MiB, 1024 by default
#   QEMU_DISK_IF      how the disk is attached, ide (default), sata needs q35
#   QEMU_VGA          the graphics card, std by default, or cirrus
#   QEMU_AUDIO        the sound card, such as AC97 (default), sb16 or
#                     intel-hda; none for no sound
#   QEMU_NIC          the network card, such as rtl8139 (default), e1000 or
#                     ne2k_pci; none for no network
#   QEMU_NET_RESTRICT on (default) keeps the guest off the internet and the
#                     host's network; off lets it out through the host's IP
#   QEMU_TABLET       1 (default) adds a USB tablet, so the pointer in the
#                     guest follows the browser's exactly; 0 for none, such as
#                     for guests without USB
#   QEMU_RTC          the clock, base=localtime by default, as Windows expects
#   QEMU_ARGS         any extra QEMU flags, split into words
#
# On the host, to install an operating system into a bundle, the same script
# boots the disk writable with the installer attached and the screen on VNC:
#
#   QEMU_MODE=install QEMU_CONF=./winxp/machine.conf QEMU_CDROM=winxp.iso \
#     ./run-qemu.sh
#
#   QEMU_CDROM        an installer CD image, booted first
#   QEMU_FLOPPY       a boot floppy image, booted first if there is no CD
#   QEMU_BOOT         the drive to boot once, d (CD) or a (floppy), worked out
#                     from the above by default; after it, the disk
#   QEMU_VNC          the VNC display, 127.0.0.1:0 (port 5900) by default
#
# The QEMU monitor is then on the terminal: shut the guest down from inside
# it, or type "quit" there to stop.
set -u

log() {
  echo "run-qemu: $*" >&2
}

# The container's QEMU_* settings win over machine.conf, so keep them aside
# and read them again after it.
OVERRIDES="$(export -p | sed -n -e 's/^declare -x \(QEMU_[A-Z_]*=\)/export \1/p' -e '/^export QEMU_[A-Z_]*=/p')"

QEMU_CONF="${QEMU_CONF:-/vm/machine.conf}"
if [ -f "$QEMU_CONF" ]; then
  # shellcheck disable=SC1090
  . "$QEMU_CONF"
  eval "$OVERRIDES"
else
  log "no machine settings at $QEMU_CONF, using the defaults"
fi

MODE="${QEMU_MODE:-run}"
DISK="${QEMU_DISK:-$(dirname "$QEMU_CONF")/disk.qcow2}"
ACCEL="${QEMU_ACCEL:-auto}"

if [ ! -f "$DISK" ]; then
  log "no disk at $DISK"
  if [ "$MODE" = "run" ]; then
    # stay running, so supervisord does not restart this over and over
    exec sleep infinity
  fi
  log "create it first, such as: qemu-img create -f qcow2 $DISK 20G"
  exit 1
fi

if [ "$ACCEL" = "auto" ]; then
  if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    ACCEL=kvm
  else
    log "WARNING: cannot open /dev/kvm, falling back to tcg, which is much slower"
    log "pass the device to the container and make it readable, see examples/qemu-windows"
    ACCEL=tcg
  fi
fi

if [ "$ACCEL" = "kvm" ]; then
  CPU="${QEMU_CPU:-host}"
else
  CPU="${QEMU_CPU:-max}"
fi

set -- \
  -name "${QEMU_NAME:-Virtual machine}" \
  -accel "$ACCEL" \
  -machine "${QEMU_MACHINE:-pc}" \
  -cpu "$CPU" \
  -smp "${QEMU_SMP:-1}" \
  -m "${QEMU_MEM:-1024}" \
  -rtc "${QEMU_RTC:-base=localtime}" \
  -vga "${QEMU_VGA:-std}" \
  -drive "file=$DISK,format=qcow2,if=${QEMU_DISK_IF:-ide},index=0,media=disk"

AUDIO="${QEMU_AUDIO:-AC97}"
if [ "$AUDIO" != "none" ]; then
  # neko's PulseAudio, from PULSE_SERVER, is what the browser hears. When
  # installing on the host there is none, but the sound card is still there,
  # so the guest installs its driver.
  if [ "$MODE" = "install" ]; then
    set -- "$@" -audiodev none,id=snd0
  else
    set -- "$@" -audiodev pa,id=snd0
  fi
  case "$AUDIO" in
    intel-hda|ich9-intel-hda)
      set -- "$@" -device "$AUDIO" -device hda-duplex,audiodev=snd0 ;;
    *)
      set -- "$@" -device "$AUDIO,audiodev=snd0" ;;
  esac
fi

NIC="${QEMU_NIC:-rtl8139}"
if [ "$NIC" = "none" ]; then
  set -- "$@" -nic none
else
  set -- "$@" -nic "user,model=$NIC,restrict=${QEMU_NET_RESTRICT:-on}"
fi

if [ "${QEMU_TABLET:-1}" = "1" ]; then
  set -- "$@" -usb -device usb-tablet
fi

if [ "$MODE" = "install" ]; then
  BOOT="${QEMU_BOOT:-}"
  if [ -n "${QEMU_CDROM:-}" ]; then
    set -- "$@" -drive "file=$QEMU_CDROM,media=cdrom,index=2,readonly=on"
    BOOT="${BOOT:-d}"
  fi
  if [ -n "${QEMU_FLOPPY:-}" ]; then
    set -- "$@" -drive "file=$QEMU_FLOPPY,if=floppy,format=raw,index=0"
    BOOT="${BOOT:-a}"
  fi
  # the installer boots once; setup's own reboots then start from the disk
  if [ -n "$BOOT" ]; then
    set -- "$@" -boot "order=c,once=$BOOT"
  fi
  set -- "$@" -display none -vnc "${QEMU_VNC:-127.0.0.1:0}" -monitor stdio
  log "installing to $DISK, connect a VNC viewer to ${QEMU_VNC:-127.0.0.1:0}"
else
  # wait for neko's X server
  display="${DISPLAY:-:99.0}"
  display="${display#:}"
  display="${display%%.*}"
  until [ -e "/tmp/.X11-unix/X$display" ]; do
    sleep 1
  done

  # -snapshot: writes go to a temporary file in TMPDIR and are thrown away
  # when QEMU exits, so the disk, mounted read-only, stays clean
  set -- "$@" -snapshot -display sdl,gl=off -full-screen
fi

log "starting with $ACCEL: $*${QEMU_ARGS:+ $QEMU_ARGS}"
# QEMU_ARGS is split into words on purpose, to pass extra flags.
# shellcheck disable=SC2086
exec qemu-system-x86_64 "$@" ${QEMU_ARGS:-}
