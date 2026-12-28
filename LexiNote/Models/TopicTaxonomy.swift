import Foundation

/// 管理 App 的主題名稱、別名與使用者新增的自訂主題。
enum TopicTaxonomy {
    private static let fallbackBuiltInTopics = [
        "日常", "旅遊", "職場", "學習", "資訊", "科技", "網路",
        "健康", "醫療", "運動", "食物", "心理", "人際關係", "家庭",
        "住家", "購物", "服飾", "城市", "交通", "天氣", "環境",
        "自然", "娛樂", "金融", "商業", "社會", "人文", "文化",
        "藝術", "科學", "語言", "閱讀", "寫作", "法律", "公共服務"
    ]

    /// 內建主題與英文名稱由 starter_topics.json 管理，避免在程式碼中維護大量對照分支。
    private static let builtInTopicTranslations: [String: String] = {
        guard let url = Bundle.main.url(forResource: "starter_topics", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let translations = try? JSONDecoder().decode([String: String].self, from: data),
              !translations.isEmpty else {
            return [:]
        }
        return translations
    }()

    /// 不同中文名稱若對應到同一個英文分類，統一使用一個內部主題，避免
    /// 「企業／商業」這類資料在英文介面變成兩個 Business。
    private static let canonicalBuiltInTopics: [String: String] = [
        "企業": "商業",
        "色彩": "顏色",
        "財務": "金融",
        "財經": "金融",
        "工業": "產業",
        "讀書": "閱讀",
        "技術": "科技"
    ]

    static let builtInTopics: [String] = {
        let rawTopics = Array(Set(builtInTopicTranslations.keys + fallbackBuiltInTopics))
        return Array(Set(rawTopics.map { canonicalBuiltInTopics[$0] ?? $0 })).sorted()
    }()
    static let fallbackTopic = "其他"

    static func englishTopic(for topic: String) -> String {
        let canonical = canonicalTopic(for: topic)
        return builtInTopicTranslations[canonical] ?? canonical
    }
    private static let customTopicsKey = "customTopics"

    /// 一個 AI 分類可以拆成多個 App 主題，避免複合詞霸佔單一分類。
    private static let aliases: [String: [String]] = [
        "日常生活": ["日常"], "生活": ["日常"], "家居": ["日常"],
        "旅行": ["旅遊"], "交通": ["旅遊"], "觀光": ["旅遊"],
        "工作": ["職場"], "商務": ["職場"], "職業": ["職場"],
        "教育": ["學習"], "考試": ["學習"], "學術": ["學習"], "校園": ["學習"],

        "資訊科技": ["資訊", "科技"], "資訊技術": ["資訊", "科技"],
        "網路科技": ["網路", "科技"], "資訊": ["資訊"], "科技": ["科技"],
        "網路": ["網路"], "網際網路": ["網路"],
        "人工智慧": ["資訊", "科技"], "軟體": ["資訊"], "硬體": ["科技"],
        "程式設計": ["資訊"],

        "飲食": ["食物"], "料理": ["食物"], "蔬果": ["食物"], "美食": ["食物"],
        "身心健康": ["健康"], "醫療": ["健康"], "疾病": ["健康"], "健身": ["健康"],
        "情緒": ["心理"], "心理學": ["心理"], "心裡": ["心理"], "思考": ["心理"],
        "認知": ["心理"], "壓力": ["心理"],
        "社交": ["人際關係"], "溝通": ["人際關係"], "友誼": ["人際關係"],
        "消費": ["購物"], "零售": ["購物"],
        "氣候": ["環境"], "永續": ["環境"], "自然環境": ["環境"],
        "電影": ["娛樂"], "音樂": ["娛樂"], "休閒": ["娛樂"], "遊戲": ["娛樂"],
        "金錢": ["金融"], "經濟": ["金融"], "投資": ["金融"],

        "社會人文": ["社會", "人文"], "社會科學": ["社會", "科學"],
        "社會": ["社會"], "人文": ["人文"], "文化": ["人文"],
        "新聞": ["社會"], "歷史": ["人文"], "政治": ["社會"],
        "繪畫": ["藝術"], "設計": ["藝術"], "文學": ["人文"],
        "自然科學": ["自然", "科學"], "物理": ["科學"], "化學": ["科學"],
        "生物": ["科學"], "戶外": ["自然"], "生態": ["自然"]
    ]

    private static let englishAliases: [String: [String]] = [
        "daily": ["日常"], "lifestyle": ["日常"],
        "travel": ["旅遊"], "transportation": ["旅遊"], "tourism": ["旅遊"],
        "work": ["職場"], "business": ["商業"], "commerce": ["商業"], "career": ["職場"],
        "study": ["學習"], "education": ["學習"], "academic": ["學習"], "exam": ["學習"],
        "information technology": ["資訊", "科技"], "technology": ["科技"],
        "tech": ["科技"], "internet": ["網路"], "software": ["資訊"], "hardware": ["科技"],
        "health": ["健康"], "medical": ["健康"], "fitness": ["健康"],
        "food": ["食物"], "cooking": ["食物"], "fruits": ["食物"], "vegetables": ["食物"],
        "psychology": ["心理"], "emotion": ["心理"], "mind": ["心理"], "cognition": ["心理"],
        "relationships": ["人際關係"], "social": ["社會"], "communication": ["人際關係"],
        "shopping": ["購物"], "consumer": ["購物"], "retail": ["購物"],
        "environment": ["環境"], "nature": ["自然"], "climate": ["環境"],
        "sustainability": ["環境"], "entertainment": ["娛樂"], "movie": ["娛樂"],
        "music": ["娛樂"], "games": ["娛樂"], "finance": ["金融"], "money": ["金融"],
        "economy": ["金融"], "investment": ["金融"], "society": ["社會"],
        "culture": ["人文"], "news": ["社會"], "history": ["人文"], "politics": ["社會"],
        "art": ["藝術"], "design": ["藝術"], "literature": ["人文"],
        "science": ["科學"], "physics": ["科學"], "chemistry": ["科學"], "biology": ["科學"],
        "healthcare": ["醫療"], "medicine": ["醫療"], "sports": ["運動"], "exercise": ["運動"],
        "family": ["家庭"], "home": ["住家"], "housing": ["住家"],
        "clothing": ["服飾"], "fashion": ["服飾"], "city": ["城市"], "urban": ["城市"],
        "transport": ["交通"], "traffic": ["交通"], "weather": ["天氣"], "forecast": ["天氣"],
        "language": ["語言"], "reading": ["閱讀"],
        "writing": ["寫作"], "law": ["法律"], "legal": ["法律"],
        "public services": ["公共服務"], "government services": ["公共服務"]
    ]

    static var customTopics: [String] {
        get {
            guard let data = UserDefaults.standard.data(forKey: customTopicsKey),
                  let values = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return Array(Set(values.flatMap(canonicalizeCustomTopic))).sorted()
        }
        set {
            let cleaned = Array(Set(newValue.flatMap(canonicalizeCustomTopic))).sorted()
            UserDefaults.standard.set(try? JSONEncoder().encode(cleaned), forKey: customTopicsKey)
        }
    }

    static var availableTopics: [String] {
        builtInTopics + customTopics
    }

    static func resetCustomTopics() {
        UserDefaults.standard.removeObject(forKey: customTopicsKey)
    }

    static func normalize(_ values: [String]) -> [String] {
        let result = values.flatMap { normalizeValue($0, preserveUnknown: false) }
        return ordered(Array(Set(result)))
    }

    /// AI 結果使用：既有主題優先，其次套用別名；複合分類會拆成多個主題。
    static func normalizeAI(_ values: [String]) -> [String] {
        let result = values.flatMap { normalizeValue($0, preserveUnknown: true) }
        let uniqueResult = Array(Set(result))
        let newTopics = uniqueResult.filter {
            !availableTopics.contains($0) && $0 != fallbackTopic
        }

        if !newTopics.isEmpty {
            customTopics = customTopics + newTopics
        }

        return ordered(uniqueResult.isEmpty ? [fallbackTopic] : uniqueResult)
    }

    static func addCustomTopic(_ value: String) {
        let topic = canonicalizeCustomTopic(value).first ?? ""
        guard !topic.isEmpty, !builtInTopics.contains(topic), topic != fallbackTopic else { return }
        customTopics = customTopics + [topic]
    }

    /// 將舊資料或 AI 誤放在中文欄位中的英文主題，轉回唯一的內部主題。
    static func canonicalTopic(for value: String) -> String {
        canonicalizeCustomTopic(value).first ?? clean(value)
    }

    static func removeCustomTopic(_ value: String, words: [Word]) {
        customTopics = customTopics.filter { $0 != value }
        for word in words where word.topics.contains(value) {
            let remaining = word.topics.filter { $0 != value }
            word.topics = normalize(remaining)
        }
    }

    private static func normalizeValue(_ value: String, preserveUnknown: Bool) -> [String] {
        let trimmed = clean(value)
        guard !trimmed.isEmpty else { return [] }

        // 先處理內建主題與其英文名稱，確保同義分類只會留下同一個主題。
        if builtInTopics.contains(trimmed) || canonicalBuiltInTopics[trimmed] != nil {
            return [canonicalBuiltInTopics[trimmed] ?? trimmed]
        }

        if let alias = aliases[trimmed] {
            return alias.filter { availableTopics.contains($0) }
        }

        let lowercased = trimmed.lowercased()
        if let alias = englishAliases[lowercased] {
            return alias.filter { availableTopics.contains($0) }
        }

        return preserveUnknown ? [trimmed] : [fallbackTopic]
    }

    private static func canonicalizeCustomTopic(_ value: String) -> [String] {
        let trimmed = clean(value)
        guard !trimmed.isEmpty, trimmed != fallbackTopic else { return [] }
        if builtInTopics.contains(trimmed) || canonicalBuiltInTopics[trimmed] != nil {
            return [canonicalBuiltInTopics[trimmed] ?? trimmed]
        }
        if let alias = aliases[trimmed] {
            return alias.filter { builtInTopics.contains($0) }
        }
        if let alias = englishAliases[trimmed.lowercased()] {
            return alias.filter { builtInTopics.contains($0) }
        }
        return [trimmed]
    }

    private static func clean(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func ordered(_ values: [String]) -> [String] {
        values.sorted {
            let lhs = availableTopics.firstIndex(of: $0) ?? .max
            let rhs = availableTopics.firstIndex(of: $1) ?? .max
            return lhs == rhs ? $0 < $1 : lhs < rhs
        }
    }
}
