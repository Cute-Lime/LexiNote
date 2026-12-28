import Foundation
import FoundationModels

func normalizedEnglishHeadword(_ value: String) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return value }
    return trimmed
}

/// 將 AI 回傳的類型收斂到單字本使用的固定選項，避免出現不一致或自創分類。
func normalizedExpressionCategory(_ value: String) -> String {
    let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if normalized.contains("phrasal") || value.contains("片語動詞") { return "片語動詞" }
    if normalized.contains("collocation") || value.contains("搭配詞") { return "搭配詞" }
    if normalized.contains("sentence pattern") || value.contains("句型") { return "句型" }
    if normalized.contains("idiom") || value.contains("慣用語") { return "慣用語" }
    if normalized.contains("phrase") || value.contains("片語") { return "常用片語" }
    return "常用單字"
}

/// 過濾句型分析中價值很低的專有名詞與直譯式名詞片語。
func shouldKeepSentenceHighlight(_ term: String) -> Bool {
    let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }

    let words = trimmed.split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
    if words.count == 1, let first = trimmed.first, first.isUppercase {
        return trimmed == trimmed.uppercased()
    }

    let lowValueModifiers = Set([
        "red", "blue", "green", "yellow", "black", "white", "pink", "purple",
        "big", "small", "little", "large", "high", "low", "new", "old"
    ])
    let lowercasedWords = Set(words.map { $0.lowercased() })
    return lowercasedWords.isDisjoint(with: lowValueModifiers)
}

// MARK: - AI 查詞結果
@Generable
struct AIExample: Identifiable {
    var id: String { en }

    @Guide(description: "Natural English example sentence")
    var en: String

    @Guide(description: "Traditional Chinese translation of the sentence")
    var zh: String
}

@Generable
struct WordLookupResult {
    @Guide(description: "True only when the input is a meaningful English word, phrase, or short expression suitable for a dictionary entry")
    var isValidInput: Bool

    @Guide(description: "Normalized English headword, phrase, or short clause")
    var headword: String

    @Guide(description: "Traditional Chinese part of speech label such as 名詞、動詞、形容詞、副詞、縮寫、片語動詞、片語 or 句子")
    var partOfSpeech: String

    @Guide(description: "Natural English part of speech label, such as noun, verb, adjective, adverb, abbreviation, phrasal verb, phrase, or sentence")
    var partOfSpeechEnglish: String

    @Guide(description: "Traditional Chinese learning category: exactly one of 常用單字、常用片語、片語動詞、搭配詞、慣用語 or 句型. 慣用語 only means a fixed non-literal idiom; ordinary or technical expressions use 常用片語 or 搭配詞.")
    var category: String

    @Guide(description: "Natural English learning category corresponding to category, such as word, phrase, phrasal verb, collocation, idiom, or sentence pattern")
    var categoryEnglish: String

    @Guide(description: "One or more Traditional Chinese topic tags selected only from 日常、旅遊、職場、學習、科技、健康、食物、心理學、人際關係、購物、環境、娛樂、金融、社會、其他. Do not invent a new topic name; use 其他 when none fits.", .maximumCount(5))
    var topics: [String]

    @Guide(description: "English topic names in the same order as topics")
    var topicsEnglish: [String]

    @Guide(description: "CEFR difficulty level: exactly one of A1, A2, B1, B2, C1, or C2")
    var level: String

    @Guide(description: "Concise meaning in Traditional Chinese (or English if requested)")
    var meaning: String

    @Guide(description: "Concise Traditional Chinese explanation; do not write an English definition")
    var definitionEN: String

    @Guide(description: "Concise natural English explanation of the word or phrase's usage and meaning")
    var definitionENText: String

    @Guide(description: "Usage register: 口語, 正式, or 通用")
    var register: String

    @Guide(description: "Common collocations or related phrases", .minimumCount(2), .maximumCount(4))
    var collocations: [String]

    @Guide(description: "Three natural English example sentences with translations", .count(3))
    var examples: [AIExample]

    @Guide(description: "Traditional Chinese practical usage or common-mistake reminder, not a generic usage scenario, in 1-2 sentences")
    var usageTip: String

    @Guide(description: "Natural English practical usage or common-mistake reminder, not a generic usage scenario, in 1-2 sentences")
    var usageTipEN: String
}

extension WordLookupResult {
    /// 解析失敗或輸入沒有學習價值時，讓畫面可以顯示正常提示，而不是把 JSON 錯誤暴露給使用者。
    static func invalidInputResult() -> WordLookupResult {
        WordLookupResult(
            isValidInput: false,
            headword: "",
            partOfSpeech: "",
            partOfSpeechEnglish: "",
            category: "常用單字",
            categoryEnglish: "word",
            topics: [],
            topicsEnglish: [],
            level: "A1",
            meaning: "",
            definitionEN: "",
            definitionENText: "",
            register: "通用",
            collocations: [],
            examples: [],
            usageTip: "",
            usageTipEN: ""
        )
    }
}

// MARK: - 句子分析結果
@Generable
struct SentenceHighlightResult: Identifiable {
    var id: String { term }

    @Guide(description: "English word or phrase selected as a useful learning point")
    var term: String

    @Guide(description: "Traditional Chinese part of speech label")
    var partOfSpeech: String

    @Guide(description: "Traditional Chinese learning category: exactly one of 常用單字、常用片語、片語動詞、搭配詞、慣用語 or 句型. 慣用語 only means a fixed non-literal idiom; ordinary or technical expressions use 常用片語 or 搭配詞.")
    var category: String

    @Guide(description: "One or more Traditional Chinese topic tags selected only from 日常、旅遊、職場、學習、科技、健康、食物、心理學、人際關係、購物、環境、娛樂、金融、社會、其他. Do not invent a new topic name; use 其他 when none fits.", .maximumCount(5))
    var topics: [String]

    @Guide(description: "English topic names in the same order as topics")
    var topicsEnglish: [String]

    @Guide(description: "CEFR difficulty level: exactly one of A1, A2, B1, B2, C1, or C2")
    var level: String

    @Guide(description: "Concise Traditional Chinese meaning")
    var meaning: String

    @Guide(description: "Natural English meaning of the selected word or phrase")
    var meaningEN: String

    @Guide(description: "Usage register: 口語, 正式, or 通用")
    var register: String

    @Guide(description: "Traditional Chinese practical note about this word or phrase")
    var note: String

    @Guide(description: "Natural English practical note about this word or phrase")
    var noteEN: String

    @Guide(description: "Natural English example sentence")
    var exampleEN: String

    @Guide(description: "Traditional Chinese translation of the example sentence")
    var exampleZH: String
}

@Generable
struct SentenceAnalysisResult {
    @Guide(description: "True only when the input is a meaningful English sentence or article that can be analyzed")
    var isValidInput: Bool

    @Guide(description: "True when the English sentence contains grammar, spelling, or wording problems")
    var hasGrammarIssues: Bool

    @Guide(description: "Corrected English sentence. If there are no grammar issues, repeat the original sentence")
    var correctedSentence: String

    @Guide(description: "The original English sentence")
    var originalSentence: String

    @Guide(description: "Traditional Chinese translation of the whole sentence")
    var translationZH: String

    @Guide(description: "Short Traditional Chinese explanation of the sentence meaning or context")
    var summaryZH: String

    @Guide(description: "Short natural English explanation of the sentence meaning or context")
    var summaryEN: String

    @Guide(description: "Useful learning points; prioritize phrasal verbs, idioms, collocations, and non-obvious vocabulary. Do not include basic function words.", .minimumCount(1), .maximumCount(30))
    var highlights: [SentenceHighlightResult]
}

// MARK: - 中英雙向翻譯結果
@Generable
struct TranslationResult {
    @Guide(description: "Complete natural translation in the target language. Preserve every paragraph break and blank line from the input. Do not add markdown or code fences.")
    var translation: String

}

// MARK: - 造句批改結果
@Generable
struct SentenceCheckResult {
    @Guide(description: "True only if grammar, preposition, and phrasing are already natural")
    var isNatural: Bool

    @Guide(description: "Grammatically corrected version of the user's sentence")
    var corrected: String

    @Guide(description: "More idiomatic and natural phrasing")
    var naturalSuggestion: String

    @Guide(description: "Traditional Chinese explanation of grammar fixes and better word choices")
    var feedback: String

    @Guide(description: "Natural English explanation of grammar fixes and better word choices")
    var feedbackEN: String

    @Guide(description: "One to five Traditional Chinese bullet-style points explaining grammar, sentence structure, word choice, or useful alternative constructions. If the sentence is already natural, explain why or mention a useful pattern.", .minimumCount(1), .maximumCount(5))
    var analysisPoints: [String]

    @Guide(description: "One to five English bullet-style points explaining grammar, sentence structure, word choice, or useful alternative constructions in the same order as analysisPoints.", .minimumCount(1), .maximumCount(5))
    var analysisPointsEN: [String]
}
