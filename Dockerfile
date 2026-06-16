FROM ubuntu:22.04

ARG WECHAT_INSTALLER_URL=https://work.weixin.qq.com/wework_admin/commdownload?platform=win&from=wwindex
ARG DEBIAN_FRONTEND=noninteractive

# Create user/group (matching zixia/wine convention)
RUN groupadd -g 1000 group \
    && useradd -m -u 1000 -g group -G audio,video -s /bin/bash user

# Install Wine 9 + dependencies
RUN dpkg --add-architecture i386 \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
       software-properties-common \
       wget \
       ca-certificates \
       gnupg2 \
    && mkdir -pm755 /etc/apt/keyrings \
    && wget -O /etc/apt/keyrings/winehq-archive.key https://dl.winehq.org/wine-builds/winehq.key \
    && wget -NP /etc/apt/sources.list.d/ https://dl.winehq.org/wine-builds/ubuntu/dists/jammy/winehq-jammy.sources \
    && apt-get update \
    && apt-get install -y --install-recommends winehq-stable \
    && apt-get install -y --no-install-recommends \
       p7zip-full \
       locales \
       procps \
       gosu \
       cabextract \
       fonts-wqy-microhei \
       fonts-wqy-zenhei \
       xfonts-wqy \
       dbus-x11 \
       fcitx-libs \
       fcitx-frontend-all \
       libdbus-1-3 \
    && localedef -i zh_CN -c -f UTF-8 zh_CN.UTF-8 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

ENV LANG=zh_CN.UTF-8 \
    LC_ALL=zh_CN.UTF-8 \
    WINEDEBUG=-all \
    WINEPREFIX=/home/user/.wine

# Initialize Wine prefix + install winetricks essentials
RUN wget -O /usr/local/bin/winetricks https://raw.githubusercontent.com/Winetricks/winetricks/master/src/winetricks \
    && chmod +x /usr/local/bin/winetricks \
    && gosu user bash -c '\
       export WINEDEBUG=-all WINEPREFIX=/home/user/.wine; \
       wineboot --init; \
       wineserver --wait' \
    && gosu user bash -c '\
       export WINEDEBUG=-all WINEPREFIX=/home/user/.wine; \
       winetricks -q msls31 ole32 riched20 riched30 win10; \
       wineserver --wait'

# Download and extract WeCom via 7z (NSIS installer)
RUN set -eux; \
    wget -O /tmp/WXWork_Installer.exe "${WECHAT_INSTALLER_URL}"; \
    mkdir -p "/home/user/.wine/drive_c/Program Files/WXWork"; \
    cd "/home/user/.wine/drive_c/Program Files/WXWork"; \
    7z x -y /tmp/WXWork_Installer.exe || true; \
    if [ -d '$PROGRAMFILES/WXWork' ]; then \
      cp -a '$PROGRAMFILES/WXWork'/* . 2>/dev/null || true; \
    fi; \
    rm -rf '$PLUGINSDIR' '$R0' '$TEMP' '$_OUTDIR' '$APPDATA' '$PROGRAMFILES' 2>/dev/null || true; \
    rm -f /tmp/WXWork_Installer.exe; \
    chown -R user:group /home/user/.wine

# Register WeCom + Chinese fonts (both file copies and registry replacements)
RUN gosu user bash -c '\
    export WINEPREFIX=/home/user/.wine WINEDEBUG=-all; \
    FONTDIR="$WINEPREFIX/drive_c/windows/Fonts"; \
    # Copy Chinese font as Windows-expected filenames
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/msyh.ttc"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/msyhbd.ttc"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/simsun.ttc"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/simhei.ttf"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/simkai.ttf"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/simfang.ttf"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/segoeui.ttf"; \
    cp /usr/share/fonts/truetype/wqy/wqy-microhei.ttc "$FONTDIR/malgun.ttf"; \
    # WeCom registry
    wine reg ADD "HKLM\\Software\\Tencent\\WXWork" /v InstallDir /t REG_SZ /d "C:\\Program Files\\WXWork" /f 2>/dev/null || true; \
    wine reg ADD "HKLM\\Software\\Tencent\\WXWork" /v InstPath /t REG_SZ /d "C:\\Program Files\\WXWork" /f 2>/dev/null || true; \
    # Font registry: file registrations
    wine reg ADD "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" \
      /v "Microsoft YaHei (TrueType)" /t REG_SZ /d "msyh.ttc" /f 2>/dev/null || true; \
    wine reg ADD "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" \
      /v "SimSun & NSimSun (TrueType)" /t REG_SZ /d "simsun.ttc" /f 2>/dev/null || true; \
    wine reg ADD "HKLM\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" \
      /v "SimHei (TrueType)" /t REG_SZ /d "simhei.ttf" /f 2>/dev/null || true; \
    # Font registry: name replacements
    for font in "SimSun" "NSimSun" "SimHei" "FangSong" "KaiTi" \
                "Microsoft YaHei" "Microsoft YaHei UI" \
                "MS Gothic" "MS PGothic" "MS UI Gothic" \
                "PMingLiU" "MingLiU"; do \
      wine reg ADD "HKCU\\Software\\Wine\\Fonts\\Replacements" /v "$font" /t REG_SZ /d "WenQuanYi Micro Hei" /f 2>/dev/null || true; \
    done; \
    wineserver --wait 2>/dev/null || true'

# Snapshot built Wine prefix for first-run initialization
RUN cp -a /home/user/.wine /opt/wine-prefix

COPY wecom-entrypoint.sh /usr/local/bin/wecom-entrypoint
RUN chmod +x /usr/local/bin/wecom-entrypoint

# Ensure directories exist
RUN mkdir -p "/home/user/WXWork" \
    && chown -R user:group "/home/user/WXWork" "/home/user/.wine"

ENTRYPOINT ["/usr/local/bin/wecom-entrypoint"]
CMD []
