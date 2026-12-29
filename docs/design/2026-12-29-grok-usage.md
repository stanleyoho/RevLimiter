# 支援 Grok 用量：開發規劃

- 日期：2026-12-29
- 狀態：Stanley 2026-12-29 確認，三題都照推薦

結論：可以支援。Grok 官方 CLI 能回報每週用量、重置時間和方案名稱，本機已用真實帳號取得，0% 與重置時間和 CLI 內的 `/usage` 畫面一致。

## 1. 要你決定的事

| # | 問題 | 推薦 | 理由與證據 | 其他選項與代價 |
|---|---|---|---|---|
| 1 | Grok 要在什麼時候出現？ | 裝了 Grok CLI 才自動出現；沒裝就完全不顯示 | 這是公開 App，不是每個人都用 Grok。Codex、Gemini 沒裝時會顯示提示卡，再加一張會更佔位置 | 一律顯示並提示安裝：沒用 Grok 的人都多一張空卡片 |
| 2 | 用一個沒寫進官方文件的查詢方法，可以接受嗎？ | 可以；失效時只有 Grok 卡片顯示錯誤，其他三家不受影響 | 官方的 `grok usage --json` 只在 Grok 的背景服務模式可用。1.0.92 與 1.0.122 在本機實跑都回 `can't show your plan's usage here yet` | 等官方指令在一般模式可用：現在看不到 Grok 用量，時間未知 |

選第 1 題推薦時要知道：設定裡關掉 Grok，和其他三家一樣只會從選單列與數字條隱藏；面板卡片、提醒和每 5 分鐘的查詢仍在。

## 2. 需求

- 要解決的問題：Stanley「有辦法也支援grok嗎」「我只想先支援grok」。目前只有 Claude、Codex、Gemini。
- 做完的樣子：已安裝並登入 Grok CLI 時，面板多一張 Grok 卡片（方案、每週用量、重置倒數），數字條與選單列多一個 Grok 數字，設定可以從選單列與數字條隱藏它，超過 80%／95% 會提醒。
- 不做：Grok 的洞察統計、Grok Build 桌面 App（原 Cursor）、瀏覽器 cookie、直接讀 `~/.grok/auth.json`、加購點數餘額、日後改用官方 `grok usage --json`（開放後另開任務）、其他 agent、push、發版。

## 3. 架構

做法和現有的 Gemini 一樣：App 定時執行官方 CLI，只取用量欄位（`Sources/UsageCore/Antigravity/AntigravityProvider.swift:26`）。差別是 Grok 要透過標準輸入送兩個 JSON-RPC 請求，現有 `ProcessCommandRunner` 固定把標準輸入接到空裝置（`Sources/UsageCore/IO.swift`），需要擴充。

```mermaid
flowchart LR
  P[定時輪詢] --> G[GrokProvider] --> C["官方 CLI：grok agent --no-leader stdio"] --> X[xAI 伺服器]
  C --> G --> R[用量解析] --> U[面板／數字條／選單列／提醒]
```

## 4. 流程圖

```mermaid
flowchart TD
  S[每 5 分鐘] --> I{找得到 grok？}
  I -- 否 --> H[清掉 Grok 舊資料，全部畫面不顯示]
  I -- 是 --> Q[送 initialize 與 _x.ai/billing]
  Q --> T{20 秒內有回應？}
  T -- 逾時、提早結束、斷網 --> K[暫時讀不到，稍後重試]
  T -- 有 --> A{回應內容}
  A -- 需要登入 --> L[提示在終端機執行 grok login]
  A -- 其他錯誤 --> K
  A -- 沒有這個方法或欄位不符 --> F[資料格式變了]
  A -- 有週期 --> O[顯示用量、重置時間、方案]
  A -- 沒有方案用量 --> N[Grok 目前沒有提供這個帳號的用量]
```

## 5. 規格細節

請求：`initialize`（`protocolVersion: 1`、空的 `clientCapabilities`）和 `_x.ai/billing`（空參數）。不建立對話、不送 prompt。

2026-12-29 實際回應（節錄）：

```json
{"config":{"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY","start":"2026-12-29T03:16:57.267+00:00","end":"2027-01-05T03:16:57.267+00:00"}},"subscription_tier":"SuperGrok"}
```

| 輸入 | 結果 |
|---|---|
| 有 `creditUsagePercent` | 顯示該百分比，限制在 0–100 |
| 沒有 `creditUsagePercent`、方案是 `SuperGrok`、現在落在有效週期內 | 0%（官方 `/usage` 同時間顯示 0%） |
| 沒有 `creditUsagePercent`、其他方案 | 「Grok 目前沒有提供這個帳號的用量」，不猜 0%（CodexBar 記載 SuperGrok Heavy 缺欄位代表未知） |
| 週期是每週 | 標籤「每週」 |
| 週期是每月 | 標籤「每月」，週期長度用回應的起訖計算 |
| 成功回應，但沒有週期資料（團隊、API key、無方案） | 「Grok 目前沒有提供這個帳號的用量」，不算錯誤 |
| 百分比不是數字、週期起訖無法解析或已過、不認得的週期類型 | 資料格式變了 |
| 錯誤 `-32000` 且訊息是 `Authentication required` | 提示執行 `grok login` |
| 錯誤 `-32601` | 資料格式變了 |
| 其他錯誤碼、逾時、斷網、行程提早結束、無法啟動、非 0 結束且沒有回應 | 暫時讀不到，稍後重試；保留上次數字並標示時間 |
| 沒有 `subscription_tier` | 照常顯示用量，不顯示方案 |
| 回應前後夾雜其他通知 | 只取 `id` 相符的回應 |

**「Grok 是否可用」只有一個判斷來源**：找得到執行檔。面板、設定開關、選單列、數字條、「是否全部隱藏」都用它。

| 情況 | 結果 |
|---|---|
| 沒裝 Grok | 視同隱藏；設定不列出開關。原本把其他服務全關掉的人，升級後仍顯示 RL 圖示，不會變成 `AI –` |
| 執行中移除 Grok | 下一次查詢（5 分鐘內）清掉 Grok 狀態與已存快照 |
| 移除後重開 App | 不還原舊數字 |
| 後來才安裝 | 5 分鐘內自動出現 |

- 執行檔：依序找 `~/.grok/bin/grok`、`~/.local/bin/grok`、`/opt/homebrew/bin/grok`、`/usr/local/bin/grok`。
- 環境：`GROK_DISABLE_AUTOUPDATER=1`，工作目錄 `/`。拿到用量後關閉標準輸入，等它自己結束；逾時才結束本次啟動的行程。寫入端要避免 SIGPIPE（例如設 `F_SETNOSIGPIPE`），否則 CLI 提早結束時可能讓整個 App 一起結束。
- 與 Gemini 相同：間隔 5 分鐘、660 秒沒更新才算過期、重開 App 不沿用上次的下次查詢時間。
- 顏色 `#4AA3DF`；圖示用 Grok 標誌。
- 會改到：`Sources/UsageCore/Grok/`（新）、`IO.swift`、`Model.swift`、`Display/DisplayModel.swift`、`Polling/`、`Insights/InsightsModels.swift`、`Sources/Revlimiter/`（`AppModel`、`Palette`、`MenuBarLabel`、`PanelView`、`SettingsView`）、`Resources/`（圖示、兩語字串）、`Tests/`、`README.md`、`README.zh-TW.md`、`DESIGN.md`、`CONTRIBUTING.md`。既有測試 `ModelTests.swift:26`、`ClaudeTests.swift:164-166` 寫死三家，要跟著改。

## 6. 畫面示意

用試做版程式畫出，Codex、Gemini、Grok 都是當時的真實數字；沒有放 Claude 只是因為示意用的資料檔不含它。排版沿用現有卡片，沒有新樣式。

![面板](2026-12-29-grok-usage-panel.png)

![數字條](2026-12-29-grok-usage-pill.png)

- 沒登入：卡片顯示「請在終端機執行 grok login 登入」。
- 沒安裝：不顯示 Grok（第 1 節第 1 題）。

## 7. 開發文件

- 兩語 README：支援清單、安裝與登入步驟、隱私段（App 執行官方 `grok` CLI，由它連到 xAI；不讀登入檔；CLI 會寫入 `~/.grok`）、商標聲明。
- `CONTRIBUTING.md`：比照 Gemini 加 Grok 手動驗收步驟。
- `DESIGN.md`：色票與「時間刻度」加 Grok。
- 建置與發佈方式不變。

## 8. 工作拆分

| Batch | 任務 id | 類型 | 做什麼 | 前置依賴 | 預計觸碰 | 驗收例子 |
|---|---|---|---|---|---|---|
| A | rl-grok-usage | UI、CLI | 第 5 節全部，一支做完 | 無 | 第 5 節清單 | 打開面板看到 Grok 卡片，數字和 `grok` 的 `/usage` 相同 |

`rl-threshold-midreset` 只動提醒邏輯，不影響這支。

## 9. 驗收與風險

- 驗收：第 5 節兩張表每列一個測試，含「子行程立刻結束時 App 不會跟著結束」；全套測試通過；真實帳號的百分比、重置時間、方案和 `/usage` 畫面一致；執行 10 次沒有殘留行程；執行中移走執行檔、移走後重開，面板、數字條、選單列、設定都不出現 Grok；兩語、深淺色截圖。
- 成本（實測 3 次，模擬 App 的環境）：0.66–0.77 秒拿到答案，1.5–1.6 秒結束，CPU 約 0.25 秒，記憶體峰值 96 MB。
- 風險：
  - 非 0 的格式已驗證：2026-12-29 11:41 真實回應為 `creditUsagePercent: 1.0`。
  - **月方案、團隊、API key 帳號沒有實測**，手上只有每週個人方案；官方文件列有這些狀態，規則照文件推定。
  - **CLI 會寫紀錄檔。** 每次查詢讓 `~/.grok/logs/unified.jsonl` 增加約 8 KB，每 5 分鐘一次約每天 2.4 MB。設 `GROK_LOG_FILE=/dev/null` 實測仍增加 8,364 bytes，擋不掉；CLI 會不會自動清理未驗證。
  - **登入過期時 CLI 會清掉自己的登入檔**，要重新 `grok login`。這是 CLI 本身的行為，實測發生過一次。
  - **查詢方法沒有官方文件**，改版可能失效；失效時顯示訊息，不影響其他三家。
- **xAI 使用條款未查到**：`https://x.ai/legal/terms-of-service` 以 `curl` 讀取回 403。發版前要用瀏覽器讀過，確認定時執行官方 CLI 沒有限制。
- 自動更新：實測舊版 1.0.92 設了 `GROK_DISABLE_AUTOUPDATER=1` 後沒有更新；沒設時自動更新到 1.0.122。
- 還原：revert 合併 commit；舊版 App 有備份。
- 需要另外授權：push 與發版。

## 10. 紅隊結果

紅隊 1 位（事實與邊界合併）：必改 5 項，全部成立、已修；可改 7 項，已修 7 項；沒有要你裁決的分歧。
