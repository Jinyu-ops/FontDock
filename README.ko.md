# FontDock

[中文](README.md) ｜ [English](README.en.md) ｜ [日本語](README.ja.md) ｜ 한국어 ｜ [繁體中文](README.zh-Hant.md)

![AI가 로컬 폰트로 렌더링](docs/screenshots/ai-render-ko.png)

*이 이미지는 AI가 FontDock을 호출해 당신의 라이브러리에 있는 Do Hyeon 폰트로 렌더링한 것입니다.*

## 문제

Mac에 폰트 수십 개를 모아두었지만 AI는 그 폰트들을 모릅니다:

- 어떤 폰트가 있는지 몰라서 시스템 기본 폰트 몇 개만 사용합니다
- 어떤 폰트가 문장을 완전히 표시하는지 몰라서 렌더링 후에야 글자 깨짐을 발견합니다
- 상업적 사용이 가능한지 몰라서 납품 후에 문제를 발견합니다

FontDock은 로컬 폰트를 AI가 조회하고 판단하고 직접 사용할 수 있는 능력으로 바꿉니다.

## AI가 할 수 있는 것

"내 라이브러리 폰트로 제목 만들어줘"라고 하면 AI가:

| 기능 | 설명 |
|---|---|
| **목록** | 보유 폰트, 웨이트, 지원 언어 |
| **판단** | 주어진 문장을 완전히 표시할 폰트, 누락된 글자 |
| **상업용** | 해당 폰트를 상업적으로 사용할 수 있는지 |
| **렌더링** | 실제 설치된 폰트로 이미지·PDF 출력 |

![폰트 라이브러리](docs/screenshots/library-ko.png)

## AI 연결

**방법 1: 프롬프트 복사** (설정 불필요)

"AI 연결" 페이지에서 "프롬프트 복사"를 누르고, 명령을 실행할 수 있는 AI 에이전트(Claude Code, Cursor, Codex CLI, Gemini CLI 등)에 붙여넣습니다.

**방법 2: MCP** (고급, 한 번만 설정)

"고급: MCP로 연결"을 열고 표준 `mcpServers` 설정을 Claude Desktop / Cursor / Windsurf에 붙여넣습니다.

![AI 연결](docs/screenshots/ai-page-ko.png)

## 사람에게도 편리함

![FontDock 화면 미리보기](docs/screenshots/demo.gif)


메뉴 막대에 상주하는 `ƒ` 아이콘:

- 검색, 미리보기, 폰트 켜기/끄기
- 활성화는 **임시**: 로그인 중에만 사용할 수 있고 로그아웃하면 사라집니다. 시스템 폰트 폴더에는 쓰지 않습니다
- 모든 폰트에 "상업적 사용 가능 / 불가 / 알 수 없음" 표시
- 텍스트를 입력하면 모든 폰트가 즉시 미리보기로 렌더링

![팝오버](docs/screenshots/popover-ko.png)

## 다운로드

[Releases](https://github.com/Jinyu-ops/FontDock/releases)에서 최신 `FontDock.zip` 다운로드:

1. 압축을 풀고 `FontDock.app`을 응용 프로그램으로 이동
2. **첫 실행: `FontDock.app` 우클릭 → 열기** (서명되지 않은 빌드라 macOS가 경고합니다)
3. 그래도 차단되면: `xattr -d com.apple.quarantine /Applications/FontDock.app`

> **왜 이 단계가 필요한가**: Apple Developer ID 서명과 공증을 하지 않았기 때문입니다 (배포하려면 연 $99의 Apple Developer Program이 필요합니다). macOS Gatekeeper는 서명·공증되지 않은 다운로드 앱을 차단합니다. 수동 우회를 원하지 않으면 아래 "설치"에서 소스로 빌드하세요.

## 설치

### AI에게 설치 맡기기

다음 문장을 AI 에이전트(Claude Code, Cursor, Codex CLI 등)에 복사하면 다운로드·빌드·설치를 자동으로 합니다:

> https://github.com/Jinyu-ops/FontDock 를 로컬에 클론하고, app 디렉터리에서 ./build.sh 를 실행해 빌드한 뒤, 생성된 FontDock.app 을 /Applications 로 옮기고 실행해 주세요. Xcode Command Line Tools 가 없으면 먼저 xcode-select --install 로 설치하세요.

### 수동 설치

macOS 14+ 및 Xcode Command Line Tools(`xcode-select --install`)가 필요합니다. 다른 의존성은 없습니다.

```sh
git clone https://github.com/Jinyu-ops/FontDock.git
cd FontDock/app
./build.sh
open FontDock.app
```

`FontDock.app`을 응용 프로그램으로 옮기면 메뉴 막대에 상주합니다.

## CLI / MCP

```sh
BIN="/Applications/FontDock.app/Contents/MacOS/FontDock"

# 폰트 목록
"$BIN" --cli list --json

# 폰트 파일 경로
"$BIN" --cli path --family "Do Hyeon" --weight 400 --json

# 텍스트 글리프 커버리지
"$BIN" --cli coverage --family "Do Hyeon" --text "안녕하세요" --json

# 라이선스 확인
"$BIN" --cli license --family "Do Hyeon" --json

# 이미지 렌더링
"$BIN" --cli render --family "Do Hyeon" --text "안녕하세요" --out /tmp/out.png --json

# MCP 서버
"$BIN" --mcp
```

전체 CLI·MCP 사양은 [app/README.md](app/README.md)를 참고하세요.

## 프로젝트 구조

```
app/          SwiftUI 소스, build.sh, CLI / MCP / 렌더러
app/assets/   앱 아이콘
docs/         제품 설명, ADR, 개발 로그, 테스트 매트릭스
fonts/        테스트용 폰트 (각자 라이선스 — fonts/README.md)
SKILL.md      DSH / AI용 FontDock 스킬
DETAILS.md    폰트 생태계 기록
```

## 라이선스

코드는 [MIT](LICENSE) 라이선스로 배포됩니다.

`fonts/`의 테스트 폰트는 각 저작자의 것이며 [fonts/README.md](fonts/README.md)의 라이선스를 따릅니다 (이 프로젝트의 라이선스 대상이 아님).

폰트 파일에는 보통 "All rights reserved"만 적혀 있고 "상업 이용 무료" 문구가 없으므로, "상업적 사용 가능" 표시는 추정이며 법적 조언이 아닙니다. 상업적 사용 전에 공식 라이선스를 확인하세요.
