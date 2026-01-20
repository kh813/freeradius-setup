#!/bin/bash
set -e

# ==============================================================================
# FreeRADIUS automator script
# ==============================================================================

if [ "$(whoami)" != "root" ]; then
  echo "このスクリプトはrootユーザーまたはsudoで実行してください。"
  echo "例: sudo ./freeradius.sh setup"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FREERADIUS_CONFIG_DIR="/etc/freeradius/3.0"

if [ -f /etc/os-release ]; then
  . /etc/os-release
  OS=$ID
else
  echo "このスクリプトはUbuntuとDebian向けです。"
  echo "OS情報を検出できないため、スクリプトを終了します。"
  exit 1
fi

if [ "$OS" == "debian" ] || [ "$OS" == "ubuntu" ]; then
  echo "現在のOSは ${OS} です。スクリプトを続行します。"
  USER="freerad"
  GROUP="freerad"
else
  echo "このスクリプトはDebianまたはUbuntuでのみ実行可能です。現在のOSは ${OS} です��"
  exit 1
fi


# ==============================================================================
# ヘルプメッセージを表示する関数
# ==============================================================================
help() {
  echo "FreeRADIUS automator script"
  echo ""
  echo "Options"
  echo " help     : show help"
  echo " setup    : install & setup FreeRADIUS (incl. ldap_google)"
  echo " start    : start FreeRADIUS service"
  echo " stop     : stop FreeRADIUS service"
  echo " restart  : restart FreeRADIUS service"
  echo ""
}

# ==============================================================================
# 特定ディレクトリの設定ファイルを再帰的に上書きする関数
# $1: source_dir_suffix (e.g., "mods")
# $2: dest_dir (e.g., "/etc/freeradius/3.0/mods-available")
# ==============================================================================
update_directory_configs() {
  local source_dir_suffix="$1"
  local dest_dir="$2"
  local source_dir="${SCRIPT_DIR}/${source_dir_suffix}"

  if [ ! -d "$source_dir" ]; then
    echo "警告: ソースディレクトリ '${source_dir}' が見つかりません。スキップします。"
    return
  fi

  if [ ! -d "$dest_dir" ]; then
    echo "エラー: 宛先ディレクトリ '${dest_dir}' が見つかりません。FreeRADIUSのインストールが不完全な可能性があります。"
    exit 1
  fi

  for source_file in "${source_dir}"/*; do
    if [ -f "$source_file" ]; then
      local filename
      filename=$(basename "$source_file")
      local dest_file="${dest_dir}/${filename}"

      # バックアップを作成
      if [ -f "$dest_file" ] && [ ! -f "${dest_file}.original" ]; then
        cp -p "$dest_file" "${dest_file}.original"
        echo "バックアップを作成しました: '${dest_file##*/}.original'"
      fi

      # ファイルを上書き
      cat "$source_file" > "$dest_file"
      echo "'${dest_file}' を '${source_file}' の内容で更新しました。"
    fi
  done
}


# ==============================================================================
# FreeRADIUSのセットアップを行う関数
# ==============================================================================
setup() {
  echo "==========================================================================="
  echo "FreeRADIUS setup script"
  echo "==========================================================================="

  echo "Checking for required packages..."
  PACKAGES_TO_INSTALL=""
  if ! command -v unzip >/dev/null 2>&1; then
    PACKAGES_TO_INSTALL="${PACKAGES_TO_INSTALL} unzip"
  fi
  if ! dpkg -s freeradius >/dev/null 2>&1; then
    PACKAGES_TO_INSTALL="${PACKAGES_TO_INSTALL} freeradius"
  fi
  if ! dpkg -s freeradius-ldap >/dev/null 2>&1; then
    PACKAGES_TO_INSTALL="${PACKAGES_TO_INSTALL} freeradius-ldap"
  fi

  if [ -n "$PACKAGES_TO_INSTALL" ]; then
    # Update packages before Installing
    apt update
    echo "Installing missing packages:${PACKAGES_TO_INSTALL}"
    apt install -y $PACKAGES_TO_INSTALL
  else
    echo "All required packages are already installed."
  fi

  echo "Verifying FreeRADIUS user and group..."
  if ! id -u "$USER" &>/dev/null; then
    echo " User '$USER' does not exist."
    exit 1
  fi
  if ! getent group "$GROUP" &>/dev/null; then
    echo " Group '$GROUP' does not exist."
    exit 1
  fi

  echo "==========================================================================="
  echo "Processing Google Secure LDAP certificate..."
  if [ -e Google_*.zip ]; then
    unzip -o Google_*.zip
    mv Google_*.crt /etc/freeradius/3.0/certs/ldap-client.crt
    mv Google_*.key /etc/freeradius/3.0/certs/ldap-client.key
    chown ${USER}:${GROUP} /etc/freeradius/3.0/certs/ldap-client.*
  else
    echo "Error: Google Secure LDAP certificate (Google_*.zip) not found."
    exit 1
  fi

  echo "==========================================================================="
  echo "Updating configuration files..."
  
  update_directory_configs "certs" "${FREERADIUS_CONFIG_DIR}/certs"
  update_directory_configs "conf"  "${FREERADIUS_CONFIG_DIR}"
  update_directory_configs "mods"  "${FREERADIUS_CONFIG_DIR}/mods-available"
  update_directory_configs "sites" "${FREERADIUS_CONFIG_DIR}/sites-available"

  echo "==========================================================================="
  echo "Generating certificates..."
  cd /etc/freeradius/3.0/certs/

  if make ca.pem > output-ca.log 2>&1; then
    echo "make ca.pem -> successful"
  else
    echo "make ca.pem -> fail"
    cat output-ca.log
    rm -f output-ca.log
    exit 1
  fi
  rm -f output-ca.log

  if make server.pem > output-server.log 2>&1; then
    echo "make server.pem -> successful"
  else
    echo "make server.pem -> fail"
    cat output-server.log
    rm -f output-server.log
    exit 1
  fi
  rm -f output-server.log

  ## Remove comment if you generate client.pem also
  #if make client.pem > output-client.log 2>&1; then
  #  echo "make client.pem -> successful"
  #else
  #  echo "make client.pem -> fail"
  #  cat output-client.log
  #  rm -f output-client.log
  #  exit 1
  #fi
  #rm -f output-client.log

  chown ${USER}:${GROUP} ca.pem server.pem
  ## Remove comment and comment above if you generate client.pem also
  #chown ${USER}:${GROUP} ca.pem server.pem client.pem

  echo "==========================================================================="
  echo "Creating symbolic links..."
  MODS_ENABLED_DIR="/etc/freeradius/3.0/mods-enabled"
  SITES_ENABLED_DIR="/etc/freeradius/3.0/sites-enabled"

  (
    cd "${MODS_ENABLED_DIR}"
    if [ ! -L "eap" ]; then
      sudo -u freerad ln -s ../mods-available/eap .
    fi
    if [ ! -L "ldap_google" ]; then
      sudo -u freerad ln -s ../mods-available/ldap_google .
    fi
    if [ ! -L "cache_auth" ]; then
      sudo -u freerad ln -s ../mods-available/cache_auth .
    fi
  )

  (
    cd "${SITES_ENABLED_DIR}"
    if [ ! -L "default" ]; then
      sudo -u freerad ln -s ../sites-available/default .
    fi
    if [ ! -L "google-ldap-auth" ]; then
      sudo -u freerad ln -s ../sites-available/google-ldap-auth .
    fi
  )

  echo "==========================================================================="
  echo "Verifying enabled modules and sites..."
  echo ""
  echo "mods-enabled"
  ls -lsh "${MODS_ENABLED_DIR}"
  echo ""
  echo "sites-enabled"
  ls -lsh "${SITES_ENABLED_DIR}"

  echo "==========================================================================="
  echo "FreeRADIUS setup is almost done, but not yet perfect"
  echo ""
  echo "ACTION REQUIRED:"
  echo "Please verify and manually update the following files : "
  echo "1. /etc/freeradius/3.0/clients.conf"
  echo "   - Update network settings, RADIUS password (secret), etc."
  echo "2. /etc/freeradius/3.0/mods-available/ldap_google"
  echo "   - Update Google Secure LDAP credentials (username/password)"
  echo "==========================================================================="
}

# (start, stop, restart関数は元のまま)
start() {
  echo "Starting FreeRADIUS service..."
  systemctl start freeradius
  systemctl status freeradius
}

stop() {
  echo "Stopping FreeRADIUS service..."
  systemctl stop freeradius
  systemctl status freeradius
}

restart() {
  echo "Restarting FreeRADIUS service..."
  systemctl restart freeradius
  systemctl status freeradius
}

if [ $# -eq 0 ]; then
  help
  exit 1
fi

case "$1" in
  help)
    help
    ;;
  setup)
    setup
    ;;
  start)
    start
    ;;
  stop)
    stop
    ;;
  restart)
    restart
    ;;
  *)
    echo "エラー: 不明なオプション '$1'"
    help
    exit 1
    ;;
esac
