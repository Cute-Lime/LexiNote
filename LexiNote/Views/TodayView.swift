import SwiftUI
import SwiftData
import TipKit

/// 今日：連續天數、今日進度、本週、今日一字
struct TodayView: View {
    @Environment(AuthSession.self) private var authSession
    @Environment(\.locale) private var locale
    @AppStorage("dailyGoal") private var dailyGoal = 10
    @Query(sort: \Word.term) private var storedWords: [Word]
    @Query(sort: \StudyLog.date, order: .reverse) private var storedLogs: [StudyLog]

    private var words: [Word] { storedWords.filter(authSession.canAccess) }
    private var logs: [StudyLog] { storedLogs.filter(authSession.canAccess) }

    var onStartLearning: () -> Void = {}
    var onStartQuiz: () -> Void = {}

    private var wordOfTheDay: Word? {
        guard !words.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return words[day % words.count]
    }

    var body: some View {
        let stats = StudyStats(logs: logs)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header(stats)
                    progressCard(stats)
                    weekCard(stats)
                    if let word = wordOfTheDay {
                        WordOfDayCard(word: word)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .appBackground()
            .navigationTitle("今日")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
        }
    }

    // MARK: 日期與連續天數
    private func header(_ stats: StudyStats) -> some View {
        HStack {
            Text(Date(), format: .dateTime.weekday(.wide).month().day())
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(Palette.amber)
                Text("連續 \(stats.streak) 天")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.textPrimary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Palette.surface, in: Capsule())
            .overlay { Capsule().stroke(Palette.hairline, lineWidth: 1) }
        }
    }

    // MARK: 今日進度
    private func progressCard(_ stats: StudyStats) -> some View {
        let progress = Double(stats.todayCount) / Double(max(dailyGoal, 1))

        return HStack(spacing: 20) {
            ZStack {
                ProgressRing(progress: progress, lineWidth: 10)
                VStack(spacing: 0) {
                    Text("\(stats.todayCount)")
                        .font(AppFont.number(28))
                        .foregroundStyle(Palette.textPrimary)
                    Text("/ \(dailyGoal)")
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("今日目標")
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                    Text("學習 \(dailyGoal) 個單字")
                        .font(.headline)
                        .foregroundStyle(Palette.textPrimary)
                }
                HStack(spacing: 8) {
                    Button(action: onStartLearning) {
                        Label("學習", systemImage: "rectangle.on.rectangle")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button(action: onStartQuiz) {
                        Label("測驗", systemImage: "square.and.pencil")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
        .card()
        .popoverTip(LexiTips.Today(), arrowEdge: .top)
    }

    // MARK: 本週
    private func weekCard(_ stats: StudyStats) -> some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = (0..<7).reversed().compactMap {
            calendar.date(byAdding: .day, value: -$0, to: today)
        }

        return VStack(alignment: .leading, spacing: 14) {
            SectionLabel(title: "最近七天", symbol: "calendar")
            HStack {
                ForEach(days, id: \.self) { day in
                    let done = stats.hasStudied(on: day)
                    VStack(spacing: 6) {
                        Text(day, format: .dateTime.weekday(.narrow))
                            .font(.caption2)
                            .foregroundStyle(Palette.textSecondary)
                        ZStack {
                            Circle().fill(done ? Palette.primary : Palette.surfaceMuted)
                            if done {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.white)
                            }
                        }
                        .frame(width: 32, height: 32)
                        .overlay {
                            Circle()
                                .stroke(calendar.isDateInToday(day) ? Palette.primary : Color.clear, lineWidth: 2)
                                .padding(-4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .card()
    }
}

/// 今日一字
struct WordOfDayCard: View {
    @Environment(\.modelContext) private var context
    @Environment(\.locale) private var locale
    let word: Word

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionLabel(title: "今日一字", symbol: "text.book.closed")
                Spacer()
                TagLabel(text: word.level)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    NavigationLink(value: word) {
                        Text(word.term)
                            .font(AppFont.headword(34))
                            .foregroundStyle(Palette.textPrimary)
                    }
                    .buttonStyle(.plain)

                    SpeakButton(text: word.term)

                    NavigationLink(value: word) {
                        HStack {
                    Text(localizedWordPartOfSpeech(word, locale: locale))
                                .font(.subheadline.italic())
                                .foregroundStyle(Palette.textSecondary)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                NavigationLink(value: word) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(word.localizedMeaning)
                            .font(.body)
                            .foregroundStyle(Palette.textPrimary)
                        Text(word.exampleEN)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if word.box == 0 {
                Button {
                    word.markLearned(in: context)
                } label: {
                    Label("加入學習", systemImage: "plus.circle")
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                Label(word.status.title, systemImage: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(word.status.color)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14).stroke(Palette.hairline, lineWidth: 1)
                    }
            }
        }
        .card()
    }
}
