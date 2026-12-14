# FontDock

[中文](README.md) ｜ [English](README.en.md) ｜ 日本語 ｜ [한국어](README.ko.md) ｜ [繁體中文](README.zh-Hant.md)

**AI があなたの Mac のフォントを読み、理解し、そのまま使えるようにします。**

![AI がローカルフォントで描画](docs/screenshots/ai-render-ja.png)

*この画像は AI が FontDock を呼び出し、あなたのライブラリにある Zen Maru Gothic で描画したものです。*

## 課題

あなたの Mac には何十ものフォントがあるのに、AI はそれを知りません：

- どのフォントを持っているか分からず、システム標準の数種類しか使えない
- そのフォントが文章を完全に表示できるか分からず、描画してから文字化けに気づく
- 商用利用できるか分からず、納品後に問題が分かる

FontDock は「ローカルフォント」を AI が検索・判定・利用できる能力に変えます。

## AI にできること

「ライブラリのフォントでタイトルを作って」と言えば、AI は：

| 機能 | 内容 |
|---|---|
| **一覧** | 持っているフォント、ウェイト、対応言語 |
| **判定** | その文章を完全に表示できるフォントはどれか、欠けはどこか |
| **商用** | そのフォントが商用利用できるか |
| **描画** | 実際にインストールされたフォントで画像・PDF を出力 |

![フォントライブラリ](docs/screenshots/library-ja.png)

## AI に接続

**方法 1：プロンプトをコピー**（設定不要）

「AI に接続」ページで「プロンプトをコピー」を押し、コマンドを実行できる AI エージェント（Claude Code、Cursor、Codex CLI、Gemini CLI など）に貼り付けます。

**方法 2：MCP**（上級・一度だけ設定）

「上級：MCP で接続」を開き、標準の `mcpServers` 設定を Claude Desktop / Cursor / Windsurf に貼り付けます。

![AI に接続](docs/screenshots/ai-page-ja.png)

## 人間にも便利

![FontDock ポップオーバー](docs/screenshots/demo.gif)


メニューバーに常駐する `ƒ` アイコン：

- 検索・プレビュー・フォントのオン/オフ
- 有効化は**一時的**：ログイン中だけ使えて、ログアウトすると元に戻ります。システムのフォントフォルダには書き込みません
- 各フォントに「商用可 / 商用不可 / 不明」を表示
- テキストを入力すると、すべてのフォントでその場でプレビュー

![ポップオーバー](docs/screenshots/popover-ja.png)

## ダウンロード

[Releases](https://github.com/Jinyu-ops/FontDock/releases) から最新の `FontDock.zip` をダウンロード：

1. 解凍して `FontDock.app` を「アプリケーション」に移動
2. **初回起動：`FontDock.app` を右クリック → 開く**（未署名のため macOS が警告します）
3. それでもブロックされる場合：`xattr -d com.apple.quarantine /Applications/FontDock.app`

> **なぜこの手順が必要か**：Apple Developer ID での署名・公証を行っていないためです（署名配布には年 $99 の Apple Developer Program が必要）。Gatekeeper は未署名・未公証のダウンロードアプリをブロックします。手動で回避したくない場合は、下の「インストール」からソースビルドしてください。

## インストール

### AI にインストールしてもらう

次の文を AI エージェント（Claude Code、Cursor、Codex CLI など）にコピーすると、ダウンロード・ビルド・インストールを自動で行います：

> https://github.com/Jinyu-ops/FontDock をローカルにクローンし、app ディレクトリで ./build.sh を実行してビルドし、生成された FontDock.app を /Applications に移動して開いてください。Xcode Command Line Tools が無い場合は先に xcode-select --install で入れてください。

### 手動インストール

macOS 14+ と Xcode Command Line Tools（`xcode-select --install`）が必要です。その他の依存はありません。

```sh
git clone https://github.com/Jinyu-ops/FontDock.git
cd FontDock/app
./build.sh
open FontDock.app
```

`FontDock.app` を「アプリケーション」に入れるとメニューバーに常駐します。

## CLI / MCP

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"

# フォント一覧
"$BIN" --cli list --json

# フォントファイルのパス
"$BIN" --cli path --family "Zen Maru Gothic" --weight 400 --json

# テキストの文字カバレッジ
"$BIN" --cli coverage --family "Zen Maru Gothic" --text "こんにちは" --json

# ライセンス
"$BIN" --cli license --family "Zen Maru Gothic" --json

# 画像を描画
"$BIN" --cli render --family "Zen Maru Gothic" --text "こんにちは" --out /tmp/out.png --json

# MCP サーバー
"$BIN" --mcp
```

CLI・MCP の全仕様は [app/README.md](app/README.md) を参照。

## プロジェクト構成

```
app/          SwiftUI ソース、build.sh、CLI / MCP / レンダラー
app/assets/   アプリアイコン
docs/         製品仕様、ADR、開発ログ、テストマトリクス
fonts/        テスト用フォント（各自のライセンス — fonts/README.md）
SKILL.md      DSH / AI 用 FontDock スキル
DETAILS.md    フォントエコシステムの記録
```

## ライセンス

コードは [MIT](LICENSE) ライセンスです。

`fonts/` のテストフォントは各作者の著作物で、[fonts/README.md](fonts/README.md) のライセンスに従います（本プロジェクトのライセンス対象外）。

フォントファイルには通常「All rights reserved」しか記載がなく「商用利用可」の明示がないため、「商用可」の表示は推測であり法的助言ではありません。商用利用前に必ず公式ライセンスを確認してください。
