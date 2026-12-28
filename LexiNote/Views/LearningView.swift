import SwiftUI
import SwiftData
import TipKit

/// 全螢幕學習卡：先看單字，再翻面查看答案並記錄熟悉度。
struct LearningView: View {
    @Environment(AuthSession.self) private var authSession
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage("dailyGoal") private var dailyGoal = 10
    @AppStorage("profileInterests") private var profileInterestsJSON = "[]"
    @Query(sort: \Word.term) private var storedWords: [Word]

    private var words: [Word] { storedWords.filter(authSession.canAccess) }

    @State private var queue: [Word] = []
    @State private var currentIndex = 0
    @State private var isAnswerVisible = false
    @State private var isCompleted = false

    private var currentWord: Word? {
        guard queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                if isCompleted {
                    completionView
                } else if let word = currentWord {
                    studyCard(word)
                        .id(word.persistentModelID)
                } else {
                    emptyView
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appBackground()
            .navigationTitle("學習")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("離開") { dismiss() }
                }
                if !isCompleted, !queue.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text("\(min(currentIndex + 1, queue.count)) / \(queue.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
            }
        }
        .task {
            if queue.isEmpty {
                loadSession()
            }
        }
    }

    private func loadSession() {
        let newWords = prioritizeByInterest(words.filter { $0.box == 0 && $0.lastStudied == nil })
        let count = min(max(dailyGoal, 1), newWords.count)

        // 學習卡只負責建立新字記憶；到期複習統一交給測驗。
        queue = Array(interleavedByLevel(Array(newWords.prefix(count))).prefix(count))
        currentIndex = 0
        isAnswerVisible = false
        isCompleted = queue.isEmpty
    }

    private func prioritizeByInterest(_ candidates: [Word]) -> [Word] {
        let preferredTopics = preferredInterestTopics
        guard !preferredTopics.isEmpty else { return candidates.shuffled() }
        let preferred = candidates.filter { !preferredTopics.isDisjoint(with: $0.topics) }.shuffled()
        let others = candidates.filter { preferredTopics.isDisjoint(with: $0.topics) }.shuffled()
        return preferred + others
    }

    private var preferredInterestTopics: Set<String> {
        guard let data = profileInterestsJSON.data(using: .utf8),
              let topics = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(topics)
    }

    private func interleavedByLevel(_ input: [Word]) -> [Word] {
        let levels = ["A1", "A2", "B1", "B2", "C1", "C2"]
        var buckets = Dictionary(uniqueKeysWithValues: levels.map { ($0, [Word]()) })
        var other: [Word] = []

        for word in input {
            if buckets[word.primaryCEFRLevel] != nil {
                buckets[word.primaryCEFRLevel, default: []].append(word)
            } else {
                other.append(word)
            }
        }
        for level in levels { buckets[level]?.shuffle() }

        var result: [Word] = []
        while result.count < input.count {
            var added = false
            for level in levels {
                if var bucket = buckets[level], !bucket.isEmpty {
                    result.append(bucket.removeFirst())
                    buckets[level] = bucket
                    added = true
                }
            }
            if !added { break }
        }
        return result + other.shuffled()
    }

    private func studyCard(_ word: Word) -> some View {
        VStack(spacing: 18) {
            ProgressView(
                value: Double(currentIndex + 1),
                total: Double(max(queue.count, 1))
            )
            .tint(Palette.primary)

            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(word.level)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.primary)
                    Spacer()
                    Text(localizedWordPartOfSpeech(word, locale: locale))
                        .font(.subheadline.italic())
                        .foregroundStyle(Palette.textSecondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 10) {
                        Text(word.term)
                            .font(AppFont.headword(42))
                            .foregroundStyle(Palette.textPrimary)
                            .textSelection(.enabled)
                        SpeakButton(text: word.term)
                        Spacer(minLength: 0)
                    }
                    if !isAnswerVisible {
                        Text("先想想這個單字的意思")
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                    } else {
                        Text(word.localizedMeaning)
                            .font(.title2)
                            .foregroundStyle(Palette.textPrimary)
                        if let example = word.allStoredExamples.first {
                            Divider().overlay(Palette.hairline)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(example.en)
                                    .font(.body)
                                    .foregroundStyle(Palette.textPrimary)
                                Text(example.zh)
                                    .font(.subheadline)
                                    .foregroundStyle(Palette.textSecondary)
                            }
                        }
                    }
                }

                if !word.topics.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(word.topics, id: \.self) { topic in
                                LocalizedTopicTag(topic: topic)
                            }
                        }
                    }
                }
            }
            .card()
            .popoverTip(LexiTips.Learning(), arrowEdge: .top)

            Button(isAnswerVisible ? (currentIndex + 1 == queue.count ? "完成" : "下一張") : "顯示答案") {
                if isAnswerVisible {
                    submitViewed()
                } else {
                    // 答案區塊會改變卡片高度；直接更新狀態比對整張卡片做 snappy 版面動畫更順。
                    isAnswerVisible = true
                }
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private var completionView: some View {
        VStack(spacing: 16) {
            CompletionBurstView()

            Text("這回合完成了")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)

            Text("你看過了 \(queue.count) 個單字，已加入學習中。")
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionLabel(title: "本次學習單字", symbol: "checkmark.seal")
                    Spacer()
                    Text("\(queue.count) 個")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.primary)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(queue) { word in
                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Palette.mint)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(word.term)
                                        .font(AppFont.headword(20))
                                        .foregroundStyle(Palette.textPrimary)
                                    Text(word.localizedMeaning)
                                        .font(.caption)
                                        .foregroundStyle(Palette.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Text(word.primaryCEFRLevel)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Palette.primary)
                            }
                            .padding(.vertical, 9)

                            if word.persistentModelID != queue.last?.persistentModelID {
                                Divider().overlay(Palette.hairline)
                            }
                        }
                    }
                }
                .frame(maxHeight: 235)
            }
            .padding(14)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Palette.hairline, lineWidth: 1)
            }

            Button("完成") { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: 560)
    }

    private var emptyView: some View {
        if words.isEmpty {
            ContentUnavailableView(
                "還沒有單字",
                systemImage: "books.vertical",
                description: Text("可以前往「查詢」加入第一個單字。")
            )
        } else {
            ContentUnavailableView(
                "目前單字都學完了",
                systemImage: "checkmark.seal.fill",
                description: Text("太棒了！可以前往「查詢」找更多單字，繼續擴充你的字庫。")
            )
        }
    }

    private func submitViewed() {
        guard let word = currentWord else { return }
        let isLast = currentIndex + 1 >= queue.count

        if isLast {
            isCompleted = true
        } else {
            currentIndex += 1
            isAnswerVisible = false
        }

        Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            word.recordViewed(in: modelContext)
            if isLast {
                try? modelContext.save()
            } else {
                modelContext.scheduleDeferredSave()
            }
        }
    }
}

private struct CompletionBurstView: View {
    @State private var isVisible = false

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { index in
                Capsule()
                    .fill(index.isMultiple(of: 2) ? Palette.primary : Palette.mint)
                    .frame(width: 4, height: 18)
                    .offset(y: isVisible ? -48 : -22)
                    .rotationEffect(.degrees(Double(index) * 30))
                    .opacity(isVisible ? 0.72 : 0)
            }

            Circle()
                .fill(Palette.mint.opacity(0.16))
                .frame(width: 86, height: 86)
                .scaleEffect(isVisible ? 1 : 0.72)

            Circle()
                .fill(Palette.mint)
                .frame(width: 58, height: 58)
                .scaleEffect(isVisible ? 1 : 0.72)

            Image(systemName: "checkmark")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
                .scaleEffect(isVisible ? 1 : 0.5)
        }
        .frame(width: 120, height: 120)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.68)) {
                isVisible = true
            }
        }
    }
}
