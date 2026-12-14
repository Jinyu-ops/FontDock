# FontDock

**A macOS menu-bar font library — the font layer your AI can use.**

Let your AI see, understand, and use the fonts on your Mac.

[![](https://img.shields.io/badge/macOS-14%2B-black)](https://github.com/Jinyu-ops/FontDock/releases) [![](https://img.shields.io/github/v/release/Jinyu-ops/FontDock)](https://github.com/Jinyu-ops/FontDock/releases) [![](https://img.shields.io/github/license/Jinyu-ops/FontDock)](LICENSE)

[中文](README.md) ｜ English ｜ [日本語](README.ja.md) ｜ [한국어](README.ko.md) ｜ [繁體中文](README.zh-Hant.md)

![Rendered with a local font by AI](docs/screenshots/ai-render-en.png)

*This image was rendered by an AI calling FontDock, using "Playfair Display" from your own font library — not a screenshot composite.*

## Who it's for

- **Designers / content creators**: dozens or hundreds of fonts on your Mac, and you want AI to use them directly
- **Making images, posters, covers with AI**: you want the text rendered in a real font, not the system default
- **Checking commercial licenses**: you need to know whether a font is licensed for commercial use before delivery

Not for: people who only use system fonts, or people who mainly work on Windows (FontDock is macOS only).

## The problem

You've collected dozens (or hundreds) of fonts on your Mac — but your AI doesn't know they exist:

- It doesn't know which fonts you have, so it falls back to the system defaults
- It doesn't know which font covers your text, so you find missing glyphs only after rendering
- It doesn't know whether a font is licensed for commercial use — you find out after delivery

FontDock turns local fonts into something AI can query, evaluate, and use directly.

## What AI can do

Say "make a title with the fonts in my library", and the AI can:

| Capability | What it means |
|---|---|
| **List** | Which fonts you have, their weights, and language support |
| **Check** | Which font fully covers a given text, and where glyphs would be missing |
| **License** | Whether a font is safe for commercial use |
| **Render** | Output images or PDFs using the fonts actually installed on your Mac |

![Font library](docs/screenshots/library-en.png)

## Connect your AI

**Option 1: copy a prompt** (no configuration)

Open the "Connect AI" page, click "Copy prompt", and paste it into any AI agent that can run shell commands (Claude Code, Cursor, Codex CLI, Gemini CLI, …). It will know how to call FontDock.

**Option 2: MCP** (advanced, configure once)

Open "Advanced: connect via MCP" and copy the standard `mcpServers` config into Claude Desktop / Cursor / Windsurf. The AI gets structured `fontdock_*` tools.

![Connect AI](docs/screenshots/ai-page-en.png)

## For humans too

![FontDock interface overview](docs/screenshots/demo.gif)


FontDock lives in your menu bar. Click the `ƒ` icon:

- Search, preview, and toggle fonts on and off
- Activation is **temporary**: fonts work only while you are logged in and go away when you log out — nothing is written into the system font folder
- Every font is labeled "Commercial use / No commercial use / Unknown"
- Type a line of text and every font previews it live

> **How is this different from Font Book?** Font Book manages **installation**; FontDock manages **temporary activation (nothing written into the system font folder) + AI queries + license checks**. They can be used side by side.

![Popover](docs/screenshots/popover-en.png)

## Download

Download the latest `FontDock.zip` from [Releases](https://github.com/Jinyu-ops/FontDock/releases):

1. Unzip and drag `FontDock.app` into Applications
2. **First launch: right-click `FontDock.app` → Open** (unsigned build, macOS will warn)
3. If still blocked: `xattr -d com.apple.quarantine /Applications/FontDock.app`

> **Why this step**: the build is not signed or notarized with an Apple Developer ID (that requires the $99/yr Apple Developer Program). macOS Gatekeeper blocks any downloaded app that isn't signed and notarized. If you'd rather not bypass it, build from source — see "Install" below.

## Install

### Let your AI install it

Copy this to your AI agent (Claude Code, Cursor, Codex CLI, …) and it will download, build and install for you:

> Clone https://github.com/Jinyu-ops/FontDock, run `./build.sh` in the `app` directory, move the built FontDock.app to /Applications, then open it. Install Xcode Command Line Tools first (xcode-select --install) if missing.

### Manual install

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`). No other dependencies.

```sh
git clone https://github.com/Jinyu-ops/FontDock.git
cd FontDock/app
./build.sh
open FontDock.app
```

Drag `FontDock.app` into Applications to keep it in the menu bar.

## CLI / MCP

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"

# List fonts (family, weights, language, license, quality)
"$BIN" --cli list --json

# Resolve a font file path
"$BIN" --cli path --family "MiSans" --weight 400 --json

# Check glyph coverage for a text
"$BIN" --cli coverage --family "MiSans" --text "中秋快乐" --json

# Check the license
"$BIN" --cli license --family "MiSans" --json

# Render an image
"$BIN" --cli render --family "MiSans" --text "中秋快乐" --out /tmp/out.png --json

# Start the MCP server
"$BIN" --mcp
```

Full CLI, MCP tools, and client configs: [app/README.md](app/README.md).

## Project layout

```
app/          SwiftUI sources, build.sh, CLI / MCP / renderer
app/assets/   app icon
docs/         product notes, ADRs, dev logs, test matrix
fonts/        test fonts (own licenses — see fonts/README.md)
SKILL.md      FontDock skill for DSH / AI
DETAILS.md    font ecosystem notes and field measurements
```

## License

Code is released under the [MIT license](LICENSE).

Fonts under `fonts/` remain the property of their respective authors (see [fonts/README.md](fonts/README.md)) and are not covered by this project's license.

Font files usually only contain "All rights reserved" and no explicit "free for commercial use" statement, so the "Commercial use" label is a heuristic, not legal advice. Verify the official license before commercial use.
