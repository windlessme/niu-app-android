# HANDOFF

給接手的 Claude Code session。最後更新：2026-12-21。目前版本：**1.9.7+197**。

## 專案概況

- NIU-Life：國立宜蘭大學的非官方 Android 校園 App，用 Flutter 寫，原生部分用 Kotlin。使用者是 Android 版維護者；iOS 版由 Qian 維護（[qian403/NIU-app](https://github.com/qian403/NIU-app)），兩邊功能與設計保持一致。描述專案時不要說 Android 版「參考」iOS 版。
- 程式在 `mobile/`，applicationId 是 `me.windless.niulife`，minSdk 26，targetSdk 36。
- 沒有自己的後端：
  - 直接連學校系統（ccsys/ccsys1、acade、euni＝M 園區、sso）。
  - 從 GitHub raw 讀公開資料：`app-content/credits.json`（本 repo）、行事曆 `calendar-data/`（目前讀 **qian403/NIU-app**）。
- 架構說明：`docs/android-flutter-architecture.md`、`mobile/lib/core/platform/README.md`。

## 每次改完的固定流程（使用者要求，不用再問）

在 `mobile/` 底下執行：

1. `set -o pipefail; tool/verify.sh`，包含 calendar/toolchain/分層/DOM 檢查、`dart format`、`flutter analyze`、`flutter test`，目前 540 項測試。
2. 把 `pubspec.yaml` 的 patch 版號和 build number 各加一。
3. commit 到 `main`，**push 到 origin main**。
4. `flutter build appbundle --release`，上傳到 Play internal 軌道（步驟見下節）。**每個新版本都要推。**

**不要在本地建 debug APK**（使用者 2026-10-06 決定）：不跑 `flutter build apk --debug`、`check_apk.py`、`smoke_android.py`、`publish_preview.py`，也不給預覽下載連結。工具還留在 `tool/`，使用者要求時才用。預覽 APK 的下載服務（systemd `niu-downloads`、`niu-downloads-router`）2026-10-07 已停用並取消開機啟動；同一天也停用了 nginx（原本在 80／443 提供同一個下載資料夾），`publish_preview.py` 要先重新啟用服務才有用；不要把主機位址寫進 repo。

## Release 簽章與 Play 上傳

- Upload key 在 repo 外面：`/root/.config/niulife-signing/upload-keystore.jks`，`key.properties` 也在同一個資料夾，密碼存在 `key.properties` 裡，權限是 600。可以用環境變數 `NIULIFE_KEY_PROPERTIES` 改路徑；找不到檔案時，release 會退回 debug 簽章。
- Firebase 設定檔（`google-services.json`，專案 `niu-life-ac16e`）也放在 repo 外：`/root/.config/niulife-firebase/google-services.json`，可以用 `NIULIFE_GOOGLE_SERVICES` 改路徑。建置時 Gradle 會把它複製到 `android/app/`（已加進 gitignore）並套用 Google Services 外掛；找不到檔案時照常建置，但 Analytics 會停用。
- Upload key 的 SHA-256 指紋：`95:04:DD:13:D3:38:D6:E5:7C:83:89:42:9F:B0:A0:AB:25:4E:F1:1F:95:CE:AB:DC:5E:4B:B4:04:46:C8:4B:FA`。已經請使用者另外備份。
- 已啟用 Play 應用程式簽署：發布用的金鑰由 Google 保管，這把只是 upload key。
- Play 各軌道現況（2026-10-13 用 MCP 查過）：
  - **正式版：1.6.1**（2026-12-21 使用者確認。1.9.2 以前的版本，包括 1.6.1，SSO 登入都會 403 `UNSUPPORTED_BROWSER`，要盡快升 1.9.6）。
  - 前一個正式版：1.5.10 (181)。
  - 前一個正式版：1.5.6 (177)（2026-12-17 使用者確認已發佈，說明是 1.5.3 之後的累計改動：學校系統更新後的登入／校務資料／圖書館碼修正、期中預警預設收合、新版本功能提示）。
  - 前一個正式版：1.5.3 (174)（2026-12-16 使用者確認已發佈，說明是 1.3.15 之後的累計改動：館藏查詢、期中預警、首頁預警提醒，成績暫存與下拉重整，修正「已公布」科目數）。
  - 2026-12-16 查：前一個正式版是 1.3.15 (168)（版本說明「修正校方登入頁無法登入的問題。」；API 的 completed 不代表已審完）。
  - **2026-10-19 查：正式版軌道是 1.2.2 (124)**（2026-10-13 使用者提交審核；API 看不出是否已審完，以 Play Console 為準）。
  - **正式版：1.2.0 (122)**（2026-10-13 使用者確認已上線，Play 上的版本說明是「我們又抓到幾隻蟲蟲」）。前兩版正式版是 1.0.40 (121)、1.0.17 (98)。注意：審查中的正式版在 API 的 track 裡也會顯示 `status: completed`，不能拿來判斷已上線。
  - 公開測試（beta）：1.0.0 (81)。
  - internal：**1.9.7 (197)**（2026-12-21 推送）。
- 正式版由使用者在 Play Console 升級（Claude 推 production 會被權限擋下，屬正常）。
- **正式版不用每版都推**，只要 versionCode 比上一個正式版大就行。建議 internal 每版都推；等使用者在手機上測過、累積一批改動或有重要修正時，再挑一版推正式版。**版本說明的寫法（使用者 2026-10-05 要求）**：
  - internal：只寫**這一版**改了什麼，讓使用者知道要測哪裡。沒有使用者看得到的改動時寫「內部調整，功能沒有變化」。不要再沿用累計說明，否則每版看起來都一樣。
  - 正式版：寫「從上一個正式版到現在的所有改變」。推正式版時由使用者貼上，草稿維護在下面的「下一個正式版的說明草稿」，每次 internal 有使用者看得到的改動就一起更新。
- 1.2.0 已是正式版。下一個正式版的說明草稿從 1.2.0 之後重新累計（1.2.0 本身沒有使用者看得到的改動）。送審後到審核結束前不要再提交新的正式版，否則會重新審查。
- **1.0.17 正式版的版本說明**（1.0.0 之後的累計改動，已上線）：
  ```
  ・長按 App 圖示可以直接開啟點名、課表、M 園區與圖書館入館碼
  ・新增桌面小工具：快捷列、下一堂課；今日課表加上快速點名與入館碼按鈕
  ・新增「上課中通知」：顯示課名、教室、下課倒數與下一堂課（在通知設定開啟）
  ・上課前提醒更準時
  ・請假：統計只列出有請假的假別，明細自動讀取簽核流程，顯示簽核人與退回原因
  ・請假節次改成依日期分組，列出課名與老師，連續節次合併顯示
  ・郵件包裹打開就自動查詢自己的郵件
  ・首頁今日課表：還沒開始的第二堂課改標「稍後」
  ・點 niu-life.app 的下載或功能連結，已安裝時直接開 App
  ・課表可以切換「整週」，一次看完一週的課，標出今天與現在時間
  ・新增公告：重要消息會顯示在首頁，也可以在「設定 → 公告」查看
  ・開關關閉時更容易看出狀態，整列都能點擊切換
  ・隱私權說明加上完整政策的連結，聯絡信箱改為 hi@niu-life.app
  ・效能最佳化，較舊的 Android 版本也支援無邊框畫面
  ```
- **Play 版本說明每種語言上限 500 字**，草稿超過時要濃縮並確認字數。
- **1.0.40 正式版的版本說明**（1.0.17 之後的累計改動，已上線；375 字的精簡版）：
  ```
  ・M 園區：新增「即將截止」與「問答」，測驗可在 App 內逐步作答，有答案卡與倒數計時
  ・M 園區課程頁改版：待繳作業、公告、出席率與成績一目了然，可搜尋整門課
  ・教材與附件可以分享、儲存，下載後直接用其他 App 開啟
  ・課表可新增自訂課程（可選顏色），也能製作鎖定畫面桌布
  ・桌面小工具改版，新增「完整課表」與「行事曆」小工具
  ・歷年成績加上 GPA 走勢圖、通過率、班排與系排
  ・期中、學期成績顯示班級排名與必修、選修類別
  ・請假：已送出的假單可以修改、補交證明或撤回
  ・活動報名：收藏、一次報名多個活動、開始前提醒，分享可選只分享連結
  ・畢業門檻新增多元學習「時數紀錄」
  ・首頁可以隱藏姓名；行事曆往下就能看到之後各月
  ・快速點名可以貼上同學分享的整段訊息
  ・修正在首頁登入後，課表與 M 園區有時仍顯示登入頁
  ・通知更準時，多項穩定性改善
  ```
- 1.0.40 版本說明的完整版（870 字，超過上限沒有使用，留作紀錄）：
  ```
  ・修好教材與信件附件無法分享或儲存
  ・.html 等網頁格式的教材可以下載
  ・教材下載後可以直接用手機上的 App 開啟
  ・M 園區新增「即將截止」，列出還沒交的作業
  ・分組名單、公告等頁面直接在 App 內顯示
  ・首頁可以隱藏姓名，只顯示「○同學」
  ・行事曆不用切換月份，往下就能看到之後各月的事項
  ・作業死線與重要日期通知更準時
  ・歷年成績加上 GPA 走勢圖、學期篩選與通過率，各學期可以收合，班級排名直接顯示在學期上
  ・期中、學期成績顯示班級排名與課程數，每門課標出必修、選修等類別
  ・請假：已送出的假單可以修改、補交證明文件或撤回
  ・活動報名：可以收藏活動、一次報名多個活動，並在已報名活動開始前提醒
  ・M 園區新增「問答」：測驗、即時問答、選擇與問卷可以在 App 內作答，測驗結果與題目複習也能直接看
  ・課表可以新增自訂課程，也能用課表製作鎖定畫面桌布
  ・M 園區課程頁改版：一眼看到待繳作業、最新公告、出席率與成績，可以搜尋整門課
  ・登入時檢查密碼至少 8 個字元
  ・歷年成績修正班級排名讀錯的問題，並加上系排名；通過、抵免計入實得學分，GPA 旁可以查看計算方式
  ・期中、學期成績尚未公布時不再顯示空白卡片，改顯示已公布科數
  ・畢業門檻全數達成時有驚喜
  ・請假頁面開啟更快
  ・報名或取消活動後，活動提醒立刻更新
  ・自訂課程過了到期日，小工具與上課提醒也會自動移除
  ・桌面小工具改版：今日課表逐堂列出時間、教室與上課狀態；新增「完整課表」與「行事曆」小工具
  ・畢業門檻新增「時數紀錄」，列出每筆多元學習認證活動與時數（需校園網路）
  ・自訂課程可以選顏色，課表、桌布與小工具都會套用
  ・M 園區測驗改成逐步作答：有答案卡、作答進度與倒數計時，可以跨頁跳題；配合、克漏字、拖放文字、排序與申論題也能直接在 App 作答
  ・行事曆小工具優先顯示接下來的假期、截止日與考試，長期事項不再佔滿版面
  ・快速點名可以直接貼上同學分享的整段訊息
  ・活動可以選擇分享完整資訊或只分享連結
  ・修正在首頁登入後，課表與 M 園區有時仍顯示登入頁
  ```
- **下一個正式版的說明草稿**（1.6.1 之後的累計改動，含縮排 353 字）：
  ```
  【新功能】
  ・新增「選課試排」：查下學期每門課的時間、教室與學分，排出不衝堂的課表，可以用 QR Code 或連結分享
  ・新增「教學評量」：列出每門課填了沒，教師教學評量與教學助理問卷都能在 App 裡直接作答
  ・新增「獎助學金」：查詢學校公告的獎助學金，以及自己的申請、學雜費減免與就學貸款紀錄
  ・新增「停車位申請」：查看機車、汽車車位與申請進度，申請、續約與繳費單直接在 App 開啟（在「小工具」裡）；桌面快捷列也加上停車位
  ・新增 App 公告推播：重要消息與學校系統異動會直接通知，可在通知設定關閉
  ・郵件包裹移到「小工具」
  【修正與優化】
  ・配合學校系統更新，修正登入顯示 HTTP 403（瀏覽器版本過舊）
  ・學校登入系統之後再更新時，App 會自動改用手機瀏覽器連線；仍無法登入時會提示更新
  ```
- **商店完整說明草稿**（1.9.6 推上正式版後由使用者更新，2026-12-21；簡短說明建議「宜大生的校園 App：課表、M 園區、成績、選課試排、教學評量，一個 App 搞定。」）：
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
- 公開測試的使用者會自動拿到 versionCode 較大的正式版，公開測試軌道不用特別處理。release 名稱用 `X.Y.Z (versionCode)`，附一句 zh-TW 版本說明。
- 上傳流程（每個新版本都要做）：`flutter build appbundle --release`（不要和 `flutter test` 同時跑：test 會改寫 `GeneratedPluginRegistrant.java` 加入 integration_test，release 編譯就會失敗），然後用 MCP 依序 `edits_insert` → `bundles_upload` → `tracks_update`（internal，status `completed`）→ `edits_commit`。

其他慣例：

- 回覆一律用**繁體中文**。
- **對外窗口一律一致（使用者 2026-10-05 決定）**：
  - 聯絡信箱：**hi@niu-life.app**（iOS 版與 Android 版共用，Cloudflare Email Routing）。不要再用 hi@windless.me。
  - 隱私權政策：**https://niu-life.app/privacy**，iOS 版、Android 版與網站共用一份，唯一來源是 niu-life-site 的 `src/content/privacy.md`。本 repo 不再有政策檔。App 內「設定 → 隱私權」是摘要（`privacy_screen.dart`），政策有實質變動時一起改，底部有「完整隱私權政策」按鈕連到網站。
  - 網站：https://niu-life.app/，下載連結 https://niu-life.app/download。
  - 問題回報表單：https://forms.gle/2ok6fydShrfe6PHr5。
  - 開源專案連結指向本 repo；本 repo 的 GitHub 首頁欄位是 https://niu-life.app。
- 查詢類畫面不要加「以學校為準」「資料來源」這類免責文字。
- commit 結尾要加 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`。
- 這台機器上的 auto-memory（`~/.claude/projects/-tmp-opencode-niu-app-android/memory/`）也記了這些規則，還有 Play 審查用示範帳號的說明。**示範帳號的密碼不要寫進 repo**，repo 裡只存它的 SHA-256。

## 這次 session 完成的事

| 版本 | Commit | 內容 |
|---|---|---|
| 0.13.4 | `3fe69df` | `NiuSection` 的標題和右側按鈕改成文字基線對齊，修好首頁「今天／完整課表」不在同一條線上 |
| 0.13.4 | `20a9b1e` | 用商店截圖旗標 `NIU_STORE_SCREENSHOTS` 建置時隱藏系統列 |
| 0.13.5 | `ba82559` | Google Play In-App Updates（彈性更新）。見 `lib/core/platform/play_update.dart` |
| 0.13.6 | `5af58d7` | `NiuRow` 的值改成貼齊右側；版本號改用半形括號，顯示為 `0.13.6 (67)` |
| 0.13.7 | `e7dfdd4` | 通知設定，功能和 iOS 版一致（見下節） |
| 0.13.8 | `9a79c1f` | Release 簽章；第一個 AAB（versionCode 69）已上 Play internal 軌道 |
| 0.13.9 | `0065c89` | 圖書館空間預約（見下節） |
| 0.13.10 | `a316df7` | 設備預約依 iOS 版重新設計（見下節） |
| 0.13.11 | `b9ebb56` | 校園信箱（全原生，見下節） |
| 0.13.12 | `ba5dc17` | 修好讀信顯示、刪除和移動誤報失敗；右上角改成 App 內的學校信箱網頁 |
| 0.13.13 | `6fb62b8` | 寬版信件縮到螢幕寬度，加「原始大小」全螢幕檢視；信件列表改成分頁 |
| 0.13.14 | `cfdceba` | 修好信件圖片在窄螢幕上變形 |
| 0.13.15 | `986f17f` | 首頁／課表／M 園區可左右滑切換並保留狀態，返回鍵先回首頁；課程詳情分頁可左右滑 |
| 0.13.16 | `3a068cb` | 修好成績三個分頁都卡在「請在學校網頁完成驗證」；期中／學期成績改讀結果頁 |
| 0.13.17 | `c6501b3` | 成績、在學證明加快取（`a620cfb`）；課表、M 園區的標題和按鈕放同一列，拿掉上方留白 |
| 0.13.18 | `9ae9438` | 所有頁首統一成單列；請假頁只留一個重新整理（加下拉更新）；修好示範模式成績顯示「尚未更新」 |
| 0.13.19 | `1434e07` | 加入 Google Analytics（Firebase）與設定開關；更新隱私權政策；開源專案連結改為本 repo；聯絡信箱改為 hi@windless.me |
| 1.0.0 | `73c2a18` | 第一個正式版，內容同 0.13.19 |
| 1.0.1 | `c4adb52` | App 捷徑改為點名／課表／M 園區／入館碼並換圖示；新增「快捷列」小工具；上課中通知；上課提醒改為逐步逼近的鬧鐘；刪除公車殘留 |
| 1.0.2 | `40bdb2e` | 修好快速點名冷啟動停在 M 園區；課表小工具改為總是讀得到課表；新增「下一堂課」小工具，「今日課表」加上快速點名與入館碼按鈕；請假確認提示改文字 |
| 1.0.3 | `8ff0bc8` | 通知設定的開關整列都可以點 |
| 1.0.4 | `4c13851`、`ca5ea23` | 升級 AGP 9.1.1／Gradle 9.3.1／Kotlin 2.4.0，啟用最佳化資源縮減；舊版 Android 也採用無邊框畫面 |
| 1.0.5 | `b3d7db7` | 郵件包裹打開時自動用登入姓名查詢自己的郵件，和 iOS 一樣 |
| 1.0.6 | `b54afe4`–`18f76b4` | 整理程式架構，使用者看不到差異（見「程式架構整理」） |
| 1.0.7 | `665ce23` | 拆開超過 1000 行的畫面檔，使用者看不到差異 |
| 1.0.8 | `55701b5` | 開關關閉時改成灰底加外框，看得出是關著的開關（淺色、深色都是） |
| 1.0.9 | `1b07feb` | 請假統計：假別名稱去掉括號、0 節合併成一行、卡片等高且每列填滿；明細自動讀取簽核流程，顯示簽核人、意見與退回原因 |
| 1.0.10 | `09edb5b` | 首頁今日課表：兩堂都還沒開始時，第一堂標「下一堂」、第二堂標「稍後」（以前兩堂都是「下一堂」；iOS 也有同樣問題） |
| 1.0.11 | `c5d9ad9` | 請假節次統一顯示：依日期分組，同一堂課連續節次合併成「第 3–4 節」並列出課名與老師；用在申請表、送出確認、請假明細，紀錄列表顯示「10/8（四）・第 3–4 節・共 2 節」；節次選擇分開讀教師／課名／教室 |
| 1.0.12 | `fe28230` | 課表加「單日／整週」切換，整週為格狀表；遠端公告（首頁卡片、一次性彈窗、設定 → 公告） |
| 1.0.13 | `136bcbe` | 設定的「版本」移到「關於」最下面（開源授權下方） |
| 1.0.14 | `5f336d4` | 整週課表重新設計：填滿畫面高度、星期下加日期、今天欄位底色、現在時間紅線、課程格左側色條與較深底色；週六日有課時也不用左右滑 |
| 1.0.15 | `0f13bd9` | 隱私權說明（App 內與 `docs/android-privacy-policy.md`，更新日期 2026-10-05）加上公告：從 GitHub 讀取、只在手機記住關掉的公告編號 |
| 1.0.16 | `8865824` | App Links：`https://niu-life.app/download` 開 App、`/open/<功能>` 開對應功能（manifest `autoVerify` + `campusDeepLink`） |
| 1.0.17 | `84d64e3` | 隱私權畫面：聯絡信箱改 hi@niu-life.app、加「完整隱私權政策」按鈕連到 niu-life.app/privacy（兩平台共用政策）；刪除本 repo 的 Android 專用政策檔 |
| 1.0.18 | `7d1ba7a` | M 園區網頁自動登入改寫（1.0.19 已還原，見「M 園區網頁登入」）；修好教材／信件附件分享（暫存資料夾建立失敗）；.html／.json 教材可下載；作業與重要日期通知改用 `wakeBy` 逐步逼近 |
| 1.0.19 | `9798811` | 還原 1.0.18 的 M 園區網頁登入架構（使用者回報課程讀取變慢）；保留附件分享、.html 下載、通知時間的修正 |
| 1.0.20 | `5dbc2f4` | M 園區教材下載後加「開啟」按鈕，用手機上的 App 開啟（使用者選擇不做 App 內預覽）：檔案寫在 `cache/attachments/`，原生 `DownloadedFiles.kt` 經 `niulife/files` 以 FileProvider 開 ACTION_VIEW，沒有對應 App 時提示改用分享 |
| 1.0.21 | `746b26d` | 依 iOS（qian403/niu-app `Features/Moodle/Upcoming`、`CourseDetail/MoodleCourseResourcesView.swift`）：M 園區頁面上方加可收合的「即將截止」（目前學期、逾期 7 天到未來 14 天、只列未繳交，`moodle_upcoming*.dart`）；教材依類型開啟（`moodle_module_open.dart`）：頁面讀 `mod_page_get_pages_by_courses` 在 App 內顯示 HTML、討論區直接列討論、作業直接開作業、單一檔案直接下載、.html 檔在 App 內顯示 |
| 1.0.22 | `57402e7` | 依 iOS `HomeView.swift`：首頁問候語旁的眼睛按鈕隱藏姓名，顯示「姓＋同學」（含複姓），切換時亂碼動畫、尊重減少動態效果，設定存在 `home.isNameMasked`；`main()` 先讀，讀到前一律遮蔽（`features/home/name_mask.dart`）。行事曆月曆模式在當天事項下方加「接下來」，依月份列出選定日期之後到學年結束的事項（使用者需求，iOS 沒有）。修好 M 園區頁面在深色模式文字變黑（CSS `*{color:inherit}` 連 body 也繼承成預設黑色） |
| 1.0.23 | `9e62248` | 依 iOS `Features/GradeHistory/`（`GradeHistoryView.swift`）補齊成績：歷年加 GPA 走勢圖（兩學期以上）、學期篩選 chip（篩選後總覽改為該學期）、通過率與每學期通過率進度條（文字成績照舊不計入，iOS 把文字成績當 0 分，Android 刻意不同）、學期卡片可收合（預設只展開最新學期）、班級排名放進學期卡片（拿掉獨立的「各學期排名」）；每門課顯示學校給的類別標籤；期中／學期卡片固定顯示平均、班級排名、課程數；排名統一整理成「7/52」。學期平均優先用學校給的值。Model 移到 `grades_models.dart`，元件在 `grades_widgets.dart`，`GradesScreen` 可注入 `session` |
| 1.0.24 | `6fb6b11` | 只升版推 internal，功能和 1.0.23 相同（使用者要求） |
| 1.0.25 | `311590c` | 依 iOS `Features/LeaveApplication/`（`LeaveApplicationScript.swift`）：請假紀錄多讀「學生請假修改」（SEC2015，`leave_manage.dart`，直接把 mainFrame 指到該頁並按一次查詢），每張假單依校方列出的操作顯示「修改假單／補交證明文件／撤回假單」。修改與補檔沿用 `LeaveApplicationScreen`（`LeaveEntry.modify/supplement`）：點列表的 `Mod`／`Detail` 格子在 viewFrame 開啟 SEC2010_01，runtime 只接受該假單號與 Mode（DETAIL 只能附件與送出，送出鍵 MOD 為「修改」、DETAIL 為「送出」），修改時節次選擇會預先勾選原本的節次；送出後只能確認校方處理了（沒有新假單號）。撤回在 `LeaveWithdrawScreen`：只自動接受校方「刪除」確認一次，`doDelete` 與 `__doPostBack` 都從 timer 執行，送出後重開列表確認假單已不在。快取多一個 `actions` 鍵 |
| 1.0.26 | `64ff80a` | 依 iOS `Features/EventRegistration/`（`Batch/`、`Stores/EventFavoritesStore.swift`、`Reminders/EventReminderScheduler.swift`）：可報名活動加收藏（星號、「只看收藏」，存在 session vault 並綁帳號，登出清除，`event_favorites.dart`）與選取模式（全選目前篩選、批次收藏、批次報名）。批次報名 `event_batch.dart`：先重讀可報名與我的報名兩份清單判斷資格（與 iOS `EventBatchEligibility` 相同規則），按確認才逐筆送出，可停止後續；結果不明的活動在同一次登入不會再送（`EventSubmissions`）。`EventActionResult` 加 `uncertain`、`EventActions` 加 `available()`。已報名活動提醒：`CampusNotifications` 多 `events` 種類（原生頻道 `events_v1`，連結 `niulife://events`），只排已確認報名、有開始時間的活動，提前 1 天／1 小時／30 分鐘，讀取失敗保留原本排程 |
| 1.0.27 | `64246ca` | 依 iOS `Features/Moodle/Questions/`：課程多一個「問答」分頁（插在作業後面），列出測驗、即時問答、選擇、回饋、問卷、調查；教材裡的這些活動也改開 `MoodleQuestionScreen`。做法與 iOS 相同：已登入的 M 園區頁面（autologin）在原生畫面底下，每秒注入 `moodleQuestionInstall`（`moodle_questions.dart`，**原封照搬 iOS 的 `MoodleQuestionPageScript.install`**，兩邊要一起改）讀題目、選項、按鈕、成績摘要與複習題；作答寫回校方欄位、按校方自己的按鈕，非導覽按鈕先確認；revision 不同就拒絕；倒數計時、圖片公式、上傳等由腳本回 `webReason`，改用校方頁面。校方 alert／confirm／prompt 都交給使用者。示範模式與測試用 `DemoQuestionDriver`（模擬開始→作答→複習）。jsdom 實測過腳本能讀表單並透過校方 form 送出 |
| 1.0.28 | `979fdb2` | 使用者回報：請假送出與撤回後都顯示「結果尚未確認」、收藏無法儲存。請假送出改等 `submissionSettled`（學校處理完送出），頁面上沒有新假單號時重開「請假紀錄」（SEC4030），找同日期、同假別、今天申請的假單（修改則找同假單號、新日期）來確認；撤回不再依送出當下的頁面狀態，學校處理完一律重開「學生請假修改」核對，假單不在、或還在但已無撤回連結都算撤回。GA 事件多記 `check`／`state` 代碼方便追查。收藏失敗是 `DeviceCredentialVault` 只允許白名單鍵，加上 `eventFavorites`（登出一樣清除）。送出前提醒改為「請務必在送出後至學校校務系統查看…」 |
| 1.0.29 | `8a5aecd` | 依 iOS（2026-10-07 `Features/ClassSchedule/` 的 `CustomCourse*`、`ClassScheduleWallpaper*`）：**自訂課程**（`custom_courses.dart`、`custom_course_editor.dart`）存在 SharedPreferences `customCourses.byAccount.v1`、依帳號分開、登出不刪（同 iOS），只放進空的節次、過到期日就不顯示；`SchedulePeriod.custom` 帶著課程物件，`scheduleLessons`、`scheduleBlocks`（小工具／提醒的快照）與首頁今日課程都會合併，學校課表快取不變，匯出行事曆不含自訂課程。課表頁右上改為「課表設定」（`schedule_settings_screen.dart`：自訂課程、桌布、行事曆）；單日加「新增自訂課程」、自訂課程標「自訂」、點擊進編輯，整週的自訂課程有外框。**課表桌布**（`schedule_wallpaper.dart`）：照片或預設漸層、淺／深色、標準／精簡、可不含自訂課程，原生 `niulife/wallpaper`（`ScheduleWallpaper.kt`）設為鎖定畫面或主畫面＋鎖定畫面（`SET_WALLPAPER`），或存到相簿 Pictures/NIU-Life（Android 9 以下改用分享） |
| 1.0.30 | `2382396` | M 園區課程頁依 iOS `MoodleCourseDetailView` 重做（`moodle_course_screen.dart`）：拿掉 7 個橫向分頁，改成總覽：課名與老師、「下一份待繳／出席率／目前成績」摘要、搜尋整門課（各部分前 3 筆＋查看全部）、待繳作業（已知未繳、截止近的在上，最多 3 筆）、最新公告（3 則）、「課程內容」清單（作業／公告／資源／問答／出缺席／成績＋各自的數量或百分比）與課程說明。`CourseOverview` 平行載入各部分，一部分失敗不影響其他、保留上次資料；各部分頁面 `CourseDestinationScreen` 有自己的搜尋，公告與作業可反轉排序。討論區併入「資源」（iOS 也沒有獨立的討論分頁）。課程列表卡片加完成進度與「已隱藏」。`CourseDetailTabs` 已移除 |
| 1.0.31 | `eaf13bb` | 登入頁要求密碼至少 8 個字元（`LoginScreen.minPassword`）：不足時登入鍵停用、欄位下方灰字提示，按下鍵盤的登入後改為紅字錯誤；不影響已保存帳密的自動登入 |
| 1.0.32 | `0b7966b` | 與 iOS 同步 7 項：問答腳本 `moodleQuestionInstall` 同步 iOS `7d5444d`（文字題以題目當標籤、revision 過期回 changed、經校方 form 送出）。**歷年排名**：摘要表選取器也會抓到修課紀錄表，課程列蓋掉摘要（學分被當班排名），改以表頭（學年期／系排名／班排名／平均）找摘要表、依欄名對應，輸出 `ranks` 物件；舊快取的 `summary` 不再採用，學期卡顯示「班排 · 系排」。GPA：`GradeStatistics` 加 `earnedCredits`／`attemptedCredits`（通過、抵免、免修算實得，不計入 GPA），「GPA 怎麼算」說明對話框；期中／學期無已公布成績時顯示空狀態、統計改「已公布 n / m 科」。活動編號只讀「活動編號」段落、移除 badge、只收數字，否則用連結編號（`events_list_dom.cjs`）。請假輪詢 0.4→0.2 秒、`Logout.aspx` 視為過期、清單與選單導覽被 MainFrame 吃掉時最多重送 2 次。畢業門檻全數達成（學分學程不算）顯示「恭喜！已全數完成！」與彩帶（`graduation_confetti.dart`，不攔點擊、減少動態時關閉），未達成最多 99%。`EventsScreen.onRegistrations` → `CampusNotifications.refreshEvents` 只重排活動提醒。`ScheduleBlock.lastDay`：自訂課程的到期日寫進原生快照，`Snapshot.on(date)` 過期就不出現在小工具與提醒 |
| 1.0.33 | `145904c` | 桌面小工具（原生 RemoteViews，全部用資源顏色，跟著系統深淺色）：**今日課表**（`ScheduleWidget`）改成逐堂一列（`schedule_widget_row.xml`：起訖時間、課程色條、課名、教室·老師、「上課中」／「下堂」標籤，已下課變淡），依高度決定列數、放不下先藏已下課的並顯示「還有 n 堂」，高度 ≥230dp 才顯示點名／入館碼；最小尺寸改 2×2。**下一堂課**多一行「接著 …」。新增 **完整課表**（`WeekWidget`，4×4）：週一到五（週末有課才出現），每小時一列，課程填滿涵蓋的時段，第一格課名、第二格教室，正在上的用強調色；週末且本週已無課時顯示下週。新增 **行事曆**（`CalendarWidget`）：進行中的事件在前、接著依日期，日期方塊＋「明天／n 天後／進行中 · 至」；資料由 Flutter `CampusNotifications.saveCalendarWidget()`（App 啟動時）經 `saveCalendar` 存到 `calendar_widget_v1`，不需登入、登出不清。課程配色與 App 週課表 `lessonHue` 相同（同一個雜湊）。`Block` 多讀 `teacher`。四個小工具共用 `ScheduleWidget.refresh` 與同一個喚醒（下一個上下課時間或午夜）；縮放時重畫 |
| 1.0.34 | `523a9cf` | 依 iOS `17776fa`：畢業門檻「多元時數」卡片右上加「時數紀錄」（`learning_hours.dart`、`learning_hours_screen.dart`）：用記住的學校帳密登入學生服務平台 `ep.niu.edu.tw`（只有校園網路連得到；`/login/student` → `/Api/MultLearn` 摘要 → `/Api/MultLearnDetail?page=n` 明細，最多 30 頁，每次獨立 Dio 與 Cookie），領域 chip 篩選；快取在 vault `learningHoursCache`（綁帳號、登出清除），先顯示快取、更新失敗保留舊資料；示範模式用假資料；錯誤記 `load_error` page=`learning_hours`。依 iOS `4376938`：**自訂課程顏色**（`course_colors.dart`）：自動＋12 種預設（名稱與 iOS 相同）＋自選（色相／飽和度／亮度），存在 `CustomCourse.colorId`（預設名或 `#RRGGBB`，未知值保留但回退自動配色）；週課表、單日卡片（底色＋實心「自訂」標籤）、桌布套用；原生快照多 `color`／`colorDark`，今日課表色條用 `setColorFilter`，完整課表格子在 Android 12 以上用背景 tint，12 以下維持依課名配色。`lessonHue` 移到 `course_colors.dart` |
| 1.0.35 | `9757c88` | 補統計（使用者看不到差異）：使用者屬性 `widgets`（App 啟動時由原生 `widgetsInUse` 回報放了哪些小工具，`schedule,next,week,calendar,quick` 或 `none`）；事件 `custom_course`（action add/edit/delete、color auto/preset/picked）、`schedule_wallpaper`（action lock/both/save/share＋result）、`schedule_view`（mode day/week）、`learning_hours`（result＋失敗 reason）。GA 自訂維度清單見「Google Analytics」一節 |
| 1.0.36 | `f2ae22e` | 與 iOS 同步 3 項：依 iOS `04fc726`，**行事曆小工具**的事件改傳 `category`（舊資料沒有就當 `other`），`CalendarWidget.visible()` 只留還沒結束的事件：已開始的只保留考試與選課，之後的教務事項只在有空位時補上，依日期、同日依考試→選課→其他排序，先依高度取筆數再排序。依 iOS `ef5f2c9`，**點名輸入網址**可以貼整段訊息：`attendanceLink()` 先試整段，再依空白與全形標點切開找連結，沒有 https 的 `euni.niu.edu.tw/…` 自動補上，仍由 `attendanceQr()` 驗證；找不到時提示「找不到 M 園區點名連結」。依 iOS `EventShareMenu`，**活動分享**有活動編號時改成選單：「分享活動資訊」（完整文字）或「只分享連結」（`CampusEvent.shareLink`）；沒有編號時維持直接分享 |
| 1.0.37 | `28b099e` | 依 iOS `564eaa4`：**測驗改為原生作答流程**。`moodleQuestionInstall` 原封同步 iOS 新版（快照多 `stage`（overview/attempt/summary/confirm/review/activity）、`navigation`（答案卡，含其他頁）、`questions`、`timer`／`timerSeconds`；欄位多 `context`／`questionID`／`part`、選項 `blank`、動作 `role`；配合、下拉克漏字、綜合克漏字、拖放文字（用 Moodle 鍵盤操作）、排序（按校方移動鈕）、申論（TinyMCE API）可原生作答；圖片拖放、要上傳附件的申論仍交校方頁面）。`stage`／`perform` 變成 async，Android 改用 `callAsyncJavaScript`（`moodleQuestionPerform`／`moodleQuestionStage` 是 function body，參數 `revision`／`actionID`／`answers`）。畫面（`moodle_question_screen.dart`＋新的 `moodle_question_widgets.dart`）：`isQuizFlow` 時依步驟顯示首頁／作答（題目卡、已作答標記）／交卷前檢查／確認／複習，上方答案卡列（已作答 n／m、計時、點題號：本頁捲動、他頁經 Moodle 自己的按鈕先存檔）、下方固定主要／次要按鈕（下一頁、上一頁、檢查並交卷、交卷、返回作答、完成複習）；測驗步驟不再跳 App 的確認視窗（靠 Moodle 自己的確認），其他活動維持。單選選項把「a.」放進圓圈、配對與空格用可展開的選擇列、排序用上下移按鈕；答案變更以當下值計算（連點兩下都算）。**計時測驗每次改答案都立刻 `stage` 寫回校方表單**，送出前先等草稿寫完。示範模式的測驗改成 4 題兩頁、10 分鐘計時，走完首頁→作答→交卷前檢查→確認→複習。`tool/check_question_page.js` 用 jsdom 跑 iOS repo 的 `scripts/check-moodle-question-page.py` 測試頁面（18/18 通過；需另裝 jsdom，見檔頭） |
| 1.0.38 | `f631f3e` | 使用者回報：在首頁登入後，切到課表或 M 園區有時仍顯示登入頁。原因：兩個分頁 `preload: true`，未登入時就建好，`AuthGate` 一顯示自己的 `LoginScreen` 就把 `completingLogin` 設成 true，只有那個登入頁呼叫 `onSignedIn` 才清掉；在首頁登入時永遠不會清，所以一直卡在登入頁。改成 `LoginScreen.onCompleting(true/false)`：只有這個登入頁開始接受 token（或進示範模式）時才擋住內容，等 M 園區等連線建立完再放行，失敗就放開；在別處登入則直接顯示內容。`AuthGate` 加 `session` 參數供測試（`test/app/auth_gate_test.dart`） |
| 1.0.39 | `a1ac2d1` | Play Console 對 1.0.17 (98) 回報「使用已淘汰的無邊框 API」：`Window.setStatusBarColor`／`setNavigationBarColor`，起點 `MainActivity.onCreate`。來源是 `WindowCompat.enableEdgeToEdge`（androidx core 1.17 無條件呼叫這兩個）；Flutter 的 `FlutterActivity` 與 `PlatformPlugin` 都已用 `SDK_INT < 35` 擋住（javap 確認過）。改成只在 Android 14 以下呼叫 `enableEdgeToEdge`，15 以上（系統強制無邊框）改設 `window.isNavigationBarContrastEnforced = false` 維持原本外觀。同時回報的「可能不會向所有使用者顯示無邊框畫面」是建議 14 以下也呼叫 `enableEdgeToEdge`，本來就有做（1.0.17 起）。使用者看不到差異 |
| 1.0.40 | `c75ee9f` | 使用者回報：M 園區課程點進「出缺席」是黑畫面（1.0.30 改版課程頁起）。`CourseDestinationScreen` 把 `AttendanceRecords`（讀完後是 `RefreshIndicator`＋`ListView`）放進 `NiuScrollPage` 的 `SliverList`，`Vertical viewport was given unbounded height`，release 版畫成黑／灰色；讀取中只有轉圈所以先正常、資料到就變黑。把紀錄清單抽成不自己捲動的 `AttendanceSectionList`（`AttendanceRecords` 與課程頁共用），課程頁「出缺席」改用總覽已讀的 `overview.attendance`，載入／錯誤與其他頁一致，下拉重新整理會重讀。補 GA：`load_error` page=`course_attendance`，reason `timeout`／`format`／`other`，有區塊讀不到時記 `section`。測試 `test/features/moodle/course_attendance_test.dart`（舊版面會失敗） |
| 1.2.0 | `a9cf09d` | 內部調整（使用者看不到差異）。版本號依使用者要求從 1.0.40 跳到 1.2.0 |
| 1.2.1 | `4112e12` | **平板第一階段**（見「平板」一節）：`NiuLayout`（`lib/shared/niu_layout.dart`）；寬度 ≥600dp 改左側 `NavigationRail`；頁面左右留白依寬度變大，內容最寬 720dp（首頁兩欄與整週課表 1040dp）；首頁寬螢幕兩欄；未選過檢視模式時寬螢幕預設整週課表。測試預設畫面 800×600 會被當成寬螢幕，測手機版面的測試要自己設 400×800 |
| 1.2.2 | `1ae9db8` | 使用者回報：Android 開歷年成績停在空白的「學生歷年學期成績及排名」頁，最後顯示逾時。校務系統用 `MenuRedirect.aspx` 的腳本 `window.open` 開成績頁，Android 的 `onCreateWindow` 拿不到這種網址（見「校務系統成績」）。`academicNavigationScript` 改從 MenuRedirect 頁讀出網址再導覽。測試在 `academic_portal_host_test.dart` |
| 1.2.3 | `1180886` | **小工具＋大樓平面圖**，與 iOS 的「大樓平面圖」一致。首頁加「小工具」（`/tools`，`lib/features/tools/tools_screen.dart`），首頁服務格線抽成 `CampusServiceGrid`（`campus_services.dart`），小工具清單是 `CampusServices.toolbox`。平面圖 `/tools/floor-plans?room=教305`（`floor_plan_screen.dart`）；資料 `floor_plan_data.dart` 由 iOS `CampusBuildingModels.swift` 逐格移植（Android 自己維護在 Dart，使用者決定不做共用 JSON），`CampusBuildingCatalog.locate` 從課表教室文字找最長的教室名。整週課表的課程詳情有「在平面圖上查看教室」。學校只公告這兩棟的 PDF；其他大樓要自己收集 |
| 1.2.4 | `406ed8f` | **校園地圖**取代大樓平面圖。資料是以公尺為單位的 JSON：`app-content/campus-map/jiaose.json`（給 iOS 等共用）與 `mobile/assets/campus_map/jiaose.json`（App 內建），兩份由 `mobile/tool/campus_map/jiaose.py` 一起產生，`verify.sh` 用 `cmp` 確認一致；**改資料只改產生器**。來源是使用者拍的各樓層逃生圖，用透視校正拉成公尺格線後量測（1F–7F 共用骨架，8F 的逃生圖是轉 90 度畫的）。1F–4F 的教室編號照教務處公告（教 214 位置不明未放），5F–8F 尚無編號。`tool/preview_campus_map.py` 可輸出預覽 PNG（`--portrait` 為手機直向）。畫面：`campus_map_screen.dart`（大樓列表＋搜尋）、`building_map_screen.dart`（`/tools/campus-map/:building?room=教305`，右側樓層列、可縮放、點教室標示）、`floor_map_painter.dart`（`FloorFrame`：寬的大樓在直向畫布轉 90 度，西側朝上）。綜合教學大樓移除，等之後有平面圖再補。指北針待使用者提供方位 |
| 1.2.5 | `d117469` | 校園地圖大樓頁改版（使用者選的方案）：全螢幕平面圖，返回／大樓名稱／搜尋浮在上方；樓層選單摺疊成一顆「3F ▾」，點開列出全部樓層、選完或點外面自動收起；底部 `DraggableScrollableSheet` 收起時顯示樓層摘要或選到的教室，往上拉列出本層有編號的教室；選教室（抽屜、搜尋、課表）會用 `Matrix4Tween` 飛到該教室並放大 2.4 倍，右下角「顯示整層」還原。`FloorFrame` 改成可分邊留白，平面圖避開浮動元件與抽屜 |
| 1.2.6 | `1f689dd` | 使用者回報 M 園區問答有問題。比對 iOS：注入的問答腳本兩邊逐行相同；差在登入恢復（iOS `0a97487`、`8a61dad`）。新增 `moodle_question_login.dart`（`QuestionLoginRecovery`，順序同 iOS：登入金鑰 → 校務 SSO（`ccsys/SSO/Std002.aspx` 找 M 園區連結，連結在本次執行期間快取）→ M 園區登入頁用「記住登入」的帳密＋驗證碼自動登入（最多 3 次）→ `SchoolReauthorization.restore(force: true)` 背景重登後再走 SSO → 才顯示校方登入頁；登入後落在首頁會自動開活動；每步 25 秒逾時、表單 60 秒）。驗證碼 `moodle_login_captcha.dart`：挑出「有 2×2 但沒有 4×4 實心區塊」的顏色當數字（30 張真實樣本全對，8 張放 `test/fixtures/moodle_captcha/`），去掉單點雜訊後放大，用 ML Kit 讀兩種渲染、需一致。**ML Kit 那段無法在伺服器測，需實機確認**；沒開「記住登入」的學生只會走到 SSO 與背景重登。重新開啟活動改從目標網址重來，不再重用用過的登入金鑰 |
| 1.2.7 | `208ce5d` | 教穡大樓 5F–8F 編號：5F、7F 照逃生圖上的編號與中文名稱；6F、8F 照使用者照片上的橘筆編號；8F 原貴賓室名為「智慧休閒農業進修學士學位學程辦公室」（無編號）。每層男女廁標上（1F–7F 北側女廁、南側男廁）。空間多了 `name` 欄位，地圖上畫編號、放不下的名稱只在抽屜／卡片／搜尋出現 |
| 1.2.8 | `6e09a08` | 使用者回報：511南、505、610 沒標、8F 沒有國際會議廳、搜尋點進去沒放大到那間、大樓內搜尋框被手機按鍵擋住。①標籤原本放不下就不畫、放大也不重算；改成跟著縮放維持螢幕字級（`FloorMapPainter.zoom`）、放不下先去掉「教」再縮到 65%。②8F 會議廳加名稱。③從搜尋點進去時鍵盤正在收起，地圖照縮小的畫面算好放大位置，鍵盤收完就偏約 300 px；大樓頁 `resizeToAvoidBottomInset: false`、改用 viewPadding、畫面大小變了會重新對準（`_aimed`），點結果前先收鍵盤；測試會在鍵盤收起後檢查教室在正中央。④大樓內搜尋面板固定 60% 高、搜尋框在上、底部讓開鍵盤與系統按鍵。另外 1F 東側弧形大廳加「往綜合教學大樓」（樓層 JSON 新增 `links`：`to`、`name`、`at`、`toward`，箭頭隨畫面轉向；綜合教學大樓還沒畫，目前只是標示） |
| 1.2.9 | `acda8d1` | 照參考 2 做**全校總覽地圖**（`campus_map_screen.dart` 取代原本的大樓列表）。資料由 `mobile/tool/campus_map/campus.py` 從 OpenStreetMap API 抓校區範圍、轉成以校園中心為原點的公尺座標（北朝上），輸出 `app-content/campus-map/campus.json` 與 `mobile/assets/campus_map/campus.json`（`verify.sh` 會 cmp）；**ODbL，地圖右下角與 NOTICE.md 都要保留「© OpenStreetMap 貢獻者」**。有平面圖的大樓用 `PLANS`（OSM way id → 平面圖 id）對應，目前只有教穡大樓。畫面：`campus_overview_painter.dart`（`OverviewFrame`、建築／道路／綠地、標籤不重疊、縮放時字級固定）、篩選廁所／餐廳／便利商店／公車站、搜尋建築與教室、建築卡片可進平面圖（樓層數以平面圖為準）。沒有做「我的位置」（要定位權限與更新隱私說明） |
| 1.2.10 | `a1a60e1` | 校園地圖可切換「地圖／清單」（搜尋列右邊的按鈕，選擇存在 SharedPreferences `campusMapListed`）。清單分「有樓層平面圖」「其他建築」，同名只列一次；點有平面圖的開平面圖，其他切回地圖並移到該建築 |
| 1.2.11 | `288f444` | 使用者在 OpenStreetMap 改了校園圖資，重跑 `python3 tool/campus_map/campus.py`（直接抓 OSM API 即時資料）：移除園藝系舊館、土木工程系實習場、生動系畜牧場工地，新增資源回收屋、實驗動物中心，新工學院大樓改名工學院大樓。**之後圖資有更新就重跑這支、看 diff、發版** |
| 1.2.12 | `86ec865` | 使用者要求：篩選只留廁所（移除餐廳、便利商店、公車站）。復興國中的群育館等建築也標 `building=school`，被誤當校內；`campus.py` 改成以**建築中心是否在校界 way 237330506 內**判斷 `campus`（體育館、資源回收屋因此變成校內），廁所也只收校界內的 |
| 1.2.13 | `1afe0f9` | 使用者要求「也先移除廁所」：總覽地圖不再有任何篩選，`campus.json` 不再輸出 `places`（Dart 端 `CampusPlace*` 一併刪除）。之後要加回地點要重新做資料與 UI |
| 1.2.14 | `8816f60` | 工學院大樓 B1–6F 平面圖（見待辦 9）。依電梯內「單位一覽表」，每層 JSON 有 `unit`／`aliases`（例如 5F 環境工程學系／環工），樓層抽屜顯示單位；系辦、系主任辦公室、系會議室等以 `note` 標系名，搜尋系名或簡稱會找到這些房間（`MapFloor.namesUnit`）。B1 沒標單位 |
| 1.2.15 | `fc9d3a4` | 使用者回報：從抽屜清單中段選教室後抽屜卡住（標題跟著清單捲走，只剩清單可拖）。標題列移出清單，用自己的拖曳／甩動／點一下開合（`dragSheet`、`settleSheet`、`toggleSheet`），有測試重現。連通標示（往時習大樓）改成從門口往內長，箭頭尖端在 `at`，外牆上的標示不再被畫面切掉 |
| 1.2.16 | `cf81913` | 時習大樓 1F–5F（`shixi.py`，代碼「時」，北朝上，E 字形朝東；1F 告示比例較窄，x 乘 1.1；1F、5F 有往工學院大樓的連通）與電資二館 1F–4F（`dianzi.py`，代碼「資」，1F/2F 房號是使用者手寫，3F/4F 名稱照門牌）。照片在 `/root/大樓平面圖預覽/時習大樓`、`電資大樓`。網站已同步 |
| 1.2.17 | `60c5c80` | 時化學舍 1F–5F（`shihua.py`，告示北在左，先在告示座標畫再轉北朝上；房號照大廳「男生宿舍各樓平面圖」，如 3A01；1F 依使用者手寫修正：C 區不開放、辦公室→廚房、南側會議室→入口、北側會議室與側門已不存在）。電資二館原本畫反 180°，`dianzi.py` 加 `flipped()`；2F 201/202 前的走道是往格致大樓的通道（link）；2F 系主任辦公室、會議室、系辦公室共用資205（後兩者對調）。格致大樓顯示為「格致大樓（電資學院）」（`campus.py` 的 `NAMES`）。標籤：小房間號碼縮到螢幕 7 px 為止；只有名稱的房間最多換三行（App 與網站都是）。抽屜不再顯示「N 個空間・N 間有編號」（使用者：沒人在乎） |
| 1.2.18 | `adff4d2` | 司令台、看台、宜蘭大學警衛室、資源回收屋不列在建築清單（`campus.py` 的 `UNLISTED` → `listed: false`），地圖與搜尋照舊。使用者說等下一版一起上 |
| 1.2.18 | `abca073` | 總覽地圖標籤：「名稱（別名）」分兩行；放不下時改放建築上下左右與四角，再縮一級字；擺放順序：有平面圖 → 有別名 → 其他 → `listed: false`。網站同規則（手機用 11px） |
| 1.2.18 | `6343c44` | 格致大樓（電資學院）1F–6F（`gezhi.py`：各層彩色系所告示＋1F 無障礙圖，四角對應後轉北朝上；告示上方＝西）。**編號規則（使用者）：顯示使用者手寫的「電XXX」；告示上的 EXXX／格XXX 學校系統也用，存成 `aka`，可搜尋、課表比對，不顯示；沒手寫的才顯示 EXXX**。`MapSpace.shortCode`：只有中文字首（教、工、電…，格除外）會在擠的時候省略。綜合教學大樓 1F–4F（`zonghe.py`，告示上下顛倒；3F 兩翼間走廊；1F/2F 往行政大樓）。網站同步 |
| 1.2.19 | `9d0ebba` | 宜大紅樓：OSM 上是 multipolygon relation，`campus.py` 新增 relation 外環支援。電資二館 3F/4F 補 301/303/305 外側到電梯廳的走廊。南北向連通標示改直式（App 與網站）。綜合教學大樓外框改由房間／走廊／樓梯聯集描出（`zonghe.py` 的 `traced`），告示白底不再算地板；分開的兩翼存成 `outlines` 多個環（`outline` 保留第一環給舊讀者），Dart `MapFloor.outlines`、網站、預覽工具都支援 |
| 1.2.20 | `d9271e5` | 電資二館 401/403/405 外側沒有走廊（使用者），`upper(..., walkway=True)` 只給 3F |
| 1.2.21 | `4800e6f` | 圖書資訊中心（`tuzi.py`）：圖書館樓層導覽 2F–6F＋1F 電算中心；告示東朝上、北在左，用外框 box 換算到 OSM 75×48 m。使用者說大樓是共構、兩邊分開，目前只有圖書館與 1F 電算中心這一側。代碼用「圖」（圖104–108、圖504–511、圖523、圖612），5F 研究小間 507–509 為推測。實驗動物中心（`dongwu.py`）1F、2F，北朝上，南側貨櫃未畫 |
| 1.2.22 | `128e782` | 使用者要求：圖資館房間不用代碼，名稱即稱呼（電腦教室一、523 討論室、511 研究小間），建築名「圖書資訊中心（圖書館）」（`NAMES`）。全校地圖選取建築的名稱改用 ink 色（原本藍字疊藍底）。宣傳截圖在 `/root/宣傳截圖/`（模擬器 1080×2400，示範帳號，狀態列用 SystemUI demo mode 固定 9:41） |
| 1.2.23 | `69ccc86` | 使用者補齊圖資館照片（`/root/大樓平面圖/圖資館/IMG_*`）：重畫成 B1（創新育成中心）到 7F（遠傳），2F–6F 改用館內北朝上的樓層總表，房間加上編號（313、409、417…）；1F 改用整層逃生圖（東半照電算中心導覽圖的名稱，西側辦公區與大廳照逃生圖）。每張照片用四個角做投影對位到 OSM 外框（`tuzi.py` 的 `Sign`）。使用者用紅筆打叉的門：樓層 JSON 新增 `closed`（線段陣列，公尺），App、網站、預覽工具都畫成紅線加 ✗。2F 東翼原本的「宜大記憶庫」名牌被紙貼住，先不標名稱 |
| 1.2.24 | `dc054ba` | 一次加七棟（照片在 `/root/大樓平面圖/<名稱>/`，由 sub agent 各畫一棟，產生器 `huodong.py`、`yuyan.py`、`tongshi.py`、`xingzheng.py`、`tiyu.py`、`jingde.py`、`shengzi.py`，docstring 記了方位與取捨）：學生活動中心 1F–5F（房號寫在名稱）、語言中心 1F–2F（代碼 LC101）、通識教育中心 1F–2F（代碼 求101，名牌稱求真樓）、行政大樓 1F–5F（處室加 note 總務處／教務處）、體育館 B1–4F（逃生圖無房號，總表四碼編號放 aka）、經德大樓 1F–7F（2F 有 經2xx 代碼；3F／4F 逃生圖名稱可能是舊的；8F 沒照片）、生資大樓 1F–8F（房號寫在名稱，各層系所 unit；9F 以上沒照片）。注意：體育館 4F 也標建築與永續規劃研究所，與工學院 4F 重複，待使用者確認 |
| 1.2.25 | `5654bfe` | 使用者審過七棟後的修正：一律正南北直角（OSM 只取尺寸，不跟它的小旋轉）、相鄰房間共用牆座標、不能走的地方不留白（挖出外框或併進房間）。逐項：學生活動中心 1F 改用 IMG_6058、春男展演廳改方正，2F 看台區延伸到兩側走道；通識 1F／2F 樓梯同一座標；語言中心照無障礙地圖，LC105 不再跨走廊；行政大樓註冊課務組維持 L 形；體育館 1F 運動傷害防護室與器材室對調、2F 有氧舞蹈室下方白區併入、3F 跑道四段直角；經德各層共用牆線。新增食品系實習工廠 1F–3F（1F 照 2F 牆線、房間未命名；3F 西側 7 m 推斷為屋頂）。共用改動：樓層比整棟小很多時（任一邊 <85%）以該層自己的範圍置中放大（`FloorFrame.region`，網站 `floorFrame`）；多邊形房間的標籤放在房內最大的直立矩形（`MapSpace.labelBox`／網站 `labelBox`／預覽工具 `label_box`） |
| 1.2.26 | `8031c3c` | 使用者重新說明圖資館（`/root/大樓平面圖/圖資館/細節/`）：1–6F 紅框是共構大樓的獨立區域，只能從 1F 獨立入口進出；1F 藍框是行政區域；2F 演講廳範圍照藍線重畫。拿掉 1.2.23 的 `closed`（紅線 ✗），樓層 JSON 改用 `zones`：`name`、`note`、`polygon`、可選 `entrance`（`at`、`toward` 朝內）。App／網站／預覽工具畫成淡灰底加虛線邊、區域名稱放在區內最大的空地，入口標「獨立入口」；點區域內的房間，副標顯示「獨立區域，由 1 樓獨立入口進出」（`MapFloor.zoneOf`、網站 `zoneOf`） |
| 1.2.27 | `30bec65` | 人文管理學院及外文系 1F–4F（`renguan.py`，照片 `/root/大樓平面圖/人文管理學院及外文系/IMG_6117–6120`，館內「人文及管理學院各樓層平面配置圖」，北朝上）。1F 照告示單一比例（34×25 m，含西側弧形的 103 階梯教室）；2F–4F 告示是填滿框的長方形，x 乘 0.9、往東移 3.4 m 後電梯、兩座 45° 樓梯與中庭西牆都和 1F 對齊（上層不蓋到階梯教室的弧形西端）。OSM 外框整面西側都是圓弧，但上層告示西側是方正房間，以告示為準。學校的教室代碼不明，房號放在名稱（101 外國語文學系專業教室（一））；各層 unit：1F／2F／4F 外國語文學系、3F 人文及管理學院。總覽地圖 `PLANS` 加 way 397462976 |
| 1.2.28 | `f0a5348` | **午餐吃什麼**（與 iOS `Features/LunchPicker` 一致）：`lib/features/lunch/`，路由 `/tools/lunch`，小工具第一格（`CampusServices.lunch`）。類別、菜色、抽籤（重抽必換、逐格放慢、震動與讀屏公告）照 iOS。第 3 步不同：iOS 用 MapKit 在 App 內列店家，Android 沒有免金鑰的同等服務，改成按鈕用 `geo:` 開手機的地圖 App 在固定中心（宜大、宜蘭火車站）搜尋該菜色，沒有地圖 App 時退回 Google 地圖網頁；App 不送出任何資料。另修斜放樓梯（多邊形 stairs）的踏階：原本照外接矩形畫會跑出框，改成垂直於最長邊並裁在多邊形內（App `floor_map_painter.dart`、網站 `treads()`、預覽工具 `treads()`） |
| 1.2.29 | `5db456f` | 使用者回報午餐吃什麼第 3 步有兩顆地圖搜尋按鈕（每個範圍一顆）：改成上方 `NiuSegmented` 選「宜大周邊／宜蘭火車站」，下方一顆「在地圖搜尋＜菜名＞」；選擇存在 SharedPreferences `lunchPicker.area` |
| 1.2.30 | `ac525f8` | 使用者提供人文管理學院在校務系統上的教室代碼，只有五個：人文308、人文402、人管階梯教室、語101、語102。`renguan.py` 的 `CODES` 依告示房號放進 `aka`（課表找得到、地圖仍顯示告示房號）。4F 告示 401 東側沒編號的那間當作 402（推測，待使用者確認） |
| 1.3.0 | `b0a6960` | 內容同 1.2.30。使用者要求：這次正式版有小工具、校園地圖、午餐吃什麼等新功能，版本號升到 1.3.0 |
| 1.3.1 | `7b59384` | 內部調整，功能和 1.3.0 相同 |
| 1.3.2 | `69f3881` | 課表交換：和 iOS 互掃的 QR Code 交換課表、看同學課表、多人比對共同空堂（見「課表交換」一節） |
| 1.3.3 | `28387b5` | 課表交換的 QR Code 中間加上 App logo（畫面與傳送的圖片都有） |
| 1.3.6 | `832814a` | 功能與 1.3.3 相同，只升版。versionCode 157、158 已在 internal 用過，下一版從 160 開始 |
| 1.3.7 | `831878e` | 學校 2026-10-28 改版 SSO 登入頁後出現「登入驗證未完成」。`SsoApiClient.info` 改成跟學校頁面一樣，帳號欄位依序接受 `acnt`、`Account`、`account`、`Username`、`username`，也接受沒有 `data` 外層的回應；失敗訊息後面加上錯誤代碼（例如 `sso_identity_missing`、`HTTP 401`），方便從截圖判斷原因。**根因未在實機確認**（Turnstile 擋自動化，無法在伺服器端重現） |
| 1.3.8 | `7de017f` | **1.3.7 沒修好，真正原因是 TLS**：ccsys1.niu.edu.tw（SSO API）的憑證鏈到 2022 年的 TWCA CYBER Root CA，卻沒附上給 TWCA Global Root CA 的交叉憑證（ccsys、euni、acade、sso、webpacx 都有附）。Dart 在 Android 讀的系統憑證庫在舊機上沒有這張根憑證，所以 `/SSO/API/Authorization/info` 握手失敗（Dio 回 `unknown`／`HandshakeException`），WebView 用較新的憑證庫所以登入頁正常。`core/network/school_trust.dart` 的 `SchoolTrust` 在 `main` 設定 `HttpOverrides.global`，在裝置根憑證之外加上 TWCA CYBER Root CA（SHA-256 3F:63:BB:28…C5:58，2047 到期）。學校若補上交叉憑證就不再需要，但留著無害 |
| 1.3.9 | `e2821e7` | 多人比對的共同空堂改成**人數熱度格**（`group_availability.dart`）：每節依有空人數深淺、全員打勾；點格子顯示「N 人中 M 人有空」、有空的人（點名字只看他有空的時間，藍色）與其他人的課名；沒有全員空堂時列「最多人有空的時間」（至少 2 人）。一對一比對仍用週視圖 |
| 1.3.10 | `f8126ae` | 學校的圖書館 `QRCode/Number/`、`QRCode/Create/Barcode` 改成要帶 ccsys1 SSO Bearer token（同 iOS 1.7.1）。`LibraryRepository` 用 `CampusSession.ssoTokenFor(account)` 取同帳號的 token，另加 Origin／Referer `https://ccsys1.niu.edu.tw`；401／403 時呼叫 `rejectSsoToken` 標記需重新登入，畫面顯示「登入狀態已過期…」。Android 沒有 token 續期，iOS 會先續期再背景重新登入 |
| 1.3.11 | `a84f8e9` | 學校新版點名（`local/niuattendancequick`）：QR 內容是 `qrcheckin.php?sessionid=…&code=niuq1.<時間>.<簽章>`，老師畫面約 35 秒換一次。`attendanceQr` 兩種格式都收。新版網頁流程是「確認 QR code 簽到」（等 3 秒，學生自己按確認簽到）→「簽到已暫存」（留在頁面，被抽中會自動換成複核碼）。`attendanceOutcome` 對前者回 `requiresAction`、後者回新的 `pending`，兩者都直接顯示學校網頁，不自動按按鈕。新版連結不提供分享。頁面文字依 2026-12-03 使用者錄的影片，實際 HTML 還沒看過 |
| 1.3.12 | `631681d` | 新版點名的 GPS 模式。外掛（`local/niuattendancequick`）有 QR、GPS＋QR、僅 GPS、手動四種；頁面：`qrcheckin.php`（QR）、`checkin.php?sessionid`（GPS，GPS＋QR 會再帶 code）、`audit.php`（複核）、`status.php`（暫存頁輪詢 JSON，要 sesskey）。僅 GPS 沒有 QR，學生從 Attendance 活動頁的「GPS 定位簽到」按鈕進入，app 裡是出席紀錄的「在學校網頁查看完整紀錄」。新增定位權限（`ACCESS_FINE/COARSE_LOCATION`，`MainActivity` 的 `requestLocation`），`MoodleWebScreen` 與點名結果頁只允許 `https://euni.niu.edu.tw` 取得定位（`school_location.dart`）。`quickCheckInOutcome` 用外掛 zh_tw 字串判斷結果（可用 `core_get_component_strings` 取得）。隱私權政策已加定位說明 |
| 1.3.13 | — | 定位權限會讓 Play 預設要求 `android.hardware.location*`，1.3.12 因此少支援 8 部裝置。Manifest 把 `location`、`location.gps`、`location.network` 都標成 `required="false"`。之後加任何權限都要檢查它隱含的硬體需求 |
| 1.3.14 | — | 校方 SSO 改版：請求帶 `X-Auth-Transport: cookie`，token 改放 HttpOnly cookie，sessionStorage 的 `niu_sso_token` 啟動時會被刪掉，登入完成後 app 一直等不到 token。`schoolLoginStateScript` 改成監看頁面自己的 `POST /SSO/API/Login` 回應（XHR 與 fetch），回應若帶 token 就直接用；只標示登入成功時，`SchoolLoginDriver` 用 `CookieManager` 讀 `ccsys1` 上 JWT 形式的 cookie（refresh 排後），交給 `acceptToken` 用 Bearer 驗證。登入成功 5 秒內仍拿不到憑證就顯示「無法取得登入憑證」，不再卡到逾時 |
| 1.3.15 | — | 1.3.14 讀不到 cookie 憑證：學校的 cookie 是 `niu_sso_at`，內容是加密的 JWT（JWE，五段），1.3.14 只認三段的 JWT。`pickSchoolCookieToken` 優先取 `niu_sso_at`，三段或五段都接受。已確認這個值當 Bearer 呼叫 `/SSO/API/Authorization/info` 與圖書館 `/QRCode/Number/` 都回 200 |
| 1.3.16 | — | 快速點名改成在 App 介面操作。確認頁（有「確認簽到」按鈕的 requiresAction）顯示 App 自己的確認鍵和學校倒數；學生按下後，App 才用 `quickConfirmScript` 按網頁上的按鈕，不會自動按。暫存（pending）也改成 App 畫面。這些頁面的倒數、暫存狀態和複核碼都是原頁面用 JS 更新，不會觸發 `onLoadStop`，所以 `onPage` 期間每秒輪詢 `inspect(poll: true)`；輪詢時忽略 unknown。寫入 Attendance 後切到成功畫面，被抽中複核就切到網頁並震動 |
| 1.4.0 | — | 新增館藏查詢（小工具、圖書館頁「更多服務」，路由 `/library/catalog`，不需登入）。細節見「館藏查詢（1.4.0）」 |
| 1.5.0 | — | 成績「期中」分頁加上期中預警，首頁提醒卡可移除、可在期中頁關閉。細節見「期中預警（1.5.0）」 |
| 1.5.1 | — | 1.5.0 有預警卻顯示「目前沒有期中預警資料」：載入時 viewFrame 會短暫出現一份沒有表格的空白 `GRD3060_01`，script 把它當成沒有資料。改成只認有 `#DataGrid` 的 `_01`，沒有「詳」也要等 1.5 秒才回傳空清單 |
| 1.5.2 | — | 成績改成快取優先（使用者 2026-12-16 要求）：`AcademicPortalScreen(cacheFirst: true)` 開頁時有快取就直接顯示、不開 WebView；下拉（`RefreshIndicator`）或右上角重新整理才讀學校，沒有快取時照常讀。切換學期／期中／歷年各自用自己的快取。首頁預警提醒因此也只會在讀過期中後更新 |
| 1.5.3 | — | 期中預警改成可收合的卡片（記住收合狀態 `grades.warningCollapsed`）；首頁提醒的開關從期中頁移到「設定 → 首頁 → 期中預警提醒」（使用者 2026-12-16 要求）。另外修正期中／學期「已公布」：學校把未上傳的成績顯示成「未上傳」，以前只把空白當未公布，所以顯示 11/11；`GradeCourse.termScore` 把空白與「（尚）未上傳／公布／送出／登錄／輸入」當成尚未公布，「未通過」照常算已公布 |
| 1.5.4 | — | 期中預警卡片預設收合（使用者 2026-12-16 要求）；手動展開過才會記住展開 |
| 1.5.5 | — | 學校 2026-12 改了 SSO API：`niu_sso_at` 只收 Cookie（加 `Origin: https://ccsys1.niu.edu.tw`），帶 Bearer（就算同時有 Cookie）一律 403，假 token 回 401；`Dart/…`、`okhttp/…` 的 User-Agent 也會 403，`SsoApiClient` 改送 `NIULife (Android)`。圖書館 QRCode 不再收 SSO token，要先 `POST /SSO/API/Authorization/qrcode-ticket`（Cookie＋Origin，body 要有長度，否則 IIS 回 411）換 `{Ticket, Exp}`（約 2 分鐘），再拿 Ticket 當 Bearer 呼叫 `sso.niu.edu.tw/QRCode/Number/`、`Create/Barcode`。info、GUID、門禁碼、借書條碼都用真實帳號實測過 |
| 1.5.6 | — | 新版本功能提示（同 iOS `WhatsNewStore`）：`lib/features/whats_new/whats_new.dart`。更新後第一次停在首頁分頁時跳出「本次更新內容」底部面板，按「開始使用」或滑掉都算看過；設定「關於」有「本版更新內容」。紀錄在 SharedPreferences `app.whatsNew.lastSeenVersion`；沒有紀錄時，偏好設定是空的就當新安裝（不跳、直接記下版本），否則只顯示不超過目前版本的最新一筆（正式版使用者跳過幾個沒有說明的修正版也看得到）。**發佈要介紹自己的版本前，在 `ReleaseNotes.catalog` 最上面加一筆**，版本號要和 pubspec 的 versionName 一致；純修正的小版本可以不加 |
| 1.5.7 | — | 使用者回報請假紀錄卡在「正在向學校系統讀取資料」、學校網頁停在首頁。原因：選單資料夾（如「學生請假」是 `TreeView_PopulateNode`，第一次點才向學校載入子項目）的載入失敗時，`leaveMenuNavigation` 只會重試最後一層，資料夾不會再點。現在資料夾點了 3 秒仍沒有展開（`<節點 id>Nodes` 不存在或 `display:none`）就再點，最多兩次；已展開的不會再點（避免收合）。用真實帳號在 Chrome 攔掉 1～2 次載入驗證過，約 5／8 秒讀到。新版本提示：沒有紀錄的舊使用者改為顯示不超過目前版本的最新一筆 |
| 1.5.8 | — | 使用者回報在學證明顯示「找不到你的註冊資料」。學校 2026-12 改了「查詢註冊」（ENR5020_01）：只列登入者自己，拿掉 `#Q_STNO` 查詢欄和 `GoToPrint` 列印鍵（原始碼註解「列印在學證明已改由其他程式提供」）。`registrationExtractScript` 沒有 `Q_STNO` 時改用表格各列一致的學號、有資料就可列印。PDF 舊網址 `ccsys…/AcadeExport/StudyProved/{學號}` 現在沒登入會導到登入頁。新流程（`CertificateService.download`，純 HTTP、每次下載自帶 cookie、只允許 acade／ccsys 的 https）：`session.academicEntry()` 的 `Login.aspx?GUID` 登入 acade → 選單「學籍及畢審→註冊作業→列印在學證明」的 `MenuRedirect.aspx?url=…`（`url` 是加密的固定值，寫在 `CertificateService.menuRedirect`）回傳 `window.open('https://ccsys…/StudyProvedSso?GUID=…')` → 302 `Account/Sso?guid=…`（設 ccsys cookie）→ 302 `StudyProved` 回 PDF。GUID 一次性。用真實帳號以 curl 跑通並確認 PDF 內容；Dart 版只有模擬測試（token 過期）。選單的加密 `url` 若改變，會顯示下載失敗，要重抓選單 onclick |
| 1.5.9 | — | 使用者回報 1.5.8 登入顯示「登入驗證未完成（HTTP 403）」。學校 2026-12-17 起 SSO API 對 User-Agent `NIULife (Android)` 一律回 403，訊息「不支援此用戶端，請改用瀏覽器開啟校務入口網」（其他任何 UA 都正常回 401），1.5.6 正式版同樣受影響。使用者決定改送 Android Chrome 的 UA：共用常數 `schoolUserAgent`（`school_clients.dart`），SSO API 和在學證明下載都用它。學校若再改成檢查 `Sec-Fetch-*`／`sec-ch-ua` 或 Cloudflare Turnstile（CSP 已允許 challenges.cloudflare.com），純 HTTP 會失效；長期建議找電算中心談正式存取 |
| 1.5.10 | — | 使用者回報在學證明卡在校務系統首頁。用真實帳號在 Chrome 照 app 流程（GUID 登入 → MainFrame → 直接載 `ENR5020_01.aspx`）跑是正常的；另開一個 acade 登入不會踢掉原本的；過期 session 會 302 到 `TimeOutPage.aspx`（app 已處理）。推測同請假：WebView 漏掉在 MainFrame 發出的換頁，而 `AcademicPortalScreen` 同一網址只載一次。改成 `PageRequests`：同一網址 4 秒後仍停在原頁就再要一次，最多 3 次。裝置上的實際原因未證實 |
| 1.5.11 | — | 1.5.10 又出現登入 HTTP 403：學校把 1.5.9 寫死的那串 Chrome UA 整串列入封鎖（同串加任何字尾也 403，改版本號或機型就 401）。改成同 iOS `DeviceUserAgent`：`lib/core/network/device_user_agent.dart` 讀系統 WebView 的 UA，去掉 `Build/…`、`; wv`、`Version/4.0` 當作這支手機的 Chrome UA，每台不同；啟動時 `DeviceUserAgent.load()`，SSO API（interceptor）和在學證明下載都等它。讀不到時才用 `fallback`。長期仍建議找電算中心談 |
| 1.5.12 | — | M 園區「即將截止」：`UpcomingRules.when`（今天／明天（二）／12/24（四）＋時間，午夜 00:00 寫成前一天 24:00）、`countdown`（剩 N 分鐘／小時（<48h）／天、已逾期…）；逾期依 `cutoffdate` 分 `late`（逾期・還能補交）與 `closed`（已截止・無法繳交，排最後）；分組 今天／明天／本週／之後，卡片內也有組標題；每列左側是課程色條（`courseHue`，由 `UpcomingController.show(hues:)` 傳入），右側倒數徽章（<24h 橘、逾期紅）。課程頁「下一份待繳」改顯示倒數。`whats_new_test` 新增檢查：`ReleaseNotes.catalog` 第一筆必須是 pubspec 版本，**每次發版都要寫本次更新內容**（使用者要每版都跳提示；內容先給使用者改過再寫進去） |
| 1.6.0 | — | **M 園區改版第二批**。課程卡片 `MoodleCourseCard(pending:)` 標「N 份要交」（`UpcomingController.pendingIn`，不算已截止）。課程頁總覽加「最近的教材」（`course_files.dart`：`CourseFile.from` 把 resource 與 folder 裡的檔案攤平、新的在上，7 天內標 NEW，`CourseFilesScreen` 可搜尋）；只有一個檔案的資料夾直接開檔。**沒有改回分頁**：1.0.30 為了跟 iOS 一致刻意拿掉分頁，保留總覽。「所有課程公告」（`moodle_announcements.dart`）：M 園區主頁「即將截止」下一列，`AnnouncementsController` 平行讀各課公告（單一課失敗不影響其他），未讀只存手機（`moodle.announcements.read`／`.since`，第一次使用前 14 天的算已讀，登出時 `AnnouncementReads.clear()`），可篩未讀與課程、全部標為已讀。交作業（`assignment_rules.dart`）：從 `configs` 讀 `filetypeslist`（只認 `.ext`，群組名稱如 document 不檢查）、`maxfilesubmissions`、`maxsubmissionsizebytes`，上傳前擋格式／數量／大小；上傳確認列出上傳後的檔案與被取代的舊檔；繳交確認列出要交的檔案，逾期時說明遲交與 `cutoffdate`。作業頁截止時間改用 `UpcomingRules.deadline` |
| 1.6.1 | — | 使用者回報通知內的連結不能點。公告貼文與通知原本都 `plain()` 成純文字。新增 `moodle_linked_text.dart`：`linkedRuns` 保留 `<a href>`（只收 http/https）並把內文裸網址轉成連結（遇中文標點停），`MoodleLinkedText` 用 `openMoodleUrl` 開（M 園區頁在 App 內，其他用瀏覽器）；通知改成點進 `MoodleNotificationScreen` 看全文＋「開啟相關頁面」。**公告已讀改為與 M 園區同步**（使用者決定）：學校是 Moodle 5.1，有 `mod_forum_set_forum_tracking`、`mod_forum_mark_posts_read`。`trackedAnnouncements` 對 `trackingtype` 1（選擇性）且未追蹤的公告區開啟追蹤（會改使用者在網站的設定），討論帶 `tracked`；有追蹤時以 `numunread` 判斷未讀，打開時 `markPostsRead([討論第一篇 id])`，全部標為已讀也一起送；失敗不影響，手機上的已讀紀錄一律優先。**兩支寫入 API 的參數（`forumid`/`targetstate`、`postids[i]`）是照 Moodle App 推測，未對真實帳號實測**（使用者不想在自己帳號上試），裝置上要確認網站端是否真的變已讀 |
| 1.7.0 | — | **獎助學金**（首頁服務，排在在學證明後，路由 `/scholarships`，`lib/features/scholarships/`）。來源是校務系統選單「獎助學金」：列表 `SGM2015_01.aspx`（`progcd` 入口頁只是把 mainFrame 導到 `_01`，直接載 `_01` 可行），#DataGrid 欄位 分類／身分條件／獎助學金名稱／金額／申請資格／應繳資料／注意事項／申請期限（`YYYY/MM/DD ~ YYYY/MM/DD`）／相關辦法、文件、檔案（`a[href]`，只收 https）；有的列名稱是空的（不是延續列，顯示「學校未填名稱」）。期限最後一天算整天（台北次日 0 點截止），分 受理中／即將開始／已截止／未提供期限。「我的紀錄」三頁：`SGM2050_01`（獎助學金申請）、`SAC5020_01`（學雜費減免）、`SAC5010_01`（就學貸款），預設 0 筆，`scholarshipRecordsPrepare` 清空學年後按一次 `QUERY_BTN1`（標記存 sessionStorage，因為可能整頁重載），欄位原樣讀出（`ScholarshipRecords` 去掉 學號／姓名／空欄），含「狀態／結果」的欄位當徽章。2026-12 只看過就學貸款有資料（學年期、系所年級、應繳／加貸／申貸金額、審查狀態、家庭所得級距），另兩頁欄位未知所以用通用顯示。學校幾乎沒有線上申請（`SGM2010_01` 含逾期也是 0 筆），所以 App 不做申請，只開辦法與申請表：niuosa 等公開網址用瀏覽器；acade 的 `downloadFile.aspx` 要登入，用新的 `SchoolDownload`（從在學證明抽出的「自帶 cookie、手動轉址、只允許 acade／ccsys」下載）先走 `academicEntry` 再下載，用在學證明的 `viewPdf` 開。測試：`test/fixtures/scholarship_dom.cjs` |
| 1.8.0 | — | **停車位申請**（路由 `/parking`；1.8.2 起在「小工具」頁，`lib/features/parking/`）。校方新系統「停車場承租管理系統 v2」：`https://ccsys1.niu.edu.tw/ParkingV2/`（Angular，API 在 `/ParkingV2/API`）。**登入**：一般的 `/SSO/API/GUID/<學號>` 換到的 GUID 拿去 `auth/sso-exchange` 會回 404 `SSO_ACCOUNT_NOT_FOUND`；SSO 入口的「停車續約申請」磚是 `GrantBound`，要 `POST /SSO/API/GUID/grant/<PKID>`（目前 157）。`SsoApiClient.grantedGuid(token, address)` 從 `AppList/allApps` 依 `SYSURL` 找 PKID 再 grant（不寫死 157），`CampusSession.grantedGuid` 包 401/403。sso-exchange（JSON `{guid}`）設 `pms_auth`（HttpOnly）與 `XSRF-TOKEN` cookie，token 約 20 分鐘。**原生只讀**（`ParkingClient`，自帶 cookie）：`parking/scooter-applications/me`、`/init`，`parking/car/me`，`parking/car-applications/init`；回 `capacity`（used/limit/disabledReason）、`openWindow`（機車 year/sms 期間；汽車 startAt/closeAt/lotteryAt/phase：Open/BeforeOpen/AwaitingLottery/AfterLottery）、`canApplyNew`、`activeVehicles`、`history`；init 有 `rates`、`applicationMemo`（汽車是 HTML、機車是純文字，`parkingMemoText` 轉成分行）。時間都是無時區的台北時間。**車位欄位只照網頁 JS 推得**（測試帳號沒有車位）：carNumber、carColor、rentKind（汽車 年/月、機車 年/學期）、rentType、rentStartAt/rentCloseAt、status（active/expiring/pending-payment/pending-start/pending-lottery/reviewing/rejected/expired/refunded/lottery-lost）＋statusLabel、amount、discountName/paymentLabel、paymentTime、memo（退件原因）、actions.{voucher,renew,refund,vehicleChange}.{enabled,reason,url}、subApplications.{refund,vehicleChange}.statusLabel、canModifyApplication/canCancelApplication；歷程 carNumber、rentType、rentStartAt/CloseAt、verifyStatusLabel。有車位的帳號要確認顯示。**申請、續約、車籍變更、退租、繳費單、修改／取消都交給校方網頁**（使用者選的方案，App 不送任何寫入）：`ParkingWebScreen` 每次 grant 新 GUID，開 `ParkingV2/login?guid=…&returnUrl=<路徑>`，網頁自己換登入後導到該頁；新申請與續約前面包 `/rules?type=S|C&return=…`（同網頁，先同意管理辦法，同意紀錄 24 小時有效）。WebView 只允許 ccsys1 的 `/ParkingV2/`。**WebView 內上傳駕照／行照（`<input type=file>`）沒有實機測過**。回到原生頁會重新讀取。2026-12 學生端：機車學年制 600／學期制 400（中低收入 400/200、低收入 200/100），學年期間開放；汽車每年約 8/5–8/21 登記、8/26 抽籤，月制 2000／年制 4000，之後只有學號 P/C/N 可申請。測試：`test/features/parking/parking_test.dart`，fixture `test/fixtures/parking/overview_2026-12.json` 是真實回應（已拿掉個資） |
| 1.8.1 | — | 桌面小工具「快捷列」加第五格「停車位」（`ic_quick_parking`、`niulife://parking` → `/parking`，request code 24），minWidth 改 300dp、minResizeWidth 250dp |
| 1.8.2 | — | 使用者要的是把「停車位申請」從首頁移進 App 內的「小工具」頁（`CampusServices.toolbox`：館藏查詢、校園地圖、停車位、午餐），不是桌面小工具；1.8.1 的快捷列停車位格與 `niulife://parking` 已撤回 |
| 1.8.3 | — | 使用者要求保留 1.8.1 的快捷列停車位格，從 8d80b8b 還原（停車位申請仍在「小工具」頁，不回首頁）。使用者要求不單獨發版，併入 1.9.0 |
| 1.9.0 | — | **教學評量**（首頁服務，接手郵件包裹的位置，路由 `/questionnaires`，`lib/features/questionnaires/`）。教師教學評量：SSO 入口「期末教學反應意見調查」（PKID 76）的 SYSURL 是 `https://ccsys.niu.edu.tw/qnr/sso.aspx?`、參數 `GUID`，用的是和教務系統一樣的帳號 GUID（`/SSO/API/GUID/<帳號>`，新的 `SsoApiClient.accountGuid`／`CampusSession.accountGuid`；`academicEntry` 改成用它，session 端三個 GUID 方法共用 `_withToken`）。期中的入口是 `qnr/login.aspx?`（PKID 75），同樣參數，目前沒接。教學助理問卷 `https://ccsys.niu.edu.tw/TAQnr/index.aspx` **沒有 SSO 入口**，只有帳號密碼（`ContentPlaceHolder1_Account`／`_PWD`），App 不存密碼，所以只自動帶入帳號。WebView 各自只允許 ccsys 的 `/qnr/`、`/taqnr/`（不分大小寫）。填答期間讀學年行事曆標題含「教學評量」的事件（進行中或下一個）。**登入後的問卷頁沒看過**（token 過期），原生只做入口；若要列出各課填答狀態，需要新的 SSO token 研究 `qnr/sso.aspx` 之後的頁面。郵件包裹移到「小工具」（`toolbox`：郵件包裹、停車位、館藏查詢、校園地圖、午餐）。含 1.8.3 的快捷列停車位格 |
| 1.9.1 | — | **教學評量改成原生**（使用者要求）。`QuestionnaireClient`（`questionnaire_client.dart`，ccsys 的 ASP.NET，自帶 cookie、手動轉址）：TAQnr 只能帳密登入（`index.aspx` 的 `Account`／`PWD`／`ButLogin`，成功轉到 `QnrList.aspx`），密碼來自「記住登入」（`RememberSchoolLogin`）或頁面上輸入一次（不保存）；教師教學評量走 `qnr/sso.aspx?GUID=`（失敗且有記住登入時改用 `Qnr/index.aspx` 帳密），清單在 `StdSeleList.aspx`。清單是 RadGrid（`tr.rgRow/rgAltRow`，表頭：TA 是 學年學期／課程名稱／TA姓名／填寫狀況，教學評量是 序號／課號／課程名稱／開課班級／填寫狀況），未填的列有 `a[href]`（TA：`Q001.aspx?id=…`）。`QuestionnaireForm`（`questionnaire_form.dart`）依文件順序通用解析：粗體 span 當段落標題、`label.control-label` 後的 span／text 當課程資訊、無 `for` 的 label 當題目、select／radio 群組／CheckBoxList（`…$pipeline$0..5`）／textarea，hidden 與 text 欄位原樣送回。TA 問卷分兩段：先只有 DP01（有／無 TA）＋`Button2`「送出」，選「有」送出後同頁展開 11 題（互動形式複選、q1–q7 五級量表 5..1、TB51／TB52 選填）＋`Button1`「確認送出」。**學校送出成功後回的還是同一頁、看不到提示**（2026-12-21 用使用者帳號實際送出「計算機概論」確認），所以 `submit` 題目變多才算下一段，否則重讀清單看該課是否變成已填畢。**教師教學評量的作答頁沒看過**（測試帳號已全部填完），解析不出題目時改開 `QuestionnaireWebScreen`（把 client 的 cookie 設進 WebView）。fixture：`test/fixtures/questionnaires/`（姓名、學號已換掉） |
| 1.9.2 | — | **選課試排**（首頁服務，排在郵件後，路由 `/course-planner`，`lib/features/course_planner/`，不需登入）。資料不在 App 端爬：`course-data/scripts/scrape.py <學年期>`（純標準庫）經 `outside.aspx`（mainPage＝路徑的 UTF-16LE base64）匿名開 TKE3210「教師教室班級課表查詢」，用 **ASP.NET AJAX 局部回傳**（`ScriptManager1=AjaxPanel|<控制項>`、`__ASYNCPOST=true`、`X-MicrosoftAjax: Delta=true`；一般 POST 會回 403 訊息）逐棟（`Q_CLSSRM_BUILD`）逐間（`Q_CLSSRM_ID`＋`QUERY_BTN4`）查週課表，格子是「班級 `<a onclick=fn_open(PKNO)>`課名`</a>`<br>老師」，格子位置＝星期／節次／教室；再逐門讀課程大綱 `PRG1100_02.aspx?OP=Y&PKNO=`（span id：`M_COSID` 課號、`M_CRD` 學分、`M_CHOICE_NAME` 必選修、`M_MAX_ST`／`M_CHOICE_QTY` 上限／選課人數、`M_OPEN_CLASS_NAME`、`M_COS_ENGLISH_FG`、`M_IS_LONGDIST_CURRI`、`M_RMK`、`M_CH_TARGET`、`M_CH_PREOBJ`；多數欄位換行後是英文，取第一行）。輸出 `course-data/terms/1152.json`＋`update_index.py` 產生 `index.json`，App 從 GitHub raw 讀（`PlannerRepository`，離線用上次的副本）；沒排教室的課不會出現。試排存在裝置（`PlannerStore`，SharedPreferences `coursePlanner.<學期>`）。分享連結 `https://niu-life.app/plan?t=1152&c=<PKNO>.<PKNO>`（`plannerLink`／`parsePlannerLink` 只收 4 位數學期與大寫英數代碼），QR 沿用課表交換的 `ScheduleQrView`，App Links 加 `/plan`，`campusDeepLink` 轉成 `/course-planner?t=&c=` 後詢問取代或合併。**網頁版**在 niu-life-site 的 `/plan`（`src/pages/plan.astro`、`src/scripts/course-planner/`，2026-12-21）：讀同一份 GitHub raw 資料，搜尋／篩選／週課表／衝堂／課程詳細，試排存在瀏覽器 localStorage（同樣的 `coursePlanner.<學期>` 鍵），分享用同一種連結＋QR，打開分享連結時詢問取代或合併後把網址清掉；掃描只在支援 `BarcodeDetector` 的瀏覽器顯示（其他人直接用相機開連結）。規則改動時兩邊要一起改。完整說明見 `course-data/README.md` |
| 1.9.3 | — | 學校 2026-12-21 起 SSO API 少了 `Sec-Fetch-Site/Mode/Dest` 就回 403 `UNSUPPORTED_BROWSER`「您的瀏覽器版本過舊」（不論 UA）。照 iOS `SchoolServerTrust.applyBrowserHeaders`（12/17 起就有送）補上：`DeviceUserAgent.sameOriginFetch`（Accept、Accept-Language、`Sec-Fetch-Dest: empty`、`Sec-Fetch-Mode: cors`、`Sec-Fetch-Site: same-origin`），`SsoApiClient` interceptor 和 `ParkingClient` 都帶。1.9.2 以前（含正式版 1.5.10）登入都會 403。新版本提示沿用 1.9.2 的選課試排內容（1.9.2 只上過 internal） |
| 1.9.4 | — | 登入時學校以「不是瀏覽器」拒絕（403 且回應含 `UNSUPPORTED_BROWSER`、「瀏覽器」或「用戶端」，`schoolRefusedClient`）不再顯示籠統的「登入驗證未完成（HTTP 403）」，改顯示「校務登入系統已更新：學校校務登入系統已更新驗證方案，請至 Google Play 檢查是否有最新版本。」並附「前往 Google Play」（`SchoolLoginRejection.outdatedApp`）。另加**瀏覽器備援**（`lib/core/network/browser_fetch.dart`）：`SsoApiClient` 收到這種拒絕時，`BrowserFallback` 改用隱藏的 `HeadlessInAppWebView` 開 `ccsys1/SSO/`，把 `niu_sso_at` 設進 WebView cookie，在頁面裡用 `fetch()`（`credentials: 'include'`）重送同一個請求，UA、Sec-Fetch、client hints、TLS 都是手機真的瀏覽器；成功後這次執行期間的 SSO 請求都直接走瀏覽器（`preferBrowser`）。瀏覽器也被拒才顯示上面的更新提示。Cookie、Origin、Referer、UA、`Sec-*` 交給瀏覽器自己帶。**沒有在手機上實測過**（學校目前不擋補了標頭的請求，備援不會觸發）；停車 API（`ParkingClient`）還沒有備援 |
| 1.9.5 | — | 選課試排 UI：「掃描匯入」「分享試排」移到右上角（分享只在有課時出現），摘要卡拿掉按鈕列，試排空的時候才顯示一顆「去找課」；課程詳細的「加入／移出試排」按下後關閉彈窗，snackbar 顯示「已加入「課名」」並可「復原」（`toggleClosing`） |
| 1.9.6 | — | **伺服器推播（FCM 主題）**。`firebase_messaging`，`lib/features/notifications/push_topics.dart`：每次啟動等 `AppAnalytics.firebaseReady` 後訂閱 `announcements` 主題（通知設定「App 公告」開關，SharedPreferences `push.announcements`，預設開），不送任何帳號資料、不存 token。點通知依 data `link`（只收 `campusDeepLink` 認得的）開頁，預設新路由 `/announcements`；App 在前景時用 snackbar。Android 頻道 `announcements_v1`「App 公告」在 `MainActivity.onCreate` 建立，manifest 設預設頻道與 `ic_notification`。Android 13+ 沒有通知權限就不會顯示（App 不會主動要權限，打開任一通知開關時才要）。**發送**：`.github/workflows/push.yml` ＋ `app-content/scripts/send_push.py`（FCM HTTP v1，google-auth）：`announcements.json` 推上 main 時，新出現且 `"push": true`、今天在 start–end 內的公告推一次（`pushLink` 可指定 `niulife://…`）；Actions 頁手動觸發可自填標題／內容／連結。需要 GitHub Secret `FCM_SERVICE_ACCOUNT`（專用服務帳戶，只給 Firebase Cloud Messaging API Admin；project id 從 JSON 讀，不進 repo）。2026-12-21 已設定（金鑰檔在 repo 外，位置見本機 memory），`validate_only` 驗證過可發送。隱私權政策（App 內與 niu-life-site）已補 FCM。**iOS 要 Qian 在 Firebase 上傳 APNs 金鑰並接 FCM 才收得到** |
| 1.9.7 | — | 選課試排「找課」先列 100 門，捲到離底部 800 px 內再多畫 100 門（`_CoursePlannerScreenState.shown`，`NotificationListener<ScrollUpdateNotification>`，一幀最多加一頁），換關鍵字或篩選時回到 100。網頁版同樣做法（IntersectionObserver） |

另外：

- google-play-developer MCP 已登記帳號 `niu-app`（金鑰在 `/root/.config/google-play-developer-mcp/service-account.json`），是目前使用中的帳號。
- GA 的 MCP（官方 `analytics-mcp`）2026-10-06 登記在本機 Claude Code 的 user 設定，沿用 Play 的服務帳戶；帳戶與專案資訊只記在本機，不寫進 repo。2026-10-07 起可以查（API 已啟用、服務帳戶有 GA4「檢視者」）；資源 ID 記在本機記憶。新 session 才會載入工具。GA 看的是 `first_open`／活躍使用者，下載數要看 Play Console。
- MCP 工具已經可以直接用，服務帳號對 `me.windless.niulife` 有權限。

## 通知系統（0.13.7）

- 入口在「設定 → 通知 → 通知設定」，畫面在 `lib/features/notifications/notification_settings_screen.dart`。
- 排程邏輯在 `lib/features/notifications/campus_notifications.dart`，規則照 iOS 的 `Core/Models/AppState.swift` `NotificationScheduler`：

| 項目 | 規則 |
|---|---|
| 作業死線 | M 園區 14 天內到期的作業，截止前 24 小時通知，最多 20 項 |
| 重要日期 | 行事曆裡 `important`／`deadline` 類別、30 天內的日期，前一天台北時間 08:00 通知，最多 20 項 |
| 上課前提醒 | 每週上課前 10 分鐘。用原有的 `ScheduleReminders.kt`，提醒時間鏈式排程，一次只排下一堂 |

- 原生端 `CampusNotifications.kt` 負責單次通知：Flutter 每次把同一類的通知整批取代，排一個不精確的 AlarmManager 鬧鐘；送出時已遲到超過 6 小時的就丟掉。開機或 App 更新後會恢復排程；登出時，`ScheduleStore.clear` 會一起清掉。
- 什麼時候重新排程：App 啟動或還原 session、登入、課表快取更新時（`app.dart` 的 `_syncNotifications`）、切換開關、按「立即更新通知」。**沒有背景輪詢**，這點和 iOS 一樣。
- 上課提醒如果沒有手動設過學期日期，會用行事曆 `semesters` 欄位裡的 `classesStartDate` 到 `endDate`（`CalendarSnapshot.semesters`）。
- 上課提醒開關已經從課表選項移走；課表選項現在只剩「學期日期」和「匯出到行事曆」，並且會讀出裝置上已存的學期日期。
- 通知點下去的深層連結：新增 `niulife://moodle`、`niulife://calendar`，寫在 `lib/app/deep_links.dart`。
- iOS 的 Live Activities 和遠端即時動態沒做，Android 沒有對應功能。

## 圖書館設備預約（0.13.9 起，0.13.10 依 iOS 重新設計）

- 入口：「圖書館」頁底部 →「設備預約」，路由是 `/library/spaces`。程式在 `lib/features/library/`：
  - `webpac_client.dart`：API client。
  - `library_space_session.dart`：session 存取。
  - `space_models.dart`：模型、時段計算和篩選。
  - `space_booking_controller.dart`：狀態，對應 iOS 的 `LibraryEquipmentViewModel`。
  - `library_space_screen.dart`：畫面。
- UX 照 iOS 的 `Features/Library/LibraryEquipment*.swift`（qian403/NIU-app，2026-10-01）：
  - 兩個分頁：「預約設備」和「我的預約（數量）」。
  - 三個步驟卡片：選日期（14 天日期條，加「其他日期」）、選類別和設備、選開始時間（30 分鐘一格，分上午、下午、晚上）。
  - 底部固定的預約列：顯示摘要，用滑桿調整時長，按「核對預約」後重新查詢，開確認頁，然後送出。
  - 我的預約：可以搜尋，用日期範圍或設備篩選。
- 規則要用**所選設備的 equipId** 查 `getDayReservedByReader`。剩餘額度 = `maxCanReserveTotalUnit − inReserve`。
- 預約或取消送出後如果斷線、逾時或收到 5xx，會丟出 `SpaceUncertain`。這種情況不自動重送，要使用者重新整理「我的預約」並按「我已核對最新紀錄」後，才能再送出。
- 後端是凌網 HyLib WebPAC（`https://webpacx.niu.edu.tw`），走 GraphQL `/api/HyLibWS/graphql`。需要 `HYSESSION` cookie 和 `X-CSRF-Token`，token 從 `/equipment` 頁面的 `"csrfToken"` 取得。
- 登入：mutation `ssoLogin(user, pass, captcha: "", encrypt: true)`。帳號和密碼都用 AES-256-CBC 加密，金鑰寫死在網站前端，格式是 `ivHex:base64`。帳密和學校 SSO 共用。errorType 3 表示一個身分有多張證，要再呼叫 `ssoChooseLogin`。
  - **真實帳密的登入流程還沒實測過。** 加密有用 Python 算出的測試向量驗證。
- Session 存在 vault 的 `librarySession` 欄位，內容是 `{account, session}`。登入學校時會順便建立。舊使用者如果有「記住登入」就自動登入，沒有就在畫面上請他輸入一次密碼。
- 用到的 API：
  - `getEquipmentGroupInfo`：取群組，只顯示 `ebPolicy` 不是 null 的群組；「長期研究小間511」對學生沒有 policy。
  - `getEquipmentInfoList` 和 `getReserveEquipmentList`：取房間和已被預約的時段。
  - `getDayReservedByReader`：取規則，`equipId` 必須是真的房間 ID。
  - `reserveEquipmentCir`：預約，時間格式是 `YYYY/MM/DD HH:mm`，`muserid` 固定 100。
  - `getEquipmentByReader(status: Reserve|Borrow)`：我的預約和使用中。
  - `cancelEquipmentCir(eccId: equipmentCirContent.id)`：取消。
- 2026-10-01 用使用者的 session 實測過一次：預約 523討論室 10/02 10:00–11:00（預約編號 26762），之後已取消。
- 示範模式用 `DemoSpaceService`，資料存在記憶體裡。

## 校園信箱（0.13.11）

- 使用者選的是**全原生**介面（不是 iOS 的 WebView）。入口在首頁服務的第一格「校園信箱」，路由 `/mail`，深層連結 `niulife://mail`。程式在 `lib/features/mail/`：
  - `numail_client.dart`：API client 和 `MailService` 介面。
  - `mail_session.dart`：登入，以及 vault 的 `mailSession` cookie 封套。
  - `mail_captcha.dart`：解析 SVG、轉成 PNG、用 ML Kit 辨識。
  - `mail_screen.dart`：登入畫面、信件匣、列表、搜尋、多選。
  - `mail_detail_screen.dart`：讀信、附件、回覆／轉寄。
  - `mail_compose_screen.dart`：寫信、附件、草稿。
  - `mail_body_view.dart`：用 WebView 顯示 HTML 信件內容，會自動調整高度並先清理內容。
- 後端是 NUMail（`https://ms.niu.edu.tw`，`mail.niu.edu.tw` 也可以用）的 JSON API，路徑在 `/api` 底下。
  - 驗證方式：`XSRF-TOKEN` cookie 和 `X-XSRF-TOKEN` header 由用戶端自己產生、兩邊要一樣，再加上伺服器發的 `SESSIONID`、`NMV`、`io` cookie。
  - 信件匣名稱要用 **base64url** 編碼，例如 INBOX 是 `SU5CT1g`。
  - 前端的 source map 是公開的（`/NUMail/static/js/main.*.chunk.js.map`），有完整原始碼可以參考。
- 用到的 API：
  - `GET /box`：信件匣和未讀數。
  - `GET /mails/box/{b64}?page&sort=date&asc=false`：信件列表，每頁 20 封。
  - `GET /mails/search?all=&box=`：搜尋。
  - `GET /mails/box/{b64}/{uid}`：讀信，回傳 `mailGroup[0]`。**讀信不會自動標成已讀。**
  - `POST /mails/box/{b64}/{uids}/flags {flags:["Seen"]}`：標成已讀，取消已讀用 `DELETE .../flags/Seen`。
  - `POST .../move {dstBox}`：搬移。不在垃圾桶和草稿裡的信，「刪除」等於搬到 Trash；`DELETE /mails/box/{b64}/{uids}` 是永久刪除。
  - `GET .../attachment/{partId}`：下載附件。
- 寫信流程：
  1. `POST /draft {inReplyTo, references}` 建立草稿，回傳 `{id}`。
  2. 附件：上傳新檔用 `POST /draft/{id}/attachments`（multipart 欄位名 `file`）；轉寄原信附件用 `POST /draft/{id}/attachments/append {attachmentId, cid}`。
  3. 寄出用 `POST /draft/{id}/send {receiver, cc, bcc, subject, type, body}`，存草稿用 `POST /draft/{id}/save`，捨棄用 `DELETE /draft/{id}`。
  4. 編輯既有草稿時，先用 `GET /draft/uid/{uid}` 取回內容。
- **寄信不會自動重送。** 如果送出後逾時或收到 5xx，會丟出 `MailUncertain`，請使用者先查看「寄件備份」。
- 登入：`POST /auth/login {username, password: base64(utf8), captcha}`，接著用 `GET /auth/user` 核對帳號。
  - 一定要輸入驗證碼。驗證碼是 svg-captcha：6 條實心路徑，加上 2 條 `fill="none"` 的干擾線。App 把它轉成 PNG，用 ML Kit（`google_mlkit_text_recognition`）辨識；在登入畫面上，辨識結果會預先填好，使用者可以修改。
  - 自動登入最多試 3 次：登入學校時順便建立，或者用「記住登入」存的帳密。
  - 錯誤訊息的對應方式照 iOS 版 `MailService.swift`，包含 2FA。
- 2026-10-01 用使用者提供的 session 做過**唯讀**實測：信件匣、列表、讀信、搜尋都正常，讀信後未讀狀態沒有改變。**真實帳密登入、ML Kit 辨識率、寄信、上傳附件、搬移和刪除都還沒在真機上測過。**
- 示範模式用 `DemoMailService`，資料存在記憶體裡。
- 0.13.12 修正的問題：
  - **不要在信件內容的 WebView 開 `useShouldInterceptRequest`。** 在 Android 上開了之後，`initialData` 會載入空白頁，信件內容整個不見（在模擬器上已確認）。外部圖片改成由 `sanitizeMailHtml(remoteImages: false)` 直接拿掉 `src` 來封鎖。
  - 搬移、刪除、標記這類修改操作，伺服器回傳 2xx 加純文字，例如 `OK`，**不是 JSON**；只要是非 GET 的請求，就以狀態碼判斷成功。
  - 右上角的按鈕改成 `MailWebScreen`：在 App 內打開學校的 NUMail 手機版，並帶入原生登入取得的 cookie。
- 0.13.13 的改動：
  - 寬版信件會用 CSS `zoom` 縮小到螢幕寬度。**Android WebView 的 `innerWidth` 會被寬內容撐大**，所以畫面寬度改由 Flutter 端量好，用 `VIEW_WIDTH` 注入頁面。
  - 縮小時信件上方會顯示「原始大小」，打開 `MailOriginalScreen`：全螢幕顯示，可以雙指縮放。
  - 信件列表改成每頁 20 封，用上一頁、下一頁切換，點頁碼可以跳頁。原本的捲到底自動載入已經拿掉。
- 0.13.14：Word／Outlook 產生的信會把圖片寫成行內 `style="width:6.5in;height:3.2in"`，優先權高過 `height:auto`，被 `max-width` 縮窄後就變形。`sanitizeMailHtml` 現在只要圖片有寬度，就拿掉固定高度，改用 `aspect-ratio: auto w / h`；CSS 另外加 `object-fit:contain` 當保險。已在 Chrome 以 390px 寬驗證各種寫法的比例都正確。
- 這台機器有 Android 模擬器：`/opt/android-sdk/emulator/emulator -avd niu_api36 -no-window -gpu swiftshader_indirect`，可以用示範帳號登入測試 UI。

## 導覽與 UX（0.13.15）

- 三個主分頁改用 `StatefulShellRoute`，建法集中在 `CampusShell.route(...)`（`lib/app/campus_shell.dart`）。分頁本體是 `PageView`，可以左右滑；三個 branch 都設 `preload: true`，滑動時才不會看到空白頁（代價是啟動時就會載入 M 園區課程列表）。
  - 每個分頁的狀態會保留，例如課表選的星期幾。
  - 不在首頁時，返回鍵會先回首頁；在首頁再按一次才離開 App。
  - 點目前所在的分頁，會回到該分頁的第一頁。
- 分頁內要開新畫面時，記得推到 **root navigator**（`rootNavigator: true` 或 `context.push` 頂層路由），不然新畫面會被包在可以滑動的分頁裡。
- 測試裡用 `scrollUntilVisible` 時要指定 `scrollable:`，因為 `PageView` 本身也是一個 Scrollable。
- 課表**不做**左右滑換日，會和分頁的滑動衝突。
- 課程詳情的 6 個分頁改成 `PageView`，可以左右滑；只在滑到或點到時才載入，看過的分頁會保留。
- UX 檢視的結論（2026-10-02）：
  1. 頁首統一：0.13.18 已處理。`NiuScrollPage` 全部改用單列 `SliverAppBar`，跟 `NiuAppBar` 一樣；主分頁的標題用 `headlineSmall`、不顯示返回鍵。
  2. 主分頁上方留白：0.13.17 已處理。
  3. M 園區的課程代碼、4. 首頁姓名出現兩次、5. 今天課上完後的顯示：**使用者決定維持現狀，不要再提。**
  7. 郵件包裹要先填收件人：使用者後來改主意，1.0.5 已改成自動查詢自己的郵件（見「郵件包裹」）。
  6. 請假頁的重新整理：0.13.18 已處理。右上角一個按鈕加下拉更新，`refreshAll()` 依序讀統計和紀錄（紀錄維持目前頁數）；讀統計時按返回取消，就不會接著讀紀錄。

## 校務系統成績（0.13.16）

- 成績頁（`lib/features/grades/grades_screen.dart`）走 `AcademicPortalScreen`：先開 acade 的 `MainFrame.aspx`，再點選單 `menuLabel`，然後用 `gradeExtractScript` 讀 DOM。
- **acade 的 `MainFrame` 一直載著 `timeoutFrame`（`timeout.aspx`），高度是 0，裡面有密碼欄。** 以前 `portalInteractionScript` 把它當成可見的登入框，所以三個分頁都卡在「請在學校網頁完成驗證或登入」。現在大小為 0 的 frame 和它底下的所有 frame 都不檢查。
- 期中（GRD5131）和學期（GRD5130）會同時載入兩頁：
  - `mainFrame` 是 `_01`，查詢頁，也有 `#DataGrid`，欄位是 學年期／系所／學號／姓名。
  - `viewFrame` 是 `_02`，結果頁，欄位是 序號／學年度／學期／選別／中文課名／成績。
  - 擷取時要挑表頭有「成績」的那頁，而且要等 `readyState === 'complete'`。結果頁沒有「xxx 學年度第 x 學期」字樣，學期名稱改從每列的學年度和學期組出來（`GradeCourse.semesterLabel`）。
  - 成績還沒上傳時是「未上傳」；排名還沒出來時頁面寫「第 名」，App 會當成沒有排名。
- 歷年成績的選單會導到 `MenuRedirect.aspx`，再用 `window.open` 開 `ccsys.niu.edu.tw/MvcTeam/Tutor/StudentCourseScoreSso?GUID=…`，最後落在 `StudentCourseScore`，讀 `#accordion修課紀錄`。**Android 的 `onCreateWindow` 拿不到腳本開的網址**（flutter_inappwebview 用 `getHitTestResult()`，只有最後點的連結），以前會停在空白的 MenuRedirect 頁直到逾時；現在 `academicNavigationScript` 直接從 `MenuRedirect.aspx` 的 `window.open('…')` 讀出網址，交給一般導覽載入（2026-10-13，用使用者的 cookie 在 headless Chrome 停用 `window.open` 重現 App 流程，約 5 秒讀到頁面）。一年級上學期的帳號，這頁本來就是空的。
- 驗證方式：用使用者提供的 acade cookie，以 headless Chrome 透過 DevTools Protocol 重現 App 的輪詢流程（導覽、檢查、點選單、擷取），三個分頁都能在 2 到 5 秒內讀到資料。**還沒在 App 裡用真實帳號實測過**；App 是用 SSO 換 GUID 登入，沒辦法直接帶 cookie 進去。

## 成績與在學證明快取（0.13.17）

- 成績、在學證明加了快取：
  - `PortalSnapshotCache`（`lib/core/session/portal_snapshot_cache.dart`）存在 vault 的 `portalCache`，綁帳號，登出時清掉。key 有 `grades.midterm`、`grades.finalTerm`、`grades.history`、`registration`。
  - `AcademicPortalScreen` 新增 `cacheKey`：打開時先顯示上次的資料，上方用 `NiuSyncStatus` 顯示「正在更新」，背景照常向學校讀取，讀到後換成新資料並更新快取。讀取失敗、逾時或學校要求登入時，保留舊資料並顯示「更新失敗，顯示上次的資料」和「再試一次」。沒有快取時，行為和以前一樣。
  - 在學證明的 PDF 不靠 WebView session，所以顯示快取時也能用。1.5.8 起的流程見版本表 1.5.8（以前直接下載 `StudyProved/{學號}`，學校已改成要登入）。

## Google Analytics（0.13.19）

- 用 Firebase Analytics（`firebase_core`、`firebase_analytics` 套件會帶入原生 SDK，不需要另外加 BoM）。程式在 `lib/core/analytics/app_analytics.dart`。
- **只送固定的名稱**：
  - 畫面：路由路徑或主分頁，例如 `home`、`grades`、`library_spaces`。
  - 功能和結果：`login`／`login_failed`(reason)、`mail_login`(result, captcha: as_read／edited／unread／two_factor)、`mail_send`、`attendance`(outcome)、`leave_apply`、`event_register`／`event_cancel`／`event_update`、`library_reserve`／`library_cancel`、`certificate_open`、`schedule_export`、`notification_setting`。
  - 錯誤：`load_error`(page = `AcademicPortalScreen` 的 title, reason)。
  - **絕對不要**放進帳號、學號、姓名、成績、課名、信件主旨或任何學校回傳的文字。
- 不收集的情況：debug 建置、商店截圖建置、示範模式、使用者在「設定 → 隱私 → 分享匿名使用統計」關閉時（預設開啟，整列都可以點）。
- Manifest 預設 `firebase_analytics_collection_enabled=false`，App 讀到使用者的選擇後才開啟，所以使用者關閉後重新啟動也不會送資料。廣告 ID、AdServices、Install Referrer 權限都已移除，也關閉了自動畫面追蹤。
- 驗證方式：用 release 版搭配 `adb shell setprop debug.firebase.analytics.app me.windless.niulife`，在 logcat 的 `FA` 看「Logging screen view」。已確認開啟時會上傳（204），關閉後切換頁面、重新啟動都是 0 筆。
- **Play Console 的資料安全性表單要配合更新**（使用者處理）。

- **自訂維度（2026-10-08 整理）**：App 和網站送出的參數要在 GA 註冊成自訂維度才查得到，而且不會回溯。事件範圍：`reason`、`page`、`result`、`method`、`kind`、`enabled`、`outcome`、`action`、`captcha`、`check`、`state`、`batch`、`store`（網站）、`color`、`mode`；使用者範圍：`widgets`。2026-10-08 服務帳戶升為「編輯者」後，已用 Admin API（analytics-mcp venv 的 `admin_v1beta.create_custom_dimension`）全部建立。新增參數時用同樣方式補建。新增參數時記得一起註冊。

## 捷徑、小工具與上課中通知（1.0.1）

- **App 捷徑**（長按圖示）：`res/xml/shortcuts.xml` 有四個：快速點名、課表、M 園區、圖書館入館碼，分別開 `niulife://attendance`、`schedule`、`moodle`、`library`。圖示是 `drawable/shortcut_*.xml`（自適應圖示，淺藍底加主色圖案），圖案來自 Material Icons Round（Apache 2.0）。
- **小工具**（配色都在 `values/widget_colors.xml`，有深色版本）：
  - 「快捷列」（`QuickWidget.kt`，4×1）：點名、課表、M 園區、入館碼四個按鈕。
  - 「下一堂課」（`NextClassWidget`，2×2）：顯示上課中或下一堂；今天沒課了，就顯示 7 天內下一個有課的日子。
  - 「今日課表」（`ScheduleWidget`，4×3）：今天的課，底部有「快速點名」和「入館碼」按鈕。
  - 課表類的小工具會用 `WidgetClockReceiver` 加 `wakeBy`，在上下課時間點和半夜更新。
  - **RemoteViews 不能用單純的 `<View>`**，用了小工具會顯示 Can't load widget；間距請用 margin。
- **原生端的課表副本**：小工具、上課提醒、上課中通知都讀 `ScheduleStore` 的 snapshot。`CampusNotifications.refresh()` 每次都會呼叫 `_saveSchedule()`，只要有課表和學期日期就寫入（以前只有開啟上課提醒時才寫，所以小工具一直顯示「同步課表」）。
- **新版點名**（1.3.11、1.3.12，見版本表）：`qrcheckin.php` 的確認頁、暫存頁都留在學校網頁上給學生操作；複核碼是頁面自己用 JS 切換，不會觸發 `onLoadStop`，所以 app 不追蹤複核結果。
- **快速點名的入口**是 `AttendanceEntry`：先等 M 園區登入恢復，成功就直接開掃描器，只有真的沒登入時才顯示 M 園區登入。以前冷啟動會停在 M 園區頁面。
- **上課中通知**（`ClassInProgress.kt`）：
  - 「通知設定 → 上課中通知」，預設關閉；開啟時跟上課提醒一樣，會把課表和學期日期寫進原生端（`CampusNotifications.setClassNow`）。
  - 上課時顯示一則低優先、常駐的通知：課名、教室、幾點下課、系統倒數，以及當天下一堂。下課時用 `setTimeoutAfter` 自動消失。
  - 連續節次在 `scheduleBlocks` 已經合併成一個區塊，所以只會顯示一則通知。
  - 在模擬器上把時間調到上課時段驗證過：會顯示、下課會消失、會自動接下一堂。
- **鬧鐘都改用 `AlarmManager.wakeBy`**（在 `ScheduleStore.kt`）：
  - 不精確的鬧鐘最多會延遲「距離觸發時間的 75%，上限 1 小時」。以前上課提醒排在幾天後，可能晚一小時才響。
  - 現在每次只設在剩餘時間的 1/1.75 處，響了之後再排更近的一次，最後一步不到一分鐘，最多晚 45 秒。
  - 不需要精準鬧鐘權限。Doze 仍可能延後。
- 公車功能確定不做，`lib/features/bus` 和測試已刪除。

## 建置工具（1.0.4）

- 依 Play Console 的建議，升級到 Flutter 3.47.5 範本使用的版本：**AGP 9.1.1、Gradle 9.3.1、Kotlin 2.4.0**，google-services 外掛升到 4.4.4。Flutter 支援的 AGP 最高是 9.2，不要升到 9.3 以上。
  - **升級建置工具時，`toolchain.json` 要一起改**，`tool/check_toolchain.py` 會比對，CI 也會檢查。
  - Gradle wrapper 的 `distributionSha256Sum` 要用 Gradle 官方公布的值。
  - AGP 9 預設開啟最佳化資源縮減（build 產物裡有 `optimized_processed_res`）。
  - `flutter_inappwebview_android` 1.1.3（2024 年後就沒更新）還在用 `proguard-android.txt`，AGP 9 預設不允許，所以 `gradle.properties` 加了 `android.r8.proguardAndroidTxt.disallowed=false`。插件更新後就拿掉。
  - `android.builtInKotlin=false`、`android.newDsl=false` 是 Flutter 遷移工具加的，先保留。
- **無邊框畫面**：`MainActivity.onCreate` 呼叫 `WindowCompat.enableEdgeToEdge(window)`（需要 androidx.core 1.17.0），讓 Android 14 以下也跟 15 以上一樣畫到系統列底下。
- 這台機器多了 Android 14 模擬器 `niu_api34`，可以測舊版 Android。release 版在上面驗證過：示範登入、主分頁、信件底部按鈕、設定頁捲到底，都沒有被系統列遮住。
- 發版指令請整串用 `set -e`。曾經發生驗證失敗，但後面不同行的 commit／push 還是執行，結果推了一個 CI 會失敗的 commit（`4c13851`）。

## 期中預警（1.5.0）

- 學校頁面：「成績及計分冊 → 期中預警 → 學生查詢當學期預警」，`GRD3060`。`_01` 是學期清單（只有當學期一列，會自己開「詳」），`_02` 在 viewFrame 顯示各科明細，`#DataGrid` 欄位：序號、課號、授課教師、中文課名、期中警示（`是`／空白）、期中評量成績、出席率、報告/評量、其他、開課班級。
- **期中評量成績、出席率、報告/評量是 disabled checkbox**（`DataGrid_ctlNN_IS_WARYING`／`IS_ATTEND`／`IS_ASSESS`），不是文字，要讀 `input.checked`。
- 不另開分頁（使用者 2026-12-16 決定，成績分頁不要再多），放在「期中」最上面。實作是 `gradeExtractScript(GradeMode.midterm)` 兩段式（`lib/features/grades/grade_warnings.dart` 的 `gradeWarningStage`）：
  1. 讀到 GRD5131 結果後，把成績存在 top window 的 `__niuMidterm`（以 `__niuAcademicRun` 區分每次讀取）。
  2. 同一個 WebView 點選單（葉節點；沒展開就先點「期中預警」；同一次讀取同一個連結只點一次，避免把資料夾關回去），讀到 `_02` 才把 `{...成績, warnings}` 一起回傳。`_01` 沒有任何列時回傳 `warnings: []`；20 秒等不到就回傳 `warnings: null`（畫面顯示「這次沒有讀到」），不擋成績。
  - 2026-12-16 用使用者的 session 實測，整段約 7 秒。
  - **載入中 viewFrame 會短暫出現沒有表格的空白 `GRD3060_01`**（`GRD5131` 也一樣）。只認有 `#DataGrid` 的 `_01`；沒有「詳」也要等 1.5 秒才當成沒有資料。App 會在頁面 readystatechange 時立刻 poll，所以比 750ms 間隔更容易抓到中間狀態；之後改這類 script 要用高頻輪詢（約 80ms）實測。
- 快取在原本的 `grades.midterm`；1.5.0 以前的快取沒有 `warnings`，不顯示預警區塊。
- 首頁提醒 `GradeWarningReminder`（`CampusHomeScreen.reminders`，在公告上面）只讀 `grades.midterm` 快取，不在背景開 WebView，所以要看過一次「期中」才會出現。按 X 會記住這組被預警的課號（`grades.warningDismissed`），之後預警科目變了才會再出現；「設定 → 首頁 → 期中預警提醒」（`grades.warningReminder`）可以完全關閉；1.5.3 以前這個開關在期中頁，使用者覺得放那裡很奇怪。期中頁的預警卡片可收合，**預設收合**（`grades.warningCollapsed`，沒存過就是收合），收合時標題列列出科目名稱。點卡片開 `/grades?tab=midterm`。
- 示範模式的期中資料有一科預警。測試：`test/fixtures/grade_warning_dom.cjs`（兩段流程、沒有資料、逾時）。

## 館藏查詢（1.4.0）

- 和 iOS 的「館藏查詢」小工具功能一致。入口：小工具第一格，和「圖書館」頁「更多服務」；路由 `/library/catalog`，不需要登入，示範模式也直接查真實館藏。
- 程式：`lib/features/library/catalog_client.dart`（API 與模型）、`catalog_screen.dart`（搜尋、篩選、結果）、`catalog_book_screen.dart`（書目與各冊館藏）。
- 同一個 webpacx GraphQL，但是匿名：先 GET `/`，從 `__NEXT_DATA__` 拿 `session.csrfToken` 和 `initialI18nStore.zh.common`（把 `common:webpac.tablelanguage.2` 這類代碼翻成中文）。請求非 200 時重建 session 重試一次。
- `search(Input: SearchForm)`：`searchField`（FullText／TI／PN／SU／ISBN）、`filterField`／`filterValue`、`startYear`、`cln`。第一頁同一個請求帶 `queryGrouping` 取篩選項（LANG、CLN、LOC、PN、SU、SE；只有一個選項的不顯示）。
- 「實體館藏」：電子書沒有館藏代碼，所以先用不帶篩選的 grouping 取這個關鍵字的 CLN 代碼（排除 EB），放進 `cln`（多個值是 OR）；同一關鍵字只查一次。沒有任何實體代碼時直接回空結果。
- 在館狀態：每頁一個請求，用 alias `h<id>: getHoldByKeepSite(Input: $f<id>)` 一次查完。`bookStatusName == common:webpac.book_status.1` 才算在館；卡片顯示在館的那一本的樓層與索書號。失敗只是不顯示狀態。
- 最近搜尋（8 筆）與「實體館藏」開關存在 SharedPreferences（`library.catalog.recent`、`library.catalog.physicalOnly`）。

## 郵件包裹（1.0.5）

- `lib/features/postal/postal_screen.dart`。學校郵務系統（`ccsys2.niu.edu.tw/GA/Postal/`）是公開查詢，不帶學校帳密。一次查詢會同時查三種狀態（學校表單一次只能查一種），狀態篩選在本機做。
- 跟 iOS 的 `PostalQueryViewModel.prepare` 一樣，打開頁面時用 profile 的 `chName` 自動查詢。
  - `chName` 等於帳號時視為還沒有姓名（profile 還沒載入時會這樣），不查詢。
  - 監聽 `CampusSession`：profile 晚到或改名時，只有表單還是自動填的狀態（沒手動改姓名、沒填手機或郵件號碼）才會重新查詢，不會蓋掉使用者輸入的條件。
  - 結果是自動查的，會顯示「依登入姓名查詢」。
- 和 iOS 的差異：iOS 把自己的包裹和「其他查詢」分成兩個畫面；Android 維持同一個表單，改姓名就能查別人。

## 程式架構整理（1.0.6）

完整說明在 `docs/android-flutter-architecture.md` 的「結構」一節。重點：

- `lib/` 分四層：shared → core → features → app，下層不能引用上層。`tool/check_architecture.py` 會檢查，`verify.sh` 也會跑。
- **示範模式**：每個功能有自己的 `*_demo.dart`（例如 `postal/postal_demo.dart`），原本集中的 `features/demo/demo_services.dart` 已刪除。示範用 PDF 與結果文字在 `core/demo/demo_documents.dart`。
- 校務系統 WebView 畫面從 `core/web` 搬到 `features/academic_portal/`。
- Model 不放在 screen 檔：`events/event_models.dart`、`schedule/schedule_models.dart`；設定頁拆出 `privacy_screen.dart`、`credits_screen.dart`；GitHub raw 下載在 `core/network/public_content.dart`；校曆 providers 在 `academic_calendar/calendar_providers.dart`。
- 測試資料夾對應 `lib/`（`test/features/<功能>/`），共用假物件在 `test/support/fakes.dart`，HTML／jsdom 在 `test/fixtures/`。
- 2026-09-30 的 UI 檢視紀錄移到 `docs/archive/`。
- 1.0.7 拆開超過 1000 行的畫面檔，現在最大的是 `academic_portal_screen.dart`（989 行）：
  - 圖書館預約：步驟卡片、日期條、時段在 `space_booking_steps.dart`，底部預約列與確認頁在 `space_booking_bar.dart`，我的預約卡片在 `space_reservation_card.dart`。
  - M 園區：一個畫面一個檔，`moodle_screen.dart`（分頁）、`moodle_courses_screen.dart`（課程列表與 `MoodleList`）、`moodle_course_screen.dart`、`moodle_module_screen.dart`、`moodle_forum_screen.dart`、`moodle_assignment_screen.dart`；`pushMoodle`、`openMoodleUrl`、附件按鈕在 `moodle_links.dart`。
  - 請假申請的節次與送出確認頁在 `leave_application_sheets.dart`；信件列表項目與分頁在 `mail_list_widgets.dart`。
- 還沒處理、可以接著做的：
  - `moodle` 和 `attendance` 互相引用（課程頁開點名、點名用 M 園區 repository）；`authentication/login_screen.dart` 登入後直接建立 M 園區、活動、信箱、圖書館的 session。目前可運作，要拆的話可以改成在 app 層註冊。

## 請假頁（1.0.9）

- 統計卡（`LeaveTypeStatistics`）：有請假的假別做成等高卡片，依寬度 1～3 欄，每列用 `Expanded` 填滿（4 種排 2 × 2）；0 節的假別合併成一行灰字。假別名稱用 `leaveTypeShortName` 去掉括號裡的子類別，例如「產假（產前假／陪產假…）」只顯示「產假」，完整名稱留在 Tooltip 和讀屏。
- 明細打開時，若沒有簽核流程、或請假紀錄比明細新，就自動讀取一次（`_autoLoaded` 避免失敗時一直重試），和 iOS 的 `.task { loadDetail }` 一樣。
- 簽核流程照 iOS 的 `LeaveApprovalTimeline`：多讀「簽核人」「簽核意見」和流程名稱（欄位存在才讀）；已簽核打勾、簽核中時鐘、退回紅色圖示；學校自動填的「(申請送出)」「(已簽核，查無簽核意見。)」「(自動歸檔)」不顯示；最新的退回意見放在明細最上面。
- 1.0.11 請假節次：`LeavePeriodEntry`／`leavePeriodEntries`（`leave_application_data.dart`）依表頭讀節次表（請假日期、請假節次、課程名稱、授課教師…），沒有表頭時依格子內容判斷；申請表另存 `periodHeaders`。`LeavePeriodSchedule`（`leave_widgets.dart`）依日期分組並合併同一堂課的連續節次。節次選擇格照 iOS 拆成教師／課名／教室三行。**真實帳號的表頭與格子內容還沒驗證**，讀不到時會退回用格子內容判斷。
- 學校實際有 10 種假別（含「心理健康假」），示範資料改成 10 種，並多一張「退回」的假單（`D1150921`）。

## 整週課表（1.0.12）

- `lib/features/schedule/schedule_week_view.dart`：橫軸星期（一～五，週末有課才出現）、縱軸節次（只顯示整週第一堂到最後一堂的範圍）。用 `scheduleLessons(..., mergeConsecutive: true)` 把同一堂課的連續節次合成一格；顏色依課名雜湊，同一門課每天同色；今天的欄位淡色底、上課中的格子加外框；點格子開底部面板（時間、教室、老師、開啟 M 園區課程）。
- 1.0.14 重新設計：`ScheduleWeekView(now:, height:)` 由課表頁傳入台北時間與可用高度（螢幕高度扣掉約 290dp 的標題列、切換、底部分頁與同步列），列高在 58dp～93dp 間填滿畫面；星期下方有日期；今天整欄淡藍底；`_NowLine` 依節次時間把紅線放在現在的位置（下課時間停在節次交界，第一節前、最後一節後不顯示）；課程格是較深的課程色底＋左側色條；**所有天數都塞進螢幕寬度，不再左右捲動**，欄寬小於 56dp 時字縮小一級。
- **模擬器每次開機都回到舊快照**：用 `-no-snapshot-save` 啟動，所以先前裝的 App 不會保留，開機後是快照裡的 1.0.1，截圖前一定要先 `adb install -r` 最新 APK（`smoke_android.py` 不加 `--no-install` 會自動安裝）。
- 這台模擬器的快照帶著 `wm density 210`（畫面像兩倍大的平板），每次開機都會回到 210。檢查版面前先 `adb shell wm density reset` 回 420（真實手機的大小）。`smoke_android.py` 在兩種密度都跑過。
- 課表頁上方的「單日／整週」切換存在 SharedPreferences 的 `scheduleWeekView`。

## 公告（1.0.12）

- 來源是 `app-content/announcements.json`，格式與發布方式寫在 `app-content/README.md`。**使用者發公告只要改這個檔、revision 加一、推到 main**，不用發新版。
- `lib/features/announcements/`：`announcement_repository.dart`（格式驗證、revision 只能往前、快取在 application support、一小時內不重讀）、`announcement_board.dart`（首頁卡片＋一次性彈窗；關掉的卡片與看過的彈窗用 SharedPreferences 記 id）、`announcements_screen.dart`（設定 → 公告、公告內容頁）。
- 每則可設 `start`／`end`（台北日期，含當天）、`minVersion`／`maxVersion`（例如只對舊版顯示「請更新」）、`popup`、HTTPS 連結。
- App 內建的公告清單永遠是空的（內建的公告在不更新的舊版上會一直留著）。測試只檢查 `announcements.json` 格式；CI 已加上 `app-content/**` 觸發，推錯格式 CI 會失敗，App 則繼續用上一份有效內容。
- 商店截圖建置（`NIU_STORE_SCREENSHOTS`）不顯示公告。
- `smoke_android.py` 會自動按掉公告彈窗。
- 2026-10-05 發過一則測試公告（id `2026-10-05-test`，revision 2），同一天已刪除（revision 3，清單是空的）。下一則公告的 revision 從 4 開始。

## 平板（第一階段 1.2.1 完成）

- **`NiuLayout`**（`lib/shared/niu_layout.dart`）：`wide = 600`（以內容區寬度判斷，導覽列已扣掉）、`readable = 720`、`spacious = 1040`。`NiuLayout.gutter(context)` 回傳 `max(20, (寬度 - 上限) / 2)`，`NiuLayout.page(context, top:, bottom:, maxWidth:)` 產生頁面 padding。新頁面的列表 padding 用它，不要直接寫 `NiuSpacing.gutter`；底部面板、相機畫面、網頁內容維持固定留白。
- **導覽**：`CampusShell` 寬度 ≥600 改 `NavigationRail`（88dp），內容區用 `MediaQuery` 告知扣掉導覽列後的真實寬度，所以各頁的 `MediaQuery.sizeOf` 是可用寬度。手機橫向（寬 ≥600）也會用側邊導覽列。從分頁推出去的詳情頁（成績、課程等）是全螢幕、沒有導覽列。
- `NiuScrollPage` 與 `NiuBottomBar` 已套用；其他自己排版的頁面（首頁、課表、成績、M 園區列表與課程、作業、問答、請假、在學證明、信箱、活動批次、時數、自訂課程、桌布、登入、點名結果）也已改用 `NiuLayout.page`。
- **首頁**：寬螢幕左欄「今天＋快速點名」、右欄「校園服務」，內容最寬 1040；服務格子每列依寬度 2～4 個（每格至少 200dp）。
- **課表**：使用者沒選過單日／整週時，寬螢幕預設整週；整週時最寬 1040，單日 720。
- **檢查方式**：不建 debug APK，用 widget test 渲染成圖片：測試裡用 `FontLoader` 載入 `/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc`（覆蓋 Roboto 等字族）與 `/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf`，`FlutterSecureStorage.setMockInitialValues({})` 後 `CampusSession.instance.enterDemo()`，pump `NiuApp`，再用 `matchesGoldenFile` 加 `--update-goldens` 輸出 PNG（820×1180、1180×820、400×860，devicePixelRatio 2）。部分按鈕字型沒載入會顯示方塊，屬測試環境問題。預覽檔不要 commit。
- **第二階段（未做）**：校園信箱、M 園區、請假紀錄改左右分欄（列表＋內容）；製作 7 吋與 10 吋平板商店截圖上傳 Play。

## 官網（2026-10-05）

- 獨立 repo：**windlessme/niu-life-site**（本機 `/root/niu-life-site`），**Astro + TypeScript + GSAP ScrollTrigger**（2026-10-05 從手寫 HTML 改寫，使用者要求換開發技術），輸出純靜態網站，推到 `main` 由 GitHub Actions 建置並部署到 GitHub Pages。結構與開發方式見該 repo 的 README。
- 正式網址：**https://niu-life.app/**（2026-10-05 上線，強制 HTTPS，Let's Encrypt 憑證涵蓋 www；`www` 轉到主網域）。DNS 在 Cloudflare，紀錄必須維持「僅 DNS」（灰色雲朵），否則 GitHub 無法續約憑證。
- 首頁是捲動敘事（參考 nycu.life 的架構，插畫與文案自製）：開場貼紙飛進手機、功能區 01～06 固定切換、許願池連回報表單。**一律播放完整動畫，不參考系統的「減少動態效果」**（使用者 2026-10-05 決定：他的手機和電腦都有開，看不到動畫）。功能區截圖用商店截圖模式在模擬器拍（見網站 README）。
- 隱私權頁網址是 **https://niu-life.app/privacy**（`/privacy.html` 也可以）。
- **App Links（1.0.16）**：網站 `/.well-known/assetlinks.json`（Play Console 產生，憑證是 Google 保管的簽署金鑰，只有從 Play 安裝的 App 會驗證通過；debug／預覽版不會，屬正常）。Manifest 宣告 `https://niu-life.app/download` 與 `/open/` 前綴並 `autoVerify`；`lib/app/deep_links.dart` 的 `campusDeepLink` 把 `/download` 導到首頁、`/open/schedule|attendance|library|mail|moodle|calendar` 導到對應頁（完整網址或只有路徑都接受）。網站對應的說明頁在 niu-life-site 的 `src/pages/open/[feature].astro`，新增功能時兩邊一起改。在模擬器上用 `adb shell am start -a android.intent.action.VIEW -d <網址> me.windless.niulife` 驗證過路由。
- **下載連結 https://niu-life.app/download**：手機自動前往 App Store／Google Play，電腦顯示按鈕與 QR Code；可加 `utm_*` 參數，Android 會帶進 Play 的安裝來源。海報、社群貼文用這個。
- 網站 GA：`G-TQSN4NFDVD`（與 App 同一個 Firebase GA4 資源的網站串流 16044768167），記頁面瀏覽與 `store_click`；隱私權頁最後一節說明網站本身的統計。
- **待使用者處理（1.0.0 已審核通過）**：Play Console 的隱私權政策網址改成 `https://niu-life.app/privacy`；商店資訊的聯絡電子郵件改成 `hi@niu-life.app`、網站填 `https://niu-life.app/`（後兩項可用 MCP `details_patch` 代改，使用者同意後再做）。
- **iOS 版要配合的（qian403 維護，不在本 repo）**：App Store Connect 的隱私權政策網址改 `https://niu-life.app/privacy`、支援網址改 `https://niu-life.app/`；iOS App 與 iOS repo 的 `docs/privacy-policy.md`、`docs/support.md` 的信箱 hi@chien.dev 改成 hi@niu-life.app。共用政策的 iOS 段落依 iOS repo 2026-10-05 版政策改寫，iOS 做法有變動時要同步更新網站上的政策。Android 這邊 1.0.0 已審核通過。
- 隱私權政策（iOS、Android、網站共用）直接寫在網站 repo 的 `src/content/privacy.md`，改完推到 niu-life-site 的 `main` 就會部署。
- 首頁的功能介紹是手寫的；App 加了使用者看得到的大功能時，順手更新網站的 `index.html`。

## 重要決策

- **不架後端。** 需要遠端內容時沿用 credits 的做法：GitHub 上的靜態 JSON，加上 App 內建的離線版本和 revision 號碼。
- **In-App Updates 只用彈性更新。** 同一個 versionCode 只問一次；只有 release 版而且是從 Play 安裝的才會檢查，debug 預覽版、截圖版、側載版都跳過。下載完成後顯示 SnackBar「重新啟動」，透過 `MaterialApp.scaffoldMessengerKey`。
- **通知功能對齊 iOS，不多做。** 例如假日也不會略過上課提醒，提醒時間固定 10 分鐘。
- Play 主題圖片（1024×500）建議用 App 的淺色配色：漸層 `#F2F3F7` 到 `#E5EEFC`，標題 `#15171C`，強調色 `#0A62D0`。

## 不做的功能

- **分享 App 的 QR Code**：使用者 2026-10-04 決定不做。

- **代點名**（掃描點名後幫其他同學點名）：使用者問過，Claude 拒絕，沒有後端的版本也不做，使用者已同意不做。不要再提或規劃。
- 公車到站資訊：已放棄（見 1.0.1）。
- UX 檢視第 3、4、5 項：維持現狀（見「導覽與 UX」）。

## M 園區網頁登入（1.0.18 試過，1.0.19 還原）

- 1.0.18 曾把網頁登入改成隱藏 WebView 依序試 Cookie → 自動登入金鑰 → 用記住的帳密填 M 園區登入表單，並把所有隱藏登入排隊執行、掃描器打開就先登入。**使用者 2026-10-06 回報讀取 M 園區課程變慢、甚至無法讀取，要求回到原本架構，1.0.19 已還原。** 不要再用同樣做法。
- 原本問題仍在：自動登入金鑰同一使用者 6 分鐘只能取一次（Moodle `autologinmintimebetweenreq`），每次開網頁都取新金鑰，所以第二次起會落到登入頁。要再處理時先跟使用者討論做法，避免拖慢課程讀取（例如不要排隊、不要在背景預先登入）。
- M 園區網站實測（2026-10-06，使用者提供的 Cookie）：已登入頁面 body 沒有 `notloggedin`、有 `logout.php` 連結；登入頁是 `#page-login-index`、body 有 `notloggedin`，表單 `#login` 有 `username`／`password`／`logintoken`。前面有 Citrix NetScaler 負載平衡（`NSC_*`、`citrix_ns_id` Cookie）。

## 課表交換（1.3.2）

和 iOS 版 `8852f4a`（Qian 2026-10-26）同一個功能，QR Code 格式完全相同，兩個平台可以互掃。程式在 `lib/features/schedule_exchange/`。

- **格式**（`schedule_share.dart`，對應 iOS `ScheduleShareModels.swift`）：`NIUTT1:` + base64url（去掉 `=`）的 **raw DEFLATE**（iOS 的 `COMPRESSION_ZLIB` 沒有 zlib header，Dart 用 `ZLibEncoder(raw: true)`）壓縮的 JSON。短 key 依字母排序：`v` 版本 1、`i` 分享 ID（大寫 UUID）、`y`/`s` 學年／學期、`t` 建立秒數、`n` 暱稱、`d` 週一為 0 的星期、`p` 節次 ID、`a` 每節起訖分鐘、`c` 課名表、`r`/`e` 教室／教師表（選擇分享才有）、`x` 每 5 個一組 `[星期, 節, 課名, 教室或 -1, 教師或 -1]`。上限：編碼後 1800 字、輸入 4096 bytes、解壓 32 KB、20 節、80 個字串、140 格、每個字串 64 bytes、暱稱 20 字。解碼拒絕外來 QR、新版本、24 小時前（容許 5 分鐘時差）、已結束學期與各種越界。文字清理（雙向字元、控制字元、Unicode White_Space）要和 iOS 一致，否則對方的碼會被當成格式錯誤。測試裡的 `iosCode` 是 iOS 檢查腳本的同一份資料，用 raw DEFLATE 產生。
- **改 iOS 格式時兩邊要一起改**：任何欄位或上限變動都要升 `v` 並同步 Qian。
- **儲存**（`schedule_exchange_store.dart`）：每個帳號一筆 flutter_secure_storage（Android Keystore 加密），key 是 `niu.scheduleExchange.<帳號的 SHA-256>`，不含學號；manifest 已排除備份。登出只清記憶體、保留資料（和 iOS、自訂課程一樣）。寫入成功才更新記憶體；讀不出來時顯示「清除」，不會自動覆蓋。學期結束 30 天後自動刪除。
- **共同空堂**：多人比對是人數熱度格（1.3.9，`GroupAvailability`／`GroupAvailabilityView`），一對一比對是週視圖標出都沒課。比對分鐘，不比對節次編號；任何人的課表沒涵蓋的時間（沒有那天或節次時間讀不到）算未知、不算空堂；20 分鐘內的下課算涵蓋。自己的自訂課程算有課（只在本機比對，不會分享）。
- **入口**：首頁服務格「課表交換」、課表頁右上角人像按鈕，路由 `/schedule-exchange`。示範模式有「加入示範同學」。
- **Android 比 iOS 多的地方**（可以和 Qian 討論要不要同步）：共同空堂另外列成文字清單（「週二・第 3–4 節・9:10–11:00」）；週視圖會顯示夾在課與課之間的共同空堂列（iOS 只顯示自己有課的範圍）；「傳送圖片」把 QR Code 存成 PNG 分享，對方用「從相簿選取」讀；顯示 QR Code 時調亮螢幕。
- **QR Code 中間的 logo（1.3.3）**：`ScheduleQr`（`my_schedule_code_screen.dart`）依大小選容錯等級：H 時不超過 129 模組、Q 時不超過 145 模組才放 logo（約 22% 邊長、5% 面積，對齊整數模組、置中）；更大的碼退回 M、不放 logo。iOS 用 M 不放 logo，掃描端不在乎容錯等級，互掃不受影響。一般課表是 H（121 模組），很滿的課表是 Q。用 OpenCV 驗證過四種大小的 PNG，原尺寸、縮到 1200／900 px 加 JPEG 壓縮都能正確解碼。logo 素材 `assets/brand/qr_logo.png` 是從 App 圖示（1024 px 版本）裁切、背景改成純白。
- **沒在實機上測過**：相機掃描、相簿讀圖（`analyzeImage`）、和 iOS 實際互掃。iOS 寫入 → Android 讀取已用同格式資料驗證；Android 寫入 → iOS 讀取還需要實機確認。

## 學校系統異動偵測（2026-12-22）

`.github/workflows/school-monitor.yml` 每兩小時跑一次 `school-monitor/check.py`（cron `7 */2`，再隨機延後 0～40 分鐘），不用帳號，一輪約十幾個請求。內容包括 SSO 登入頁的 bundle、登入表單 selector、API 路徑、錯誤代碼，不帶 token 的 SSO API 狀態，停車、M 園區、圖書館、acade TKE3210 和 ccsys。有變動就開或更新 issue（label `school-monitor`），之後兩小時每 15 分鐘再看一次。狀態存在 Actions cache，不進 repo。細節見 `school-monitor/README.md`。使用者要求頻率不要太高，避免被學校擋；不做輪換 IP 或偽裝來源。

- **acade 與 ccsys 擋掉了開發用伺服器的 IP**：2026-12-22 從伺服器連，整個站都回 403（acade 回「權限不足」自訂頁），GitHub runner 連則是 200／302。很可能是 12/21 爬選課資料（約 1700 個請求）造成的。之後在 GitHub Actions 上爬課程資料，要放慢速度。
- 匿名呼叫 SSO API（`Authorization/info`、`Login/refreshToken`）不論有沒有帶 `Sec-Fetch-*`，都回 401，所以 `UNSUPPORTED_BROWSER` 的標頭檢查要登入後才看得到。偵測只能看前端 bundle 的錯誤代碼常數，以及沒帶 token 時是否從 401 變成 403。
- 之後要接上 GA 的 `login_failed` 暴增偵測（需要另一個 secret），以及排程爬課程資料。

## 尚未驗證／已知事項


- **郵件包裹偶爾沒有自動查詢**（2026-10-04 觀察到）：在模擬器上全新安裝、登入示範帳號後，有一次打開郵件包裹沒有自動查詢，有顯示「帶入我的姓名」，代表姓名有讀到。同一個 App 程序裡再開一次也一樣。之後重裝重跑 3 次完整流程、同一程序開關 12 次，都正常，找不到原因。`_searchOwnMail` 只在第一個 frame 後和 session 通知時執行；如果再發生，先在它開頭加 log 看是哪個條件提早 return。`smoke_android.py` 會檢查這一步。

- **測驗原生作答（1.0.37）沒在真實測驗上測過**：Android WebView 的 `callAsyncJavaScript`、拖放文字的鍵盤操作、TinyMCE 申論、計時測驗的草稿寫回都只用 jsdom（iOS 的測試頁面）和示範模式驗證過；iOS 的測試頁面也沒有拖放文字與 TinyMCE。有機會時用真實測驗確認。
- 通知、In-App Updates 都**沒在實機上測過**。In-App Updates 要用 Play 內部測試軌道，而且需要兩個不同的 versionCode 才測得出來。
- `NiuSection` 改成基線對齊、`NiuRow` 的值改成填滿空間，都會影響全 App。只用測試環境渲染確認過幾個畫面。
- 行事曆資料的網址指向 `qian403/NIU-app`，不是本 repo（`calendar_repository.dart` 的 `baseUrl`）。要不要改成自己維護，還沒決定。

## 可以接著做的事

1. **正式版 1.2.0 已上線（2026-10-13 確認）**。之後有使用者看得到的改動，就一起更新「下一個正式版的說明草稿」。
2. 在實機上驗證三種通知和點通知後的跳轉，必要時調整文案或時間。
3. 等使用者把測試人員加進 internal 名單，再推版本號更大的 build，在實機上測 In-App Updates。
4. 用 release 版上 Play 內部測試軌道，驗證 In-App Updates。
5. 在實機上測試校園信箱：登入時驗證碼的辨識率、寄信（先寄給自己）、附件上傳和下載、搬移和刪除。
6. 在實機上用真實帳密測試圖書館登入，包含登入學校時順便建立 session，以及在畫面上手動輸入密碼。
7. 決定行事曆資料來源要不要改成本 repo。
8. **平板優化第二階段**：校園信箱、M 園區、請假紀錄改左右分欄（列表＋內容）；製作 7 吋與 10 吋平板商店截圖上傳 Play。第一階段已在 1.2.1 完成（見「平板」一節）。
9. **校園地圖（進行中，1.2.4 已上教穡大樓）**：**網站 https://niu-life.app/map 用同一份資料（2026-10-14 上線）：地圖資料改了以後，到 niu-life-site 執行 `node scripts/sync-campus-map.mjs ../niu-app-android` 再提交，網站才會更新。**一棟一棟加（使用者拍各樓層逃生圖放在 `/root/大樓平面圖`，預覽輸出到 `/root/大樓平面圖預覽`），全校總覽地圖之後再加。待辦：指北針（需方位）、其他大樓。**工學院大樓（`mobile/tool/campus_map/gongxue.py` → `gongxue.json`，B1–6F，2026-10-14 使用者 review 通過，1.2.14 發版）**：各層告示比例與方向不一（1F 轉 90°、3F 倒置、B1 轉 -90°），以每層共用的 6×6 柱網對齊（東西 7.2 m 一跨；南北 51.4 m 依 OSM）。對照圖在 `/root/大樓平面圖預覽/工學院大樓/對照-*.png`（`preview_campus_map.py --labels` 會標房號）。教室代碼前綴「工」。資料用共用 JSON（見 1.2.4 列）。**之後要串接校務系統的「教師／教室／班級課表查詢列印」**，在地圖上查某間教室的課表、標示空教室，所以每個空間要存和校務系統一致的教室代碼。
