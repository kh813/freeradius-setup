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
  echo " help         : show help"
  echo " setup        : install & setup FreeRADIUS (incl. ldap_google)"
  echo " update-check : compare repo files with deployed files and show diff"
  echo " start        : start FreeRADIUS service"
  echo " stop         : stop FreeRADIUS service"
  echo " restart      : restart FreeRADIUS service"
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
        chown ${USER}:${GROUP} "${dest_file}.original"
        chmod 640 "${dest_file}.original"
        echo "バックアップを作成しました: '${dest_file##*/}.original'"
      fi

      # ファイルを上書き
      cp -p "$source_file" "$dest_file"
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
  GOOGLE_ZIPS=( Google_*.zip )
  if [ ! -e "${GOOGLE_ZIPS[0]}" ]; then
    echo "Error: Google Secure LDAP certificate (Google_*.zip) not found."
    exit 1
  elif [ ${#GOOGLE_ZIPS[@]} -gt 1 ]; then
    echo "Error: 複数の Google_*.zip が見つかりました: ${GOOGLE_ZIPS[*]}"
    echo "1つだけ残してから再実行してください。"
    exit 1
  fi
  unzip -o "${GOOGLE_ZIPS[0]}"
  GOOGLE_CRT=$(ls Google_*.crt 2>/dev/null | head -1)
  GOOGLE_KEY=$(ls Google_*.key 2>/dev/null | head -1)
  mv "$GOOGLE_CRT" /etc/freeradius/3.0/certs/ldap-client.crt
  mv "$GOOGLE_KEY" /etc/freeradius/3.0/certs/ldap-client.key
  chown ${USER}:${GROUP} /etc/freeradius/3.0/certs/ldap-client.*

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

  chown ${USER}:${GROUP} ca.pem ca.key server.pem server.key
  ## Remove comment and comment above if you generate client.pem also
  #chown ${USER}:${GROUP} ca.pem ca.key server.pem server.key client.pem client.key

  echo "==========================================================================="
  echo "Creating TLS session cache directory..."
  mkdir -p /var/log/freeradius/tlscache
  chown freerad:freerad /var/log/freeradius/tlscache
  chmod 700 /var/log/freeradius/tlscache
  echo "Created: /var/log/freeradius/tlscache"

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
  echo "Verifying FreeRADIUS configuration..."
  if freeradius -C; then
    echo "Configuration is valid."
  else
    echo "Error: Configuration check failed. Please review the above errors."
    exit 1
  fi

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

# ==============================================================================
# リポジトリのファイルとデプロイ済みファイルを比較する関数
# ==============================================================================
update_check() {
  echo "==========================================================================="
  echo "FreeRADIUS update-check: リポジトリ vs デプロイ済みファイルの比較"
  echo "==========================================================================="

  local has_changes=false
  local term_cols w
  term_cols=$(tput cols 2>/dev/null || echo 120)
  w=$(( (term_cols - 17) / 2 ))
  [ "$w" -lt 40 ] && w=40

  local dirs=(
    "certs:${FREERADIUS_CONFIG_DIR}/certs"
    "conf:${FREERADIUS_CONFIG_DIR}"
    "mods:${FREERADIUS_CONFIG_DIR}/mods-available"
    "sites:${FREERADIUS_CONFIG_DIR}/sites-available"
  )

  for entry in "${dirs[@]}"; do
    local source_suffix="${entry%%:*}"
    local dest_dir="${entry##*:}"
    local source_dir="${SCRIPT_DIR}/${source_suffix}"

    [ -d "$source_dir" ] || continue

    for source_file in "${source_dir}"/*; do
      [ -f "$source_file" ] || continue
      local filename
      filename=$(basename "$source_file")
      local dest_file="${dest_dir}/${filename}"

      if [ ! -f "$dest_file" ]; then
        echo ""
        echo "  [NEW]  ${source_suffix}/${filename}"
        echo "         ${dest_file} が存在しません（要コピー）"
        has_changes=true
      elif ! diff -q "$source_file" "$dest_file" > /dev/null 2>&1; then
        echo ""
        echo "  [DIFF] ${source_suffix}/${filename}"
        echo "         左: デプロイ済み (${dest_file})"
        echo "         右: リポジトリ   (${source_file})"
        echo "         ( | 変更  < 削除のみ  > 追加のみ )"
        diff -u "$dest_file" "$source_file" | awk -v w="$w" '
            function expand(s,    r, i, c, col, sp, j) {
                r = ""; col = 0
                for (i = 1; i <= length(s); i++) {
                    c = substr(s, i, 1)
                    if (c == "\t") {
                        sp = 8 - (col % 8)
                        for (j = 1; j <= sp; j++) r = r " "
                        col += sp
                    } else {
                        r = r c; col++
                    }
                }
                return r
            }
            function fmt(s,    e) {
                e = expand(s)
                return (length(e) > w) ? substr(e, 1, w - 3) "..." : e
            }
            BEGIN { bn = 0 }
            /^--- / || /^\+\+\+ / { next }
            /^@@/ {
                for (i = 1; i <= bn; i++)
                    printf "  %4d  %-*s <\n", bl[i], w, bc[i]
                bn = 0
                split($2, a, ","); lnum = substr(a[1], 2) + 0
                split($3, a, ","); rnum = substr(a[1], 2) + 0
                printf "\n  %s\n", $0
                next
            }
            /^-/ {
                bn++; bc[bn] = fmt(substr($0, 2)); bl[bn] = lnum++
                next
            }
            /^\+/ {
                r = expand(substr($0, 2))
                if (bn > 0) {
                    printf "  %4d  %-*s | %4d  %s\n", bl[1], w, bc[1], rnum++, r
                    for (i = 2; i <= bn; i++) { bl[i-1] = bl[i]; bc[i-1] = bc[i] }
                    bn--
                } else {
                    printf "  %4s  %-*s > %4d  %s\n", "", w, "", rnum++, r
                }
                next
            }
            /^ / {
                for (i = 1; i <= bn; i++)
                    printf "  %4d  %-*s <\n", bl[i], w, bc[i]
                bn = 0
                printf "  %4d  %-*s   %4d  %s\n", lnum++, w, fmt(substr($0, 2)), rnum++, expand(substr($0, 2))
                next
            }
            END {
                for (i = 1; i <= bn; i++)
                    printf "  %4d  %-*s <\n", bl[i], w, bc[i]
            }
        ' || true
        has_changes=true
      else
        echo "  [OK]   ${source_suffix}/${filename}"
      fi
    done
  done

  echo ""
  echo "--- シンボリックリンク確認"
  local mods_enabled="${FREERADIUS_CONFIG_DIR}/mods-enabled"
  local sites_enabled="${FREERADIUS_CONFIG_DIR}/sites-enabled"
  for link in eap ldap_google cache_auth; do
    if [ ! -L "${mods_enabled}/${link}" ]; then
      echo "  [NEW]  mods-enabled/${link} が存在しません"
      has_changes=true
    else
      echo "  [OK]   mods-enabled/${link}"
    fi
  done
  for link in default google-ldap-auth; do
    if [ ! -L "${sites_enabled}/${link}" ]; then
      echo "  [NEW]  sites-enabled/${link} が存在しません"
      has_changes=true
    else
      echo "  [OK]   sites-enabled/${link}"
    fi
  done

  echo ""
  echo "--- ディレクトリ確認"
  local tlscache_dir="/var/log/freeradius/tlscache"
  if [ ! -d "$tlscache_dir" ]; then
    echo "  [NEW]  ${tlscache_dir} が存在しません"
    echo "         以下のコマンドで作成してください:"
    echo "           mkdir -p ${tlscache_dir}"
    echo "           chown freerad:freerad ${tlscache_dir}"
    echo "           chmod 700 ${tlscache_dir}"
    has_changes=true
  else
    local owner perms
    owner=$(stat -c '%U:%G' "$tlscache_dir" 2>/dev/null)
    perms=$(stat -c '%a' "$tlscache_dir" 2>/dev/null)
    if [ "$owner" != "freerad:freerad" ] || [ "$perms" != "700" ]; then
      echo "  [DIFF] ${tlscache_dir}"
      echo "         owner=${owner} (expected: freerad:freerad), perms=${perms} (expected: 700)"
      has_changes=true
    else
      echo "  [OK]   ${tlscache_dir} (owner=${owner}, perms=${perms})"
    fi
  fi

  echo ""
  echo "==========================================================================="
  if [ "$has_changes" = false ]; then
    echo "差分なし: すべてのファイルはデプロイ済みと一致しています。"
  else
    echo "上記の差分を手動で確認・反映してください。"
    echo "  [NEW]  : ファイルはコピー、ディレクトリは作成、symlink は ln -s で対応してください。"
    echo "  [DIFF] : (+) 行がリポジトリ側の変更です。手動でデプロイ先に適用してください。"
    echo "  注意   : identity / password 等のカスタム値は変更しないよう注意してください。"
  fi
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
  update-check)
    update_check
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
