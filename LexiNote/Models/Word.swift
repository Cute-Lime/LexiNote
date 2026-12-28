import Foundation
import SwiftUI
import SwiftData

// MARK: - 學習狀態
struct StoredWordExample: Codable, Identifiable {
    let en: String
    let zh: String
    var createdAt: Date

    var id: String { en }

    init(en: String, zh: String, createdAt: Date = Date()) {
        self.en = en
        self.zh = zh
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case en, zh, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        en = try container.decode(String.self, forKey: .en)
        zh = try container.decode(String.self, forKey: .zh)
        // 舊版沒有時間欄位，視為較早加入，讓新例句優先保留。
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? .distantPast
    }
}

/// 同一個單字的不同詞性／詞義，各自保存自己的解釋、難度與例句。
struct StoredWordSense: Codable, Identifiable {
    var partOfSpeech: String
    var category: String
    var level: String
    var meaningZH: String
    var definitionEN: String
    var note: String
    var examples: [StoredWordExample]

    var id: String { "\(partOfSpeech)|\(meaningZH)".lowercased() }
}

enum WordStatus {
    case new, learning, mastered

    var title: LocalizedStringKey {
        switch self {
        case .new: "新單字"
        case .learning: "學習中"
        case .mastered: "已熟悉"
        }
    }

    var color: Color {
        switch self {
        case .new: Palette.textSecondary.opacity(0.4)
        case .learning: Palette.primary
        case .mastered: Palette.mint
        }
    }
}

// MARK: - 單字
@Model
final class Word {
    var id = UUID()
    var ownerID = "local"          // 之後登入時，用來區分不同帳號的資料
    var term = ""
    var partOfSpeech = ""
    /// AI 回傳的英文詞性；保留資料而不是在顯示時猜測。
    var partOfSpeechEN = ""
    /// 詞彙類型：常用單字、常用片語、片語動詞、慣用語、搭配詞
    var category = "常用單字"
    /// AI 回傳的英文分類。
    var categoryEN = ""
    /// AI 或使用者建立的可複選主題，JSON 陣列儲存以便後續擴充
    var topicsJSON = "[]"
    /// 與 topicsJSON 對應的英文主題，讓切換介面語言不需要重新查詢 AI。
    var topicsENJSON = "[]"
    var meaningZH = ""
    var definitionEN = ""
    /// AI 回傳的英文補充解釋；definitionEN 保留為舊版中文解釋欄位。
    var definitionENText = ""
    var exampleEN = ""
    var exampleZH = ""
    /// CEFR 難度：A1、A2、B1、B2、C1 或 C2
    var level = "B1"
    var note = ""
    /// AI 回傳的英文使用提醒／我的筆記英文內容。
    var noteEN = ""
    var sourceSentence = ""
    var examplesJSON = ""
    /// 新版多詞義資料；舊資料仍由原本欄位向下相容。
    var sensesJSON = "[]"
    var sourceRaw = "pack"         // pack（內建）、lookup（AI 查詞）、sentenceAnalysis（句子分析）、manual（手動）
    var isFavorite = false
    var createdAt = Date()

    // 間隔複習：box 0 = 新單字，1～5 = 學習階段，5 = 已熟悉
    var box = 0
    var nextReview: Date?
    var lastStudied: Date?
    var correctCount = 0
    var wrongCount = 0

    @Relationship(deleteRule: .cascade, inverse: \StudyLog.word)
    var logs: [StudyLog] = []

    init(
        term: String,
        partOfSpeech: String,
        meaningZH: String,
        definitionEN: String,
        exampleEN: String,
        exampleZH: String,
        level: String,
        source: String = "pack"
    ) {
        self.term = term
        self.partOfSpeech = partOfSpeech
        self.meaningZH = meaningZH
        self.definitionEN = definitionEN
        self.exampleEN = exampleEN
        self.exampleZH = exampleZH
        self.level = level
        self.sourceRaw = source
    }
}

extension Word {
    static let maximumStoredExamples = 6

    /// 各階段的複習間隔（天）
    static let intervals = [0, 1, 3, 7, 14, 30]

    var topics: [String] {
        get {
            guard let data = topicsJSON.data(using: .utf8),
                  let values = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return Array(Set(values.map { TopicTaxonomy.canonicalTopic(for: $0) })).sorted()
        }
        set {
            let normalized = Array(Set(newValue.map { TopicTaxonomy.canonicalTopic(for: $0) }
                .filter { !$0.isEmpty })).sorted()
            topicsJSON = (try? String(
                data: JSONEncoder().encode(normalized),
                encoding: .utf8
            )) ?? "[]"
            topicsENJSON = (try? String(
                data: JSONEncoder().encode(normalized.map(TopicTaxonomy.englishTopic(for:))),
                encoding: .utf8
            )) ?? "[]"
        }
    }

    var topicsEnglish: [String] {
        guard let data = topicsENJSON.data(using: .utf8),
              let values = try? JSONDecoder().decode([String].self, from: data),
              values.count == topics.count else {
            return topics.map(TopicTaxonomy.englishTopic(for:))
        }
        return values
    }

    var storedExamples: [StoredWordExample] {
        guard let data = examplesJSON.data(using: .utf8) else {
            return exampleEN.isEmpty ? [] : [StoredWordExample(en: exampleEN, zh: exampleZH)]
        }
        return (try? JSONDecoder().decode([StoredWordExample].self, from: data))
            ?? (exampleEN.isEmpty ? [] : [StoredWordExample(en: exampleEN, zh: exampleZH)])
    }

    var allStoredExamples: [StoredWordExample] {
        mergeExamples(storedExamples + senses.flatMap(\.examples))
    }

    var senses: [StoredWordSense] {
        get {
            if let data = sensesJSON.data(using: .utf8),
               let values = try? JSONDecoder().decode([StoredWordSense].self, from: data),
               !values.isEmpty {
                return values
            }
            guard !partOfSpeech.isEmpty || !meaningZH.isEmpty || !definitionEN.isEmpty else { return [] }
            return [StoredWordSense(partOfSpeech: partOfSpeech, category: category, level: level,
                                    meaningZH: meaningZH, definitionEN: definitionEN, note: note,
                                    examples: storedExamples)]
        }
        set { sensesJSON = encodeJSON(newValue) ?? "[]" }
    }

    /// 將新查詢的詞義合併進既有字卡，不會覆蓋其他詞性。
    func mergeSense(partOfSpeech: String, category: String, level: String,
                    meaningZH: String, definitionEN: String, note: String,
                    examples: [StoredWordExample]) {
        let normalizedPOS = partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var values = senses
        if let index = values.firstIndex(where: {
            $0.partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedPOS
        }) {
            var value = values[index]
            if !meaningZH.isEmpty { value.meaningZH = meaningZH }
            if !definitionEN.isEmpty { value.definitionEN = definitionEN }
            if !note.isEmpty { value.note = note }
            if !category.isEmpty { value.category = category }
            value.level = mergedLevels([value.level, level])
            value.examples = mergeExamples(value.examples + examples)
            values[index] = value
        } else {
            values.append(StoredWordSense(partOfSpeech: partOfSpeech, category: category,
                                          level: level, meaningZH: meaningZH,
                                          definitionEN: definitionEN, note: note,
                                          examples: mergeExamples(examples)))
        }

        senses = values
        self.partOfSpeech = values.map(\.partOfSpeech).joined(separator: "、")
        self.level = mergedLevels(values.map(\.level))
        self.category = values.first?.category ?? category
        self.meaningZH = values.first?.meaningZH ?? meaningZH
        self.definitionEN = values.first?.definitionEN ?? definitionEN
        self.note = values.first?.note ?? note
        let allExamples = mergeExamples(values.flatMap(\.examples))
        self.exampleEN = allExamples.first?.en ?? exampleEN
        self.exampleZH = allExamples.first?.zh ?? exampleZH
        self.examplesJSON = encodeJSON(allExamples) ?? examplesJSON
    }

    func appendExamples(_ newExamples: [StoredWordExample]) {
        let merged = mergeExamples(allStoredExamples + newExamples)
        examplesJSON = encodeJSON(merged) ?? examplesJSON
        exampleEN = merged.first?.en ?? exampleEN
        exampleZH = merged.first?.zh ?? exampleZH
        var values = senses
        if !values.isEmpty {
            values[0].examples = mergeExamples(values[0].examples + newExamples)
            senses = values
        }
    }

    func removeExample(_ example: StoredWordExample) {
        let remaining = allStoredExamples.filter { $0.id != example.id }
        examplesJSON = encodeJSON(remaining) ?? examplesJSON
        exampleEN = remaining.first?.en ?? ""
        exampleZH = remaining.first?.zh ?? ""

        var values = senses
        for index in values.indices {
            values[index].examples.removeAll { $0.id == example.id }
        }
        if !values.isEmpty {
            senses = values
        }
    }

    var status: WordStatus {
        // box 可以降回 0，但只要曾經學習過，仍然屬於學習中。
        if box == 0 && lastStudied == nil { return .new }
        return box >= 5 ? .mastered : .learning
    }

    /// 依介面語言顯示中文意思或英文解釋
    var localizedMeaning: String {
        if AppLanguage.isChinese { return meaningZH }
        return definitionENText.isEmpty ? definitionEN : definitionENText
    }

    /// 查詢結果中的補充解釋，依介面語言顯示已儲存的對應版本。
    var localizedSupplement: String {
        if AppLanguage.isChinese { return definitionEN }
        return definitionENText.isEmpty ? definitionEN : definitionENText
    }

    var studiedToday: Bool {
        guard let lastStudied else { return false }
        return Calendar.current.isDateInToday(lastStudied)
    }

    var totalAttempts: Int {
        correctCount + wrongCount
    }

    var accuracyRate: Double? {
        guard totalAttempts > 0 else { return nil }
        return Double(correctCount) / Double(totalAttempts)
    }

    /// 匯入字庫可能同時標示多個 CEFR 等級，例如同一個字的不同詞性。
    var cefrLevels: [String] {
        let order = ["A1", "A2", "B1", "B2", "C1", "C2"]
        return level
            .uppercased()
            .components(separatedBy: CharacterSet(charactersIn: "/,、 "))
            .filter { order.contains($0) }
            .sorted { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }
    }

    var primaryCEFRLevel: String {
        cefrLevels.first ?? "B1"
    }

    private func encodeJSON<T: Encodable>(_ value: T) -> String? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func mergeExamples(_ values: [StoredWordExample]) -> [StoredWordExample] {
        var result: [StoredWordExample] = []
        for value in values where !value.en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let key = value.en.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !result.contains(where: { $0.en.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }) {
                result.append(value)
            }
        }
        result.sort { $0.createdAt < $1.createdAt }
        return Array(result.suffix(Self.maximumStoredExamples))
    }

    private func mergedLevels(_ values: [String]) -> String {
        let order = ["A1", "A2", "B1", "B2", "C1", "C2"]
        let levels = values.flatMap { $0.uppercased().components(separatedBy: CharacterSet(charactersIn: "/,、 ")) }
            .filter { order.contains($0) }
        return Array(Set(levels)).sorted { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }.joined(separator: " / ")
    }

    /// 首次加入學習清單：新單字進入學習階段（熟悉度 0 -> 1），後續熟悉度改由測驗累積或扣減
    func markLearned(in context: ModelContext) {
        guard box == 0 else { return }
        box = 1
        lastStudied = Date()
        nextReview = Calendar.current.date(
            byAdding: .day,
            value: Word.intervals[1],
            to: Date()
        )
        let log = StudyLog(kind: .learn, isCorrect: true)
        log.ownerID = UserDefaults.standard.string(forKey: "activeUserID") ?? ownerID
        context.insert(log)
        log.word = self
    }

    /// 看過學習卡後記錄一次複習，不把它當成答對，避免未測驗就直接升級熟悉度。
    func recordViewed(in context: ModelContext) {
        if box == 0 {
            markLearned(in: context)
            return
        }

        lastStudied = Date()
        nextReview = Calendar.current.date(
            byAdding: .day,
            value: Word.intervals[min(max(box, 0), Word.intervals.count - 1)],
            to: Date()
        )
        let log = StudyLog(kind: .review, isCorrect: true)
        log.ownerID = UserDefaults.standard.string(forKey: "activeUserID") ?? ownerID
        context.insert(log)
        log.word = self
    }

    /// 記錄測驗結果：答對累積熟悉度並拉長間隔，答錯扣減熟悉度並提前複習
    func recordQuizResult(isCorrect: Bool, in context: ModelContext) {
        if isCorrect {
            correctCount += 1
            box = min(max(box, 0) + 1, 5)
            nextReview = Calendar.current.date(
                byAdding: .day,
                value: Word.intervals[box],
                to: Date()
            )
        } else {
            wrongCount += 1
            // 可以降到 0，但保留 lastStudied，讓它仍留在學習中並優先再次出現。
            box = max(box - 1, 0)
            nextReview = Date()
        }
        lastStudied = Date()
        let log = StudyLog(kind: .quiz, isCorrect: isCorrect)
        log.ownerID = UserDefaults.standard.string(forKey: "activeUserID") ?? ownerID
        context.insert(log)
        log.word = self
    }
}

// MARK: - 學習紀錄
enum StudyKind: String {
    case learn, review, quiz
}

@Model
final class StudyLog {
    var id = UUID()
    var ownerID = "local"
    var date = Date()
    var kindRaw = StudyKind.learn.rawValue
    var isCorrect = true
    var word: Word?

    init(kind: StudyKind, isCorrect: Bool) {
        self.kindRaw = kind.rawValue
        self.isCorrect = isCorrect
    }
}
