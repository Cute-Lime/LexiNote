import SwiftUI
import SwiftData
import FoundationModels
import TipKit

private enum LookupMode: String, CaseIterable, Identifiable {
    case lookup, sentenceAnalysis, translate, check

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .lookup: "單字／片語"
        case .sentenceAnalysis: "句子分析"
        case .translate: "雙向翻譯"
        case .check: "造句批改"
        }
    }

    var actionTitle: LocalizedStringKey {
        switch self {
        case .lookup: "開始查詢"
        case .sentenceAnalysis: "開始分析"
        case .translate: "開始翻譯"
        case .check: "開始批改"
        }
    }
}

private enum TranslationTarget: String, CaseIterable, Identifiable {
    case english = "英文"
    case traditionalChinese = "繁體中文"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .english: "英文"
        case .traditionalChinese: "繁體中文"
        }
    }
}

/// 正式查詢頁：提供單字、句子分析、翻譯與造句批改。
struct LookupView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(AuthSession.self) private var authSession

    @State private var wordCacheByKey: [String: Word] = [:]
    @State private var saveTask: Task<Void, Never>?
    @State private var lookupTips = TipGroup(.ordered) {
        LexiTips.LookupWord()
        LexiTips.LookupSentence()
        LexiTips.LookupTranslate()
        LexiTips.LookupCheck()
    }

    @State private var mode: LookupMode = .lookup
    @AppStorage("aiBackend") private var backendRawValue = AIBackend.local.rawValue
    @State private var availability: AIAvailability = LocalAIService.checkAvailability()

    private var backend: AIBackend {
        AIBackend(rawValue: backendRawValue) ?? .local
    }
    @State private var groqAPIKey = GroqAIService.loadAPIKey() ?? ""
    @State private var keySaveMessage: String?

    @State private var lookupInput = "resilient"
    @State private var analysisInput = "I was reluctant to take the offer because it didn't seem worthwhile."
    @State private var translateInput = "這件事我們明天開會再討論"
    @State private var translationTarget: TranslationTarget = .english
    @State private var sentenceInput = "I am reluctant to wake up early in Monday."

    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var lookupResult: WordLookupResult?
    @State private var analysisResult: SentenceAnalysisResult?
    @State private var translateResult: TranslationResult?
    @State private var checkResult: SentenceCheckResult?
    @State private var savedOverrides: [String: Bool] = [:]
    @State private var favoriteOverrides: [String: Bool] = [:]
    @State private var isSavingAllHighlights = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    modePicker
                    inputCard

                    if let errorMessage {
                        errorCard(errorMessage)
                    }

                    resultSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .appBackground()
            .navigationTitle("查詢")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                availability = LocalAIService.checkAvailability()
                refreshWordCache()
            }
            .onChange(of: authSession.user?.uid) { _, _ in
                refreshWordCache()
            }
        }
    }

    // MARK: - AI 服務選擇
    private var backendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "AI 服務", symbol: "arrow.triangle.2.circlepath")

            Picker("AI 服務", selection: $backendRawValue) {
                ForEach(AIBackend.allCases) { item in
                    Text(item.title).tag(item.rawValue)
                }
            }
            .pickerStyle(.segmented)

            if backend == .groq {
                SecureField("貼上 Groq API Key（gsk_...）", text: $groqAPIKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 10) {
                    Button("儲存 Key") {
                        do {
                            try GroqAIService.saveAPIKey(groqAPIKey)
                            keySaveMessage = "已安全儲存到本機 Keychain"
                        } catch {
                            keySaveMessage = error.localizedDescription
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(groqAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("清除") {
                        GroqAIService.removeAPIKey()
                        groqAPIKey = ""
                        keySaveMessage = "已清除 API Key"
                    }
                    .buttonStyle(.bordered)
                }

                if let keySaveMessage {
                    Text(keySaveMessage)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }

                Text("Groq Cloud 需要網路連線；API Key 僅儲存在本機 Keychain。")
                    .font(.caption2)
                    .foregroundStyle(Palette.amber)
            }
        }
        .card()
    }

    // MARK: - 模型與環境狀態
    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(
                    title: backend == .local ? "本機模型狀態" : "Groq Cloud 狀態",
                    symbol: backend == .local ? "cpu" : "cloud"
                )
                Spacer()
                Text(backend == .local ? availability.badgeText : (GroqAIService.hasAPIKey ? "API Key 已設定" : "尚未設定 API Key"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(availability.isReady ? Palette.mint : Palette.amber)
            }
            Text(backend == .local
                 ? availability.description
                 : "模型：\(GroqAIService.model)・使用雲端 API，需要網路連線。")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TagLabel(text: "Locale: \(Locale.current.identifier)")
                    TagLabel(text: AppLanguage.isChinese ? "介面：繁體中文" : "UI: English")
                }
            }
        }
        .card()
    }

    // MARK: - 模式切換
    private var modePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LookupMode.allCases) { item in
                    FilterChip(title: item.title, isSelected: mode == item) {
                        withAnimation(.snappy) {
                            mode = item
                            errorMessage = nil
                        }
                    }
                    .popoverTip(lookupTip(for: item), arrowEdge: .top)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func lookupTip(for mode: LookupMode) -> (any Tip)? {
        switch mode {
        case .lookup:
            lookupTips.currentTip as? LexiTips.LookupWord
        case .sentenceAnalysis:
            lookupTips.currentTip as? LexiTips.LookupSentence
        case .translate:
            lookupTips.currentTip as? LexiTips.LookupTranslate
        case .check:
            lookupTips.currentTip as? LexiTips.LookupCheck
        }
    }

    // MARK: - 輸入區與快速範本
    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch mode {
            case .lookup:
                SectionLabel(title: "輸入單字或片語", symbol: "magnifyingglass")
                TextField("例如：resilient / take for granted", text: $lookupInput, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(12)
                    .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 12))

                presetButtons {
                    presetButton("resilient") { lookupInput = "resilient" }
                    presetButton("take for granted") { lookupInput = "take for granted" }
                    presetButton("break the ice") { lookupInput = "break the ice" }
                    presetButton("sustainable") { lookupInput = "sustainable" }
                    presetButton("on the same page") { lookupInput = "on the same page" }
                }

            case .sentenceAnalysis:
                SectionLabel(title: "輸入英文句子", symbol: "text.alignleft")
                TextField("例如：I was reluctant to take the offer.", text: $analysisInput, axis: .vertical)
                    .lineLimit(2...5)
                    .padding(12)
                    .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 12))

                presetButtons {
                    presetButton("句子範例") {
                        analysisInput = "I was reluctant to take the offer because it didn't seem worthwhile."
                    }
                    presetButton("長文範例") {
                        analysisInput = """
                        When our team moved to a hybrid work model, we initially assumed that productivity would improve automatically because everyone could choose the environment in which they worked best. However, after several weeks, we realized that flexibility alone was not enough. Some colleagues felt isolated, important decisions were discussed in too many different channels, and new employees struggled to understand how work actually got done. We eventually agreed on a few simple principles: meetings would have a clear purpose, important decisions would be documented, and every team member would have regular opportunities to ask questions and share feedback. These changes did not eliminate every challenge, but they helped us build a healthier routine and made collaboration much more predictable.
                        """
                    }
                    presetButton("旅遊情境") {
                        analysisInput = "Although the flight was delayed, we managed to arrive at the hotel before midnight."
                    }
                }

            case .translate:
                SectionLabel(title: "輸入中文或英文句子", symbol: "character.book.closed")
                TextField("輸入要翻譯的內容", text: $translateInput, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 12))

                Picker("翻譯成", selection: $translationTarget) {
                    ForEach(TranslationTarget.allCases) { target in
                        Text(target.title).tag(target)
                    }
                }
                .pickerStyle(.segmented)

                presetButtons {
                    presetButton("中→英") {
                        translateInput = "這件事我們明天開會再討論"
                        translationTarget = .english
                    }
                    presetButton("英→中") {
                        translateInput = "I really appreciate you squeezing me into your schedule."
                        translationTarget = .traditionalChinese
                    }
                    presetButton("中→英：工作") {
                        translateInput = "如果我們提早準備，就能降低臨時出錯的風險。"
                        translationTarget = .english
                    }
                    presetButton("英→中：旅行") {
                        translateInput = "Could you recommend a quiet restaurant within walking distance?"
                        translationTarget = .traditionalChinese
                    }
                }

            case .check:
                SectionLabel(title: "輸入英文句子", symbol: "pencil.and.outline")
                TextField("寫一句英文造句讓 AI 檢查", text: $sentenceInput, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 12))

                presetButtons {
                    presetButton("有錯例句") {
                        sentenceInput = "I am reluctant to wake up early in Monday."
                    }
                    presetButton("自然例句") {
                        sentenceInput = "It takes me forty minutes to commute to work by train."
                    }
                    presetButton("時態練習") {
                        sentenceInput = "I have finished the report yesterday and sent it to my manager."
                    }
                    presetButton("正式寫法") {
                        sentenceInput = "I would appreciate it if you could review the proposal before Friday."
                    }
                }
            }

            Button {
                Task { await runQuery() }
            } label: {
                if isLoading {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text(backend == .local ? "本機推論中…" : "Groq 回應中…")
                    }
                } else {
                    Text(runButtonTitle)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isActionDisabled)
            .opacity(isActionDisabled ? 0.55 : 1)
        }
        .card()
    }

    private var runButtonTitle: LocalizedStringKey {
        mode.actionTitle
    }

    private var isActionDisabled: Bool {
        isLoading
            || currentInputIsEmpty
            || (backend == .local && !availability.isReady)
            || (backend == .groq && !GroqAIService.hasAPIKey)
    }

    private var currentInputIsEmpty: Bool {
        switch mode {
        case .lookup: lookupInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .sentenceAnalysis: analysisInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .translate: translateInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .check:
            sentenceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    @ViewBuilder
    private func presetButtons<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8, content: content)
                .padding(.horizontal, 1)
        }
    }

    private func presetButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            Text(LocalizedStringKey(title))
        }
            .font(.caption.weight(.medium))
            .foregroundStyle(Palette.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Palette.surfaceMuted, in: Capsule())
    }

    // MARK: - 錯誤卡片
    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(title: "執行錯誤", symbol: "exclamationmark.triangle")
            Text(message)
                .font(.caption)
                .foregroundStyle(Palette.danger)
        }
        .card()
    }

    // MARK: - 結果呈現（字典詞條風格）
    @ViewBuilder
    private var resultSection: some View {
        switch mode {
        case .lookup:
            if let result = lookupResult {
                if result.isValidInput {
                    lookupResultCards(result)
                } else {
                    invalidInputCard(message: "這段內容看起來不是有意義的英文單字或片語。請確認拼字後再查詢。")
                }
            }
        case .sentenceAnalysis:
            if let result = analysisResult {
                if result.isValidInput {
                    sentenceAnalysisCards(result)
                } else {
                    invalidInputCard(message: "這段內容看起來不是可分析的英文句子。請輸入完整句子或文章後再試一次。")
                }
            }
        case .translate:
            if let result = translateResult {
                translationResultCards(result)
            }
        case .check:
            if let result = checkResult {
                sentenceCheckCards(result)
            }
        }
    }

    private func invalidInputCard(message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "無法建立學習內容", symbol: "questionmark.circle")
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Palette.textPrimary)
            Text("AI 不會替沒有意義的內容捏造單字解釋。")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
        .card()
    }

    private func displayPartOfSpeech(_ value: String) -> String {
        return localizedPartOfSpeechText(value, locale: Locale(identifier: "zh-Hant"))
    }

    private func displayPartOfSpeechForUI(_ value: String, englishValue: String? = nil) -> String {
        if locale.identifier.lowercased().hasPrefix("en"),
           let englishValue,
           !englishValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return normalizedEnglishPartOfSpeech(englishValue)
        }
    return locale.identifier.lowercased().hasPrefix("en")
        ? normalizedEnglishPartOfSpeech(value)
        : localizedPartOfSpeechText(displayPartOfSpeech(value), locale: locale)
    }

    private func normalizedLevel(_ value: String) -> String {
        let level = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return ["A1", "A2", "B1", "B2", "C1", "C2"].contains(level) ? level : "B1"
    }

    private func displayCategory(_ value: String) -> String {
        normalizedExpressionCategory(value)
    }

    private func shouldShowCategory(for result: WordLookupResult) -> Bool {
        let partOfSpeech = result.partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let category = localizedCategoryText(result.category, englishValue: result.categoryEnglish, locale: locale)
        let partOfSpeechText = displayPartOfSpeechForUI(result.partOfSpeech, englishValue: result.partOfSpeechEnglish)
        let isGenericWordLabel = ["word", "words", "vocabulary", "常用單字", "單字"].contains(partOfSpeech)
        return !isGenericWordLabel && category.caseInsensitiveCompare(partOfSpeechText) != .orderedSame
    }

    private func lookupResultCards(_ result: WordLookupResult) -> some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            TagLabel(text: displayPartOfSpeechForUI(result.partOfSpeech, englishValue: result.partOfSpeechEnglish))
                            if shouldShowCategory(for: result) {
                                TagLabel(text: localizedCategoryText(result.category, englishValue: result.categoryEnglish, locale: locale))
                            }
                            TagLabel(text: "CEFR \(normalizedLevel(result.level))")
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            TagLabel(text: displayPartOfSpeechForUI(result.partOfSpeech, englishValue: result.partOfSpeechEnglish))
                            if shouldShowCategory(for: result) {
                                TagLabel(text: localizedCategoryText(result.category, englishValue: result.categoryEnglish, locale: locale))
                            }
                            TagLabel(text: "CEFR \(normalizedLevel(result.level))")
                        }
                    }
                    Spacer(minLength: 8)
                    wordbookActions(term: result.headword) { favorite in
                        saveLookupResult(result, favorite: favorite)
                    }
                }
                HStack(alignment: .center, spacing: 10) {
                    Text(result.headword)
                        .font(AppFont.headword(34))
                        .foregroundStyle(Palette.textPrimary)
                    SpeakButton(text: result.headword)
                    Spacer(minLength: 0)
                }
                if !result.topics.isEmpty {
                    topicTags(result.topics, englishTopics: result.topicsEnglish)
                }
                Divider().overlay(Palette.hairline)
                Text(result.meaning)
                    .font(.title3)
                    .foregroundStyle(Palette.textPrimary)
                Text("補充解釋")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                if locale.identifier.lowercased().hasPrefix("en") {
                    if !result.definitionENText.isEmpty {
                        Text(result.definitionENText)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                    }
                } else {
                    Text(result.definitionEN)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(title: "常見搭配", symbol: "link")
                FlowWrapTags(tags: result.collocations)
            }
            .card()

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "例句", symbol: "text.quote")
                ForEach(Array(result.examples.enumerated()), id: \.offset) { index, ex in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ex.en)
                                .font(.body)
                                .foregroundStyle(Palette.textPrimary)
                            Text(ex.zh)
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        Spacer(minLength: 0)
                        SpeakButton(text: ex.en)
                    }
                    if index < result.examples.count - 1 {
                        Divider().overlay(Palette.hairline)
                    }
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(title: "易錯／使用提醒", symbol: "info.circle")
                if locale.identifier.lowercased().hasPrefix("en") {
                    if !result.usageTipEN.isEmpty {
                        Text(result.usageTipEN)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textPrimary)
                    }
                } else {
                    Text(result.usageTip)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textPrimary)
                }
            }
            .card()

            footerCaption
        }
    }

    private func sentenceAnalysisCards(_ result: SentenceAnalysisResult) -> some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(title: "句子意思", symbol: "text.quote")
                if result.hasGrammarIssues {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Palette.amber)
                            Text("原句有需要修正的地方")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.amber)
                        }
                        Text(result.correctedSentence)
                            .font(.body)
                            .foregroundStyle(Palette.textPrimary)
                        Text("以下分析以修正後的句子為基礎。")
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    Divider().overlay(Palette.hairline)
                }
                Text(result.originalSentence)
                    .font(.body)
                    .foregroundStyle(Palette.textPrimary)
                Divider().overlay(Palette.hairline)
                Text(result.translationZH)
                    .font(.title3)
                    .foregroundStyle(Palette.textPrimary)
                if locale.identifier.lowercased().hasPrefix("en") {
                    if !result.summaryEN.isEmpty {
                        Text(result.summaryEN)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                    }
                } else {
                    Text(result.summaryZH)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionLabel(title: "學習重點", symbol: "lightbulb")
                    Spacer()
                    Button {
                        saveAllHighlights(result)
                    } label: {
                        Text(LocalizedStringKey(isSavingAllHighlights ? "加入中…" : "全部加入"))
                    }
                    .disabled(isSavingAllHighlights)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.primary)
                    
                }

                ForEach(result.highlights) { highlight in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .center, spacing: 8) {
                                    Text(highlight.term)
                                        .font(AppFont.headword(24))
                                        .foregroundStyle(Palette.textPrimary)
                                    SpeakButton(text: highlight.term)
                                }
                                HStack(spacing: 6) {
                                    TagLabel(text: displayPartOfSpeechForUI(highlight.partOfSpeech))
                                    TagLabel(text: "CEFR \(normalizedLevel(highlight.level))")
                                }
                            }
                            Spacer(minLength: 8)
                            wordbookActions(term: highlight.term) { favorite in
                                saveHighlight(
                                    highlight,
                                    sourceSentence: result.originalSentence,
                                    favorite: favorite
                                )
                            }
                        }

                        if !highlight.topics.isEmpty {
                            topicTags(highlight.topics, englishTopics: highlight.topicsEnglish)
                        }

                        Text(highlight.meaning)
                            .font(.body)
                            .foregroundStyle(Palette.textPrimary)

                        if locale.identifier.lowercased().hasPrefix("en") {
                            if !highlight.noteEN.isEmpty {
                                Text(highlight.noteEN)
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.textSecondary)
                            }
                        } else {
                            Text(highlight.note)
                                .font(.subheadline)
                                .foregroundStyle(Palette.textSecondary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(highlight.exampleEN)
                                .font(.subheadline)
                                .foregroundStyle(Palette.textPrimary)
                            Text(highlight.exampleZH)
                                .font(.caption)
                                .foregroundStyle(Palette.textSecondary)
                        }
                    }

                    if highlight.id != result.highlights.last?.id {
                        Divider().overlay(Palette.hairline)
                    }
                }
            }
            .card()

            footerCaption
        }
    }

    private func translationResultCards(_ result: TranslationResult) -> some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionLabel(title: "翻譯結果", symbol: "character.book.closed")
                    Spacer()
                    SpeakButton(text: result.translation)
                }
                Text(result.translation)
                    .font(.body)
                    .foregroundStyle(Palette.textPrimary)
                    .textSelection(.enabled)
            }
            .card()

            footerCaption
        }
    }

    private func sentenceCheckCards(_ result: SentenceCheckResult) -> some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionLabel(title: "文法檢查", symbol: result.isNatural ? "checkmark.circle" : "pencil")
                    Spacer()
                    Text(result.isNatural ? "自然正確" : "建議調整")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(result.isNatural ? Palette.mint : Palette.amber)
                }

                if !result.isNatural {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("修正結果")
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                        HStack {
                            Text(result.corrected)
                                .font(.body)
                                .foregroundStyle(Palette.textPrimary)
                            Spacer()
                            SpeakButton(text: result.corrected)
                        }
                    }

                    Divider().overlay(Palette.hairline)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(result.isNatural ? "自然說法" : "更自然的說法")
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                    HStack {
                        Text(result.naturalSuggestion)
                            .font(.body)
                            .foregroundStyle(Palette.textPrimary)
                        Spacer()
                        SpeakButton(text: result.naturalSuggestion)
                    }
                }

                Divider().overlay(Palette.hairline)

                VStack(alignment: .leading, spacing: 6) {
                    SectionLabel(
                        title: result.isNatural ? "檢查說明" : "修改說明",
                        symbol: "info.circle"
                    )
                    Text(locale.identifier.lowercased().hasPrefix("en") ? result.feedbackEN : result.feedback)
                        .font(.body)
                        .foregroundStyle(Palette.textPrimary)
                }

                if !result.analysisPoints.isEmpty {
                    Divider().overlay(Palette.hairline)
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel(title: "句型分析與延伸提醒", symbol: "list.bullet")
                        ForEach(Array(result.analysisPoints.enumerated()), id: \.offset) { index, point in
                            let displayPoint = locale.identifier.lowercased().hasPrefix("en")
                                ? (result.analysisPointsEN.indices.contains(index) ? result.analysisPointsEN[index] : point)
                                : point
                            Text("• \(displayPoint)")
                                .font(.subheadline)
                                .foregroundStyle(Palette.textPrimary)
                        }
                    }
                }
            }
            .card()

            footerCaption
        }
    }

    private func topicTags(_ topics: [String], englishTopics: [String] = []) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(topics.enumerated()), id: \.offset) { index, topic in
                    LocalizedTopicTag(
                        topic: topic,
                        englishName: englishTopics.indices.contains(index) ? englishTopics[index] : nil
                    )
                }
            }
        }
    }

    private func wordbookActions(
        term: String,
        saveAction: @escaping (Bool) -> Void
    ) -> some View {
        let key = normalizedTerm(term)
        let existing = wordCacheByKey[key]
        let saved = savedOverrides[key] ?? (existing != nil)
        let favorite = favoriteOverrides[key] ?? (existing?.isFavorite ?? false)
        let isPackWord = existing?.sourceRaw == "pack"

        return HStack(spacing: 6) {
            Button {
                if let existing, existing.sourceRaw != "pack" {
                    savedOverrides[key] = false
                    favoriteOverrides[key] = false
                    wordCacheByKey.removeValue(forKey: key)
                    performDeferredModelWrite {
                        modelContext.delete(existing)
                        scheduleModelSave()
                    }
                } else if !saved {
                    savedOverrides[key] = true
                    performDeferredModelWrite {
                        saveAction(false)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    BookmarkMark(isSelected: saved, width: 13, height: 15)
                    Text(isPackWord ? "內建字卡" : (saved ? "取消加入" : "加入單字本"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    saved ? Palette.primary.opacity(0.12) : Palette.surfaceMuted,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .stroke(
                            saved ? Palette.primary.opacity(0.32) : Palette.hairline,
                            lineWidth: 1
                        )
                }
            }
            .disabled(isPackWord)
            .foregroundStyle(Palette.primary)
            .buttonStyle(InteractivePlainButtonStyle())
            .transaction { $0.animation = nil }

            Button {
                if let existing {
                    let nextValue = !favorite
                    favoriteOverrides[key] = nextValue
                    performDeferredModelWrite {
                        existing.isFavorite = nextValue
                        scheduleModelSave()
                    }
                } else {
                    savedOverrides[key] = true
                    favoriteOverrides[key] = true
                    performDeferredModelWrite {
                        saveAction(true)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    FavoriteMark(isSelected: favorite, size: 15)
                    Text(favorite ? "取消收藏" : "收藏")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    favorite ? Palette.danger.opacity(0.12) : Palette.surfaceMuted,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .stroke(
                            favorite ? Palette.danger.opacity(0.32) : Palette.hairline,
                            lineWidth: 1
                        )
                }
            }
            .foregroundStyle(favorite ? Palette.danger : Palette.primary)
            .buttonStyle(InteractivePlainButtonStyle())
            .transaction { $0.animation = nil }
        }
        .font(.caption.weight(.semibold))
    }

    private func isSaved(_ term: String) -> Bool {
        wordCacheByKey[normalizedTerm(term)] != nil
    }

    private func refreshWordCache() {
        let words = ((try? modelContext.fetch(FetchDescriptor<Word>())) ?? [])
            .filter(authSession.canAccess)
        var next: [String: Word] = [:]
        next.reserveCapacity(words.count)
        for word in words {
            let key = normalizedTerm(word.term)
            if next[key] == nil {
                next[key] = word
            }
        }
        wordCacheByKey = next
        if saveTask == nil {
            savedOverrides.removeAll()
            favoriteOverrides.removeAll()
        }
    }

    private func scheduleModelSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            modelContext.scheduleDeferredSave()
            saveTask = nil
        }
    }

    /// Defers SwiftData mutations until after the current interaction has rendered.
    /// ModelContext is main-actor-bound, so the write remains on MainActor safely.
    private func performDeferredModelWrite(_ write: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            write()
        }
    }

    private func normalizedTerm(_ term: String) -> String {
        term
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private func saveLookupResult(_ result: WordLookupResult, favorite: Bool = false) {
        insertOrUpdateWord(
            term: result.headword,
            partOfSpeech: displayPartOfSpeech(result.partOfSpeech),
            partOfSpeechEnglish: normalizedEnglishPartOfSpeech(
                result.partOfSpeechEnglish.isEmpty ? result.partOfSpeech : result.partOfSpeechEnglish
            ),
            category: displayCategory(result.category),
            categoryEnglish: localizedCategoryText(
                result.category,
                englishValue: result.categoryEnglish,
                locale: Locale(identifier: "en")
            ),
            topics: result.topics,
            level: normalizedLevel(result.level),
            meaningZH: result.meaning,
            definitionEN: result.definitionEN,
            definitionENText: result.definitionENText,
            exampleEN: result.examples.first?.en ?? "",
            exampleZH: result.examples.first?.zh ?? "",
            note: result.usageTip,
            noteEN: result.usageTipEN,
            source: "lookup",
            sourceSentence: "",
            topicsEnglish: result.topicsEnglish,
            examplesJSON: encodeExamples(result.examples),
            favorite: favorite
        )
    }

    private func saveHighlight(
        _ highlight: SentenceHighlightResult,
        sourceSentence: String,
        favorite: Bool = false,
        saveImmediately: Bool = true
    ) {
        insertOrUpdateWord(
            term: highlight.term,
            partOfSpeech: displayPartOfSpeech(highlight.partOfSpeech),
            partOfSpeechEnglish: "",
            category: displayCategory(highlight.category),
            categoryEnglish: "",
            topics: highlight.topics,
            level: normalizedLevel(highlight.level),
            meaningZH: highlight.meaning,
            definitionEN: highlight.meaning,
            definitionENText: highlight.meaningEN,
            exampleEN: highlight.exampleEN,
            exampleZH: highlight.exampleZH,
            note: highlight.note,
            noteEN: highlight.noteEN,
            source: "sentenceAnalysis",
            sourceSentence: sourceSentence,
            topicsEnglish: highlight.topicsEnglish,
            favorite: favorite,
            saveImmediately: saveImmediately
        )
    }

    private func saveAllHighlights(_ result: SentenceAnalysisResult) {
        isSavingAllHighlights = true
        for highlight in result.highlights {
            savedOverrides[normalizedTerm(highlight.term)] = true
        }

        Task { @MainActor in
            await Task.yield()
            for highlight in result.highlights {
                guard !Task.isCancelled else { break }
                saveHighlight(
                    highlight,
                    sourceSentence: result.originalSentence,
                    saveImmediately: false
                )
                await Task.yield()
            }
            scheduleModelSave()
            isSavingAllHighlights = false
        }
    }

    private func encodeExamples(_ examples: [AIExample]) -> String {
        let stored = examples.map { StoredWordExample(en: $0.en, zh: $0.zh) }
        guard let data = try? JSONEncoder().encode(stored) else {
            return ""
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func decodeExamples(_ value: String) -> [StoredWordExample] {
        guard let data = value.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([StoredWordExample].self, from: data)) ?? []
    }

    private func encodeTopicNames(_ topics: [String]) -> String {
        guard let data = try? JSONEncoder().encode(topics),
              let value = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return value
    }

    private func insertOrUpdateWord(
        term: String,
        partOfSpeech: String,
        partOfSpeechEnglish: String = "",
        category: String,
        categoryEnglish: String = "",
        topics: [String],
        level: String,
        meaningZH: String,
        definitionEN: String,
        definitionENText: String = "",
        exampleEN: String,
        exampleZH: String,
        note: String,
        noteEN: String = "",
        source: String,
        sourceSentence: String,
        topicsEnglish: [String] = [],
        examplesJSON: String = "",
        favorite: Bool = false,
        saveImmediately: Bool = true
    ) {
        let normalized = normalizedTerm(term)

        if let existing = wordCacheByKey[normalized] {
            let newExamples = decodeExamples(examplesJSON)
            let previousTopics = existing.topics
            let previousEnglishTopics = existing.topicsEnglish
            let previousEnglishByTopic = Dictionary(
                uniqueKeysWithValues: zip(previousTopics, previousEnglishTopics)
            )
            existing.partOfSpeechEN = partOfSpeechEnglish.isEmpty ? existing.partOfSpeechEN : partOfSpeechEnglish
            existing.categoryEN = categoryEnglish.isEmpty ? existing.categoryEN : categoryEnglish
            existing.definitionENText = definitionENText.isEmpty ? existing.definitionENText : definitionENText
            existing.noteEN = noteEN.isEmpty ? existing.noteEN : noteEN
            existing.mergeSense(
                partOfSpeech: partOfSpeech,
                category: category,
                level: level,
                meaningZH: meaningZH,
                definitionEN: definitionEN,
                note: note,
                examples: newExamples.isEmpty && !exampleEN.isEmpty ? [StoredWordExample(en: exampleEN, zh: exampleZH)] : newExamples
            )
            let normalizedTopics = TopicTaxonomy.normalizeAI(existing.topics + topics)
            existing.topics = normalizedTopics
            var incomingEnglishByTopic: [String: String] = [:]
            for (index, topic) in topics.enumerated() {
                let englishName = topicsEnglish.indices.contains(index) ? topicsEnglish[index] : ""
                for normalizedTopic in TopicTaxonomy.normalizeAI([topic]) where !englishName.isEmpty {
                    incomingEnglishByTopic[normalizedTopic] = englishName
                }
            }
            let englishTopics = normalizedTopics.map { topic in
                incomingEnglishByTopic[topic]
                    ?? previousEnglishByTopic[topic]
                    ?? TopicTaxonomy.englishTopic(for: topic)
            }
            existing.topicsENJSON = encodeTopicNames(englishTopics)
            if !sourceSentence.isEmpty { existing.sourceSentence = sourceSentence }
            existing.isFavorite = existing.isFavorite || favorite
        } else {
            let word = Word(
                term: term,
                partOfSpeech: partOfSpeech,
                meaningZH: meaningZH,
                definitionEN: definitionEN,
                exampleEN: exampleEN,
                exampleZH: exampleZH,
                level: level,
                source: source
            )
            word.ownerID = UserDefaults.standard.string(forKey: "activeUserID") ?? "local"
            word.partOfSpeechEN = partOfSpeechEnglish
            word.category = category
            word.categoryEN = categoryEnglish
            word.definitionENText = definitionENText
            let normalizedTopics = TopicTaxonomy.normalizeAI(topics)
            word.topics = normalizedTopics
            var incomingEnglishByTopic: [String: String] = [:]
            for (index, topic) in topics.enumerated() {
                let englishName = topicsEnglish.indices.contains(index) ? topicsEnglish[index] : ""
                for normalizedTopic in TopicTaxonomy.normalizeAI([topic]) where !englishName.isEmpty {
                    incomingEnglishByTopic[normalizedTopic] = englishName
                }
            }
            let englishTopics = normalizedTopics.map { topic in
                incomingEnglishByTopic[topic] ?? TopicTaxonomy.englishTopic(for: topic)
            }
            word.topicsENJSON = encodeTopicNames(englishTopics)
            word.note = note
            word.noteEN = noteEN
            word.sourceSentence = sourceSentence
            word.examplesJSON = examplesJSON
            word.isFavorite = favorite
            word.mergeSense(
                partOfSpeech: partOfSpeech,
                category: category,
                level: level,
                meaningZH: meaningZH,
                definitionEN: definitionEN,
                note: note,
                examples: decodeExamples(examplesJSON)
            )
            modelContext.insert(word)
            wordCacheByKey[normalized] = word
        }

        if saveImmediately {
            scheduleModelSave()
        }
    }

    private var footerCaption: some View {
        Text("\(backend == .local ? "本機 AI" : "Groq Cloud") 整理・僅供參考")
            .font(.caption2)
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 執行查詢
    private func runQuery() async {
        if backend == .local {
            availability = LocalAIService.checkAvailability()
            guard availability.isReady else { return }
        } else {
            guard GroqAIService.hasAPIKey else {
                errorMessage = GroqAIError.missingAPIKey.localizedDescription
                return
            }
        }

        isLoading = true
        errorMessage = nil
        do {
            switch (backend, mode) {
            case (.local, .lookup):
                lookupResult = try await LocalAIService.lookup(lookupInput)
            case (.local, .sentenceAnalysis):
                analysisResult = try await LocalAIService.analyzeSentence(analysisInput)
            case (.local, .translate):
                translateResult = try await LocalAIService.translate(translateInput, targetLanguage: translationTarget.rawValue)
            case (.local, .check):
                checkResult = try await LocalAIService.checkSentence(sentenceInput)
            case (.groq, .lookup):
                lookupResult = try await GroqAIService.lookup(lookupInput)
            case (.groq, .sentenceAnalysis):
                analysisResult = try await GroqAIService.analyzeSentence(analysisInput)
            case (.groq, .translate):
                translateResult = try await GroqAIService.translate(translateInput, targetLanguage: translationTarget.rawValue)
            case (.groq, .check):
                checkResult = try await GroqAIService.checkSentence(sentenceInput)
            }

            refreshWordCache()
            autoAppendGeneratedExamples()

        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    private func autoAppendGeneratedExamples() {
        switch mode {
        case .lookup:
            guard let result = lookupResult, result.isValidInput,
                  let word = wordCacheByKey[normalizedTerm(result.headword)] else { return }
            word.appendExamples(result.examples.map { StoredWordExample(en: $0.en, zh: $0.zh) })
        case .sentenceAnalysis:
            guard let result = analysisResult, result.isValidInput else { return }
            for highlight in result.highlights {
                guard let word = wordCacheByKey[normalizedTerm(highlight.term)] else { continue }
                word.appendExamples([StoredWordExample(en: highlight.exampleEN, zh: highlight.exampleZH)])
            }
        case .translate, .check:
            return
        }
        scheduleModelSave()
    }
}

/// 簡單換行排列標籤
private struct FlowWrapTags: View {
    let tags: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tags, id: \.self) { tag in
                    TagLabel(text: tag)
                }
            }
        }
    }
}
