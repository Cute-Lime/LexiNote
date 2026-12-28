import Foundation
import SwiftData

/// 內建的起始單字包（starter_words.json）
struct StarterWord: Decodable {
    let term: String
    let pos: String
    let zh: String
    let en: String
    let ex: String
    let exzh: String
    let topics: [String]
    let level: String
    let senses: [StoredWordSense]

    private enum CodingKeys: String, CodingKey {
        case term, pos, zh, en, ex, exzh, topics, level, senses
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        term = try container.decode(String.self, forKey: .term)
        pos = try container.decode(String.self, forKey: .pos)
        zh = try container.decode(String.self, forKey: .zh)
        en = try container.decode(String.self, forKey: .en)
        ex = try container.decode(String.self, forKey: .ex)
        exzh = try container.decode(String.self, forKey: .exzh)
        topics = try container.decode([String].self, forKey: .topics)
        level = try container.decode(String.self, forKey: .level)
        senses = try container.decodeIfPresent([StoredWordSense].self, forKey: .senses) ?? []
    }
}

enum StarterPack {
    private static let bundledDataVersion = "v4-proper-casing"

    static func load() -> [StarterWord] {
        guard let url = Bundle.main.url(forResource: "starter_words", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([StarterWord].self, from: data)
        else { return [] }
        return list
    }

    private static func makeWord(for item: StarterWord) -> Word {
        let example = starterExample(for: item)
        let word = Word(
            term: item.term,
            partOfSpeech: item.pos,
            meaningZH: item.zh,
            definitionEN: item.en,
            exampleEN: example.en,
            exampleZH: example.zh,
            level: item.level
        ).withStarterMetadata(
            category: starterCategory(for: item.pos),
            topics: item.topics
        )

        guard !item.senses.isEmpty else { return word }

        word.senses = item.senses
        word.partOfSpeech = item.senses.map { $0.partOfSpeech }.joined(separator: "、")
        word.level = uniqueLevels(item.senses.map { $0.level })
        word.category = item.senses.first?.category ?? word.category
        word.meaningZH = item.senses.first?.meaningZH ?? word.meaningZH
        word.definitionEN = item.senses.first?.definitionEN ?? word.definitionEN
        if let firstExample = item.senses.flatMap({ $0.examples }).first {
            word.exampleEN = firstExample.en
            word.exampleZH = firstExample.zh
        }
        return word
    }

    /// 第一次開啟 App 時，把起始單字包放進單字本
    @MainActor
    static func seedIfNeeded(context: ModelContext) {
        if UserDefaults.standard.bool(forKey: "starterSeeded") {
            let storedVersion = UserDefaults.standard.string(forKey: "starterPackDataVersion")
            guard storedVersion != bundledDataVersion else { return }

            // 只在內建資料版本更新時同步一次；平常啟動不再掃描整個字庫。
            mergeUpdatedStarterPack(context: context)
            restoreStarterMetadata(context: context)
            UserDefaults.standard.set(bundledDataVersion, forKey: "starterPackDataVersion")
            return
        }

        for item in load() {
            context.insert(makeWord(for: item))
        }
        context.scheduleDeferredSave()
        UserDefaults.standard.set(true, forKey: "starterSeeded")
        UserDefaults.standard.set(bundledDataVersion, forKey: "starterPackDataVersion")
    }

    /// 更新內建字卡時只補入缺少的項目，不覆蓋使用者的學習狀態或收藏。
    @MainActor
    private static func mergeUpdatedStarterPack(context: ModelContext) {
        let existingTerms = Set(
            ((try? context.fetch(FetchDescriptor<Word>())) ?? [])
                .map { $0.term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )

        for item in load() where !existingTerms.contains(item.term.lowercased()) {
            context.insert(makeWord(for: item))
        }
        context.scheduleDeferredSave()
    }

    /// 重置使用者學習資料，但保留內建字卡與 AI 補全內容。
    /// 內建字卡是 App 的基礎資料，不應因重置而遺失中文、例句或多詞性內容。
    @MainActor
    static func resetLocalData(context: ModelContext) {
        let logs = (try? context.fetch(FetchDescriptor<StudyLog>())) ?? []
        logs.forEach(context.delete)

        let words = (try? context.fetch(FetchDescriptor<Word>())) ?? []
        for word in words {
            if word.sourceRaw != "pack" {
                context.delete(word)
            } else {
                word.box = 0
                word.nextReview = nil
                word.lastStudied = nil
                word.correctCount = 0
                word.wrongCount = 0
                word.isFavorite = false
            }
        }

        // 主題與分類屬於字卡內容，不隨學習進度重置。
        // 尤其是 AI 補全後的主題，不能因清除自訂主題設定而變成「其他」。
        context.scheduleDeferredSave()
        seedIfNeeded(context: context)
        restoreStarterMetadata(context: context)
    }

    /// 從專案內建資料還原內建字卡的分類、主題與多詞義內容，
    /// 不會修改學習進度、收藏或學習紀錄。
    @MainActor
    private static func restoreStarterMetadata(context: ModelContext) {
        let starterByTerm = Dictionary(
            uniqueKeysWithValues: load().map {
                ($0.term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), $0)
            }
        )
        let words = ((try? context.fetch(FetchDescriptor<Word>())) ?? [])
            .filter { $0.sourceRaw == "pack" }

        for word in words {
            let key = word.term.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard let starter = starterByTerm[key] else { continue }

            word.term = starter.term
            word.topics = starter.topics
            word.category = starter.senses.first?.category ?? starterCategory(for: starter.pos)

            let bundledExamples = starter.senses.flatMap(\.examples)
            let fallbackExample = starterExample(for: starter)
            let originalExamples = bundledExamples.isEmpty
                ? (fallbackExample.en.isEmpty ? [] : [StoredWordExample(en: fallbackExample.en, zh: fallbackExample.zh)])
                : bundledExamples
            if let data = try? JSONEncoder().encode(originalExamples),
               let json = String(data: data, encoding: .utf8) {
                word.examplesJSON = json
            }
            word.exampleEN = originalExamples.first?.en ?? fallbackExample.en
            word.exampleZH = originalExamples.first?.zh ?? fallbackExample.zh

            guard !starter.senses.isEmpty else { continue }
            word.senses = starter.senses
            word.partOfSpeech = starter.senses.map { $0.partOfSpeech }.joined(separator: "、")
            word.level = uniqueLevels(starter.senses.map { $0.level })
            word.meaningZH = starter.senses.first?.meaningZH ?? starter.zh
            word.definitionEN = starter.senses.first?.definitionEN ?? starter.en
            if let firstExample = starter.senses.flatMap({ $0.examples }).first {
                word.exampleEN = firstExample.en
                word.exampleZH = firstExample.zh
            }
        }

        context.scheduleDeferredSave()
    }

    private static func starterCategory(for partOfSpeech: String) -> String {
        switch partOfSpeech {
        case "片語動詞":
            return "片語動詞"
        case "片語":
            return "常用片語"
        default:
            return "常用單字"
        }
    }

    private static func starterExample(for item: StarterWord) -> (en: String, zh: String) {
        let isPlaceholder = item.ex.localizedCaseInsensitiveContains("This example shows")
            || item.exzh.contains("這個例句示範")
        guard isPlaceholder else { return (item.ex, item.exzh) }

        switch item.pos {
        case "名詞":
            return (
                "The \(item.term) affects our daily lives.",
                "\(item.term) 會影響我們的日常生活。"
            )
        case "動詞":
            return (
                "People often \(item.term) when they need to solve a problem.",
                "人們遇到問題時，常常會\(item.term)。"
            )
        case "形容詞":
            return (
                "It is important to make a \(item.term) choice.",
                "做出\(item.term)的選擇很重要。"
            )
        default:
            return (
                "People often use \"\(item.term)\" in everyday conversation.",
                "人們在日常對話中常常會使用「\(item.term)」。"
            )
        }
    }

    private static func uniqueJoined(_ values: [String], separator: String) -> String {
        var result: [String] = []
        for value in values.flatMap({ $0.components(separatedBy: separator) }) {
            let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty && !result.contains(cleaned) {
                result.append(cleaned)
            }
        }
        return result.joined(separator: separator)
    }

    private static func uniqueLevels(_ values: [String]) -> String {
        let order = ["A1", "A2", "B1", "B2", "C1", "C2"]
        let levels = values
            .flatMap { $0.uppercased().components(separatedBy: CharacterSet(charactersIn: "/,、 ")) }
            .filter { order.contains($0) }
            .sorted { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }
        return uniqueJoined(levels, separator: " / ")
    }

}

private extension Word {
    func withStarterMetadata(category: String, topics: [String]) -> Word {
        self.category = category
        self.topics = TopicTaxonomy.normalize(topics)
        return self
    }
}
