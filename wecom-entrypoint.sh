#!/usr/bin/env bash
set -euo pipefail

export WINEDEBUG=${WINEDEBUG:--all}

WECOM_USER=user
WECOM_GROUP=group
WINEPREFIX="/home/${WECOM_USER}/.wine"

find_wecom_exe() {
  local candidates=(
    "$WINEPREFIX/drive_c/Program Files/WXWork/WXWork.exe"
    "$WINEPREFIX/drive_c/Program Files (x86)/WXWork/WXWork.exe"
    "$WINEPREFIX/drive_c/Program Files/Tencent/WeCom/WXWork.exe"
    "$WINEPREFIX/drive_c/Program Files (x86)/Tencent/WeCom/WXWork.exe"
  )
  for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  # Fallback: search entire wine C: drive
  find "$WINEPREFIX/drive_c" -type f -iname 'WXWork.exe' 2>/dev/null | head -n 1
}

setup_font_dpi() {
  local dpi="${WINE_DPI:-120}"
  wine reg DELETE 'HKEY_CURRENT_USER\Control Panel\Desktop' /v LogPixels /f > /dev/null 2>&1 || true
  wine reg DELETE 'HKEY_CURRENT_USER\Software\Wine\Fonts' /v LogPixels /f > /dev/null 2>&1 || true
  wine reg ADD \
    'HKEY_LOCAL_MACHINE\System\CurrentControlSet\Hardware Profiles\Current\Software\Fonts' \
    /v LogPixels /t REG_DWORD /d "$dpi" /f > /dev/null 2>&1 || true
}

init_wine_prefix() {
  # If the mounted Wine prefix is empty (first run), copy from image snapshot
  if [[ ! -f "$WINEPREFIX/system.reg" ]]; then
    echo "First run: initializing Wine prefix from image..."
    cp -a /opt/wine-prefix/. "$WINEPREFIX/"
    chown -R "$WECOM_USER:$WECOM_GROUP" "$WINEPREFIX"
    echo "Wine prefix initialized."
  fi
}

setup_user_group() {
  if [[ -n "${AUDIO_GID:-}" ]]; then
    groupmod -o -g "$AUDIO_GID" audio 2>/dev/null || true
  fi
  if [[ -n "${VIDEO_GID:-}" ]]; then
    groupmod -o -g "$VIDEO_GID" video 2>/dev/null || true
  fi
  if [[ "${GID:-}" != "$(id -g $WECOM_USER)" ]]; then
    groupmod -o -g "${GID:-1000}" "$WECOM_GROUP" 2>/dev/null || true
  fi
  if [[ "${UID:-}" != "$(id -u $WECOM_USER)" ]]; then
    usermod -o -u "${UID:-1000}" "$WECOM_USER" 2>/dev/null || true
  fi

  chown "$WECOM_USER:$WECOM_GROUP" \
    "/home/$WECOM_USER/WXWork" \
    "$WINEPREFIX/drive_c/users/$WECOM_USER/Application Data" \
    2>/dev/null || true
}

setup_hostname() {
  if [[ -w /etc/hostname ]]; then
    echo "DoWork" > /etc/hostname
    hostname DoWork 2>/dev/null || true
  fi
}

wait_for_wecom() {
  local app_exe="$1"
  while true; do
    # Wait for WXWork.exe to exit
    if ! pgrep -f 'WXWork\.exe' > /dev/null 2>&1; then
      # Check if an updater is running
      if pgrep -f 'WXWorkUpdate\|wework_update' > /dev/null 2>&1; then
        echo "WeCom is updating, waiting..."
        sleep 5
        # Restart after update
        echo "Restarting WeCom after update..."
        wine "$app_exe" &
      else
        break
      fi
    fi
    sleep 3
  done
}

start_wecom() {
  setup_font_dpi

  app_exe="$(find_wecom_exe || true)"

  if [[ -z "${app_exe:-}" ]]; then
    echo "ERROR: WXWork.exe not found in Wine prefix." >&2
    echo "The image may not have been built correctly." >&2
    exit 1
  fi

  echo "Starting WeCom: $app_exe"
  if [[ -n "${WECOM_DESKTOP:-}" ]]; then
    echo "Using virtual desktop: $WECOM_DESKTOP"
    wine explorer /desktop=DoWork,"$WECOM_DESKTOP" "$app_exe" &
  else
    wine "$app_exe" &
  fi

  wait_for_wecom "$app_exe"
}

# Main
if [[ "$(id -u)" -ne 0 ]]; then
  start_wecom
else
  setup_user_group
  setup_hostname
  init_wine_prefix
  exec gosu "$WECOM_USER" "$0" "$@"
fi
