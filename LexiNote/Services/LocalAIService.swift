import Foundation
import FoundationModels

enum AIAvailability: Equatable {
    case available
    case notEnabled
    case modelNotReady
    case unsupportedDevice
    case unsupportedLocale
    case unavailableOther

    var isReady: Bool {
        self == .available
    }

    var badgeText: String {
        switch self {
        case .available: "本機模型已就緒"
        case .notEnabled: "尚未開啟 Apple Intelligence"
        case .modelNotReady: "模型準備或下載中"
        case .unsupportedDevice: "裝置／模擬器不支援"
        case .unsupportedLocale: "目前語系尚未支援"
        case .unavailableOther: "暫時無法使用"
        }
    }

    var description: String {
        switch self {
        case .available:
            "可離線執行 Foundation Models 結構化生成。"
        case .notEnabled:
            "請到「系統設定 > Apple Intelligence 與 Siri」開啟功能後再試。"
        case .modelNotReady:
            "系統正在下載或初始化本機模型資源，請稍候再試。"
        case .unsupportedDevice:
            "目前裝置（或 iOS 模擬器）不支援本機模型。在 Xcode 請改選 My Mac (Designed for iPad) 或支援的實機測試。"
        case .unsupportedLocale:
            "系統目前語系不在本機模型支援範圍內。"
        case .unavailableOther:
            "本機模型目前無法使用，請稍後再試。"
        }
    }
}

enum LocalAIService {
    static func checkAvailability() -> AIAvailability {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return model.supportsLocale() ? .available : .unsupportedLocale
        case .unavailable(.appleIntelligenceNotEnabled):
            return .notEnabled
        case .unavailable(.modelNotReady):
            return .modelNotReady
        case .unavailable(.deviceNotEligible):
            return .unsupportedDevice
        case .unavailable(_):
            return .unavailableOther
        }
    }

    // MARK: - 提示詞設定（遵循 Apple 官方建議的 locale 與語言指令）
    private static func baseInstructions(chineseFields: String) -> String {
        var lines: [String] = []
        let locale = Locale.current
        if !Locale.Language(identifier: "en_US").isEquivalent(to: locale.language) {
            lines.append("The person's locale is \(locale.identifier).")
        }
        lines.append("You are a concise, accurate English dictionary and writing assistant for a language learning app.")
        lines.append("For \(chineseFields), you MUST respond ONLY in Traditional Chinese (繁體中文、臺灣用語). NEVER use Simplified Chinese characters.")
        lines.append("The interface language is Traditional Chinese; never infer the response language from the input.")
        lines.append("Follow the structured fields exactly: English headwords, terms, and example sentences stay in English; all explanation, meaning, note, register, and example-translation fields stay in Traditional Chinese.")
        lines.append("A translation field follows the explicitly requested target language.")
        lines.append("Do NOT include IPA or phonetic transcriptions.")
        return lines.joined(separator: " ")
    }

    // MARK: - 1. AI 查詞（單字 / 片語 / 句子）
    static func lookup(_ query: String) async throws -> WordLookupResult {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = LanguageModelSession(
            instructions: baseInstructions(chineseFields: "meaning, definitionEN, usageTip, and Chinese translations; partOfSpeechEnglish, categoryEnglish, definitionENText, and usageTipEN must be natural English")
        )
        let prompt = """
        Explain this English input for a learner: "\(trimmed)". First decide whether it is a meaningful English word, phrase, or short expression. Set isValidInput to false for random characters, uninterpretable typos, or meaningless input; when false, do not invent an explanation. Use standard dictionary capitalization for headword: lowercase for common words or phrases even if the input starts with a capital letter, and standard capitalization for acronyms, proper nouns, days, months, and branded names (e.g., DNA, HIV, Monday, January, Taiwan, pH, iPhone) even if the input is all lowercase.
        Provide both partOfSpeech in Traditional Chinese and partOfSpeechEnglish in natural English (including abbreviation when appropriate). Provide both category in Traditional Chinese and categoryEnglish in natural English using matching values such as word, phrase, phrasal verb, collocation, idiom, or sentence pattern. 慣用語 only means a fixed non-literal idiom; ordinary or technical expressions such as analysis paralysis must use 常用片語 or 搭配詞. Also provide up to five concise Traditional Chinese topic tags such as 日常、心理學、美食、蔬果、旅遊 or 職場, and classify the CEFR difficulty as exactly A1, A2, B1, B2, C1, or C2. Then provide a concise Traditional Chinese meaning, a longer Traditional Chinese explanation, an English definitionENText, register (口語 / 正式 / 通用), 2-4 common English collocations, 3 natural example sentences with Traditional Chinese translations, a Traditional Chinese usageTip, and a natural English usageTipEN. The reminder must not be a generic usage scenario.
        """
        let response = try await session.respond(
            to: prompt,
            generating: WordLookupResult.self,
            options: GenerationOptions(temperature: 0.3)
        )
        var result = response.content
        result.headword = normalizedEnglishHeadword(result.headword)
        return result
    }

    // MARK: - 2. 句子分析
    static func analyzeSentence(_ sentence: String) async throws -> SentenceAnalysisResult {
        let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = LanguageModelSession(
            instructions: baseInstructions(chineseFields: "translationZH, summaryZH, meaning, register, note, and example translations")
        )
        let prompt = """
        Analyze this English sentence or article for a language learner. First decide whether it is meaningful English. Set isValidInput to false for random or unintelligible input. Also decide whether the input contains grammar or wording problems; set hasGrammarIssues and provide correctedSentence when needed:
        "\(trimmed)"
        Keep originalSentence and every learning-point term in English, using standard dictionary capitalization for each term (lowercase for common words/phrases; standard capitalization for acronyms, proper nouns, days, and months such as DNA, Monday, or pH). Keep example sentences in English. If hasGrammarIssues is true, base the learning-point selection on correctedSentence while still showing the user's original sentence.
        Translate the whole sentence into Traditional Chinese and briefly explain its meaning or context.
        Select 8-15 useful learning points from the sentence or article when enough useful items exist. Prefer common individual words, even simple but reusable ones, and include only genuinely useful phrasal verbs, idioms, or collocations. Do not return people's names, animal names, place names, colors, numbers, basic size adjectives, or simple adjective+noun combinations such as red ball, big tree, blue pond, or yellow flower. Proper names are allowed only when historically or socially significant. Do not include a phrase merely because it appears in the sentence. Prioritize useful vocabulary and phrasal verbs,
        collocations, and vocabulary that is not obvious from the literal meaning. Do not include
        basic function words. Every learning point must include a Traditional Chinese part of speech and one of the categories 常用單字、常用片語、片語動詞、搭配詞、慣用語 or 句型. 慣用語 only means a fixed non-literal idiom; ordinary or technical expressions such as analysis paralysis must use 常用片語 or 搭配詞, and up to five Traditional Chinese topic tags plus one CEFR level (A1-C2),
        meaning, register, a practical Traditional Chinese note, and one natural English example with a
        Traditional Chinese translation. Each example must be a complete, useful sentence of at least eight words,
        comparable in quality to a single-word dictionary lookup; do not reuse the short input sentence or create a childish placeholder sentence.
        """
        let response = try await session.respond(
            to: prompt,
            generating: SentenceAnalysisResult.self,
            options: GenerationOptions(temperature: 0.3)
        )
        var result = response.content
        result.highlights = result.highlights.filter { shouldKeepSentenceHighlight($0.term) }
        return result
    }

    // MARK: - 3. 中英雙向翻譯
    static func translate(_ text: String, targetLanguage: String) async throws -> TranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = LanguageModelSession(
            instructions: baseInstructions(chineseFields: "all explanations and metadata; the translation itself must be in \(targetLanguage)")
        )
        let prompt = """
        Translate the input into \(targetLanguage), regardless of the input language.
        The output must be written entirely in \(targetLanguage), except for unavoidable proper nouns:
        "\(trimmed)"
        Return one complete natural translation only. Preserve every paragraph break and blank line.
        Do not summarize, omit content, or add Markdown/code fences.
        """
        let response = try await session.respond(
            to: prompt,
            generating: TranslationResult.self,
            options: GenerationOptions(temperature: 0.3)
        )
        return response.content
    }

    // MARK: - 3. 造句批改
    static func checkSentence(_ sentence: String) async throws -> SentenceCheckResult {
        let trimmedSentence = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = LanguageModelSession(
            instructions: baseInstructions(chineseFields: "feedback and analysisPoints")
        )
        let prompt = """
        Learner's English sentence: "\(trimmedSentence)"
        Check grammar, word choice, and naturalness. Provide a corrected sentence, a more natural phrasing,
        brief Traditional Chinese feedback, and 1 to 5 Traditional Chinese points about sentence structure,
        grammar, word choice, or useful alternative patterns. If it is already natural, explain a useful pattern.
        """
        let response = try await session.respond(
            to: prompt,
            generating: SentenceCheckResult.self,
            options: GenerationOptions(temperature: 0.25)
        )
        return response.content
    }
}
