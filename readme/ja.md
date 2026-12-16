# DevSpace

**ChatGPT、Claude、その他のAIアプリに、ご自身のパソコン上のプロジェクトで作業させましょう。**

DevSpaceはWindows向け（ウィンドウ付き）と、Linux・macOS向け（コンソールプログラム、実験的）の小さなローカルMCPサーバーです。AIアプリは公開トンネルを経由してこれに接続し、ローカルフォルダー内のコードを読み取り、検索、編集、実行できるようになります。ファイルはお使いのパソコンに残り、追加のサービスにアップロードされるものはありません。DevSpaceはトンネルを開き、AIアプリのリクエストに応答するだけです。

![DevSpaceのウィンドウ（実行中）](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [その他の言語](../README.md)

## 目次

- [クイックスタート](#クイックスタート)
- [Linux と macOS（実験的）](#linux-と-macos実験的)
- [DevSpace 2.x からのアップグレード](#devspace-2x-からのアップグレード)
- [ウィンドウ](#ウィンドウ)
- [設定](#設定)
- [トンネルとその順序](#トンネルとその順序)
- [ChatGPT、Claude、Geminiへの接続](#chatgptclaudegeminiへの接続)
- [AIにできること](#aiにできること)
- [セキュリティ](#セキュリティ)
- [アップデート](#アップデート)
- [トラブルシューティング](#トラブルシューティング)
- [ソースからのビルド](#ソースからのビルド)

## クイックスタート

1. [Releases](https://github.com/snakex21/devspace-go/releases)から`devspace-gui.exe`をダウンロードし、専用のフォルダー（例: `C:\DevSpace`）に入れます。`devspace.exe`は同じサーバーをウィンドウなしで動かすもので、コンソール用です。
2. 固定の公開アドレスを得るには、[ngrok](https://ngrok.com)で無料アカウントを作成します。`ngrok.exe`をDevSpaceの隣の`tools`フォルダーに入れ、`ngrok config add-authtoken <your token>`を一度実行し、ngrokのダッシュボードから無料の固定ドメイン（例: `name.ngrok-free.app`）をコピーします。
3. `devspace-gui.exe`をダブルクリックします。初回起動時に、隣にコメント付きの`devspace.toml`を書き出し、サーバーとトンネルを起動します。
4. **設定**でプロジェクトのフォルダーを追加し、ngrokドメインを貼り付けてから、**保存**と**再起動**をクリックします。
5. "MCP サーバーのアドレス"の横にある**コピー**をクリックし、そのアドレスをAIアプリに追加します（[接続](#chatgptclaudegeminiへの接続)を参照）。

インストーラーもコマンドラインも必要ありません。すべての設定はウィンドウと`devspace.toml`にあり、両者は同期されています。

## Linux と macOS（実験的）

3.1 以降、どのリリースにもコンソール用パッケージがあります: `devspace-linux-x64.tar.gz`、`devspace-linux-arm64.tar.gz`、`devspace-macos-arm64.tar.gz`（Apple シリコン）、`devspace-macos-x64.tar.gz`（Intel）。これは`devspace.exe`と同じツールとトンネルを備えた同じサーバーで、ウィンドウはありません。設定は`devspace.toml`にあります。これらのパッケージはGitHub上で自動的にビルドとテストされていますが、実機での利用はまだ少ないため、問題があればご報告ください。

1. お使いのシステム用のパッケージと`SHA256SUMS`を[Releases](https://github.com/snakex21/devspace-go/releases)からダウンロードし、検証（`sha256sum -c SHA256SUMS --ignore-missing`、macOSでは`shasum -a 256 -c SHA256SUMS --ignore-missing`）してから展開します: `tar -xzf devspace-linux-x64.tar.gz`。
2. `cd devspace-linux-x64` を実行し、展開ツールで実行権限が失われた場合は`chmod +x devspace`を実行します。macOSではプログラムはAppleによる公証を受けていません。macOSが開くのを拒否する場合は、`xattr -d com.apple.quarantine devspace`を実行してください（サムを確認したファイルに対してのみ）。
3. `./devspace`を実行します。初回起動時に、Linuxでは`~/.config/devspace/`（設定されている場合は`$XDG_CONFIG_HOME/devspace`）、macOSでは`~/Library/Application Support/DevSpace/`に、コメント付きの`devspace.toml`を書き出します。状態は隣の`.devspace-state`に保存され、サーバーとトンネルが起動します。持ち運び可能な構成にするには、`devspace.toml`をプログラムの隣に置きます。そのフォルダーが使われます。`--config FILE`で別のファイルを指定できます。
4. トンネル用のプログラム: `ngrok`または`cloudflared`をインストールして`PATH`に通すか、プログラムまたは`devspace.toml`の隣にある`tools`フォルダーに入れます。pinggyは`ssh`（OpenSSH）を使います。
5. `devspace.toml`を編集します（プロジェクトフォルダーは`[workspaces]`の下、ngrokドメインは`[tunnel.ngrok]`の下）。その後Ctrl+CでDevSpaceを停止し、再び起動します。コンソールの枠内に表示されるMCPサーバーのアドレスをAIアプリにコピーします（[接続](#chatgptclaudegeminiへの接続)を参照）。

Windowsとの違い:

- `bash`ツールは、ログインシェルの`bash -l`を実行します（bashがない場合は`sh`）。`shell = 'powershell'`の場合はPowerShell 7（`pwsh`）を使います。
- 「コンピューター全体」のアクセスでは、キーチェーンとキーリング（`~/Library/Keychains`、`~/.local/share/keyrings`）、ブラウザーのプロファイル、DevSpace自身の設定フォルダーも遮断されます。`devspace.toml`と状態ファイルは、あなたのみが読み取れます。
- コマンドが停止されると、そのコマンドが開始したものはすべて一緒に停止されます。ただし、意図的にそのセッションから離れるプログラム（デーモン、`setsid`）は除きます。
- 自動アップデートはありません。新しいパッケージをダウンロードして、プログラムを入れ替えてください。
- システムと一緒に起動する機能は組み込まれていません。必要な場合は、Linuxではsystemdユーザーサービス（`~/.config/systemd/user/devspace.service`に`ExecStart=/path/to/devspace`と`Restart=on-failure`を記述し、その後`systemctl --user enable --now devspace`）を、macOSでは`KeepAlive`付きのLaunchAgentを使ってください。

## DevSpace 2.x からのアップグレード

**DevSpace 3.0.0 は Windows 専用でした。** 3.1 以降、Linux と macOS には上記のコンソール用パッケージ（実験的）があります。これらのシステムでは DevSpace 2.x を引き続き使うこともできます。

1. DevSpace 2.xを終了します。
2. `devspace-gui.exe`（コンソールを使う場合は`devspace.exe`も）を古いDevSpaceのフォルダーか新しいフォルダーに置き、`devspace-gui.exe`をダブルクリックします。
3. **新しいアドレスをAIアプリに貼り付けます。** DevSpace 2.xには秘密のパスがなかったため、AIアプリのアドレスは`/mcp`で終わっており、トンネル経由では動作しなくなります。ウィンドウから新しい**MCP サーバーのアドレス**をコピーし（`/mcp/<secret>`で終わります）、AIアプリの古いアドレスを置き換えます。古いコネクターを削除し、このアドレスで新しいコネクターを追加してください。

設定は引き継がれます。DevSpace 3は初回起動時に古い`.devspace\config.json`を一度読み込み（フォルダー、ポート、アクセスモード、トンネル、ngrokドメイン）、`devspace.toml`を書き出します。`tools`フォルダー（`ngrok.exe`、`cloudflared.exe`）はこれまでどおり使われます。恒久的なCloudflareアドレスを使っている場合は、新しいトンネルのポートに向けてください（[トンネル](#トンネルとその順序)を参照）。

## ウィンドウ

**概要**には次の内容が表示されます。

- **MCP サーバーのアドレス**: 秘密のパスを含む公開アドレス。**表示**をクリックするまで非表示になります。**コピー**でコピーできます。
- 使用中の**トンネル**とその状態。
- **ローカルアドレス**（`http://127.0.0.1:7676/mcp`）と設定ファイル。
- **開始**、**停止**、**再起動**、および**接続方法は？**。
- **ログ**: AIが行ったツール呼び出しごとの1行（内容、場所、結果、時刻）と、接続メッセージやエラー。すべて / ツール / 接続 / エラーで絞り込むか、検索できます。

![接続方法](../docs/img/en-help.png)

同じポートで別のDevSpace（コンソール版など）が既に動いている場合、ウィンドウがそれを通知し、**引き継ぐ**または**表示のみ**を提示します。

DevSpaceはWindowsの起動時に自動で開始できます（スタートアップフォルダーのショートカット）。通知領域に常駐させることもできます。トレイアイコンは状態を示し、そのメニューには表示、アドレスをコピー、再起動、終了があります。

## 設定

![設定](../docs/img/en-settings-dark.png)

| セクション | 設定内容 |
|---|---|
| ローカルアドレス | 待ち受けアドレス（`127.0.0.1` = このパソコンのみ、推奨）とポート（既定値 `7676`）。 |
| フォルダー | AIが開けるプロジェクトフォルダー。最初のものが既定になります。**プロジェクト外のアクセス**: コンピューター全体（既定）、指定したフォルダー、またはプロジェクトのみ。 |
| 外観と言語 | 47言語（またはWindowsの言語）、ライト、ダーク、システムのテーマ、ログの詳しさ。 |
| 開始 | ウィンドウを開いたときにサーバーとトンネルを起動（既定でオン）。Windowsと一緒に起動。アイコンを通知領域に残す。 |
| トンネル | トンネルの順序、ngrokドメインと`ngrok.exe`のパス、恒久的なCloudflareアドレスとそのトークン、秘密のパス。 |
| アップデート | アップデートを確認、および起動時に確認するかどうか（1日に最大1回）。 |
| 復元 | **既定の設定に戻す**: 現在のファイルは`devspace.toml.bak-<日時>`として保存され、新しいものを求めない限り秘密のパスは変わりません。各セクションにはそれぞれ**既定値に戻す**のリンクもあります。 |

変更は**保存**で保存されます。一部（ポート、トンネル）は**再起動**の後に反映されます。ウィンドウがその旨を知らせます。

## トンネルとその順序

AIアプリはクラウドで動作するため、お使いのパソコンに届く公開HTTPSアドレスが必要です。DevSpaceはリストの上から順にトンネルを試し、最初に動作したものを使います。

![トンネルの順序](../docs/img/en-tunnels-dark.png)

| トンネル | アドレス | 必要なもの |
|---|---|---|
| 恒久的なCloudflareアドレス | 自分のホスト名。変わりません | Cloudflareのドメインと、Cloudflare Zero Trustのトンネルトークン。`tools`に`cloudflared.exe`。Cloudflareでトンネルのサービスを`http://127.0.0.1:7677`（ローカルポート + 1）に設定します。 |
| **ngrok（推奨）** | 無料の固定ドメイン。変わりません | 無料のngrokアカウント、`tools`の`ngrok.exe`、`ngrok config add-authtoken`で保存したauthtoken、そして設定のドメイン。 |
| 簡易Cloudflareトンネル | ランダム。起動のたびに新しくなります | `tools`の`cloudflared.exe`。アカウント不要。 |
| pinggy | ランダム。起動のたびに新しくなります | `ssh.exe`（Windowsに標準搭載）。アカウント不要。無料セッションには時間制限があります。 |

安定したアドレスは重要です。ランダムなアドレスだと、再起動のたびにAIアプリへ新しいアドレスを貼り付け直す必要があります。だからこそ、無料の固定ドメインを持つngrokをおすすめしています。トンネルを飛ばしたい場合はチェックを外し、矢印で順序を変更でき、`devspace.toml`で`provider = 'off'`を設定するとDevSpaceはローカルのみで動作します。

トンネルが切れた場合（スリープ、ネットワークの変更、プロバイダーの制限など）、DevSpaceはそれを検出して再接続し、必要に応じて次のトンネルに切り替えます。

## ChatGPT、Claude、Geminiへの接続

ウィンドウから**MCP サーバーのアドレス**をコピーします。形式は`https://name.ngrok-free.app/mcp/<secret>`です。これをAIアプリにリモートMCPサーバーとして追加します。DevSpaceはStreamable HTTPトランスポートを使い、サインイン（OAuth）は不要です。

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer modeをオンにし、Create → アドレスを貼り付け → Authentication: none。
- **Claude**（claude.aiまたはデスクトップアプリ）: Settings → Connectors → Add custom connector → アドレスを貼り付け。
- **Gemini**: Gemini CLIはMCPサーバーに接続します（`settings.json`の`"httpUrl"`）。このガイドの執筆時点では、Geminiのウェブアプリにはカスタムコネクターがありませんでした。

AIアプリのメニュー名は、バージョンや言語によって異なる場合があります。

DevSpaceはChatGPTでテストされています。ClaudeとGeminiも同じMCP標準に従っていますが、DevSpaceとの組み合わせはまだテストされていません。

## AIにできること

AIはプロジェクトフォルダーの1つをワークスペースとして開き、次のツールを使います。

| ツール | 内容 |
|---|---|
| `open_workspace`、`open_default_workspace` | プロジェクトフォルダーを開きます（`AGENTS.md` / `CLAUDE.md`も読み込みます）。 |
| `read`、`write`、`edit` | ファイルの読み取り、書き込み、一部の変更。 |
| `mkdir`、`move`、`ls` | フォルダーの作成、移動や名前変更、一覧表示。 |
| `grep`、`glob` | 内容やファイル名の検索。 |
| `bash`、`bash_jobs` | コマンドの実行（既定はPowerShell。cmd、pwsh、bashも選択可能）。長いコマンドはバックグラウンドで実行でき、ウィンドウから停止できます。 |

## セキュリティ

- **秘密のパス。** 公開アドレスは`/mcp/<secret>`で終わります。これがないトンネル経由のリクエストは`404`になります。トンネルのアドレスを見つけた第三者を防ぎます。アドレス全体をパスワードと同じように扱ってください。漏えいした場合は、設定の**新規生成**をクリックし、新しいアドレスをAIアプリに貼り付けてください。
- **ディスク全体へのアクセスが既定です。** "コンピューター全体"では、AIは開いているプロジェクトだけでなく、ドライブ上のどのフォルダーも読み書きできます。認証情報の保管場所（SSHキー、ブラウザのパスワードなど）とDevSpace自身の設定は、常にブロックされます。アクセスを制限するには**指定したフォルダー**または**プロジェクトのみ**を選んでください。プロジェクト外へのアクセスはすべて`.devspace-state\outside-access.log`に記録されます。これは、AIがDevSpaceの起動するプログラム（例: `tools\ngrok.exe`）を変更し、あなたのユーザー権限でコマンドを実行できることも意味するため、信頼できるAIアプリやチャットでのみ使用してください。
- **トンネルの通信には専用のポートがあります。** トンネルは`127.0.0.1`上の別のポート（ローカルポート + 1、既定値`7677`）に転送します。そこに届いたものはすべてインターネットからのものとみなされ、ヘッダーの内容にかかわらず秘密のパスが必要です。ローカルポートはこのパソコン上のプログラムにのみ応答します。転送ヘッダーが付いている場合や`Host`ヘッダーが重複している場合など、トンネルプログラムからのリクエストは拒否されるか、リモートとして扱われます。 このポートは自動で変わることはありません。使用中の場合は DevSpace が起動せず、そのポートを使用しているプログラム名が表示されます。ウィンドウとコンソールにトンネルのポートが表示されます。
- **DevSpace自身の秘密は保護されます。** `devspace.toml`とそのすべてのコピー（例: `devspace.toml.bak-...`）、`.devspace-state`フォルダー、`cloudflare-tunnel.json`は、どのフォルダーにあっても、どのアクセスモードでも、ファイルツールから読み取りや変更ができません。
- **秘密のパスをオフにする**には、トンネルが設定されている場合は確認が必要です。オフの間はウィンドウに赤い警告が表示されます。
- **コマンドはあなたの権限で実行されます。** `bash`ツールはWindowsアカウントの権限でコマンドを実行します。信頼できるAIアプリだけを接続し、ログを確認してください。
- **ローカルのみ。** `provider = 'off'`の場合、外部から到達できるものはありません。サーバーは`127.0.0.1`で待ち受けます。

## アップデート

**設定 → アップデート → アップデートを確認**は、このリポジトリの[GitHubリリース](https://github.com/snakex21/devspace-go/releases)を確認します。"DevSpace の起動時に確認（1 日に最大 1 回）"がオン（既定）の場合、確認は1日1回までで、通知のみを行います。クリックしない限り何もインストールされません。

**ダウンロードしてインストール**は`devspace-gui.exe`、`devspace.exe`、`SHA256SUMS`をダウンロードし、2つのファイルをチェックサムと照合します。チェックサムが一致しない場合は何も変更されません。一致すれば、DevSpaceは終了し、ファイルを置き換え、古いファイルを`.old`として残してから再起動します。**新機能**はリリースノートを表示します。**以前のバージョンに戻す**は`.old`ファイルを元に戻します。

アップデートでは`devspace.toml`と`.devspace-state`フォルダーは変更されません。Linux と macOS では自動アップデートはありません。GitHubリリースから新しいパッケージをダウンロードしてください。

## トラブルシューティング

| 問題 | 対処 |
|---|---|
| "Port 7676 is in use" | 別のプログラムがポートを使用しています。ウィンドウに名前が表示されるので、設定で別のポートを選ぶか、そのプログラムを終了してください。別のDevSpaceであれば引き継ぐを使います。 |
| トンネルが起動しない | ログを確認してください（接続フィルター）。ngrokの場合: `ngrok.exe`が`tools`にあるか、authtokenが保存されているか、ドメインが正しいか。DevSpaceはその後次のトンネルを試します。 |
| AIアプリが接続できない | アドレスをコピーし直してください（秘密のパスで終わっている必要があります）。状態が"実行中"であること、トンネルに"ngrok — 動作中"と表示されていることを確認します。ランダムなトンネルではアドレスが起動のたびに変わります。 |
| 再起動後にアドレスが変わった | 安定したトンネルを使ってください。固定ドメインのngrok、または恒久的なCloudflareアドレスです。 |
| 設定がおかしくなった | 設定 → 復元 → 既定の設定に戻す。古いファイルは`devspace.toml.bak-...`として残ります。 |
| DevSpaceがクラッシュした | 自動的に再起動し、次回は簡単なレポートを表示します。完全なログは`.devspace-state\logs`にあります。 |

## ソースからのビルド

DevSpace 3は[Zig](https://ziglang.org) 0.15.2で書かれており、ほかの依存関係はありません。

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd`は`tools\`にある固定バージョンのコンパイラーを実行します（[tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)を参照）。GUIと耐障害性テストは`tests\`にあります。設計とテスト結果は[docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md)、[docs/DESIGN.md](../docs/DESIGN.md)、[docs/RESILIENCE.md](../docs/RESILIENCE.md)に記載されています。

3.0より前のバージョンはGoで書かれていました。そのコードはgitの履歴（移行前のタグまたはコミット）にあります。DevSpace 3は、それらの古い`.devspace\config.json`を一度読み込み、そこから`devspace.toml`を書き出します。

同梱部分のライセンスについては[NOTICE.md](../NOTICE.md)を参照してください。
