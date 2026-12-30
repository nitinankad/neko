# Neko - QEMU (Windows)

The `qemu` image (`apps/qemu`) runs a virtual machine full screen in Neko. It
holds no operating system. Each one is a **bundle**, a folder on the host
mounted read-only at `/vm`:

```
winxp/
├─ disk.qcow2     the installed operating system (not in git: it is large and licensed)
└─ machine.conf   the virtual hardware it was installed on
```

Windows only has drivers for the hardware it was installed on, so a disk and
its `machine.conf` belong together. Adding another version of Windows is a new
bundle, with no new image. Every setting is described in
[`apps/qemu/run-qemu.sh`](../../apps/qemu/run-qemu.sh).

Each start is a fresh boot of the clean disk: QEMU's `-snapshot` keeps the
guest's writes in a temporary file and throws them away when it stops. Shutting
the guest down starts it again, clean. Many rooms can share one bundle.

## Host setup

KVM is needed for usable speed: without it QEMU falls back to emulating the CPU
in software, and says so in `/var/log/neko/qemu.log`.

```sh
# the CPU must support virtualization, and KVM must be loaded
grep -cE 'vmx|svm' /proc/cpuinfo   # more than 0
ls -l /dev/kvm

# Neko runs QEMU as the neko user, whose groups do not match the host's, so let
# everyone open /dev/kvm (the default on many distributions already)
echo 'KERNEL=="kvm", MODE="0666"' | sudo tee /etc/udev/rules.d/65-kvm.rules
sudo udevadm control --reload && sudo udevadm trigger
```

## Making the Windows XP disk

You need your own Windows XP Professional SP3 (32-bit) installer and product
key. On the host, with QEMU installed (`apt install qemu-system-x86 qemu-utils`):

```sh
qemu-img create -f qcow2 winxp/disk.qcow2 20G

QEMU_MODE=install QEMU_CONF=winxp/machine.conf QEMU_CDROM=/path/to/winxp.iso \
  ../../apps/qemu/run-qemu.sh
```

This boots the installer with the screen on VNC at `127.0.0.1:5900`, on the
host only. From your own computer, tunnel to it and connect any VNC viewer to
`localhost:5900`:

```sh
ssh -L 5900:127.0.0.1:5900 you@your-server
```

When Setup is done, inside XP:

- set the screen to **1024x768**, the same as `NEKO_DESKTOP_SCREEN`
- turn off the screensaver and power saving
- install Realtek's AC97 driver if there is no sound

Then shut XP down from its Start menu, which also stops QEMU. The disk is now
the clean image every room boots. Later changes, such as installing a game for
everyone, are made the same way, without `QEMU_CDROM`.

## Running it

```sh
docker compose up -d --build
```

Open `http://<your-server>:8085` and watch XP boot.

### With neko-rooms

No changes to neko-rooms are needed. In its configuration:

- add the image to `neko_images`, such as `ghcr.io/<owner>/neko/qemu:v1`
- whitelist the folder of bundles in `mounts.whitelist`, such as `/root/vm`

Then create rooms with the bundle as a `protected` (read-only) mount at `/vm`,
`/dev/kvm` in `resources.devices`, and `NEKO_DESKTOP_SCREEN` matching the
guest, such as `1024x768@30`.

## Safety

The guest is unpatched, and anyone with control of the room controls it.
`QEMU_NET_RESTRICT=on`, the default, keeps it off the internet and the host's
network. Never bridge it onto the host's network: besides the risk, a hosting
provider may lock a server whose network shows a MAC address it does not know.
