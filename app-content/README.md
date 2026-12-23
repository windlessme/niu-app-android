# App 公開內容

`credits.json` 由 App 從 GitHub `main` 分支直接讀取，不需要後端。修改後推到 `main` 就會生效，不必發新版 App。

- `credits.json`：特別感謝名單（見下方）
- `announcements.json`、`campus-map/`：鏡像（見最下方）

## 特別感謝名單

`credits.json` 是唯一維護來源。App 從本專案（windlessme/niu-app-android）`main` 分支讀取；同樣內容也內建於 `mobile/lib/features/settings/credits_repository.dart` 的 `bundled`，供首次離線開啟使用，修改名單時兩者一起更新。

## 修改與發布

1. 修改 `entries`：每筆有穩定且唯一的 `id`、`name`、`description`、`projectName`、HTTPS `url` 與整數 `order`（小的先顯示，相同時依 ID 排序）。現有項目改名時保留 ID。
2. 每次內容變動增加 `revision`，`schemaVersion` 維持 `1`。名單完整取代，可刪除已撤下的項目；空陣列會顯示空結果。
3. 執行 `mobile/tool/verify.sh`，確認內建名單與此檔一致且測試通過。
4. 將資料提交並推送至 GitHub `main`。App 下次開啟此頁時檢查更新，成功檢查後 6 小時內使用快取；下拉更新可立即重試（仍受 GitHub CDN 傳播時間影響）。

回復舊內容時，請把舊內容發布為更大的 revision，不要降低 revision。相同 revision 不得對應不同內容。支援 HTTPS 網址，禁止 URL 內含使用者名稱／密碼。

App 驗證格式、大小、ID 唯一性及 revision 後才原子替換快取。網路錯誤、未知 schema、舊版或有問題的資料不會清空有效名單。取消或過期請求不會覆寫較新的回應。這是公開內容，登出不需刪除；不會上傳校務帳號或個資。

僅更新名單不需增加 App Build 或重新上架。首次導入此功能，以及修改原生呈現／解析邏輯，才需要發行新 App。開源授權文件另隨 App 打包，不依賴此感謝名單。

## 公告、校園地圖（鏡像）

`announcements.json` 與 `campus-map/` 的正本在 [NIU-Life/data](https://github.com/NIU-Life/data)，App 1.10 起讀 `https://api.niu-life.app/v1/`。這裡的副本由 `.github/workflows/mirror-data.yml` 每三小時從正本複製（校園地圖同時更新 App 內建的 `mobile/assets/campus_map/`），給讀本 repo GitHub Raw 網址的舊版 App。**不要直接修改這裡**，改正本；發公告與推播的說明見 [NIU-Life/data 的 announcements](https://github.com/NIU-Life/data/tree/main/announcements)。
