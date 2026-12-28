import SwiftUI
import SwiftData
import TipKit

/// 單字詳細頁：像字典的詞條
struct WordDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.locale) private var locale
    @Bindable var word: Word
    @State private var showingLevelGuide = false
    @State private var favoriteState = false
    @State private var wordTips = TipGroup(.ordered) {
        LexiTips.WordOverview()
        LexiTips.WordExamples()
        LexiTips.WordProgress()
        LexiTips.WordNotes()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headwordCard
                if word.senses.count > 1 {
                    sensesCard
                }
                exampleCard
                progressCard
                noteCard

                if word.box == 0 {
                    Button {
                        word.markLearned(in: context)
                    } label: {
                        Label("加入學習", systemImage: "plus.circle")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    Label(
                        word.box >= 5 ? "已達熟悉（測驗答錯會重新安排複習）" : "已在學習清單（完成測驗後自動提升熟悉度）",
                        systemImage: "checkmark.circle"
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(word.status.color)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14).stroke(Palette.hairline, lineWidth: 1)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .appBackground()
        .navigationTitle(word.term)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            favoriteState = word.isFavorite
        }
        .alert("CEFR 難度說明", isPresented: $showingLevelGuide) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("A1–A2：基礎日常用語\nB1–B2：中階、較複雜或常見於學習與工作情境\nC1–C2：進階、抽象、正式或較少見的用語。\n\n難度由 AI 依詞彙常見度、抽象程度、句法複雜度與使用情境估計，僅供參考。")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    favoriteState.toggle()
                    word.isFavorite = favoriteState
                    context.scheduleDeferredSave()
                } label: {
                    FavoriteMark(isSelected: favoriteState)
                }
                .transaction { $0.animation = nil }
            }
        }
    }

    // MARK: 詞條
    private var headwordCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TagLabel(text: "CEFR \(word.level)")
                Button {
                    showingLevelGuide = true
                } label: {
                    Image(systemName: "info.circle")
                        .foregroundStyle(Palette.primary)
                }
                .accessibilityLabel("CEFR 難度說明")
                Spacer()
            }
            if !word.topics.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(word.topics.enumerated()), id: \.offset) { index, topic in
                            LocalizedTopicTag(
                                topic: topic,
                                englishName: word.topicsEnglish.indices.contains(index) ? word.topicsEnglish[index] : nil
                            )
                        }
                    }
                }
            }
            HStack(alignment: .center, spacing: 10) {
                Text(word.term)
                    .font(AppFont.headword(40))
                    .foregroundStyle(Palette.textPrimary)
                SpeakButton(text: word.term)
                Text(localizedWordPartOfSpeech(word, locale: locale))
                    .font(.title3.italic())
                    .foregroundStyle(Palette.textSecondary)
                TagLabel(text: localizedCategoryText(word.category, englishValue: word.categoryEN, locale: locale))
                Spacer(minLength: 0)
            }
            Divider().overlay(Palette.hairline)
            Text(word.localizedMeaning)
                .font(.title3)
                .foregroundStyle(Palette.textPrimary)
            if !word.localizedSupplement.isEmpty,
               word.localizedSupplement != word.localizedMeaning {
                Text(word.localizedSupplement)
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .card()
            .popoverTip(wordTips.currentTip as? LexiTips.WordOverview, arrowEdge: .top)
    }

    // MARK: 多詞性／詞義
    private var sensesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "不同詞性與詞義", symbol: "text.book.closed")
            ForEach(Array(word.senses.enumerated()), id: \.offset) { index, sense in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(localizedPartOfSpeechText(sense.partOfSpeech, locale: locale))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.primary)
                        TagLabel(text: "CEFR \(sense.level)")
                    }
                    Text(sense.meaningZH)
                        .font(.body)
                        .foregroundStyle(Palette.textPrimary)
                    if !sense.definitionEN.isEmpty {
                        Text(sense.definitionEN)
                            .font(.caption)
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
                if index < word.senses.count - 1 {
                    Divider().overlay(Palette.hairline)
                }
            }
        }
        .card()
    }

    // MARK: 例句
    private var exampleCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: "例句", symbol: "text.quote")

            if word.allStoredExamples.isEmpty {
                Text("目前沒有儲存的例句")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            } else {
                ForEach(word.allStoredExamples) { example in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .top) {
                            Text(example.en)
                                .font(.body)
                                .foregroundStyle(Palette.textPrimary)
                            Spacer(minLength: 8)
                            SpeakButton(text: example.en)
                        }
                        Text(example.zh)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            word.removeExample(example)
                        } label: {
                            Label("刪除例句", systemImage: "trash")
                        }
                    }

                    if example.id != word.allStoredExamples.last?.id {
                        Divider().overlay(Palette.hairline)
                    }
                }
            }
        }
        .card()
            .popoverTip(wordTips.currentTip as? LexiTips.WordExamples, arrowEdge: .top)
    }

    // MARK: 熟悉度分析
    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel(title: "熟悉度分析", symbol: "chart.bar")
                Spacer()
                HStack(spacing: 6) {
                    Text("Lv.\(word.box)/5")
                        .font(AppFont.number(13))
                        .foregroundStyle(Palette.textSecondary)
                    Text(word.status.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(word.status == .new ? Palette.textSecondary : word.status.color)
                }
            }

            // 五個熟悉度階段
            HStack(spacing: 6) {
                ForEach(1...5, id: \.self) { step in
                    Capsule()
                        .fill(step <= word.box ? word.status.color : Palette.surfaceMuted)
                        .frame(height: 6)
                }
            }

            HStack(spacing: 8) {
                compactMetric(title: "答對", value: "\(word.correctCount)", color: Palette.mint)
                compactMetric(title: "答錯", value: "\(word.wrongCount)", color: Palette.danger)
                compactMetric(
                    title: "正確率",
                    value: word.accuracyRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—",
                    color: Palette.primary
                )
            }

            if let next = word.nextReview {
                Label {
                    Text("下次複習：\(next, format: .dateTime.month().day())")
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .font(.caption2)
                .foregroundStyle(Palette.textSecondary)
            }

            if word.totalAttempts == 0 {
                Text("熟悉度會在每日測驗後自動累積或扣減")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .card()
            .popoverTip(wordTips.currentTip as? LexiTips.WordProgress, arrowEdge: .top)
    }

    private func compactMetric(title: LocalizedStringKey, value: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Text(title)
            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(color)
        }
        .font(.caption2)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(Palette.surfaceMuted.opacity(0.55), in: Capsule())
    }

    // MARK: 筆記
    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "我的筆記", symbol: "square.and.pencil")
            TextField("寫下自己的記憶方式", text: localizedNoteBinding, axis: .vertical)
                .lineLimit(2...6)
                .foregroundStyle(Palette.textPrimary)
        }
        .card()
            .popoverTip(wordTips.currentTip as? LexiTips.WordNotes, arrowEdge: .top)
    }

    private var localizedNoteBinding: Binding<String> {
        Binding(
            get: {
                locale.identifier.lowercased().hasPrefix("en") ? word.noteEN : word.note
            },
            set: { value in
                if locale.identifier.lowercased().hasPrefix("en") {
                    word.noteEN = value
                } else {
                    word.note = value
                }
                context.scheduleDeferredSave()
            }
        )
    }
}
