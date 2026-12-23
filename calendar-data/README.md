# 學年度行事曆（鏡像）

正本在 [NIU-Life/data](https://github.com/NIU-Life/data/tree/main/calendar)，App 1.10 起讀 `https://api.niu-life.app/v1/calendar/`。

這裡的 `index.json` 與 `years/` 由 `.github/workflows/mirror-data.yml` 從正本複製，再由 `mobile/tool/sync_calendar.py` 同步成 App 內建的離線資料（`mobile/assets/academic_calendar/`）。**不要直接修改這裡**，改正本。
