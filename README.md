# FreeRADIUS Automated Setup for Google Secure LDAP

## 概要

UbuntuまたはDebian環境において、FreeRADIUSのインストールからGoogle Secure LDAP（SLDAP）との連携設定までを自動化するスクリプトです。

このスクリプトは、"conf", "mods", "sites", "certs"の各ディレクトリに格納された設定ファイルを利用し、FreeRADIUSのシステム設定ファイル（/etc/freeradius/3.0/）を直接上書きします。初回の上書き時には、元の設定ファイルのバックアップ（".original"拡張子）が自動的に作成されます。

## 使い方

### 0. サーバーへのファイル転送

git・rsync が使えない環境では、`tar` と `ssh` を組み合わせてローカルのマシンからサーバーへ直接転送します。**以降の手順はすべてサーバー上で実行します。**

**初回（新規デプロイ）**

```bash
# 1. ディレクトリを作成して所有者を変更（sudo が必要、1回だけ実行）
ssh user@192.168.x.x \
  'sudo mkdir -p /opt/freeradius-setup && sudo chown user:user /opt/freeradius-setup'

# 2. ファイルを転送（ローカルの freeradius-setup ディレクトリ内で実行）
tar czf - --exclude='./.git' . | ssh user@192.168.x.x \
  'cd /opt/freeradius-setup && tar xzf -'
```

> **macOS の場合:** xattr の警告が出る場合は `--no-mac-metadata` を追加してください。
> ```bash
> tar czf - --no-mac-metadata --exclude='./.git' . | ssh user@192.168.x.x \
>   'cd /opt/freeradius-setup && tar xzf -'
> ```
> 警告は転送の成否には影響しません。

**2回目以降（リポジトリ更新後）**

```bash
tar czf - --exclude='./.git' . | ssh user@192.168.x.x \
  'cd /opt/freeradius-setup && tar xzf -'
```

転送後、SSH でサーバーにログインして作業ディレクトリに移動します。

```bash
ssh user@192.168.x.x
cd /opt/freeradius-setup
```

---

### 1. セットアップ（初回のみ）

サーバー上で以下の手順を実行します。

1.  **実行権限の確認**

    転送直後はスクリプトに実行権限がない場合があります。
    ```bash
    chmod +x freeradius-automator.sh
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

4.  **セットアップの実行**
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

## 既存環境への更新手順

リポジトリの設定を変更した場合、稼働中のサーバーへは以下の手順で反映します。`setup` コマンドは新規インストール用（全ファイルを上書き）のため、既存環境への部分適用には使用しないでください。

### 1. 更新ファイルの転送

ローカルで変更を加えた後、サーバーへ転送します。

```bash
# ローカルの freeradius-setup ディレクトリ内で実行
tar czf - --exclude='./.git' . | ssh user@192.168.x.x \
  'cd /opt/freeradius-setup && tar xzf -'
```

転送後、SSH でサーバーにログインします。

```bash
ssh user@192.168.x.x
cd /opt/freeradius-setup
```

### 2. 差分の確認

```bash
sudo ./freeradius-automator.sh update-check
```

各ファイルの状態が以下の記号で表示されます。

| 記号 | 意味 |
| :--- | :--- |
| `[OK]` | デプロイ済みと一致。対応不要。 |
| `[DIFF]` | 差分あり。左列がデプロイ済み、右列がリポジトリの内容。 |
| `[NEW]` | デプロイ先に存在しない。新規作成が必要。 |

`[DIFF]` の差分はサイドバイサイド形式で、変更前後の行が実際のファイル行番号付きで並んで表示されます。変更箇所の前後3行がコンテキストとして表示されます。表示幅はターミナル幅に自動調整されます（取得できない場合は幅120にフォールバック）。

| セパレータ | 意味 |
| :--- | :--- |
| `\|` | 変更行（左右で内容が異なる） |
| `<` | 削除のみ（デプロイ済みにあり、リポジトリにない） |
| `>` | 追加のみ（リポジトリにあり、デプロイ済みにない） |
| （なし） | コンテキスト行（変更なし） |

### 3. 差分の反映

#### `[DIFF]` のファイル

`|` または `>` の右列に表示された内容がリポジトリ側の変更です。行番号を参考に、デプロイ先のファイルを直接編集して内容を反映します。

> **Note**
> `mods/ldap_google` や `conf/clients.conf` には `identity`・`password`・`secret` などの本番固有の値が含まれます。`update-check` の diff に表示されても、これらのカスタム値は変更しないよう注意してください。

#### `[NEW]` のファイル

```bash
# 例: mods/cache_auth が新規の場合
sudo cp /path/to/repo/mods/cache_auth /etc/freeradius/3.0/mods-available/cache_auth
```

#### `[NEW]` のシンボリックリンク

```bash
# 例: mods-enabled/cache_auth が存在しない場合
cd /etc/freeradius/3.0/mods-enabled
sudo -u freerad ln -s ../mods-available/cache_auth .
```

#### `[NEW]` のディレクトリ

`update-check` の出力に作成コマンドが表示されます。そのままコピーして実行してください。

### 4. FreeRADIUS の再起動

```bash
sudo ./freeradius-automator.sh restart
```

### `certs/` の更新について

`certs/` ディレクトリには `.cnf`（証明書生成テンプレート）のみ含まれます。`[DIFF]` が表示された場合はテンプレートファイルをコピーするだけで構いません。実際の証明書（`ca.pem`・`server.pem`）はデプロイ先のものがそのまま使われ続けるため、**証明書の再生成は現行証明書の有効期限到来時に行えば十分です**。

---

## スクリプトのコマンド一覧

`freeradius-automator.sh`には、セットアップ以外にも以下のコマンドがあります。

| コマンド | 説明 |
| :--- | :--- |
| `sudo ./freeradius-automator.sh setup` | FreeRADIUSのインストールと初期設定を実行します。 |
| `sudo ./freeradius-automator.sh update-check` | リポジトリの設定ファイルとデプロイ済みファイルの差分を確認します。既存環境への変更反映時に使用します。 |
| `sudo ./freeradius-automator.sh start` | FreeRADIUSサービスを開始します。 |
| `sudo ./freeradius-automator.sh stop` | FreeRADIUSサービスを停止します。 |
| `sudo ./freeradius-automator.sh restart` | FreeRADIUSサービスを再起動します。 |
| `sudo ./freeradius-automator.sh help` | ヘルプメッセージを表示します。 |

---

## 設定のカスタマイズ内容

デフォルトの FreeRADIUS 設定から変更されている主な項目を説明します。

### 認証キャッシュ (`mods/cache_auth`)

Google Secure LDAP への繰り返しのバインドを避けるため、認証結果をメモリにキャッシュします。

| キャッシュ | 用途 | TTL | max_entries |
| :--- | :--- | :--- | :--- |
| `cache_auth_accept` | 認証成功のキャッシュ | 2分 | 10000 |
| `cache_auth_reject` | 認証失敗のキャッシュ | 2分 | 10000 |
| `cache_ldap_user_dn` | LDAP ユーザー DN のキャッシュ | 1時間 | 10000 |

`max_entries` はデフォルトの `0`（無制限）からエントリ数を 10000 に制限しています。無制限のままでは長時間稼働でメモリを使い続ける恐れがあります。

キーには `ユーザー名 + SHA1(パスワード)` を使用しています。パスワードが変わった場合はキャッシュミスとなり LDAP への再問い合わせが発生するため、誤ったパスワードによるロックアウトを防ぎます。TTL を 2 分に設定しているのは、アカウントを無効化した際の最大反映遅延を抑えるためです。

> **Note**
> iPhoneなどの一部端末はランダムMACアドレスを使用するため、MACアドレスをキャッシュキーに含めると同一ユーザーでキャッシュミスが多発します。このリポジトリでは MAC アドレスをキーに使用しない設計としています。

### EAP TLS セッションキャッシュ (`mods/eap`)

Wi-Fi ローミング時に AP 間を移動するたびに発生する TLS ハンドシェイクをスキップし、再認証を高速化します。セッション情報は `/var/log/freeradius/tlscache` に保存されます（サーバー再起動後も引き継ぎ可能）。

> **Note**
> `setup` コマンドは `/var/log/freeradius/tlscache` ディレクトリを自動作成します。既存環境に反映する場合は `update-check` で確認後、手動で作成してください。
> ```bash
> sudo mkdir -p /var/log/freeradius/tlscache
> sudo chown freerad:freerad /var/log/freeradius/tlscache
> sudo chmod 700 /var/log/freeradius/tlscache
> ```

### TLS 暗号スイート (`mods/eap`)

`cipher_list` をデフォルトの `"DEFAULT"` から以下に変更し、脆弱な暗号スイートを除外しています。

```
cipher_list = "HIGH:!aNULL:!eNULL:!EXPORT:!DES:!3DES:!RC4:!MD5"
```

### localhost クライアントの無効化 (`conf/clients.conf`)

デフォルトで有効になっている `client localhost` および `client localhost_ipv6`（`secret = testing123`）をコメントアウトしています。本番環境ではこれらのクライアントは不要です。実際に使用する RADIUS クライアント（AP など）は同ファイルに追加してください。

### CA 証明書の CRL 配布ポイント削除 (`certs/ca.cnf`)

デフォルトに含まれていた `crlDistributionPoints`（例示 URL）をコメントアウトしています。CRL 配布を行わない環境でこの設定を残すと、厳格なクライアントが無効な URL へのアクセスを試みる場合があります。
