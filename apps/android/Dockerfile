ARG BASE_IMAGE=ghcr.io/m1k1o/neko/base:latest
FROM $BASE_IMAGE

# scrcpy mirrors an Android device (here: a redroid container) into an X window
# and forwards mouse and keyboard back to it over adb. The official static Linux
# build is x86_64 only and ships its own adb and scrcpy-server.
ARG SCRCPY_VERSION=5.1
ARG SCRCPY_SHA256=2baf9aa7ce484f23fea9acde48dc9d339a271c04ba36df301a6741ffa96e769e

#
# install openbox, the X libraries SDL loads at runtime, and scrcpy
RUN set -eux; apt-get update; \
    apt-get install -y --no-install-recommends \
        openbox curl ca-certificates \
        libx11-6 libxext6 libxi6 libxrandr2 libxcursor1 libxfixes3 libxss1 libpulse0; \
    #
    # download and verify scrcpy
    curl -fsSL -o /tmp/scrcpy.tar.gz \
        "https://github.com/Genymobile/scrcpy/releases/download/v${SCRCPY_VERSION}/scrcpy-linux-x86_64-v${SCRCPY_VERSION}.tar.gz"; \
    echo "${SCRCPY_SHA256}  /tmp/scrcpy.tar.gz" | sha256sum -c -; \
    mkdir -p /opt/scrcpy; \
    tar -xzf /tmp/scrcpy.tar.gz -C /opt/scrcpy --strip-components=1; \
    rm /tmp/scrcpy.tar.gz; \
    ln -s /opt/scrcpy/scrcpy /usr/local/bin/scrcpy; \
    ln -s /opt/scrcpy/adb /usr/local/bin/adb; \
    #
    # add a 720x1280 portrait mode, so the desktop matches the phone screen 1:1
    sed -i \
        -e '/^\s*Modeline "800x1600_30.00"/a\  Modeline "720x1280_30.00" 35.57 720 752 824 912 1280 1283 1293 1300 -HSync +Vsync' \
        -e 's/"800x1600_25.00"\(\r\?\)$/"800x1600_25.00" "720x1280_30.00"\1/' \
        /etc/neko/xorg.conf; \
    test "$(grep -c '"720x1280_30.00"' /etc/neko/xorg.conf)" -eq 2; \
    #
    # clean up
    apt-get clean -y; \
    rm -rf /var/lib/apt/lists/* /var/cache/apt/*

ENV ADB=/opt/scrcpy/adb \
    SCRCPY_SERVER_PATH=/opt/scrcpy/scrcpy-server \
    ANDROID_SERIAL=redroid:5555

#
# copy configuation files
COPY supervisord.conf /etc/neko/supervisord/android.conf
COPY openbox.xml /etc/neko/openbox.xml
COPY run-scrcpy.sh /usr/local/bin/run-scrcpy.sh
COPY run-app.sh /usr/local/bin/run-app.sh
RUN chmod +x /usr/local/bin/run-scrcpy.sh /usr/local/bin/run-app.sh
