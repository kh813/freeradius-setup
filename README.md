# FreeRADIUS Automated Setup for Google Secure LDAP

## 概要

UbuntuまたはDebian環境において、FreeRADIUSのインストールからGoogle Secure LDAP（SLDAP）との連携設定までを自動化するスクリプトです。

このスクリプトは、"conf", "mods", "sites", "certs"の各ディレクトリに格納された設定ファイルを利用し、FreeRADIUSのシステム設定ファイル（/etc/freeradius/3.0/）を直接上書きします。初回の上書き時には、元の設定ファイルのバックアップ（".original"拡張子）が自動的に作成されます。

## 使い方

### 1. セットアップ

サーバー上で以下の手順を実行します。

1.  **リポジトリの展開**

    "freeradius-setup.zip" をサーバーに転送し、展開します。
    ```bash
    sudo apt update
    sudo apt install -y unzip
    unzip freeradius-setup.zip
    cd freeradius-setup
    ```

2.  **証明書の配置**

    Google Secure LDAPからダウンロードした証明書ファイル"Google_*.zip"）を、展開した"freeradius-setup"ディレクトリ内に配置します。
    > **Note**
    > ".zip"ファイルはスクリプトによって自動的に展開され、必要な証明書が適切な場所に配置されます。
    >
    > 配置後のディレクトリ構造の例:
    > ```
    > freeradius-setup/
    > ├── Google_*.zip
    > ├── freeradius-automator.sh
    > ├── certs/
    > │   ├── ca.cnf
    > │   ├── client.cnf
    > │   └── server.cnf
    > └── ... (その他のファイルやフォルダ)
    > ```

3.  **設定のカスタマイズ**

    "setup"コマンドを実行する前に、ご利用の環境に合わせて設定ファイルを直接編集します。最低限、以下の2つのファイルを更新する必要があります。

    > **Note**
    > 以下のファイルは、ご利用の環境に合わせて内容を更新する必要があります。
    >
    > ```
    > freeradius-setup/
    > ├── conf/
    > │   └── clients.conf  # RADIUSクライアントのIPアドレスとsecret
    > ├── mods/
    > │   └── ldap_google   # Google Secure LDAPの認証情報とドメイン
    > └── certs/
    >     ├── ca.cnf          # 会社名、ドメイン、Emailなどの情報
    >     ├── client.cnf     # 会社名、ドメイン、Emailなどの情報
    >     └── server.cnf    # 会社名、ドメイン、Emailなどの情報
    > ```

    -   **conf/clients.conf**: Wi-Fiアクセスポイントなど、RADIUSクライアントのIPアドレスと"secret"（パスワード）を設定します。
    -   **mods/ldap_google**: Google Secure LDAPの認証情報（"identity"と"password"）およびご自身のドメイン（"base_dn"）を設定します。

4.  **実行権限の付与**
    ```bash
    chmod +x freeradius-automator.sh
    ```

5.  **セットアップの実行**
    ```bash
    sudo ./freeradius-automator.sh setup
    ```
    スクリプトを実行すると、`conf`, `mods`, `sites`, `certs`ディレクトリ内のファイルが、`/etc/freeradius/3.0/`以下の適切な場所にコピー（上書き）されます。

---

## 設定ファイルの管理方法

本スクリプトは、リポジトリ内の設定ファイルを「正」として扱います。FreeRADIUSの設定を変更したい場合は、"/etc/freeradius/3.0/"内のファイルを直接編集するのではなく、このリポジトリ内の対応するファイルを編集し、再度`setup`コマンドを実行してください。

-   **`conf/`**: `radiusd.conf`, `clients.conf` などのコア設定ファイル
-   **`mods/`**: `eap`, `ldap_google` などのモジュール設定ファイル
-   **`sites/`**: `default`, `google-ldap-auth` などのサイト設定ファイル
-   **`certs/`**: `ca.cnf`, `server.cnf`, `client.cnf` などの証明書設定ファイル

`setup`コマンドは、これらのディレクトリ内のすべてのファイルを、FreeRADIUSの設定ディレクトリにコピーします。コピー先のファイルがすでに存在し、かつ`.original`バックアップが存在しない場合は、初回のみバックアップが作成されます。

---

## スクリプトのコマンド一覧

`freeradius-automator.sh`には、セットアップ以外にも以下のコマンドがあります。

| コマンド | 説明 |
| :--- | :--- |
| `sudo ./freeradius-automator.sh setup` | FreeRADIUSのインストールと初期設定を実行します。 |
| `sudo ./freeradius-automator.sh start` | FreeRADIUSサービスを開始します。 |
| `sudo ./freeradius-automator.sh stop` | FreeRADIUSサービスを停止します。 |
| `sudo ./freeradius-automator.sh restart` | FreeRADIUSサービスを再起動します。 |
| `sudo ./freeradius-automator.sh help` | ヘルプメッセージを表示します。 |
