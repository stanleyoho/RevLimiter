# Developer ID 簽章與 Apple 公證：開發規劃

- 日期：2026-12-25 ｜ 專案：`/Users/stanley/stanley-project/ai-usage-menubar`（Revlimiter）｜ 任務檔：`/Users/stanley/stanley-project/tasks/2026-12-25-rl-notarization.md`
- 狀態：已確認（2026-12-25，Stanley：「都照推薦，開工」）

結論：從 1.1.1 起，發佈流程自動用你的 Developer ID 簽章並送 Apple 公證。新使用者第一次開啟時不用再進系統設定按「強制打開」。你要做的是註冊、付款、建立憑證與金鑰（第 7 節），其餘由我做；程式部分不用等帳號，可以先做。

## 1. 要你決定的事

| # | 問題 | 推薦 | 理由與證據 | 其他選項與代價 |
|---|---|---|---|---|
| D1 | 用個人還是公司名義註冊？ | 沒有已登記的公司就用**個人** | 你說之後其他 App 也要上架，這個選擇會一起影響：App Store 的賣家名稱，個人會顯示**你的法定姓名**，公司會顯示公司名稱 [S1][S2]。Developer ID 憑證也會帶註冊名稱，任何人都能從 App 的簽章讀到 | 公司：要有法人資格、D‑U‑N‑S 編號、公開網站、公司網域的 email，商號或品牌名不收 [S1]；審核步驟較多。先個人、之後要轉公司，需聯絡 Apple 處理 [S2]，所需時間未查證 |
| D2 | 在哪裡簽章和公證？ | **GitHub Actions**（沿用現在推標籤就發佈的流程） | 不必每次用你的 Mac 手動做。憑證與金鑰存成 GitHub 加密 secret，只給 `v*` 標籤的發佈工作用 | 只在你的 Mac 簽：私鑰不離開電腦，但每次發佈都要你的 Mac 在場，現有流程也要拆成兩段 |
| D3 | 第一個公證版放什麼？ | **1.1.1 只加簽章與公證**，不混入其他修改；驗收全過就 push 並公開發佈 | 出問題時容易判斷原因 | 和後續小修一起發：少發一版，但要多等小修做完 |

## 2. 需求

- **問題**：現在的 App 只有 ad-hoc 簽章。2026-12-25 在你的 Mac 實測，`spctl` 對 `/Applications/Revlimiter.app` 回 `rejected`，要手動放行才能開。
- **做完的樣子**：從 GitHub 或 Homebrew 裝好後直接打開，只會看到 macOS 一般的「這是從網路下載的 App，要打開嗎」，按「打開」就能用。
- **不做**：上架 Mac App Store、App 內自動更新、送 Homebrew 官方倉庫（另有知名度門檻）、替 1.1.0 以前的版本補公證、其他 App 的上架流程。

## 3. 架構

| 項目 | 現在 | 改動後 |
|---|---|---|
| 簽章 | `scripts/bundle.sh` 用 `codesign --sign -` | 本機開發照舊；發佈時由 `scripts/package.sh` 用 Developer ID 重新簽，加上 hardened runtime 和時間戳記（公證的必要條件 [S3]） |
| 公證 | 只有 TODO（`scripts/package.sh:55`、`release.yml` 的 Route A 佔位） | App 與 DMG 各送一次，通過後把票證附進檔案 |
| 檢查 | `verify-release.sh` 要求 `Signature=adhoc` | 1.1.1 起（含測試版）要求 Developer ID、你的 Team ID、hardened runtime、時間戳記、票證、Gatekeeper 通過；1.1.0 以前照舊檢查 ad-hoc |
| 說明文字 | README、發佈說明、Homebrew 提示都寫「未公證」 | 改成現況；1.1.0 以前的放行步驟留一小段 |

```mermaid
flowchart LR
  T[推 v1.1.1 標籤] --> C[GitHub Actions：測試、編譯]
  S[(GitHub secrets：憑證、公證金鑰)] --> P
  C --> P[簽章並打包]
  P <--> A[Apple 公證服務]
  P --> R[GitHub Release]
  R --> H[Homebrew tap]
  R --> U[使用者直接打開]
  H --> U
```

App 和 DMG 都附票證，是因為使用者會把 App 從 DMG 拖出來；兩邊都附，沒有網路時 Gatekeeper 也能確認 [S4]。

## 4. 流程圖

```mermaid
flowchart TD
  A[推標籤] --> B{測試通過?}
  B -- 否 --> X[停止，不發佈]
  B -- 是 --> C{5 個 secret 都在?}
  C -- 否 --> X
  C -- 是 --> D[建立臨時鑰匙圈，匯入憑證]
  D --> E[簽 App，送公證]
  E --> F{Apple 回 Accepted?}
  F -- 拒絕 --> L[印出 Apple 的錯誤紀錄] --> K
  F -- 超過 1 小時 --> K[刪除臨時鑰匙圈與金鑰檔] --> X
  F -- 是 --> G[附票證，做 DMG，簽章並公證 DMG]
  G --> I{DMG 通過?}
  I -- 否 --> L
  I -- 是 --> J[算 sha256，刪除鑰匙圈與金鑰檔]
  J --> M[verify-release.sh 檢查]
  M -- 不過 --> X
  M -- 全過 --> N[公開 GitHub Release] --> H{Homebrew 更新成功?}
  H -- 是 --> Z[完成]
  H -- 否 --> Y[用已發佈的 sha256 單獨補跑，不重跑整個工作]
```

簽章、公證、檢查任一步失敗都不會公開，使用者仍拿到上一個版本。Homebrew 是公開之後才更新，失敗時只補這一步；重跑整個工作會重新打包，sha256 可能不同（推論）。

## 5. 規格細節

**GitHub 設定**：建立 `release` environment，只允許 `v*` 標籤使用；5 個 secret 放在裡面，由你用指令直接輸入，不貼到對話。

| secret | 內容 |
|---|---|
| `DEVELOPER_ID_P12_BASE64` | Developer ID Application 憑證與私鑰（`.p12` 轉 base64） |
| `DEVELOPER_ID_P12_PASSWORD` | `.p12` 的密碼 |
| `NOTARY_KEY_P8` | App Store Connect **Team** API key。Apple 網頁寫 Individual key 不能用於公證 [S5]，`notarytool` 說明卻寫可以，採較保守的 Team key |
| `NOTARY_KEY_ID`、`NOTARY_ISSUER_ID` | 金鑰編號、發行者編號 |

Team ID 不是秘密（簽章裡就看得到），寫在 repo 內供檢查比對。

**規則**

| 情況 | 結果 |
|---|---|
| 推標籤但缺 secret | 發佈失敗並寫出缺哪個；不會退回 ad-hoc 簽章偷偷發佈 |
| 本機跑 `scripts/bundle.sh`、`swift test` | 和現在一樣，不需要憑證 |
| 本機跑 `scripts/package.sh` | 預設仍做 ad-hoc DMG，並印「不可發佈」；CI 用明確參數開啟簽章與公證，開啟後缺任何值就失敗 |
| 用 `verify-release.sh` 檢查舊版 | 依版本號判斷：1.1.0 以前要求 ad-hoc，1.1.1 起一律要求公證，不提供「兩種都接受」的選項 |
| 公證等超過 1 小時 | 失敗，不公開；到 Actions 重跑。Apple 文件寫通常不到 1 小時 [S4] |
| 公證被拒 | 印出 `notarytool log`，不公開 |
| 公證通過但有警告 | 紀錄一律印出來，驗收時檢查 |
| 失敗或取消 | 臨時鑰匙圈與金鑰檔都要刪；secret 只給需要的步驟，不給第三方 action |
| sha256 | 附完票證後才算；附票證會改變檔案 |

**hardened runtime 是否影響功能**：App 沒有連結系統以外的函式庫（`otool -L` 查過）。我用 ad-hoc 簽章加 hardened runtime（不是 Developer ID，這台 Mac 還沒有憑證）簽一支小程式，它能啟動 `agy` 並讀到用量，指令與輸出在任務檔。因此預計不需要例外權限。完整 App 的畫面、通知和登入項目尚未驗證，由測試版驗收。

**會改到的檔案**：`scripts/package.sh`、`scripts/verify-release.sh`、`scripts/release-notes.sh`、`scripts/make-cask.sh`、`scripts/test-verify-release.sh`、`scripts/test-cask.sh`、新增 `scripts/test-package-signing.sh`、`.github/workflows/release.yml`、`.github/workflows/ci.yml`、第 7 節的文件。Swift 程式不改。

## 6. 畫面示意

App 畫面不變。使用者第一次開啟的差別：

| 現在 | 改動後 |
|---|---|
| 「無法驗證」→ 按完成 → 系統設定 → 隱私權與安全性 → 強制打開 → 輸入密碼 → 打開 | 「從網路下載的 App」→ 打開 |

## 7. 開發文件

**你要做的事**（畫面名稱取自 Apple 文件，我沒有帳號可以實際走一遍；做到時我會陪你逐步核對）

1. Apple 帳號開啟雙重認證，姓名用法定姓名；用暱稱或公司名會延誤審核 [S1]。
2. 到 developer.apple.com/programs/enroll 註冊並付款，每年 99 美元，實際以當地幣別顯示 [S1]。個人註冊要用**自己的**信用卡 [S2]。
3. 在這台 Mac 的 Xcode 建立 **Developer ID Application** 憑證，不是 Developer ID Installer。用開發者網站建立要另外產生憑證要求檔（CSR），只當備案。個人帳號的你就是 Account Holder [S6]。
4. 從「鑰匙圈存取」把憑證連同私鑰匯出成 `.p12`，設一組密碼，自己另外保存一份。
5. 到 App Store Connect 申請 API 使用權，建立一把 **Team key**。`.p8` 只能下載一次 [S5]。角色選 Developer，Apple 的角色表列它可以公證 [S7]；實際送件還沒測。
6. 用我給的指令把 5 個值存進 GitHub secret。

**文件更新**

| 文件 | 改什麼 |
|---|---|
| `README.md`、`README.zh-TW.md` | 「第一次開啟」改成一般開啟，標題保留（舊版發佈說明會連到這裡），並連到常見問題裡 1.1.0 以前的放行步驟 |
| `CONTRIBUTING.md` | 發佈步驟、secret 設定、憑證到期或外洩時怎麼處理；測試步驟裡的放行指示也要改 |
| `CHANGELOG.md` | 1.1.1 |
| `docs/launch/posts-en.md`、`docs/launch/posts-zh-TW.md` | 拿掉「未經公證」 |

`CONTRIBUTING.md` 跟腳本一起合併。README 與推廣文案等測試版驗收通過後，才和 CHANGELOG 日期一起合併，接著馬上發 1.1.1，避免 README 說已公證、下載到的卻還是 1.1.0。

## 8. 工作拆分

| Batch | 任務 id | 類型 | 做什麼 | 前置依賴 | 預計觸碰 | 驗收例子 |
|---|---|---|---|---|---|---|
| A | `rl-notarize-pipeline` | CLI、文件 | 第 5 節的腳本、CI 與文件；用假的簽章與公證工具測每條失敗路線。腳本和對外文字分成兩個 commit 範圍，做完審查後**先不合併** | 無，現在可做 | `scripts/`、`.github/workflows/`、文件 | 缺 secret、公證被拒、逾時都不會產生可發佈的檔案 |
| A | （你） | — | 第 7 節的 6 步 | 無 | Apple 帳號、GitHub secret | `gh secret list --env release` 看得到 5 個名稱 |
| B | `rl-release-1-1-1` | CLI | ① 合併腳本與 CI，發 `v1.1.1-rc.1` ② 在你的 Mac 驗收 ③ 合併 README 等對外文字 ④ 發 1.1.1 | A 的兩項 | 標籤、Release、tap | 1.1.1 下載後直接能開 |

## 9. 驗收與風險

**測試版驗收（公開正式版之前）**
1. `scripts/verify-release.sh --version 1.1.1-rc.N` 全過。App 用 `spctl -a -vv -t execute`，來源要是 `Notarized Developer ID`；App 和 DMG 各跑一次 `stapler validate`。
2. 用瀏覽器下載 DMG，不清除隔離標記，直接打開；不需要進系統設定。
3. 升級：在 `/Applications` 的 1.1.0 上覆蓋測試版（先備份設定），檢查開機啟動、通知、設定、懸浮數字條，三家用量都更新，執行 60 秒沒有當機。做完還原成 1.1.0。
4. 公證紀錄沒有錯誤，警告逐條確認。

**正式版驗收**
5. `scripts/verify-release.sh --version 1.1.1 --source curl` 全過；`--version 1.1.0` 也仍然全過。
6. 用 Homebrew 從 1.1.0 升級到 1.1.1，再查一次第 3 項的內容。

**風險與還原**

| 風險 | 處理 |
|---|---|
| 憑證外洩 | 有人能用你的名義簽 App。撤銷憑證後，用它簽的 App 不能再安裝，**已安裝的也會打不開** [S6]，所以要用新憑證重發 |
| API key 外洩 | Team key 不限單一 App，會碰到你之後上架的其他 App [S5]。用最低可行角色，並且只給這個 repo；外洩時單獨撤銷，不影響已發佈的版本（後半句未實測） |
| 會員到期 | 已發佈的 App 仍可下載和執行；憑證到期後要有會員資格才能簽新版 [S6] |
| 簽章身分改變 | macOS 可能要求重新允許通知或開機啟動，未驗證。測試版驗收第 3 項會檢查，需要時寫進發佈說明 |
| 1.1.1 有問題 | 在 tap 用 `git revert` 退回 1.1.0（現有 `publish-cask.sh` 會略過較舊版本，不能用），GitHub 把 Latest 改回 1.1.0，再發修正版。`git revert` 已在暫存複本演練，會連同版本與提示文字一起退回；正式 repo 沒試過。這只影響之後安裝的人，已裝 1.1.1 的要等修正版 |

**確認後代表你同意**：建立 `release` environment、把 1.1.1 相關 commit push 到 main、公開發佈 `v1.1.1-rc.N` 測試版與 `v1.1.1`、更新 Homebrew tap、在你的 Mac 換成 1.1.1。付款、憑證和 secret 一律由你操作。

**來源**（2026-12-25 讀取）
- [S1] https://developer.apple.com/programs/enroll/
- [S2] https://developer.apple.com/help/account/membership/program-enrollment/
- [S3] https://developer.apple.com/documentation/security/resolving-common-notarization-issues
- [S4] https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- [S5] https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api
- [S6] https://developer.apple.com/help/account/certificates/create-developer-id-certificates/ 、 https://developer.apple.com/support/certificates/
- [S7] https://developer.apple.com/help/account/access/roles/

## 10. 紅隊結果

2 位審查。必改提出 7 項，合併重複後 6 項，全部成立並已修：合併順序、Homebrew 退版做法、升級檢查的時機、舊版驗證、公開後失敗的走法、hardened runtime 測試的說法。可改 8 項也已處理。剩餘分歧：無。
