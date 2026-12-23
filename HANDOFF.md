# HANDOFF

給接手的 Claude Code session。最後更新：2026-12-23。目前版本：`v2` 分支 **2.0.0+204**（Beta）；`main` **1.12.2+203**。

這份只放「現在」需要知道的事。各功能的校方系統細節在 [docs/feature-notes.md](docs/feature-notes.md)，逐版紀錄在 [docs/archive/version-history.md](docs/archive/version-history.md)，架構規則在 [docs/android-flutter-architecture.md](docs/android-flutter-architecture.md)。

## 2.0 Beta（`v2` 分支）

- 嘗試 Material 3 Expressive，可隨時反悔：2.x 只進 `v2`，`main` 維持能發版的 1.12。`main` 的修正要併進 `v2`，不要反過來。Play 的 versionCode 只能遞增，退回 1.x 要用更高的 versionCode 重發。
- 規則：藍色只用在操作與選取，選取一律是實心 accent 配 onAccent；固定品牌藍，不用動態取色；同組項目用 `NiuGroup`／`NiuSegmented`（外角大、內角小、間距 3）；標題用 `NiuSection`；圖示用填滿的 rounded，線框只留給未選取狀態。
- 顯示保存資料的頁面：`NiuSyncStatus` 放內容最上方一次，標題列最右邊放重新整理，並支援下拉更新。

## 專案概況

- NIU-Life：國立宜蘭大學的非官方 Android 校園 App，Flutter 寫，原生部分用 Kotlin。使用者是 Android 版維護者；iOS 版由 Qian 維護（[qian403/NIU-app](https://github.com/qian403/NIU-app)），兩邊功能與設計保持一致。描述專案時不要說 Android 版「參考」iOS 版。
- 程式在 `mobile/`，applicationId `me.windless.niulife`，minSdk 26，targetSdk 36。
- 沒有自己的後端：
  - 校務功能直接連學校系統（ccsys/ccsys1、acade、euni＝M 園區、sso、ms＝信箱、webpacx＝圖書館）。
  - 兩個 App 共用的公開資料在 **[NIU-Life/data](https://github.com/NIU-Life/data)**，發布在 **https://api.niu-life.app/v1/**（見下方「共用資料」）。
  - 致謝名單 `app-content/credits.json` 仍由本 repo 提供（GitHub raw）。

## 每次改完的固定流程（使用者要求，不用再問）

在 `mobile/` 底下：

1. `set -o pipefail; bash tool/verify.sh`：校曆同步、工具版本、架構檢查、DOM fixtures、`dart format`、`flutter analyze`、`flutter test`（目前 650 多項）。
2. commit 到 `main` 並 push。
3. 使用者看得到的改動，或比較大的調整：`pubspec.yaml` 的 patch 版號和 build number 各加一，發到 Play internal（見下節）。

**不要在本地建 debug APK**：不跑 `flutter build apk --debug`、`check_apk.py`、`smoke_android.py`、`publish_preview.py`，使用者要求時才用。Kotlin 只要編譯或跑單元測試時，用 `cd android && ./gradlew :app:compileDebugKotlin` 或 `:app:testDebugUnitTest`。發版指令整串用 `set -e`，避免驗證失敗後仍然 commit／push。

## Release 與 Play

- Upload key、`key.properties`、Firebase 的 `google-services.json` 都在 repo 外的設定資料夾（位置記在本機 memory），可用 `NIULIFE_KEY_PROPERTIES`、`NIULIFE_GOOGLE_SERVICES` 改路徑。找不到 upload key 時，release APK 會退回 debug 簽章，但 **`bundleRelease` 會直接失敗**，不會產生用 debug key 簽的上傳檔。已啟用 Play 應用程式簽署。
- 上傳流程：`flutter build appbundle --release`（不要和 `flutter test` 同時跑：test 會改寫 `GeneratedPluginRegistrant.java`），再用 google-play-developer MCP 依序 `edits_insert` → `bundles_upload` → `tracks_update`（internal，status `completed`）→ `edits_commit`。release 名稱用 `X.Y.Z (versionCode)`，附一句 zh-TW 版本說明。
- 正式版由使用者在 Play Console 推（Claude 推 production 會被擋，屬正常）。審查中的正式版在 API 也顯示 `completed`，不能拿來判斷已上線，以使用者說的為準。送審後到審核結束前不要再提交新的正式版。
- 軌道現況：
  - **正式版：1.6.1**（2026-12-21 使用者確認）。1.9.2 以前的版本 SSO 登入都會 403 `UNSUPPORTED_BROWSER`，正式版要盡快升到 1.9.6 以上。
  - internal：**2.0.0 (204)**（2026-12-24，2.0 Beta，從 `v2` 建置）。
- 版本說明（使用者 2026-10-05 要求）：internal 只寫**這一版**改了什麼，沒有使用者看得到的改動就寫「內部調整，功能沒有變化」；正式版寫「從上一個正式版到現在的所有改變」，由使用者貼上。**Play 每種語言上限 500 字。**
- **下一個正式版的說明草稿**（1.6.1 之後的累計改動，約 460 字）：
  ```
  【新功能】
  ・新增「選課試排」：查下學期每門課的時間、教室與學分，排出不衝堂的課表，可以用 QR Code 或連結分享
  ・新增「教學評量」：列出每門課填了沒，教師教學評量與教學助理問卷都能在 App 裡直接作答
  ・新增「獎助學金」：查詢學校公告的獎助學金，以及自己的申請、學雜費減免與就學貸款紀錄
  ・新增「停車位申請」：查看機車、汽車車位與申請進度，申請、續約與繳費單直接在 App 開啟（在「小工具」裡）；桌面快捷列也加上停車位
  ・新增 App 公告推播：重要消息與學校系統異動會直接通知，可在通知設定關閉
  ・郵件包裹移到「小工具」
  ・課表上方顯示學期第幾週，每門課可以設定上到第幾週或哪一天
  ・上課提醒和小工具的學期日期會跟著學校行事曆
  ・選課試排可以從照片匯入同學的 QR Code
  ・館藏查詢可以掃描書本條碼
  【修正與優化】
  ・配合學校系統更新，修正登入顯示 HTTP 403（瀏覽器版本過舊）
  ・學校登入系統之後再更新時，App 會自動改用手機瀏覽器連線；仍無法登入時會提示更新
  ```
- **商店完整說明草稿**（1.9.6 推上正式版後由使用者更新）：簡短說明建議「宜大生的校園 App：課表、M 園區、成績、選課試排、教學評量，一個 App 搞定。」完整說明：
  ```
  宜大生的校園 App。課表、M 園區、成績、校園信箱、選課試排，用學校帳號登入就能全部搞定，不用再開一堆網頁。

  【這學期新功能】
  ・選課試排：查下學期每門課的時間、教室、學分與人數，排出不衝堂的課表，用 QR Code 或連結分享給同學
  ・教學評量：每門課填了沒一目了然，教師教學評量與教學助理問卷直接在 App 作答
  ・獎助學金：學校公告的獎助學金依截止日排好，還能查自己的申請、學雜費減免與就學貸款
  ・停車位申請：機車、汽車車位與申請進度，續約與繳費單直接開啟

  【今天的課，一眼就知道】
  ・首頁顯示今天的課、時間與教室，點一下就開啟 M 園區課程
  ・完整週課表、桌面小工具、上課前提醒與上課中通知
  ・課表可以做成桌布，或用 QR Code 和同學交換

  【M 園區】
  ・所有課程公告集中看，新的標成未讀
  ・待繳作業依截止時間排好，顯示還剩多久
  ・上傳作業前先檢查檔案，測驗可以直接在 App 作答
  ・掃描點名 QR Code，快速完成點名

  【成績與畢業門檻】
  ・期中、學期與歷年成績，GPA 與排名
  ・畢業學分、外語、體適能與多元學習時數進度
  ・離線也能看上次的成績與在學證明

  【校園信箱】
  ・收信、寫信、回覆、轉寄與附件，搜尋與整理信件

  【請假與活動】
  ・線上請假、上傳證明、查看簽核進度
  ・校園活動報名、修改與取消，報名的活動會提醒

  【圖書館】
  ・入館 QR Code 與借書條碼
  ・研究小間、討論室與設備預約

  【更多】
  ・在學證明、郵件包裹、館藏查詢、校園地圖、行事曆、午餐吃什麼
  ・作業死線、重要日期與 App 公告通知，可以個別開關
  ・支援深色模式

  【關於 NIU-Life】
  NIU-Life 為個人開發的非官方 App，與國立宜蘭大學沒有隸屬或合作關係。帳號密碼只用來登入學校系統，不會傳給我們。
  原始碼以 AGPL-3.0 授權公開：
  Android：https://github.com/windlessme/niu-app-android
  iOS：https://github.com/qian403/NIU-app
  ```

## 共用資料（NIU-Life/data，2026-12-23 起）

- 公開 repo **NIU-Life/data**（GitHub org NIU-Life，使用者是 admin，Qian 是成員）。內容：校曆 `calendar/`、選課資料 `courses/`、公告 `announcements/`、校園地圖 `campus-map/`（含產生器）、學校系統監控 `school-monitor/`。
- 推到 `main` 時，`Publish` workflow 先驗證，全部通過才用 GitHub Pages 發布到 **https://api.niu-life.app/v1/**。DNS 是 Cloudflare 的 `api` CNAME → `niu-life.github.io`，**必須維持「僅 DNS」（灰色雲朵）**，否則 GitHub 無法續約憑證。
- 公告推播（`Push announcements`，repo secret `FCM_SERVICE_ACCOUNT`）和學校系統監控（`School monitor`，每兩小時）都在那個 repo 跑。監控結果發布在 `/v1/status/school.json`，狀態存在 `monitor-state` 分支。**iOS 目前沒有接 FCM**，推播只有 Android 收得到。
- App 讀 `PublicData`（`lib/core/network/public_content.dart`）：先讀 api.niu-life.app，失敗再退回舊的 GitHub raw 網址。
- **舊版 App 還在讀舊網址**：Android 1.9.x 以前讀本 repo 的 `course-data/`、`app-content/announcements.json`；iOS 讀 `qian403/NIU-app` 的 `calendar-data/`，也讀本 repo 的 `course-data/`。本 repo 的 `Mirror shared data` workflow 每三小時從 NIU-Life/data 複製回這些路徑，順便更新 App 內建的校園地圖與校曆。**這些鏡像不要直接改**，改正本。
- 致謝名單（`credits.json`）不搬，兩個 App 各自維護。

## 慣例

- 回覆一律用**繁體中文**。
- 對外窗口一致：聯絡信箱 **hi@niu-life.app**；隱私權政策 **https://niu-life.app/privacy**（三方共用，唯一來源是 niu-life-site 的 `src/content/privacy.md`；App 內「設定 → 隱私權」是摘要）；網站 https://niu-life.app/，下載連結 https://niu-life.app/download；問題回報表單 https://forms.gle/2ok6fydShrfe6PHr5。
- 查詢類畫面不要加「以學校為準」「資料來源」這類免責文字。
- commit 結尾要加 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`。
- **專案 ID、服務帳戶、金鑰位置、主機位址都不寫進 repo**，只記在本機 memory。Play 審查用示範帳號的密碼也不寫進 repo，repo 只存它的 SHA-256。

## 重要決策

- **不架後端。** 需要遠端內容時用靜態 JSON（現在是 NIU-Life/data），加上 App 內建的離線版本和 revision 號碼。
- **In-App Updates 只用彈性更新。** 同一個 versionCode 只問一次；只有從 Play 安裝的 release 版才檢查。
- **通知功能對齊 iOS，不多做。** 例如假日也不會略過上課提醒，提醒時間固定 10 分鐘。
- **狀態管理不全面改 Riverpod**（2026-12 refactor 決定）：畫面的載入狀態用 `AsyncLoader`／`NiuAsyncBuilder`，Riverpod 只管校曆資料來源。
- Play 主題圖片（1024×500）用 App 的淺色配色：漸層 `#F2F3F7` 到 `#E5EEFC`，標題 `#15171C`，強調色 `#0A62D0`。

## 不做的功能

- 分享 App 的 QR Code（2026-10-04 決定）。
- **代點名**（掃描點名後幫其他同學點名）：不做，不要再提或規劃。
- 公車到站資訊。
- UX 檢視第 3、4、5 項（M 園區課程代碼、首頁姓名出現兩次、今天課上完後的顯示）：維持現狀，不要再提。
- M 園區網頁的背景自動登入：1.0.18 試過後拖慢課程讀取，1.0.19 已還原，不要再用同樣做法（見 feature-notes）。

## 尚未驗證／已知事項

- **2026-12 refactor（1.10.0–1.11.0）只用自動測試驗證過**：登入後分給 M 園區、活動、圖書館、信箱的帳密（`CredentialFanout`）、教務頁面的讀取與登入恢復（`PortalController`、`PortalSessionBridge`）、隱藏 WebView 的設定統一（`hidden_page.dart`）、示範模式工廠，都需要用真實帳號在實機上走一次：登入 → 課表／成績／畢業門檻 → M 園區 → 活動報名 → 信箱 → 圖書館 → 登出。
- 測驗原生作答（1.0.37）沒在真實測驗上測過，只用 jsdom 和示範模式驗證。
- 通知、In-App Updates 沒在實機上測過。In-App Updates 要兩個不同 versionCode 的 internal build 才測得出來。
- 校園信箱的真實帳密登入、驗證碼辨識率、寄信、附件上傳、搬移和刪除；圖書館真實帳密登入；請假節次表頭；課表交換和 iOS 實機互掃：都還沒在實機上測過。
- M 園區網頁自動登入金鑰同一使用者 6 分鐘只能取一次，第二次起會落到登入頁。要處理前先跟使用者討論做法。
- 郵件包裹偶爾沒有自動查詢（2026-10-04 觀察到一次，之後重現不出來；細節見 feature-notes）。
- 開發用伺服器的 IP 可能被 acade／ccsys 擋了（2026-12-21 爬選課資料約 1700 個請求之後）。之後爬課程資料要放慢速度，或改在 GitHub Actions 上跑。

## 可以接著做的事

1. **用真實帳號驗收 1.10.x**（見上一節第一點），沒問題再考慮推正式版。
2. **請 Qian 讓 iOS 改讀 api.niu-life.app**：校曆、選課、校園地圖（iOS 的 `renguan.json` 還是舊版），並在 `qian403/NIU-app` 加校曆的鏡像 workflow，或等 iOS 新版普及後停止更新舊路徑。
3. **網站改讀 api.niu-life.app 的校園地圖**：niu-life-site 的 `scripts/sync-campus-map.mjs` 目前從本 repo 複製。
4. **學校系統異常提示**：`/v1/status/school.json` 已經發布，App 還沒有讀。
5. **校園地圖遠端更新**：App 只用內建地圖，地圖改了仍要發新版。`campus-map/index.json` 有各檔的 SHA-256 可以用來判斷要下載哪些。
6. **CI 發版**：需要把 upload key 放進 GitHub secrets，要使用者決定；目前在本機建置再用 MCP 上傳。
7. **平板優化第二階段**：校園信箱、M 園區、請假紀錄改左右分欄；製作 7 吋與 10 吋平板商店截圖。
8. **校園地圖內容**：繼續補大樓（產生器在 NIU-Life/data 的 `campus-map/generators/`）、指北針；之後串接校務系統的「教師／教室／班級課表查詢」，在地圖上查教室課表、標示空教室。
