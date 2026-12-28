import SwiftUI
import SwiftData

/// 延後 SwiftData 保存，讓目前的互動與畫面更新先完成。
/// ModelContext 必須在主執行緒使用，因此先讓出一次執行權，再安全保存。
@MainActor
extension ModelContext {
    func scheduleDeferredSave() {
        Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            try? save()
        }
    }

    func saveAfterYield() async throws {
        await Task.yield()
        try save()
    }
}

func localizedPartOfSpeechKey(_ value: String) -> LocalizedStringKey {
    switch value {
    case "名詞": return "名詞"
    case "動詞": return "動詞"
    case "形容詞": return "形容詞"
    case "副詞": return "副詞"
    case "介系詞": return "介系詞"
    case "片語動詞": return "片語動詞"
    case "片語": return "片語"
    case "句子": return "句子"
    default: return LocalizedStringKey(value)
    }
}

func localizedTopicKey(_ value: String) -> LocalizedStringKey {
    LocalizedStringKey(value)
}

func localizedTopicName(_ value: String, locale: Locale) -> String {
    let canonical = TopicTaxonomy.canonicalTopic(for: value)
    return locale.identifier.lowercased().hasPrefix("en")
        ? TopicTaxonomy.englishTopic(for: canonical)
        : canonical
}

// MARK: - 詞性（中英對照）
//
// 只要在 partOfSpeechNames 加一列，所有畫面（單字本、測驗、查詢、詳細頁）就會自動支援。
// aliases 是其他常見寫法（小寫、不含句點），AI 回傳的中文或英文詞性都會對應到同一個項目。

private struct PartOfSpeechName {
    let chinese: String
    let english: String
    let aliases: [String]
}

private let partOfSpeechNames: [PartOfSpeechName] = [
    // 基本詞性
    .init(chinese: "名詞", english: "Noun", aliases: ["n", "noun", "名词"]),
    .init(chinese: "動詞", english: "Verb", aliases: ["v", "verb", "动词"]),
    .init(chinese: "形容詞", english: "Adjective", aliases: ["adj", "adjective", "形容词"]),
    .init(chinese: "副詞", english: "Adverb", aliases: ["adv", "adverb", "副词"]),
    .init(chinese: "介系詞", english: "Preposition", aliases: ["prep", "preposition", "介詞", "介係詞", "介词"]),
    .init(chinese: "連接詞", english: "Conjunction", aliases: ["conj", "conjunction", "連詞", "连词"]),
    .init(chinese: "感嘆詞", english: "Interjection", aliases: ["interj", "int", "interjection", "exclamation", "感歎詞", "嘆詞", "驚嘆詞"]),
    .init(chinese: "代名詞", english: "Pronoun", aliases: ["pron", "pronoun", "代詞", "代词"]),
    .init(chinese: "限定詞", english: "Determiner", aliases: ["det", "determiner"]),
    .init(chinese: "冠詞", english: "Article", aliases: ["art", "article"]),
    .init(chinese: "數詞", english: "Numeral", aliases: ["num", "numeral", "number", "數字"]),

    // 名詞、動詞的細分
    .init(chinese: "專有名詞", english: "Proper noun", aliases: ["proper noun"]),
    .init(chinese: "可數名詞", english: "Countable noun", aliases: ["countable noun"]),
    .init(chinese: "不可數名詞", english: "Uncountable noun", aliases: ["uncountable noun", "mass noun"]),
    .init(chinese: "及物動詞", english: "Transitive verb", aliases: ["vt", "transitive verb"]),
    .init(chinese: "不及物動詞", english: "Intransitive verb", aliases: ["vi", "intransitive verb"]),
    .init(chinese: "助動詞", english: "Auxiliary verb", aliases: ["aux", "auxiliary", "auxiliary verb", "輔助動詞"]),
    .init(chinese: "情態動詞", english: "Modal verb", aliases: ["modal", "modal verb", "情態助動詞", "模態動詞"]),

    // 動詞的變化形
    .init(chinese: "動名詞", english: "Gerund", aliases: ["gerund", "verbal noun"]),
    .init(chinese: "分詞", english: "Participle", aliases: ["participle"]),
    .init(chinese: "現在分詞", english: "Present participle", aliases: ["present participle"]),
    .init(chinese: "過去分詞", english: "Past participle", aliases: ["past participle"]),
    .init(chinese: "不定詞", english: "Infinitive", aliases: ["infinitive", "to 不定詞"]),

    // 其他
    .init(chinese: "助詞", english: "Particle", aliases: ["particle", "語助詞"]),
    .init(chinese: "縮寫", english: "Abbreviation", aliases: ["abbr", "abbreviation", "acronym", "簡稱"]),
    .init(chinese: "縮約形", english: "Contraction", aliases: ["contraction", "縮約"]),
    .init(chinese: "前綴", english: "Prefix", aliases: ["prefix", "字首"]),
    .init(chinese: "後綴", english: "Suffix", aliases: ["suffix", "字尾"]),

    // 片語與句子
    .init(chinese: "名詞片語", english: "Noun phrase", aliases: ["noun phrase", "noun phrases", "名詞短語"]),
    .init(chinese: "動詞片語", english: "Verb phrase", aliases: ["verb phrase", "verb phrases", "動詞短語"]),
    .init(chinese: "形容詞片語", english: "Adjective phrase", aliases: ["adjective phrase", "adjectival phrase", "形容詞短語"]),
    .init(chinese: "副詞片語", english: "Adverb phrase", aliases: ["adverb phrase", "adverbial phrase", "副詞短語"]),
    .init(chinese: "片語動詞", english: "Phrasal verb", aliases: ["phrasal verb", "phrasal verbs"]),
    .init(chinese: "片語", english: "Phrase", aliases: ["phrase", "phrases", "短語", "常用片語"]),
    .init(chinese: "慣用語", english: "Idiom", aliases: ["idiom", "idioms"]),
    .init(chinese: "句子", english: "Sentence", aliases: ["sentence", "sentences"]),
    .init(chinese: "單字", english: "Word", aliases: ["word", "words", "vocabulary", "常用單字", "常見單字"])
]

/// 把各種寫法（中文、英文、縮寫）對應到同一個詞性項目
private let partOfSpeechLookup: [String: PartOfSpeechName] = {
    var table: [String: PartOfSpeechName] = [:]
    for entry in partOfSpeechNames {
        for key in [entry.chinese, entry.english] + entry.aliases {
            table[normalizedPartOfSpeechKey(key)] = entry
        }
    }
    return table
}()

private func normalizedPartOfSpeechKey(_ value: String) -> String {
    value
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()
        .replacingOccurrences(of: ".", with: "")
        .replacingOccurrences(of: "-", with: " ")
}

/// 依介面語言顯示詞性。支援多個詞性以「、」「,」「/」分隔，例如「連接詞、介系詞」。
func localizedPartOfSpeechText(_ value: String, locale: Locale) -> String {
    let isEnglish = locale.identifier.lowercased().hasPrefix("en")
    let separators = CharacterSet(charactersIn: ",、/|;，；")
    let parts = value
        .components(separatedBy: separators)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

    let translated = parts.map { part -> String in
        if let entry = partOfSpeechLookup[normalizedPartOfSpeechKey(part)] {
            return isEnglish ? entry.english : entry.chinese
        }
        // 對照表沒有的詞性：英文介面至少把第一個字母轉大寫，其餘照原樣顯示
        guard isEnglish, let first = part.first, first.isASCII, first.isLetter else { return part }
        return first.uppercased() + part.dropFirst()
    }

    return translated.joined(separator: isEnglish ? ", " : "、")
}

func localizedWordPartOfSpeech(_ word: Word, locale: Locale) -> String {
    let isEnglish = locale.identifier.lowercased().hasPrefix("en")
    guard isEnglish else {
        return localizedPartOfSpeechText(word.partOfSpeech, locale: locale)
    }
    // 英文介面：優先使用 AI 回傳的英文詞性，沒有的話由中文詞性轉換
    let source = word.partOfSpeechEN.isEmpty ? word.partOfSpeech : word.partOfSpeechEN
    return normalizedEnglishPartOfSpeech(source)
}

/// 將中文或英文詞性統一轉成可儲存的英文值（例如「連接詞」→ Conjunction）
func normalizedEnglishPartOfSpeech(_ value: String) -> String {
    localizedPartOfSpeechText(value, locale: Locale(identifier: "en"))
}

func localizedCategoryText(_ value: String, englishValue: String? = nil, locale: Locale) -> String {
    let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let chinese: String
    switch normalized {
    case "word", "words", "vocabulary", "常用單字", "單字": chinese = "常用單字"
    case "phrase", "phrases", "常用片語", "片語": chinese = "常用片語"
    case "phrasal verb", "phrasal verbs", "片語動詞", "動詞片語": chinese = "片語動詞"
    case "collocation", "collocations", "搭配詞": chinese = "搭配詞"
    case "idiom", "idioms", "慣用語": chinese = "慣用語"
    case "sentence pattern", "sentence", "句型": chinese = "句型"
    case "abbreviation", "acronym", "abbr.", "縮寫", "簡稱": chinese = "縮寫"
    default: chinese = value
    }
    guard locale.identifier.lowercased().hasPrefix("en") else { return chinese }
    if let englishValue, !englishValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return localizedCategoryText(englishValue, locale: locale)
    }
    switch chinese {
    case "常用單字": return "Word"
    case "常用片語": return "Phrase"
    case "片語動詞": return "Phrasal verb"
    case "搭配詞": return "Collocation"
    case "慣用語": return "Idiom"
    case "句型": return "Sentence pattern"
    case "縮寫": return "Abbreviation"
    default: return value
    }
}

struct LocalizedTopicTag: View {
    let topic: String
    var englishName: String? = nil
    @Environment(\.locale) private var locale

    private var displayName: String {
        if locale.identifier.lowercased().hasPrefix("en"),
           let englishName,
           !englishName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return localizedTopicName(englishName, locale: locale)
        }
        return localizedTopicName(topic, locale: locale)
    }

    var body: some View {
        Text(displayName)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// 環形進度
struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.surfaceMuted, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(
                    progress >= 1 ? Palette.mint : Palette.primary,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .animation(.easeOut(duration: 0.6), value: progress)
    }
}

/// 篩選用的小標籤
struct FilterChip: View {
    let title: LocalizedStringKey
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isSelected ? Color.white : Palette.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? Palette.primary : (isHovered ? Palette.surfaceMuted : Palette.surface), in: Capsule())
                .overlay {
                    Capsule().stroke(isSelected ? Color.clear : Palette.hairline, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.02 : 1)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

/// 詞性、等級等小標示（內容是資料，不翻譯）
struct TagLabel: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// 區塊小標題
struct SectionLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(Palette.primary)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.textSecondary)
    }
}

/// 主要按鈕
struct PrimaryButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background((configuration.isPressed ? Palette.primary.opacity(0.82) : (isHovered ? Palette.primary.opacity(0.88) : Palette.primary)), in: RoundedRectangle(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.97 : (isHovered ? 1.01 : 1))
            .opacity(configuration.isPressed ? 0.9 : 1)
            .shadow(
                color: Palette.primary.opacity(configuration.isPressed ? 0.08 : 0.18),
                radius: configuration.isPressed ? 2 : 6,
                y: configuration.isPressed ? 1 : 3
            )
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.16), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// 次要按鈕
struct SecondaryButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Palette.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(isHovered ? Palette.surfaceMuted : Palette.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).stroke(Palette.hairline, lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : (isHovered ? 1.01 : 1))
            .opacity(configuration.isPressed ? 0.78 : 1)
            .shadow(
                color: Color.black.opacity(configuration.isPressed ? 0.03 : 0.06),
                radius: configuration.isPressed ? 1 : 4,
                y: configuration.isPressed ? 1 : 2
            )
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.16), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// 保留自訂按鈕外觀，同時提供滑入與按下回饋。
struct InteractivePlainButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : (isHovered ? 1.01 : 1))
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// 可縮放的收藏圖示；空心代表未收藏，填滿代表已收藏。
struct FavoriteMark: View {
    let isSelected: Bool
    var size: CGFloat = 20

    var body: some View {
        HeartShape()
            .fill(isSelected ? Palette.danger : Color.clear)
            .overlay {
                HeartShape()
                    .stroke(isSelected ? Palette.danger : Palette.textSecondary, lineWidth: 1.7)
            }
            .frame(width: size, height: size)
            .transaction { $0.animation = nil }
            .accessibilityLabel(isSelected ? "已收藏" : "未收藏")
    }
}

/// 可縮放的單字本圖示；空心代表尚未加入，填滿代表已加入。
struct BookmarkMark: View {
    let isSelected: Bool
    var width: CGFloat = 18
    var height: CGFloat = 21

    var body: some View {
        BookmarkShape()
            .fill(isSelected ? Palette.primary : Color.clear)
            .overlay {
                BookmarkShape()
                    .stroke(Palette.primary, lineWidth: 1.7)
            }
            .frame(width: width, height: height)
            .transaction { $0.animation = nil }
            .accessibilityLabel(isSelected ? "已加入單字本" : "尚未加入單字本")
    }
}

private struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        let width = rect.width
        let height = rect.height
        let top = height * 0.22
        var path = Path()
        path.move(to: CGPoint(x: width * 0.5, y: height * 0.9))
        path.addCurve(to: CGPoint(x: width * 0.08, y: top), control1: CGPoint(x: width * 0.28, y: height * 0.76), control2: CGPoint(x: width * 0.08, y: height * 0.56))
        path.addCurve(to: CGPoint(x: width * 0.5, y: height * 0.16), control1: CGPoint(x: width * 0.08, y: -height * 0.02), control2: CGPoint(x: width * 0.4, y: height * 0.02))
        path.addCurve(to: CGPoint(x: width * 0.92, y: top), control1: CGPoint(x: width * 0.6, y: height * 0.02), control2: CGPoint(x: width * 0.92, y: -height * 0.02))
        path.addCurve(to: CGPoint(x: width * 0.5, y: height * 0.9), control1: CGPoint(x: width * 0.92, y: height * 0.56), control2: CGPoint(x: width * 0.72, y: height * 0.76))
        return path
    }
}

private struct BookmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 1, y: rect.minY + 1))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.minY + 1))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 5))
        path.addLine(to: CGPoint(x: rect.minX + 1, y: rect.maxY - 1))
        path.closeSubpath()
        return path
    }
}

/// 發音按鈕
struct SpeakButton: View {
    let text: String
    @State private var tapCount = 0
    @State private var isHovered = false

    var body: some View {
        Button {
            tapCount += 1
            Speaker.shared.speak(text)
        } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.subheadline)
                .foregroundStyle(Palette.primary)
                .symbolEffect(.bounce, value: tapCount)
                .frame(width: 36, height: 36)
                .background(Palette.surfaceMuted, in: Circle())
                .scaleEffect(isHovered ? 1.08 : 1)
                .animation(.easeOut(duration: 0.14), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("播放發音")
    }
}
