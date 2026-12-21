# 選課試排課程資料

NIU-Life「選課試排」與之後的網頁版共用的課程資料。這是非官方整理，只收學校公開可查的頁面，不含帳號或個人資料。

## 來源

1. 教務系統「教師教室班級課表查詢」（TKE3210，經 `outside.aspx` 不需登入即可開啟）：逐棟大樓、逐間教室查詢週課表。每格寫出開課班級、課名（附課程大綱代碼）與老師，格子位置就是星期、節次與教室。
2. 「課程大綱」（PRG1100_02）：每門課一次，取課號、學分、必選修、人數上限、選課人數、全英語、遠距、備註、先修與教學目標。

沒有排教室或沒有上課時間的課不會出現。

## 檔案

- `index.json`：可用的學期、路徑、更新時間與課程數。
- `terms/<學年期>.json`：例如 `1152`。`courses[].slots` 是 `[星期(1=一), 節次 id, 教室]`，節次 id 見 `periods`（`0` 特早課、`1`–`9`、`A`–`D` 夜間）。`courses[].id` 是課程大綱代碼（PKNO），試排分享連結用它。
- 讀取：`https://raw.githubusercontent.com/windlessme/niu-app-android/main/course-data/index.json`

## 更新

```sh
python3 course-data/scripts/scrape.py 1152
python3 course-data/scripts/update_index.py
```

爬一次約三十分鐘（約 330 間教室加上每門課的大綱，請求之間有間隔）。`enrolled` 是爬取當下的選課人數，只供參考。

## 分享連結

`https://niu-life.app/plan?t=1152&c=<id>.<id>…`：App 以 App Links 開啟並詢問是否匯入；網頁版也會讀同樣的格式。
