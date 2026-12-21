# App 公開內容

這個資料夾的 JSON 會被 App 從 GitHub `main` 分支直接讀取，不需要後端。修改後推到 `main` 就會生效，不必發新版 App。

- `credits.json`：特別感謝名單（見下方）
- `announcements.json`：公告（見最下方）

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

## 公告

`announcements.json` 是 App 首頁公告卡片、彈出視窗與「設定 → 公告」的來源。App 開啟首頁時讀取，同一小時內不重複讀取；「設定 → 公告」下拉可立即重讀。讀到的內容會快取，離線也能看。

```json
{
  "schemaVersion": 1,
  "revision": 2,
  "announcements": [
    {
      "id": "2026-10-maintenance",
      "title": "校務系統今晚維護",
      "body": "學校公告 10/8 22:00–24:00 系統維護，期間無法查詢成績與請假。",
      "level": "warning",
      "popup": true,
      "start": "2026-10-07",
      "end": "2026-10-08",
      "url": "https://www.niu.edu.tw/",
      "linkLabel": "學校公告",
      "maxVersion": "1.0.11"
    }
  ]
}
```

| 欄位 | 必填 | 說明 |
|---|---|---|
| `id` | ✓ | 每則唯一、不要重複使用。使用者關掉卡片、看過彈窗都用它記住。 |
| `title` | ✓ | 100 字以內。 |
| `body` | ✓ | 2000 字以內，卡片只顯示前兩行，點開看全文。 |
| `level` | | `info`（預設，藍色）或 `warning`（橘色、標「重要」）。 |
| `popup` | | `true` 時第一次看到會跳出視窗，每台裝置只跳一次。 |
| `start`／`end` | | `YYYY-MM-DD`，台北時間，包含當天。不填就是不限。 |
| `url`／`linkLabel` | | 只接受 HTTPS；按鈕文字預設「開啟連結」。 |
| `minVersion`／`maxVersion` | | 只給這個版本範圍的 App 看，例如 `maxVersion: "1.0.11"` 可提醒舊版更新。 |

規則：

1. 每次修改都把 `revision` 加一，`schemaVersion` 維持 `1`。App 不接受較舊的 revision，同一個 revision 也不能有不同內容。
2. 過期的公告可以直接刪掉，或留著讓 `end` 自動隱藏。整份格式有任何錯誤時，App 會繼續顯示上一份有效的內容。
3. App 內建的 `AnnouncementRepository.bundled` 永遠是空清單（內建的公告在舊版 App 上會一直留著），發公告不用改程式。CI（`verify.sh`）會檢查這個檔案的格式，推上去後如果 CI 失敗，代表格式寫錯，App 會繼續顯示上一份。
4. GitHub raw 有快取，推上去後最多約 5 分鐘才會被讀到。

### 推播

公告加上 `"push": true` 推到 `main` 後，`.github/workflows/push.yml` 會把**新加上推播**且今天在 `start`–`end` 期間內的公告推給訂閱「公告」主題的手機（標題＋內文第一段，最多 180 字）。點通知預設打開「公告」，可用 `"pushLink": "niulife://calendar"` 這類 App 連結改去別頁。同一則只推一次；之後修改內容不會重推。`minVersion`／`maxVersion` 不影響推播，所有版本都會收到。

臨時通知可以到 GitHub Actions →「Push announcements」→ Run workflow 手動填標題、內容與連結。需要 repo secret `FCM_SERVICE_ACCOUNT`（只有 Firebase Cloud Messaging API Admin 角色的服務帳戶 JSON）。本機試跑：`python3 app-content/scripts/send_push.py --before HEAD~1 --dry-run`。
