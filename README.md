<div align="center">
  <h1> 📘 LexiNote 詞記 </h1>
  <p>
    <img src="https://img.shields.io/badge/iOS-26.0+-blue.svg?logo=apple&logoColor=white&style=flat-square" alt="iOS" />
    <img src="https://img.shields.io/badge/SwiftUI-SwiftData-orange.svg?logo=swift&logoColor=white&style=flat-square" alt="SwiftUI" />
    <img src="https://img.shields.io/badge/AI-Apple_Foundation_Models-5BB5D0.svg?style=flat-square" alt="AI" />
    <img src="https://img.shields.io/badge/作業-SwiftUI_iOS_App_期末專題-purple.svg?style=flat-square" alt="Final Project" />
  </p>
  <p><b>查詞、學習、測驗、複習：用本機 AI 整理的英文學習 App，介面乾淨、適合長時間閱讀</b></p>
  <p>
    👉 <a href="https://medium.com/@peterabc219/249531f43410">Medium 報告</a>
    ｜ 🎬 <a href="https://youtu.be/hR1ezzhAMvE">Demo 影片</a>
  </p>
</div>

---

## 📸 作品展示 (Picture)

<p align="center">
  <img src="Screenshot1.png" alt="Screenshot 1" width="240" />
  <img src="Screenshot2.png" alt="Screenshot 2" width="240" />
  <img src="Screenshot3.png" alt="Screenshot 3" width="240" />
</p>

## 📖 App 介紹 (Features)

1. **🌱 引導流程：** 第一次開啟時，選擇介面語言、設定暱稱、英文程度、感興趣的主題與每日目標，之後的學習內容會依照你的設定調整。
2. **☀️ 今日：** 連續學習天數、今日進度環、最近七天打卡、今日一字，從這裡直接開始學習或測驗。
3. **🔎 查詢：** 四種模式，由 AI 整理結果。
   - **單字／片語：** 中文意思、詞性、CEFR 等級、例句，可加入單字本。
   - **句子分析：** 貼上一句或一段英文，取得翻譯、文法問題與值得學習的重點。
   - **雙向翻譯：** 中英互譯。
   - **造句批改：** 檢查自己寫的句子，給出文法、用字與更自然的改寫。
4. **📚 單字本：** 內建 6,624 個單字，涵蓋 150 個主題，可搜尋、依主題與狀態篩選、收藏；單字詳細頁有多詞性與詞義、例句、發音與個人筆記。
5. **🧠 學習與測驗：** 學習卡翻看新單字；測驗有三種題型：單字選擇題、句子填空、聽音拼字，答對提高熟悉度，答錯降低，並依熟悉度安排複習。
6. **👤 我的：** 個人資訊與頭像（含裁切）、每日目標、程度、感興趣的主題、深淺色外觀、介面語言與 AI 設定。
7. **☁️ 登入與同步：** 帳號密碼或 Google 登入，個人的單字與學習紀錄會同步到雲端，換裝置也能繼續學。

整個 App 支援 **繁體中文與英文**、**深色／淺色模式**，並在各個主要頁面用 **TipKit** 提示功能的用法。

## 🎓 期末專題需求對照

| 需求 | 實作 |
|---|---|
| AI 功能 | 以 **Apple Foundation Models** 在本機執行（隱私、可離線），並先檢查模型是否可用；另提供選用的 **Groq Cloud**，API Key 只存在本機 Keychain |
| 登入功能 | **Firebase Authentication**：帳號密碼與 **Google 登入** |
| SwiftData | `Word`（單字、詞義、熟悉度）與 `StudyLog`（學習紀錄）兩個模型 |
| TipKit | 今日、查詢、單字本、學習、測驗、個人頁，以及各查詢模式都有操作提示 |
| SPM 第三方套件 | `firebase-ios-sdk`、`GoogleSignIn-iOS` |
| 多國語言 | **String Catalog**，繁體中文與英文，可在 App 內切換介面語言 |
| 特別功能 | **Firebase Firestore** 雲端同步（單字與學習紀錄、個人資料） |

## 🧱 專案結構

```
LexiNote/
├── Core/        主題色、字體、共用元件
├── Models/      Word、StudyLog、AI 回傳結構、主題分類
├── Services/    登入、雲端同步、本機 AI、Groq、TipKit、發音
├── Views/       今日、查詢、單字本、學習、測驗、我的、引導、登入
├── starter_words.json    內建單字（6,624 筆）
└── starter_topics.json   主題索引與英文名稱（150 個）
```

## 🚀 如何執行

1. 使用 **Xcode 27**，開啟 `LexiNote.xcodeproj`，等待 Swift Package 下載完成。
2. 專案需要 **iOS 26.0** 以上。
3. 要使用本機 AI，裝置或 Mac 需開啟 **Apple Intelligence**（設定 → Apple Intelligence 與 Siri），並等待模型下載完成。模擬器會使用 Mac 的設定。
4. 登入與同步使用 Firebase。若要連到自己的 Firebase 專案，請把自己的 `GoogleService-Info.plist` 放進 `LexiNote/`，並在專案的 URL Types 設定對應的 Reversed Client ID。
5. 想使用 Groq：到「我的」或查詢頁貼上自己的 API Key（`gsk_...`）。使用時，輸入的文字會傳到 Groq 的伺服器。

## 📚 資料來源

內建單字 `starter_words.json`（6,624 筆）依據以下公開資料集整理：

- **單字清單與 CEFR 等級：** [CEFR-J Wordlist Version 1.5](https://github.com/openlanguageprofiles/olp-en-cefrj)，由 Yukio Tono（東京外國語大學）編製，著作權屬 Tono Laboratory, TUFS。可免費用於研究與商業用途，使用時須標示出處。
- **C1／C2 等級單字：** [Octanove Vocabulary Profile C1/C2 (ver 1.0)](https://github.com/openlanguageprofiles/olp-en-cefrj)，由 Octanove Labs 製作，採用 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 授權。
- **中文意思、例句、主題分類：** [請填入：自行整理／AI 協助產生／其他來源]。

本專案對上述資料做了改編（加入中文意思、例句、多詞性詞義與主題分類），因此 `starter_words.json` 以 CC BY-SA 4.0 授權散布。詳細說明請見 [`DATA_SOURCES.md`](DATA_SOURCES.md)。

## ⚠️ 注意事項

- AI 產生的內容可能有誤，僅供學習參考。
- 本專案為課程作業，無商業用途。
