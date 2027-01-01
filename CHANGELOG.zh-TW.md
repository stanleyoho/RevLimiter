# 更新紀錄

[English](CHANGELOG.md) | 繁體中文

這裡列出 Revlimiter 每個版本的重要變更。下載請到 [Releases](https://github.com/stanleyoho/revlimiter/releases)。

## [1.3.0] - 2027-01-01

### 新增

- 安裝官方 Grok CLI 後，顯示 Grok 方案用量與重置時間。

## [1.2.0] - 2026-12-29

### 新增

- 設定頁新增「回報問題」：先預覽報告內容，再拷貝，或開啟已填好的 GitHub issue 草稿。按下送出前都不會公開。

## [1.1.2] - 2026-12-29

包含原本要在 1.1.1 發佈的所有內容（1.1.1 只有標籤，沒有正式發佈）。

### 新增

- Claude 卡片的用量旁會顯示 Claude Code CLI 目前登入帳號的方案。

### 變更

- 新的 App 圖示與選單列標誌：粗體 R，中間的空隙是 L。
- 洞察會先顯示已讀完的服務，並顯示檔案進度。重新開啟視窗時立刻顯示上次的結果，只重讀有變動的紀錄。結果只留在記憶體，結束 App 或關閉洞察就會清除。

### 修正

- 帳號不再有 Claude 5 小時上限時，不再顯示那一條。
- 認得 Claude Ultra 方案。
- Claude 用量上限提前重置時，不再停在舊的百分比。最多約 30 分鐘後會反映。
- 洞察讀取大量紀錄時，記憶體用量大幅降低。
- 螢幕較矮時，設定頁可以捲動，「完成」按鈕保持看得到。繁體中文介面的 Claude 說明連結改開中文說明。
- Claude 設定有問題時，面板與設定頁會說明原因，修好後提示會消失。
- 關閉 Claude 用量時，會先檢查還原紀錄再改回設定；刪除用量檔時選單不會卡住。
- 重置時間的微小變動不再重複觸發通知。結束後立刻重開 App 也能正常啟動。

## [1.1.0] - 2026-12-25

### 新增

- Claude Code 的 5 小時與每週用量，以及重置時間。在設定打開「顯示 Claude 用量」後，Revlimiter 會加進 `~/.claude/settings.json` 的狀態列，你原本的狀態列照常運作；關閉時會還原。數字在你使用 Claude Code 時更新。
- 關掉「顯示選單列圖示」後，可以只用懸浮數字條開啟面板。如果數字條也隱藏，圖示會自動回來。

### 變更

- Gemini 用量改由官方 Antigravity CLI（`agy`）提供。如果你只裝了 Antigravity App，升級後請另外安裝 CLI，並執行 `agy` 登入。

## [1.0.1] - 2026-12-24

### 修正

- 修正 1.0.0 啟動時當機的問題。

## [1.0.0] - 2026-12-24

第一個公開版本。

### 新增

- 選單列顯示 Codex 與 Gemini（Antigravity）的用量摘要，點開可看各項上限與重置時間。
- 懸浮數字條：顯示各服務的圖示與最高用量，可拖到任何位置，點一下開啟面板。
- Codex 或 Gemini 用量跨過警告或危險門檻時發出通知。
- 洞察視窗（預設關閉）：Claude Code、Codex 與 Gemini（Antigravity）的使用歷史與習慣。只讀取這台 Mac 的紀錄，不上傳。
- 可在設定隱藏選單列用量，或關掉個別服務。
- 每天檢查一次更新，可在設定關閉。
- 可用 Homebrew 從 `stanleyoho/tap` 安裝。
- 英文與繁體中文介面，跟隨 macOS 語言。
- 支援 Apple 晶片與 Intel，macOS 14 以上。

1.0.0 相對於測試版的修正與移除項目，請看[英文版](CHANGELOG.md#100---2026-12-24)。

[1.2.0]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.2.0
[1.1.2]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.1.2
[1.1.0]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.1.0
[1.0.1]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.0.1
[1.0.0]: https://github.com/stanleyoho/revlimiter/releases/tag/v1.0.0
