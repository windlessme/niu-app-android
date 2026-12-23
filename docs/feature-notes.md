# 功能技術筆記

各功能的校方系統細節、格式與實測紀錄，從 HANDOFF 移出。標題括號是功能首次上線的版本；之後的變動看 git log 與 [版本歷史](archive/version-history.md)。

## 通知系統（0.13.7）

- 入口在「設定 → 通知 → 通知設定」，畫面在 `lib/features/notifications/notification_settings_screen.dart`。
- 排程邏輯在 `lib/features/notifications/campus_notifications.dart`，規則照 iOS 的 `Core/Models/AppState.swift` `NotificationScheduler`：

| 項目 | 規則 |
|---|---|
| 作業死線 | M 園區 14 天內到期的作業，截止前 24 小時通知，最多 20 項 |
| 重要日期 | 行事曆裡 `important`／`deadline` 類別、30 天內的日期，前一天台北時間 08:00 通知，最多 20 項 |
| 上課前提醒 | 每週上課前 10 分鐘。用原有的 `ScheduleReminders.kt`，提醒時間鏈式排程，一次只排下一堂 |

- 原生端 `CampusNotifications.kt` 負責單次通知：Flutter 每次把同一類的通知整批取代，排一個不精確的 AlarmManager 鬧鐘；送出時已遲到超過 6 小時的就丟掉。開機或 App 更新後會恢復排程；登出時，`ScheduleStore.clear` 會一起清掉。
- 什麼時候重新排程：App 啟動或還原 session、登入、課表快取更新時（`app_bootstrap.dart` 的 `_syncNotifications`）、切換開關、按「立即更新通知」。**沒有背景輪詢**，這點和 iOS 一樣。
- 學期日期（1.11.0）：預設是行事曆的開課日到第 18 週最後一天（以前到 1/31、7/31，寒暑假還會提醒）。使用者自己選的日期會保留到那個學期結束，再自動換成新學期。以前日期存進手機後就不再更新，下學期小工具和提醒會停掉。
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
- 開發機有 Android 模擬器（`niu_api36`、`niu_api34`），可以用示範帳號登入測試 UI。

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
- 不收集的情況：debug 建置、商店截圖建置、示範模式。
- 廣告 ID、AdServices、Install Referrer 權限都已移除，也關閉了自動畫面追蹤。
- 驗證方式：用 release 版搭配 `adb shell setprop debug.firebase.analytics.app me.windless.niulife`，在 logcat 的 `FA` 看「Logging screen view」。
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
- **點名測試（1.12.1）**：網站 `niu-life.app/attendance-test`（niu-life-site）是老師端畫面，QR Code 每 35 秒換一次，有九種結果可以選。掃描器用 `scannedAttendance` 接受它，`attendanceAsMoodle` 把網址換成對應的 M 園區網址後走同一套判斷，所以學校改流程或用字時，網站的 `student.ts` 和 `attendance_repository.dart` 要一起改。測試不會帶 M 園區登入、不能分享、不記統計，每一步都標示「測試」。示範帳號也可以用。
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
- **掃描條碼（1.12.0）**：`catalog_scan_screen.dart`。封底 ISBN（EAN-13，978／979）用 `ISBN` 欄位查，10 碼與 13 碼會互通（2026-12-23 實測）；圖書館貼的館藏條碼是 10 位數字，要用 `ACN` 欄位，`FullText` 查不到。只有一筆時直接開書目頁。掃描的號碼不存進最近搜尋。館藏條碼的條碼格式沒有實際掃過，先開放 Code 39／128、Codabar、ITF。
- 最近搜尋（8 筆）與「實體館藏」開關存在 SharedPreferences（`library.catalog.recent`、`library.catalog.physicalOnly`）。

## 郵件包裹（1.0.5）

- `lib/features/postal/postal_screen.dart`。學校郵務系統（`ccsys2.niu.edu.tw/GA/Postal/`）是公開查詢，不帶學校帳密。一次查詢會同時查三種狀態（學校表單一次只能查一種），狀態篩選在本機做。
- 跟 iOS 的 `PostalQueryViewModel.prepare` 一樣，打開頁面時用 profile 的 `chName` 自動查詢。
  - `chName` 等於帳號時視為還沒有姓名（profile 還沒載入時會這樣），不查詢。
  - 監聽 `CampusSession`：profile 晚到或改名時，只有表單還是自動填的狀態（沒手動改姓名、沒填手機或郵件號碼）才會重新查詢，不會蓋掉使用者輸入的條件。
  - 結果是自動查的，會顯示「依登入姓名查詢」。
- 和 iOS 的差異：iOS 把自己的包裹和「其他查詢」分成兩個畫面；Android 維持同一個表單，改姓名就能查別人。

## 程式架構

見 `docs/android-flutter-architecture.md`（2026-12 refactor 後的版本）。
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

## 上課週數（1.11.0）

- 學校採 16＋2 週，最後兩週上不上由每位老師決定，課表和選課資料都沒有這項資訊，所以由使用者設定。入口：課表設定 → 上課週數、整週課表點課程的面板。
- `CourseWeekStore`（`course_weeks.dart`）存在 SharedPreferences `courseWeeks.byAccount.v1`，依帳號分開、只記一個學期（`115-1`），用「課名＋老師」認課程。登出後保留，和自訂課程一樣。
- 可以選第 1～18 週任何一週，或直接選最後上課日：老師會用補課提早結束，例如第 15 週的中間。
- 週數換日期查行事曆的逐週表，每週到星期六。設第 18 週等於跟著學期結束。
- 原生端沒有改：Dart 給學校課程也帶上 `lastDay`，Kotlin 本來就會照它停止。匯出 ICS 也照各課的 `lastDay`。
- 課表交換的格式沒有改，不分享週數；iOS 還沒有這個功能。

## 公告（1.0.12）

- 正本在 **NIU-Life/data** 的 `announcements/announcements.json`，格式與發布方式見該 repo 的 `announcements/README.md`。**發公告只要改那個檔、revision 加一、推到 main**，不用發新版；App 讀 `https://api.niu-life.app/v1/announcements.json`。本 repo 的 `app-content/announcements.json` 是給舊版 App 的鏡像，不要直接改。
- `lib/features/announcements/`：`announcement_repository.dart`（格式驗證、revision 只能往前、快取在 application support、一小時內不重讀）、`announcement_board.dart`（首頁卡片＋一次性彈窗；關掉的卡片與看過的彈窗用 SharedPreferences 記 id）、`announcements_screen.dart`（設定 → 公告、公告內容頁）。
- 每則可設 `start`／`end`（台北日期，含當天）、`minVersion`／`maxVersion`（例如只對舊版顯示「請更新」）、`popup`、HTTPS 連結。
- App 內建的公告清單永遠是空的（內建的公告在不更新的舊版上會一直留著）。格式由 NIU-Life/data 的 Publish workflow 驗證，有錯就不發布，App 繼續用上一份有效內容。
- 商店截圖建置（`NIU_STORE_SCREENSHOTS`）不顯示公告。
- `smoke_android.py` 會自動按掉公告彈窗。

## 平板（第一階段 1.2.1 完成）

- **`NiuLayout`**（`lib/shared/niu_layout.dart`）：`wide = 600`（以內容區寬度判斷，導覽列已扣掉）、`readable = 720`、`spacious = 1040`。`NiuLayout.gutter(context)` 回傳 `max(20, (寬度 - 上限) / 2)`，`NiuLayout.page(context, top:, bottom:, maxWidth:)` 產生頁面 padding。新頁面的列表 padding 用它，不要直接寫 `NiuSpacing.gutter`；底部面板、相機畫面、網頁內容維持固定留白。
- **導覽**：`CampusShell` 寬度 ≥600 改 `NavigationRail`（88dp），內容區用 `MediaQuery` 告知扣掉導覽列後的真實寬度，所以各頁的 `MediaQuery.sizeOf` 是可用寬度。手機橫向（寬 ≥600）也會用側邊導覽列。從分頁推出去的詳情頁（成績、課程等）是全螢幕、沒有導覽列。
- `NiuScrollPage` 與 `NiuBottomBar` 已套用；其他自己排版的頁面（首頁、課表、成績、M 園區列表與課程、作業、問答、請假、在學證明、信箱、活動批次、時數、自訂課程、桌布、登入、點名結果）也已改用 `NiuLayout.page`。
- **首頁**：寬螢幕左欄「今天＋快速點名」、右欄「校園服務」，內容最寬 1040；服務格子每列依寬度 2～4 個（每格至少 200dp）。
- **課表**：使用者沒選過單日／整週時，寬螢幕預設整週；整週時最寬 1040，單日 720。
- **檢查方式**：不建 debug APK，用 widget test 渲染成圖片：測試裡用 `FontLoader` 載入系統的文泉驛正黑（覆蓋 Roboto 等字族）與 Flutter 附帶的 MaterialIcons 字型，`FlutterSecureStorage.setMockInitialValues({})` 後 `CampusSession.instance.enterDemo()`，pump `NiuApp`，再用 `matchesGoldenFile` 加 `--update-goldens` 輸出 PNG（820×1180、1180×820、400×860，devicePixelRatio 2）。部分按鈕字型沒載入會顯示方塊，屬測試環境問題。預覽檔不要 commit。
- **第二階段（未做）**：校園信箱、M 園區、請假紀錄改左右分欄（列表＋內容）；製作 7 吋與 10 吋平板商店截圖上傳 Play。

## 官網（2026-10-05）

- 獨立 repo：**windlessme/niu-life-site**，**Astro + TypeScript + GSAP ScrollTrigger**（2026-10-05 從手寫 HTML 改寫，使用者要求換開發技術），輸出純靜態網站，推到 `main` 由 GitHub Actions 建置並部署到 GitHub Pages。結構與開發方式見該 repo 的 README。
- 正式網址：**https://niu-life.app/**（2026-10-05 上線，強制 HTTPS，Let's Encrypt 憑證涵蓋 www；`www` 轉到主網域）。DNS 在 Cloudflare，紀錄必須維持「僅 DNS」（灰色雲朵），否則 GitHub 無法續約憑證。
- 首頁是捲動敘事（參考 nycu.life 的架構，插畫與文案自製）：開場貼紙飛進手機、功能區 01～06 固定切換、許願池連回報表單。**一律播放完整動畫，不參考系統的「減少動態效果」**（使用者 2026-10-05 決定：他的手機和電腦都有開，看不到動畫）。功能區截圖用商店截圖模式在模擬器拍（見網站 README）。
- 隱私權頁網址是 **https://niu-life.app/privacy**（`/privacy.html` 也可以）。
- **App Links（1.0.16）**：網站 `/.well-known/assetlinks.json`（Play Console 產生，憑證是 Google 保管的簽署金鑰，只有從 Play 安裝的 App 會驗證通過；debug／預覽版不會，屬正常）。Manifest 宣告 `https://niu-life.app/download` 與 `/open/` 前綴並 `autoVerify`；`lib/app/deep_links.dart` 的 `campusDeepLink` 把 `/download` 導到首頁、`/open/schedule|attendance|library|mail|moodle|calendar` 導到對應頁（完整網址或只有路徑都接受）。網站對應的說明頁在 niu-life-site 的 `src/pages/open/[feature].astro`，新增功能時兩邊一起改。在模擬器上用 `adb shell am start -a android.intent.action.VIEW -d <網址> me.windless.niulife` 驗證過路由。
- **下載連結 https://niu-life.app/download**：手機自動前往 App Store／Google Play，電腦顯示按鈕與 QR Code；可加 `utm_*` 參數，Android 會帶進 Play 的安裝來源。海報、社群貼文用這個。
- 網站也有 GA（同一個 GA4 資源的網站串流，ID 只記在本機），記頁面瀏覽與 `store_click`；隱私權頁最後一節說明網站本身的統計。
- 隱私權政策（iOS、Android、網站共用）直接寫在網站 repo 的 `src/content/privacy.md`，改完推到 niu-life-site 的 `main` 就會部署。
- 首頁的功能介紹是手寫的；App 加了使用者看得到的大功能時，順手更新網站首頁。

## M 園區網頁登入（1.0.18 試過，1.0.19 還原）

- 1.0.18 曾把網頁登入改成隱藏 WebView 依序試 Cookie → 自動登入金鑰 → 用記住的帳密填 M 園區登入表單，並把所有隱藏登入排隊執行、掃描器打開就先登入。**使用者 2026-10-06 回報讀取 M 園區課程變慢、甚至無法讀取，要求回到原本架構，1.0.19 已還原。** 不要再用同樣做法。
- 原本問題仍在：自動登入金鑰同一使用者 6 分鐘只能取一次（Moodle `autologinmintimebetweenreq`），每次開網頁都取新金鑰，所以第二次起會落到登入頁。要再處理時先跟使用者討論做法，避免拖慢課程讀取（例如不要排隊、不要在背景預先登入）。
- M 園區網站實測（2026-10-06，使用者提供的 Cookie）：已登入頁面 body 沒有 `notloggedin`、有 `logout.php` 連結；登入頁是 `#page-login-index`、body 有 `notloggedin`，表單 `#login` 有 `username`／`password`／`logintoken`。前面有 Citrix NetScaler 負載平衡（`NSC_*`、`citrix_ns_id` Cookie）。

## 課表交換（1.3.2）

和 iOS 版同一個功能，QR Code 格式完全相同，兩個平台可以互掃。程式在 `lib/features/schedule_exchange/`。

- **格式**（`schedule_share.dart`，對應 iOS `ScheduleShareModels.swift`）：`NIUTT1:` + base64url（去掉 `=`）的 **raw DEFLATE**（iOS 的 `COMPRESSION_ZLIB` 沒有 zlib header，Dart 用 `ZLibEncoder(raw: true)`）壓縮的 JSON。短 key 依字母排序：`v` 版本 1、`i` 分享 ID（大寫 UUID）、`y`/`s` 學年／學期、`t` 建立秒數、`n` 暱稱、`d` 週一為 0 的星期、`p` 節次 ID、`a` 每節起訖分鐘、`c` 課名表、`r`/`e` 教室／教師表（選擇分享才有）、`x` 每 5 個一組 `[星期, 節, 課名, 教室或 -1, 教師或 -1]`。上限：編碼後 1800 字、輸入 4096 bytes、解壓 32 KB、20 節、80 個字串、140 格、每個字串 64 bytes、暱稱 20 字。解碼拒絕外來 QR、新版本、24 小時前（容許 5 分鐘時差）、已結束學期與各種越界。文字清理（雙向字元、控制字元、Unicode White_Space）要和 iOS 一致，否則對方的碼會被當成格式錯誤。測試裡的 `iosCode` 是 iOS 檢查腳本的同一份資料，用 raw DEFLATE 產生。
- **改 iOS 格式時兩邊要一起改**：任何欄位或上限變動都要升 `v` 並同步 Qian。
- **儲存**（`schedule_exchange_store.dart`）：每個帳號一筆 flutter_secure_storage（Android Keystore 加密），key 是 `niu.scheduleExchange.<帳號的 SHA-256>`，不含學號；manifest 已排除備份。登出只清記憶體、保留資料（和 iOS、自訂課程一樣）。寫入成功才更新記憶體；讀不出來時顯示「清除」，不會自動覆蓋。學期結束 30 天後自動刪除。
- **共同空堂**：多人比對是人數熱度格（1.3.9，`GroupAvailability`／`GroupAvailabilityView`），一對一比對是週視圖標出都沒課。比對分鐘，不比對節次編號；任何人的課表沒涵蓋的時間（沒有那天或節次時間讀不到）算未知、不算空堂；20 分鐘內的下課算涵蓋。自己的自訂課程算有課（只在本機比對，不會分享）。
- **入口**：首頁服務格「課表交換」、課表頁右上角人像按鈕，路由 `/schedule-exchange`。示範模式有「加入示範同學」。
- **Android 比 iOS 多的地方**（可以和 Qian 討論要不要同步）：共同空堂另外列成文字清單（「週二・第 3–4 節・9:10–11:00」）；週視圖會顯示夾在課與課之間的共同空堂列（iOS 只顯示自己有課的範圍）；「傳送圖片」把 QR Code 存成 PNG 分享，對方用「從相簿選取」讀；顯示 QR Code 時調亮螢幕。
- **QR Code 中間的 logo（1.3.3）**：`ScheduleQr`（`my_schedule_code_screen.dart`）依大小選容錯等級：H 時不超過 129 模組、Q 時不超過 145 模組才放 logo（約 22% 邊長、5% 面積，對齊整數模組、置中）；更大的碼退回 M、不放 logo。iOS 用 M 不放 logo，掃描端不在乎容錯等級，互掃不受影響。一般課表是 H（121 模組），很滿的課表是 Q。用 OpenCV 驗證過四種大小的 PNG，原尺寸、縮到 1200／900 px 加 JPEG 壓縮都能正確解碼。logo 素材 `assets/brand/qr_logo.png` 是從 App 圖示（1024 px 版本）裁切、背景改成純白。
- **沒在實機上測過**：相機掃描、相簿讀圖（`analyzeImage`）、和 iOS 實際互掃。iOS 寫入 → Android 讀取已用同格式資料驗證；Android 寫入 → iOS 讀取還需要實機確認。
