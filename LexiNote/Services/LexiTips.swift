import SwiftUI
import TipKit

/// 所有教學提示共用的協定：id 會帶上「重置次數」，
/// 重置後 TipKit 會把它們視為全新的提示，不需要重啟 App。
protocol LexiTip: Tip {}

extension LexiTip {
    var id: String { "\(Self.self)-\(LexiTipConfiguration.epoch)" }
}

enum LexiTips {
    struct Today: LexiTip {
        var title: Text { Text("從今日目標開始") }
        var message: Text? { Text("點擊「學習」開始今天的單字卡，也可以直接進入測驗。")}
        var image: Image? { Image(systemName: "sun.max.fill") }
    }

    struct Lookup: LexiTip {
        var title: Text { Text("查詢單字與句子") }
        var message: Text? { Text("可以輸入單字、片語、整句或文章，取得意思、例句與句型分析。") }
        var image: Image? { Image(systemName: "magnifyingglass") }
    }

    struct Wordbook: LexiTip {
        var title: Text { Text("你的單字本") }
        var message: Text? { Text("可以搜尋、依主題篩選，點擊單字查看完整內容；收藏與加入單字本分開管理。") }
        var image: Image? { Image(systemName: "books.vertical.fill") }
    }

    struct Learning: LexiTip {
        var title: Text { Text("翻看學習卡") }
        var message: Text? { Text("先看單字與意思，再點擊繼續。看過的卡片會自動加入今天的學習進度。") }
        var image: Image? { Image(systemName: "rectangle.on.rectangle") }
    }

    struct Quiz: LexiTip {
        var title: Text { Text("選擇測驗方式") }
        var message: Text? { Text("可以選擇單字選擇題、句子填空或聽音拼字；每回合約十題。") }
        var image: Image? { Image(systemName: "square.and.pencil") }
    }

    struct Profile: LexiTip {
        var title: Text { Text("在這裡調整你的學習") }
        var message: Text? { Text("可以修改每日目標、程度、感興趣的主題、外觀、語言與帳號設定。") }
        var image: Image? { Image(systemName: "person.crop.circle") }
    }

    // 查詢頁四種功能：由 TipGroup 控制依序顯示。
    struct LookupWord: LexiTip {
        var title: Text { Text("單字／片語查詢") }
        var message: Text? { Text("輸入英文單字或片語，取得中文意思、CEFR、詞性、例句與收藏選項。") }
        var image: Image? { Image(systemName: "character.book.closed") }
    }

    struct LookupSentence: LexiTip {
        var title: Text { Text("句子分析") }
        var message: Text? { Text("貼上一句英文或文章，查看翻譯、文法問題與值得學習的重點。") }
        var image: Image? { Image(systemName: "text.alignleft") }
    }

    struct LookupTranslate: LexiTip {
        var title: Text { Text("雙向翻譯") }
        var message: Text? { Text("選擇翻譯目標語言，快速取得自然的中英翻譯。") }
        var image: Image? { Image(systemName: "arrow.left.arrow.right") }
    }

    struct LookupCheck: LexiTip {
        var title: Text { Text("造句批改") }
        var message: Text? { Text("輸入自己寫的英文句子，查看文法、用字與更自然的改寫建議。") }
        var image: Image? { Image(systemName: "checkmark.circle") }
    }

    // 單字詳細頁依內容區塊依序介紹。
    struct WordOverview: LexiTip {
        var title: Text { Text("單字基本資料") }
        var message: Text? { Text("這裡可以查看 CEFR、詞性、中文意思、主題與英文發音。") }
        var image: Image? { Image(systemName: "character.book.closed.fill") }
    }

    struct WordExamples: LexiTip {
        var title: Text { Text("例句與發音") }
        var message: Text? { Text("例句可以幫助你理解實際用法，也能點擊喇叭聽發音。") }
        var image: Image? { Image(systemName: "text.quote") }
    }

    struct WordProgress: LexiTip {
        var title: Text { Text("熟悉度與複習") }
        var message: Text? { Text("測驗結果會更新熟悉度，系統也會安排下一次複習時間。") }
        var image: Image? { Image(systemName: "chart.bar.fill") }
    }

    struct WordNotes: LexiTip {
        var title: Text { Text("個人筆記") }
        var message: Text? { Text("寫下聯想、例句或記憶方法，之後複習時可以快速回想。") }
        var image: Image? { Image(systemName: "note.text") }
    }

    // 個人設定頁依分區依序介紹。
    struct ProfileSummary: LexiTip {
        var title: Text { Text("學習摘要") }
        var message: Text? { Text("這裡會顯示你的單字總數、學習中單字與已熟悉單字。") }
        var image: Image? { Image(systemName: "chart.bar.xaxis") }
    }

    struct ProfileAppearance: LexiTip {
        var title: Text { Text("外觀與語言") }
        var message: Text? { Text("可以切換淺色、深色或跟隨系統，也能選擇介面語言。") }
        var image: Image? { Image(systemName: "paintbrush") }
    }

    struct ProfileLearning: LexiTip {
        var title: Text { Text("個人化學習") }
        var message: Text? { Text("設定英文程度、每日學習目標與感興趣的主題，讓學習內容更貼近你。") }
        var image: Image? { Image(systemName: "slider.horizontal.3") }
    }

    struct ProfileAI: LexiTip {
        var title: Text { Text("AI 設定") }
        var message: Text? { Text("選擇本機模型或 Groq Cloud；使用雲端模型時，API Key 只會保存於本機 Keychain。") }
        var image: Image? { Image(systemName: "cpu") }
    }

    struct ProfileTopics: LexiTip {
        var title: Text { Text("主題分類") }
        var message: Text? { Text("管理自訂主題，讓單字本與查詢結果更容易依興趣整理。") }
        var image: Image? { Image(systemName: "folder.badge.gearshape") }
    }

    struct ProfileData: LexiTip {
        var title: Text { Text("本機資料與帳號") }
        var message: Text? { Text("可以重置學習資料、查看帳號或清除個人設定；操作前請留意提示內容。") }
        var image: Image? { Image(systemName: "externaldrive") }
    }

    // 三種測驗模式各自第一次進入時的教學。
    struct QuizChoice: LexiTip {
        var title: Text { Text("單字選擇題") }
        var message: Text? { Text("根據英文單字或中文意思，從選項中選出正確答案。") }
        var image: Image? { Image(systemName: "checklist") }
    }

    struct QuizFillBlank: LexiTip {
        var title: Text { Text("句子填空") }
        var message: Text? { Text("閱讀句子與中文翻譯，選出最適合放入空格的單字。") }
        var image: Image? { Image(systemName: "text.badge.checkmark") }
    }

    struct QuizSpelling: LexiTip {
        var title: Text { Text("聽音拼字") }
        var message: Text? { Text("先聽單字發音，再輸入完整拼字；英文與數字都可以輸入。") }
        var image: Image? { Image(systemName: "waveform") }
    }
}

enum LexiTipConfiguration {
    static let resetOnNextLaunchKey = "resetTipsOnNextLaunch"
    static let epochKey = "tipsResetEpoch"

    /// 每次重置 +1，用來讓所有 Tip 變成新的 id。
    static var epoch: Int { UserDefaults.standard.integer(forKey: epochKey) }

    static func configure() {
        do {
            if UserDefaults.standard.bool(forKey: resetOnNextLaunchKey) {
                resetTips()
                try Tips.resetDatastore()
                UserDefaults.standard.set(false, forKey: resetOnNextLaunchKey)
            }

            try Tips.configure([.displayFrequency(.immediate)])
        } catch {
            print("TipKit configuration failed: \(error.localizedDescription)")
        }
    }

    /// 排程在下次啟動 App 時重置（設定頁的「重置教學提示」按鈕使用）。
    static func requestResetOnNextLaunch() {
        UserDefaults.standard.set(true, forKey: resetOnNextLaunchKey)
    }

    /// 立即重置所有教學提示（Tip 的 id 換新），歡迎流程完成時使用。
    static func resetTips() {
        UserDefaults.standard.set(epoch + 1, forKey: epochKey)
    }
}
