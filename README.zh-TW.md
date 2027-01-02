<h1 align="center">Revlimiter</h1>

<p align="center">逼近紅線前先知道：把 Claude Code、Codex 與透過 Antigravity 取得的 Gemini 用量上限放進 macOS 選單列。</p>

<p align="center"><a href="README.md">English</a> | 繁體中文</p>

<p align="center">
  <a href="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml"><img src="https://github.com/stanleyoho/revlimiter/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/stanleyoho/revlimiter/releases/latest"><img src="https://img.shields.io/github/v/release/stanleyoho/revlimiter" alt="最新版本"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="授權：MIT"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-lightgrey" alt="macOS 14+">
</p>

<p align="center">
  <img src="docs/images/hero-zh-TW.png" width="880" alt="Revlimiter 的選單列、懸浮數字條與面板，顯示 Claude、Codex 與 Gemini 的用量上限（示範數字）">
</p>

[介紹頁](https://revlimiter.jslab.studio/zh-tw/) · [安裝](#安裝) · [第一次開啟](#第一次開啟) · [設定服務](#設定服務) · [隱私與安全](#隱私與安全) · [使用手冊](docs/user-guide.zh-TW.md) · [更新紀錄](CHANGELOG.zh-TW.md)

## 功能

- 在選單列或可拖動的懸浮數字條，查看每項上限用了多少、何時重置。
- 支援 Claude Code、Codex、Grok，以及透過 Antigravity CLI 取得的 Gemini 用量。不支援 Gemini CLI。
- 用量跨過警告或危險門檻時發出通知，門檻可以自己調。
- 可選的**洞察**視窗，查看使用歷史與習慣，預設關閉。
- 免費、開源，沒有伺服器、帳號或遙測。
- 支援繁體中文與英文、Apple 晶片與 Intel，需要 macOS 14 以上。

<p align="center">
  <img src="docs/images/insights-zh-TW.png" width="880" alt="洞察視窗：每日 token 用量與 26 週活躍日曆（示範數字）">
</p>

## 安裝

**Homebrew**

```sh
brew trust stanleyoho/tap
brew install --cask stanleyoho/tap/revlimiter
```

**DMG：** 從[最新 Release](https://github.com/stanleyoho/revlimiter/releases/latest) 下載，再把 Revlimiter 拖進**應用程式**。

## 第一次開啟

Revlimiter **未經 Apple 公證**，所以 macOS 第一次會擋下來。以下步驟只需做一次。

**macOS 15 以上**

1. 開啟 Revlimiter。macOS 跳出警告時按**完成**（或**取消**），不要按**移到垃圾桶**。
2. 開啟**系統設定 → 隱私權與安全性**，捲到**安全性**，按 Revlimiter 旁的**強制打開**（Open Anyway）。按鈕在被擋下後約保留一小時。
3. 輸入密碼或使用 Touch ID 確認，再按**打開**。

**macOS 14：** 在應用程式中按住 Control 點 Revlimiter，選**打開**，再按一次**打開**。

**若以上都不行**（例如出現「Revlimiter 已損毀，無法打開」），請在終端機執行下面的指令。它會關閉 macOS 對這個 app 的一項安全檢查，所以只用在從本專案 Releases 或 Homebrew tap 取得的 app。

```sh
xattr -dr com.apple.quarantine /Applications/Revlimiter.app
```

想收到用量通知，請在 macOS 詢問時允許。

## 設定服務

點選單列上的 Revlimiter，再按齒輪，就會開啟設定。

| 服務 | 要做的事 |
|------|----------|
| Claude Code | 需要訂閱方案。在設定打開「顯示 Claude 用量」，再用一次 Claude Code。 |
| Codex | 用 ChatGPT 帳號登入 Codex CLI。 |
| Grok | 安裝官方 Grok CLI，再執行 `grok login` 登入。未安裝時不顯示。 |
| Gemini | 安裝 [Antigravity CLI](https://antigravity.google/)（`brew install --cask antigravity-cli`，1.5.22 以上），再執行 `agy` 登入。 |

Codex、Grok 和 Gemini 約 5 分鐘內會更新。選單列、設定與洞察的用法請看[使用手冊](docs/user-guide.zh-TW.md)。

### Claude Code

「顯示 Claude 用量」會把 Revlimiter 加進 `~/.claude/settings.json` 的狀態列，你原本的狀態列照常運作。關閉開關就會還原。

**一直沒出現？** 請確認帳號有訂閱、已信任專案資料夾，再檢查是否啟用 `disableAllHooks`、專案另設 `statusLine`，或自訂了 `CLAUDE_CONFIG_DIR`。只有使用 Claude Code 時數字才會更新。[運作方式與手動清理](docs/user-guide.zh-TW.md#claude-code)

## 隱私與安全

- **Codex：** 讀取 `~/.codex/auth.json` 的登入資料，只傳給 `chatgpt.com` 查詢用量。
- **Claude Code：** 讀取本機檔案，不讀登入權杖，也不直接連線到 Anthropic。
- **Gemini：** 執行官方 `agy` 指令，由它自行連線到 Google。Revlimiter 不讀取它的登入檔。
- **Grok：** 執行官方 Grok CLI，由它自行連線到 xAI。Revlimiter 不讀取它的登入檔。
- **更新檢查：** 每天連線 `api.github.com` 一次，可在設定關閉。
- **洞察：** 開啟後才讀取本機的 agent 紀錄，不上傳，也不寫入磁碟。

請看[完整的檔案與連線清單](docs/user-guide.zh-TW.md#資料與網路)。要回報安全問題，請見 [SECURITY.md](SECURITY.md)。

## 更新與解除安裝

如果開過「顯示 Claude 用量」，解除安裝前請先關閉，否則設定會留在 `~/.claude/settings.json`。

| | Homebrew | DMG |
|---|---|---|
| 更新 | `brew upgrade --cask revlimiter` | 結束 Revlimiter，換成新版 app |
| 解除安裝 | `brew uninstall --cask revlimiter` | 結束 Revlimiter，刪除 app |
| 連同資料移除 | `brew uninstall --zap --cask revlimiter` | 照[使用手冊](docs/user-guide.zh-TW.md#移除所有資料dmg)操作 |

## 需要幫忙？

- **某個服務沒有資料：** 請照[設定步驟](#設定服務)重新登入，等 5 分鐘再看。Claude Code 請看[一直沒出現？](#claude-code)
- **回報問題：** 在設定按「回報問題⋯」，內容可以先看過、修改，再送出成公開 issue。
- **更改語言：** 請看[使用手冊](docs/user-guide.zh-TW.md#語言)。

## 參與貢獻

歡迎提出 issue 與 pull request，建置與測試請見 [CONTRIBUTING.md](CONTRIBUTING.md)。請勿把權杖、`auth.json` 或請求標頭貼到 issue。

## 非官方聲明

Revlimiter is an independent project. It is not affiliated with, endorsed by, or sponsored by Anthropic, OpenAI, Google, or xAI. Claude, Claude Code, ChatGPT, Codex, Gemini, Grok and Antigravity are trademarks of their respective owners; their names and logos are used only to identify the services Revlimiter reads.

（中文說明：Revlimiter 是獨立專案，與 Anthropic、OpenAI、Google、xAI 沒有隸屬、背書或贊助關係。上述名稱與標誌為各自擁有者的商標，僅用來標示 Revlimiter 所讀取的服務。）

## 授權

[MIT](LICENSE)
