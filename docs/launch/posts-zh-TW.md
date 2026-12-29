# Revlimiter 發文草稿

由維護者本人發文。repo 公開後，把 `<REPO_URL>` 換成 https://github.com/stanleyoho/revlimiter，`<RELEASE_URL>` 換成 https://github.com/stanleyoho/revlimiter/releases/latest。

## Threads

每則上限 500 字元，實測含換行與完整網址。附圖用 `docs/images/hero-zh-TW.png`、`docs/images/insights-zh-TW.png`（示範數字）。

主文實測 210／500 字元。
```
用 Claude Code 寫到一半，最怕突然跳出「額度用完」。

所以我做了 Revlimiter，把 Claude Code、Codex、Gemini 的用量放進 Mac 選單列：

・用了幾 %，抬頭就看得到
・每個上限什麼時候重置
・快滿之前跳通知，門檻自己設

免費、開源，不用註冊、沒有遙測，有繁中介面。

名字取自引擎的轉速限制器（rev limiter）：逼近紅線前，先讓你知道。

你們現在同時訂幾家？
```

回覆實測 337／500 字元。
```
下載與安裝步驟（macOS 14 以上）：
https://github.com/stanleyoho/revlimiter/blob/main/README.zh-TW.md

安裝前先知道：
・還沒經過 Apple 公證，第一次開啟會被 macOS 擋下。照上面的步驟做一次就好
・Claude Code：要有訂閱方案。在設定打開「顯示 Claude 用量」，再用一次 Claude Code 就會出現
・Codex：先登入 Codex CLI
・Gemini：透過 Antigravity CLI（agy）讀取，要先登入。不支援 Gemini CLI

個人專案，與 Anthropic、OpenAI、Google 無關。有問題可以用設定裡的「回報問題」，或直接留言。
```

### 英文版

附圖用 `docs/images/hero-en.png`、`docs/images/insights-en.png`（示範數字）。

主文實測 461／500 字元。
```
The worst time to hit a usage limit is halfway through a Claude Code session.

So I built Revlimiter. It puts your Claude Code, Codex and Gemini usage in the Mac menu bar:

・How much you've used, at a glance
・When each limit resets
・An alert before you run out, at a level you set

Free and open source. No account, no telemetry.

It's named after an engine's rev limiter: know before you hit the redline.

How many AI coding plans are you paying for right now?
```

回覆實測 449／500 字元。
```
Download and setup (macOS 14+):
https://github.com/stanleyoho/revlimiter

Before you install:
・Not notarized by Apple yet, so macOS blocks the first launch. The README has the one-time fix
・Claude Code: needs a subscription. Turn on "Show Claude usage", then use Claude Code once
・Codex: sign in to Codex CLI
・Gemini: sign in to Antigravity CLI (agy). Gemini CLI isn't supported

Independent project, not affiliated with Anthropic, OpenAI or Google.
```

## Facebook 開發者社團

發文前先讀該社團的規則和置頂公告。只在明確允許分享自家作品的社團發文。

內文實測 391 字元（含換行與替換後的完整網址）。
```
大家好，我做了一個免費開源的 macOS 選單列工具 Revlimiter（MIT 授權）。

選單列會顯示 Claude Code、Codex 和 Gemini（透過 Antigravity）的用量百分比，點開面板可看各項限額的重置時間。懸浮數字條可拖動，警告和危險門檻也能自行調整。

Revlimiter 沒有自己的伺服器、帳號或遙測。繁中 README 列出它會連哪些主機、讀取哪些資料。

這個版本沒有經過 Apple 公證，請照 README 的「第一次開啟」操作。Revlimiter 是獨立專案，與 Anthropic、OpenAI、Google 無關。

原始碼：<REPO_URL>
下載：<RELEASE_URL>
```
