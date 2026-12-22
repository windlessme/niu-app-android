# 學校系統異動偵測

`.github/workflows/school-monitor.yml` 每兩小時跑一次 `check.py`，起跑時間會隨機延後 0～40 分鐘。它不用任何帳號，一輪大約發十幾個請求，請求之間間隔 2 秒。

## 看什麼

| 系統 | 內容 |
|---|---|
| 校務 SSO 登入頁（ccsys1 `/SSO/login`） | 主程式與登入頁的 bundle 檔名、Turnstile、登入表單的 `#username`／`#password`／`form.login-form`／送出按鈕（`school_login_scripts.dart` 用到的）、App 呼叫的 API 路徑、錯誤代碼常數（例如 `UNSUPPORTED_BROWSER`） |
| 校務 SSO API | 帶 App 的標頭、不帶 token 呼叫 `Authorization/info`，正常是 401；如果變成 403，代表學校在檢查登入之前就把請求擋掉了 |
| 停車位申請（ParkingV2） | bundle 檔名 |
| M 園區（euni） | 登入表單欄位、佈景主題與版本 |
| 圖書館（webpacx） | Next.js build id |
| 教務系統（acade） | `outside.aspx` 開 TKE3210 是否成功，以及 `course-data/scripts/scrape.py` 用到的控制項 |
| ccsys | `Std002.aspx` 的狀態與轉址 |

## 回報

- 上次的結果存在 Actions cache（`school-monitor-state.json`），不會提交進 repo。第一次執行或 cache 過期時只記錄、不回報。
- 內容改變當次就回報；連線狀態改變（狀態碼、逾時）要連續兩次相同才回報。
- 回報方式是開 issue（label `school-monitor`），同一個標題已經有開著的 issue 時，改成在底下留言。標題開頭是「學校系統異動」的要先處理；「學校前端更新」只是重新部署，App 依賴的部分沒變。
- 有回報之後，接下來兩小時每 15 分鐘再看一次，之後回到每兩小時一次。

## 手動執行

```sh
python3 school-monitor/check.py --state /tmp/state.json --report /tmp/report.md
```

GitHub 上可以用 Actions 頁面的 Run workflow 手動觸發。App 改了依賴的 selector、標頭或 API 時，`check.py` 要跟著改。
