ARG BASE_IMAGE=ghcr.io/m1k1o/neko/base:latest
FROM $BASE_IMAGE

# QEMU runs a virtual machine, such as an old version of Windows, full screen
# on neko's display. The image holds no operating system: each one is a
# "bundle" folder on the host, mounted read-only at /vm, holding its disk
# (disk.qcow2) and the virtual hardware it was installed on (machine.conf).
# See run-qemu.sh for every setting, and examples/qemu-windows for a bundle.

#
# install openbox and QEMU (qemu-system-gui has the SDL display and the
# PulseAudio audio backend)
RUN set -eux; apt-get update; \
    apt-get install -y --no-install-recommends \
        openbox qemu-system-x86 qemu-system-gui qemu-utils; \
    #
    # fail the build now, rather than every room at start, if a module is missing
    qemu-system-x86_64 -display help | grep -qx 'sdl'; \
    qemu-system-x86_64 -audiodev help | grep -qx 'pa'; \
    #
    # add a 1024x768 mode (4:3, for Windows XP), so the desktop matches the
    # guest screen 1:1. Modeline from: gtf 1024 768 30
    sed -i \
        -e '/^\s*Modeline "960x720_30.00"/a\  Modeline "1024x768_30.00" 28.90 1024 1032 1128 1232 768 769 772 782 -HSync +Vsync' \
        -e '/^\s*Modes /s/"960x720_30.00"/"1024x768_30.00" "960x720_30.00"/' \
        /etc/neko/xorg.conf; \
    test "$(grep -c '"1024x768_30.00"' /etc/neko/xorg.conf)" -eq 2; \
    #
    # clean up
    apt-get clean -y; \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/*

#
# copy configuation files
COPY supervisord.conf /etc/neko/supervisord/qemu.conf
COPY openbox.xml /etc/neko/openbox.xml
COPY run-qemu.sh /usr/local/bin/run-qemu.sh
RUN chmod +x /usr/local/bin/run-qemu.sh
