# Revlimiter 使用手冊

[English](user-guide.md) | 繁體中文

這裡是 [README](../README.zh-TW.md) 沒寫到的細節。安裝與設定請先看 README。

[選單列與懸浮數字條](#選單列與懸浮數字條) · [設定](#設定) · [洞察](#洞察) · [Codex 與 Gemini](#codex-與-gemini) · [Claude Code](#claude-code) · [資料與網路](#資料與網路) · [語言](#語言) · [驗證下載檔](#驗證下載檔) · [移除所有資料](#移除所有資料dmg)

## 選單列與懸浮數字條

Revlimiter 沒有 Dock 圖示，出現在兩個地方：

- **選單列項目。** 每個服務顯示一個彩色圓點，後面接著該服務最高的 5 小時百分比與最高的每週百分比（例如 `6/45`）；只有其中一種時就只顯示那一個。數字跨過警告或危險門檻時會變色。點一下開啟詳細面板，查看各項上限與重置時間。
- **懸浮數字條。** 一條小小的列，顯示各服務的圖示與最高用量。拖曳可移動位置；點一下開啟或關閉面板。可以在設定中關閉。

## 設定

面板中的齒輪會開啟**設定**：

- 警告與危險門檻（用量跨過時發出通知）。
- **開啟洞察：**洞察視窗的開關（預設關閉）。
- 開機時啟動。
- 顯示或隱藏懸浮數字條，並可把位置重設回右上角。
- **選單列：** 關掉**顯示選單列圖示**後，點懸浮數字條開啟面板。若也關掉懸浮數字條，圖示會自動出現。**在選單列顯示用量**，以及每個服務各一個開關。關掉的服務也會從懸浮數字條隱藏，但面板中的卡片與通知仍會保留。選單列圖示顯示時，若關閉顯示用量或關掉所有服務，選單列會顯示 RL 圖示。

## 洞察

面板中的圖表按鈕會開啟**洞察（Insights）**，這是獨立的視窗，上方可切換 Claude Code、Codex 與 Gemini（Antigravity），下方有四個分頁：**用量**、**日曆**、**洞察**與**趣味統計**。在你按下視窗裡的**啟用**，或在設定中開啟**開啟洞察**之前，這項功能都是關閉的。第一次開啟洞察時會完整掃描紀錄。之後每次重新開啟視窗，以及視窗開著時每 5 分鐘，只會重讀新增或有變動的檔案。結束 App 或關閉洞察開關就會清除快取。Gemini 只記錄你何時、在哪個資料夾用過，所以 token 與工具相關數字會顯示「未提供」。在設定中關掉開關後，視窗會回到啟用前的說明畫面。

## Codex 與 Gemini

- **Codex：** 登入過期時，會改用 Codex 工作紀錄（`~/.codex/sessions/`）裡最近一次的數字。尚未設定時顯示「這台 Mac 尚未設定」。
- **Gemini：** Revlimiter 每 5 分鐘執行一次 `agy usage --json`，不用開啟 Antigravity App。也可以用 `curl -fsSL https://antigravity.google/cli/install.sh | bash` 安裝 CLI。Gemini 卡片會提示你安裝、登入或更新 agy。

## Claude Code

在設定打開「顯示 Claude 用量」，再用一次 Claude Code。Revlimiter 每 30 秒檢查本機檔案，只有使用 Claude Code 時才會更新用量。狀態列沒有提供 Fable 每週額度或方案名稱。

**方案標籤。** 讀到有效用量時，Revlimiter 執行本機 Claude CLI（`claude auth status --json`），只取登入狀態與方案類型。標籤顯示目前 CLI 帳號的方案。歷史取樣沒有帳號識別資訊，可能包含其他帳號的用量。登出、CLI 無法使用、執行失敗、逾時或無法辨識方案時，卡片仍顯示用量，並隱藏方案標籤。

**百分比。** 每個時段各自取最新取樣往前 30 分鐘內的最高用量。持續取樣時，期中調降最多約 30 分鐘後會反映。

**一直沒出現？** 請確認帳號有訂閱、已信任專案資料夾，再檢查是否啟用 `disableAllHooks`、專案另設 `statusLine`，或自訂了 `CLAUDE_CONFIG_DIR`。自動安裝使用預設的個人設定目錄。

**檔案。** Revlimiter 讀取並修改 `~/.claude/settings.json`，在同一目錄備份為 `settings.json.before-revlimiter`（同名時加時間戳），把還原資料存入 `revlimiter-restore.json`，並安裝 `revlimiter-statusline.sh`。腳本查詢對話紀錄檔的修改時間，把輸入轉交原指令，並以工作階段 ID 為檔名，在 `~/Library/Application Support/Revlimiter/claude-usage/` 儲存格式版本、取樣時間和 `rate_limits`。Revlimiter 讀取這些檔案並更新 `active`。Claude 用量功能不讀取登入權杖，也不直接向 Anthropic 發出請求。

**手動清理。** 解除安裝前請先關閉開關。手動清理時，比對備份與現有設定，只還原原本的 `statusLine`（原本沒有就移除）。確認沒有指令引用腳本後，刪除腳本、還原檔與用量資料夾。備份可在不再需要時刪除。標記超過 24 小時沒更新，腳本就會停止記錄。

## 資料與網路

**網路。** Revlimiter 直接連線的主機如下。

- `chatgpt.com`（`/backend-api/wham/usage`），取得 Codex 用量。
- `api.github.com`（`/repos/stanleyoho/revlimiter/releases/latest`），每天檢查一次更新，可在設定中關閉。

**讀取的內容：**

- 僅在按下「回報問題⋯」時讀取 `~/Library/Logs/DiagnosticReports/` 裡的 Revlimiter 當機報告。
- `~/.codex/auth.json`。
- `~/.codex/sessions/` 工作紀錄（僅作備援）。
- 開啟「顯示 Claude 用量」時：`~/.claude/settings.json` 與 `~/Library/Application Support/Revlimiter/claude-usage/`。讀到有效取樣時，Revlimiter 也會從本機 Claude CLI 的 JSON 輸出讀取登入狀態與方案類型。狀態列腳本只查詢對話紀錄檔的修改時間，不讀取內容。
- 僅在開啟洞察時：`~/.claude/projects/`（Claude Code 工作紀錄）、`~/.codex/sessions/`（Codex 工作紀錄）與 `~/.gemini/antigravity-cli/`（Antigravity 歷史）。只會從中讀取時間戳記、token 數量、模型名稱、工具名稱與結果、專案資料夾、app 版本與壓縮標記；對話內容不會被保留或記錄。所有計算都在這台 Mac 上完成，只存在記憶體中，不會上傳，也不會寫入磁碟。
- Gemini 用量來自官方 `agy` 的標準輸出。Revlimiter 不讀取它的登入檔。

**寫入的內容：**

- 開啟「顯示 Claude 用量」時：`~/.claude/settings.json`、`~/.claude/settings.json.before-revlimiter*`、`~/.claude/revlimiter-restore.json`、`~/.claude/revlimiter-statusline.sh` 和 `~/Library/Application Support/Revlimiter/claude-usage/`。
- `~/Library/Application Support/Revlimiter/snapshots.json`：用量數字、標籤、重置時間與時間戳記。
- 自己的 UserDefaults：門檻、數字條位置、選單列顯示設定、警示狀態及更新檢查狀態（`claudeUsageEnabled`、`checkForUpdates`、`updateLastCheck`、`updateLatestVersion`、`updateLatestURL`、`updateDismissedVersion`、`updateNotifiedVersion`）。

官方 `agy` 自行連線到 Google，並在 `~/.gemini` 寫入自己的檔案。官方 Grok CLI 自行連線到 xAI，並在 `~/.grok` 寫入檔案（含紀錄檔）。Grok 的用量查詢沒有官方文件，CLI 改版可能失效。

另外會發送本機通知。

權杖（token）不會被記錄、儲存，也不會傳送到各服務自己的端點以外的任何地方。

它不會要求輔助使用、螢幕錄製或完整磁碟取用權限。

## 語言

Revlimiter 會依 macOS 偏好語言清單的順序，採用最先出現的英文或繁體中文（zh-Hant、zh-TW、zh-HK 都算繁體中文）；兩者都不在清單上時用英文。若只想改 Revlimiter，請到**系統設定 → 一般 → 語言與地區 → App**，加入 Revlimiter 並選擇語言，然後重新開啟 app。切換語言後，上次儲存的資料中的標籤可能會維持舊語言，直到下一次更新。

## 驗證下載檔

把同一個 Release 的 `.sha256` 檔放在 dmg 旁邊，執行下面的指令，並把 `1.2.0` 換成你下載的版本：

```sh
cd ~/Downloads
shasum -a 256 -c Revlimiter-1.2.0.dmg.sha256
```

檔案完整時會印出 `Revlimiter-1.2.0.dmg: OK`。標記為 `-rc` 的 Release 是測試版，一般使用請下載最新的正式版。

## 移除所有資料（DMG）

如果開過「顯示 Claude 用量」，請先在設定關閉。接著結束 Revlimiter、從應用程式刪除它，再執行：

```sh
rm -rf ~/Library/Application\ Support/Revlimiter
defaults delete io.github.stanleyoho.revlimiter
```
