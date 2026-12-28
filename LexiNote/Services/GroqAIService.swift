import Foundation
import SwiftUI
import Security

enum AIBackend: String, CaseIterable, Identifiable {
    case local
    case groq

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .local:
            "本機 AI"
        case .groq:
            "Groq Cloud"
        }
    }
}

enum GroqAIService {
    static let model = "openai/gpt-oss-20b"

    private static let endpoint = URL(string: "https://api.groq.com/openai/v1/chat/completions")!
    private static let keychainService = "com.lexinote.groq"
    private static let keychainAccount = "api-key"

    static var hasAPIKey: Bool {
        loadAPIKey() != nil
    }

    static func saveAPIKey(_ key: String) throws {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GroqAIError.missingAPIKey
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: Data(trimmedKey.utf8)
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = Data(trimmedKey.utf8)
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw GroqAIError.keychainFailure(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw GroqAIError.keychainFailure(updateStatus)
        }
    }

    static func removeAPIKey() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    static func loadAPIKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    static func lookup(_ query: String) async throws -> WordLookupResult {
        let trimmed = try validatedInput(query)
        let instructions = languageInstructions + """
        Return ONLY a valid JSON object with these keys:
        isValidInput (boolean), headword (English string), partOfSpeech (Traditional Chinese label such as 名詞、動詞、形容詞、副詞、縮寫、片語動詞、片語 or 句子), partOfSpeechEnglish (the matching natural English label), category (Traditional Chinese), categoryEnglish (the matching natural English category). Use 慣用語 only for a fixed non-literal idiom such as break the ice; ordinary or technical expressions such as analysis paralysis must be 常用片語 or 搭配詞, not 慣用語., topics (array of 0 to 5 Traditional Chinese topic tags), topicsEnglish (English topic names in the same order as topics), level (exactly A1, A2, B1, B2, C1, or C2),
        meaning (Traditional Chinese string), definitionEN (Traditional Chinese concise explanation), definitionENText (concise natural English explanation),
        register (only 口語、正式 or 通用), collocations (array of 2 to 4 English strings),
        examples (array of exactly 3 objects), usageTip (Traditional Chinese string), usageTipEN (natural English reminder). Each example object must contain en and zh strings.
        usageTip must be a practical usage or common-mistake reminder, not a generic usage scenario.
        """
        let prompt = """
        Explain this English input for a learner: "\(trimmed)". Set isValidInput to false for random characters, uninterpretable typos, or meaningless input; do not invent an explanation when false.
        Normalize the headword to lowercase unless it is a proper noun, acronym, or branded name.
        Provide a concise dictionary entry. The register must be one of 口語, 正式, or 通用.
        """

        let response: GroqLookupResponse
        do {
            response = try await send(
                instructions: instructions,
                prompt: prompt,
                maxCompletionTokens: 900
            )
        } catch GroqAIError.invalidJSON, GroqAIError.invalidResponse, GroqAIError.emptyResponse {
            return .invalidInputResult()
        }

        return WordLookupResult(
            isValidInput: response.isValidInput ?? true,
            headword: normalizedEnglishHeadword(response.headword),
            partOfSpeech: response.partOfSpeech,
            partOfSpeechEnglish: response.partOfSpeechEnglish ?? "",
            category: response.category,
            categoryEnglish: response.categoryEnglish ?? "",
            topics: response.topics,
            topicsEnglish: response.topicsEnglish ?? response.topics.map(TopicTaxonomy.englishTopic(for:)),
            level: response.level,
            meaning: response.meaning,
            definitionEN: response.definitionEN,
            definitionENText: response.definitionENText ?? "",
            register: response.register,
            collocations: response.collocations,
            examples: response.examples.map { AIExample(en: $0.en, zh: $0.zh) },
            usageTip: response.usageTip,
            usageTipEN: response.usageTipEN ?? ""
        )
    }

    static func analyzeSentence(_ sentence: String) async throws -> SentenceAnalysisResult {
        let trimmed = try validatedInput(sentence, maxCharacters: 18_000)
        // 較短的分段可以讓每次 request 選出更多真正有用的單字，避免長文只得到幾個片語。
        let chunks = splitIntoChunks(trimmed, maxCharacters: 600)
        var responses: [GroqSentenceAnalysisResponse] = []

        for chunk in chunks {
            responses.append(try await analyzeChunk(chunk))
        }

        let highlights = responses
            .flatMap(\.highlights)
            .filter { shouldKeepSentenceHighlight($0.term) }
            .reduce(into: [GroqSentenceHighlightResponse]()) { result, item in
                let key = item.term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !key.isEmpty, !result.contains(where: {
                    $0.term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key
                }) else { return }
                result.append(item)
            }
            .prefix(30)
            .map {
                SentenceHighlightResult(
                    term: $0.term,
                    partOfSpeech: $0.partOfSpeech,
                    category: $0.category,
                    topics: $0.topics,
                    topicsEnglish: $0.topicsEnglish ?? $0.topics.map(TopicTaxonomy.englishTopic(for:)),
                    level: $0.level,
                    meaning: $0.meaning,
                    meaningEN: $0.meaningEN ?? "",
                    register: $0.register,
                    note: $0.note,
                    noteEN: $0.noteEN ?? "",
                    exampleEN: $0.exampleEN,
                    exampleZH: $0.exampleZH
                )
            }

        return SentenceAnalysisResult(
            isValidInput: responses.first?.isValidInput ?? true,
            hasGrammarIssues: responses.contains { $0.hasGrammarIssues == true },
            correctedSentence: responses.first?.correctedSentence ?? trimmed,
            originalSentence: trimmed,
            translationZH: responses.map(\.translationZH).joined(separator: "\n\n"),
            summaryZH: responses.map(\.summaryZH).joined(separator: "\n"),
            summaryEN: responses.compactMap(\.summaryEN).filter { !$0.isEmpty }.joined(separator: "\n"),
            highlights: Array(highlights)
        )
    }

    private static func analyzeChunk(_ chunk: String) async throws -> GroqSentenceAnalysisResponse {
        let instructions = languageInstructions + """
        Return ONLY a valid JSON object with isValidInput, hasGrammarIssues, correctedSentence, originalSentence, translationZH, summaryZH, summaryEN, and highlights.
        highlights must contain 6 to 15 useful learning points when enough useful items exist. Include mostly common individual words, plus genuinely useful phrasal verbs, idioms, and collocations. Do not return people's names, animal names, place names, colors, numbers, basic size adjectives, or simple adjective+noun combinations such as red ball, big tree, blue pond, or yellow flower. Do not return a phrase merely because it appears in the sentence; it must be useful as a reusable expression. Proper names are allowed only when they are historically or socially significant. Each object must contain term,
        partOfSpeech (Traditional Chinese), category (exactly one of 常用單字、常用片語、片語動詞、搭配詞、慣用語 or 句型). Use 慣用語 only for a fixed non-literal idiom such as break the ice; ordinary or technical expressions such as analysis paralysis must be 常用片語 or 搭配詞, not 慣用語., topics (0 to 5 Traditional Chinese topic tags), topicsEnglish (English topic names in the same order as topics), level (exactly A1, A2, B1, B2, C1, or C2), meaning, meaningEN, register, note, noteEN, exampleEN, and exampleZH.
        Keep meaning, register, note, and exampleZH in Traditional Chinese; meaningEN and noteEN must be natural English.
        Set isValidInput to false for random or unintelligible text. If hasGrammarIssues is true, provide correctedSentence and select learning points from the corrected wording.
        Prioritize phrasal verbs, idioms, collocations, and useful individual vocabulary.
        Every exampleEN must be a natural, complete sentence of at least eight words with real context,
        comparable to a single-word dictionary lookup; do not reuse the short input sentence or create a childish placeholder sentence.
        Do not choose basic function words.
        """
        let prompt = """
        Analyze this part of an English article for a language learner:
        "\(chunk)"
        Keep originalSentence, every highlight term, and every exampleEN in English, using standard dictionary capitalization for each highlight term. Keep meaning, register, note, summaryZH, translationZH, and exampleZH in Traditional Chinese; provide natural English in meaningEN, noteEN, and summaryEN.
        Translate this part into Traditional Chinese, explain its meaning briefly, and select 3 to 8 useful
        words or phrases. Cover the most useful vocabulary in this part instead of stopping at three items.
        """
        return try await send(
            instructions: instructions,
            prompt: prompt,
            maxCompletionTokens: 1_600,
            timeout: 60
        )
    }

    static func translate(_ text: String, targetLanguage: String) async throws -> TranslationResult {
        let trimmed = try validatedInput(text, maxCharacters: 18_000)
        let instructions = languageInstructions + """
        Return ONLY a valid JSON object with one key: translation.
        The translation must be complete, natural, and written in the explicitly requested target language: \(targetLanguage).
        Preserve every paragraph break and blank line from the input. Do not summarize, omit content,
        add headings, or add Markdown/code fences.
        """
        let prompt = """
        Translate this input into \(targetLanguage), regardless of the input language.
        The value of the translation field must be written in \(targetLanguage), not in the source language.
        Keep the same paragraph structure and line breaks:
        "\(trimmed)"
        """

        let response: GroqTranslationResponse = try await send(
            instructions: instructions,
            prompt: prompt,
            maxCompletionTokens: max(1_500, min(8_000, trimmed.count / 2)),
            timeout: 60
        )

        return TranslationResult(translation: cleanedText(response.translation))
    }

    static func checkSentence(_ sentence: String) async throws -> SentenceCheckResult {
        let trimmedSentence = try validatedInput(sentence, maxCharacters: 4_000)
        let instructions = languageInstructions + """
        Return ONLY a valid JSON object with these keys:
        isNatural (boolean), corrected (English string), naturalSuggestion (English string),
        feedback (Traditional Chinese explanation), feedbackEN (English explanation), analysisPoints (array of 1 to 5 Traditional Chinese strings), analysisPointsEN (English strings in the same order).
        """
        let prompt = """
        Check this English sentence:
        "\(trimmedSentence)"
        Determine whether the grammar, word choice, and phrasing are natural. Provide a corrected sentence,
        a more idiomatic alternative, a brief Traditional Chinese explanation, and 1 to 5 useful Traditional
        Chinese sentence-structure or grammar points. If it is already natural, explain a useful pattern.
        """

        let response: GroqSentenceCheckResponse = try await send(
            instructions: instructions,
            prompt: prompt,
            maxCompletionTokens: 900
        )

        return SentenceCheckResult(
            isNatural: response.isNatural,
            corrected: response.corrected,
            naturalSuggestion: response.naturalSuggestion,
            feedback: response.feedback,
            feedbackEN: response.feedbackEN ?? "",
            analysisPoints: response.analysisPoints,
            analysisPointsEN: response.analysisPointsEN ?? []
        )
    }

    private static var languageInstructions: String {
        "The app interface language is Traditional Chinese (繁體中文、臺灣用語). Never infer the response language from the input. Keep Chinese fields in Traditional Chinese; every field ending in EN must contain natural English parallel content. For sentence checking, feedbackEN and analysisPointsEN must be English. The translation field follows the explicitly requested target language. Never use Simplified Chinese. "
    }

    private static func validatedInput(_ input: String, maxCharacters: Int = 2_000) throws -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GroqAIError.emptyInput
        }
        return String(trimmed.prefix(maxCharacters))
    }

    private static func splitIntoChunks(_ text: String, maxCharacters: Int) -> [String] {
        let paragraphs = text.components(separatedBy: "\n\n")
        var chunks: [String] = []
        var current = ""

        for paragraph in paragraphs {
            if paragraph.count > maxCharacters {
                if !current.isEmpty {
                    chunks.append(current)
                    current = ""
                }
                var remaining = paragraph
                while remaining.count > maxCharacters {
                    chunks.append(String(remaining.prefix(maxCharacters)))
                    remaining = String(remaining.dropFirst(maxCharacters))
                }
                if !remaining.isEmpty {
                    current = remaining
                }
            } else if current.count + paragraph.count + (current.isEmpty ? 0 : 2) <= maxCharacters {
                current += (current.isEmpty ? "" : "\n\n") + paragraph
            } else {
                chunks.append(current)
                current = paragraph
            }
        }

        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks.isEmpty ? [text] : chunks
    }

    private static func cleanedText(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let fence = String(repeating: Character(UnicodeScalar(96)!), count: 3)
        if value.hasPrefix(fence) {
            if let newline = value.firstIndex(of: "\n") {
                value = String(value[value.index(after: newline)...])
            }
            if value.hasSuffix(fence) {
                value.removeLast(fence.count)
            }
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func send<Response: Decodable>(
        instructions: String,
        prompt: String,
        maxCompletionTokens: Int,
        timeout: TimeInterval = 30
    ) async throws -> Response {
        guard let apiKey = loadAPIKey(), !apiKey.isEmpty else {
            throw GroqAIError.missingAPIKey
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = GroqRequest(
            model: model,
            messages: [
                GroqMessage(role: "system", content: instructions),
                GroqMessage(role: "user", content: prompt)
            ],
            temperature: 0.2,
            maxCompletionTokens: maxCompletionTokens,
            reasoningEffort: "low",
            responseFormat: GroqResponseFormat(type: "json_object")
        )
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch is CancellationError {
            throw GroqAIError.cancelled
        } catch {
            throw GroqAIError.network(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GroqAIError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Unknown server error"
            if httpResponse.statusCode == 401 {
                throw GroqAIError.invalidAPIKey
            }
            if httpResponse.statusCode == 429 {
                throw GroqAIError.rateLimited
            }
            throw GroqAIError.server(statusCode: httpResponse.statusCode, message: message)
        }

        let envelope: GroqEnvelope
        do {
            envelope = try JSONDecoder().decode(GroqEnvelope.self, from: data)
        } catch {
            throw GroqAIError.invalidResponse
        }

        guard let content = envelope.choices.first?.message.content,
              let contentData = content.data(using: .utf8) else {
            throw GroqAIError.emptyResponse
        }

        do {
            return try JSONDecoder().decode(Response.self, from: contentData)
        } catch {
            throw GroqAIError.invalidJSON
        }
    }
}

enum GroqAIError: LocalizedError {
    case missingAPIKey
    case invalidAPIKey
    case emptyInput
    case emptyResponse
    case invalidResponse
    case invalidJSON
    case rateLimited
    case cancelled
    case network(String)
    case server(statusCode: Int, message: String)
    case keychainFailure(OSStatus)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "尚未設定 Groq API Key。請先在測試頁輸入 API Key。"
        case .invalidAPIKey:
            "Groq API Key 無效，請重新確認或建立新的 Key。"
        case .emptyInput:
            "請先輸入內容。"
        case .emptyResponse:
            "Groq 沒有回傳可用內容。"
        case .invalidResponse:
            "Groq 回傳格式無法辨識。"
        case .invalidJSON:
            "Groq 回傳的 JSON 格式不符合目前資料結構，請再試一次。"
        case .rateLimited:
            "已達 Groq 目前的速率限制，請稍候再試。"
        case .cancelled:
            "查詢已取消。"
        case .network(let message):
            "網路連線失敗：\(message)"
        case .server(let statusCode, let message):
            "Groq 伺服器錯誤（\(statusCode)）：\(message)"
        case .keychainFailure(let status):
            "無法安全儲存 API Key（錯誤碼 \(status)）。"
        }
    }
}

private struct GroqRequest: Encodable {
    let model: String
    let messages: [GroqMessage]
    let temperature: Double
    let maxCompletionTokens: Int
    let reasoningEffort: String
    let responseFormat: GroqResponseFormat

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case temperature
        case maxCompletionTokens = "max_completion_tokens"
        case reasoningEffort = "reasoning_effort"
        case responseFormat = "response_format"
    }
}

private struct GroqMessage: Encodable {
    let role: String
    let content: String
}

private struct GroqResponseFormat: Encodable {
    let type: String
}

private struct GroqEnvelope: Decodable {
    let choices: [GroqChoice]
}

private struct GroqChoice: Decodable {
    let message: GroqResponseMessage
}

private struct GroqResponseMessage: Decodable {
    let content: String
}

private struct GroqExample: Codable {
    let en: String
    let zh: String
}

private struct GroqLookupResponse: Codable {
    let isValidInput: Bool?
    let headword: String
    let partOfSpeech: String
    let partOfSpeechEnglish: String?
    let category: String
    let categoryEnglish: String?
    let topics: [String]
    let topicsEnglish: [String]?
    let level: String
    let meaning: String
    let definitionEN: String
    let definitionENText: String?
    let register: String
    let collocations: [String]
    let examples: [GroqExample]
    let usageTip: String
    let usageTipEN: String?
}

private struct GroqSentenceHighlightResponse: Codable {
    let term: String
    let partOfSpeech: String
    let category: String
    let topics: [String]
    let topicsEnglish: [String]?
    let level: String
    let meaning: String
    let register: String
    let note: String
    let meaningEN: String?
    let noteEN: String?
    let exampleEN: String
    let exampleZH: String
}

private struct GroqSentenceAnalysisResponse: Codable {
    let isValidInput: Bool?
    let hasGrammarIssues: Bool?
    let correctedSentence: String?
    let originalSentence: String
    let translationZH: String
    let summaryZH: String
    let summaryEN: String?
    let highlights: [GroqSentenceHighlightResponse]
}

private struct GroqTranslationResponse: Codable {
    let translation: String
}

private struct GroqSentenceCheckResponse: Codable {
    let isNatural: Bool
    let corrected: String
    let naturalSuggestion: String
    let feedback: String
    let feedbackEN: String?
    let analysisPoints: [String]
    let analysisPointsEN: [String]?
}
