import SwiftUI
import SwiftData

private enum OnboardingStep {
    case welcome, nickname, placement, placementResult, goal, topics, completion
}

private struct PlacementQuestion: Identifiable {
    let id = UUID()
    let word: Word
    let options: [String]
    let correctAnswer: String
}

struct LaunchScreenView: View {
    var body: some View {
        ZStack {
            Palette.background
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 26)
                        .fill(Palette.surface)
                        .frame(width: 154, height: 154)

                    VStack(spacing: 16) {
                        Text("Aa")
                            .font(.system(size: 68, weight: .semibold, design: .serif))
                            .tracking(-5)
                            .foregroundStyle(Palette.textPrimary)

                        VStack(alignment: .leading, spacing: 8) {
                            Capsule()
                                .fill(Palette.mint)
                                .frame(width: 86, height: 8)
                            Capsule()
                                .fill(Palette.primary.opacity(0.32))
                                .frame(width: 58, height: 8)
                        }
                    }
                }

                Text("LexiNote")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(Palette.textPrimary)

                Text("讓每天的學習，留下真正的記憶")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
    }
}

struct OnboardingView: View {
    @Environment(AuthSession.self) private var authSession
    @Environment(\.locale) private var locale
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("profileNickname") private var profileNickname = ""
    @AppStorage("profileLevel") private var profileLevel = "B1"
    @AppStorage("dailyGoal") private var dailyGoal = 10
    @AppStorage("profileInterests") private var profileInterestsJSON = "[]"
    @AppStorage("interfaceLanguage") private var interfaceLanguage = "zh-Hant"

    @Query(sort: \Word.term) private var storedWords: [Word]

    private var words: [Word] { storedWords.filter(authSession.canAccess) }

    @State private var step: OnboardingStep = .welcome
    @State private var nickname = ""
    @State private var goalInput = "10"
    @State private var selectedTopics: Set<String> = []
    @State private var questions: [PlacementQuestion] = []
    @State private var questionIndex = 0
    @State private var correctAnswers = 0
    @State private var selectedAnswer: String?
    @State private var answerWasCorrect: Bool?
    @State private var placementLevel = "B1"
    @State private var searchText = ""
    @State private var completionAnimationVisible = false

    private var parsedGoal: Int {
        min(max(Int(goalInput) ?? 5, 5), 100)
    }

    private var currentQuestion: PlacementQuestion? {
        guard questions.indices.contains(questionIndex) else { return nil }
        return questions[questionIndex]
    }

    private var filteredTopics: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return TopicTaxonomy.builtInTopics }
        return TopicTaxonomy.builtInTopics.filter {
            $0.localizedCaseInsensitiveContains(query)
                || TopicTaxonomy.englishTopic(for: $0).localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            switch step {
            case .welcome:
                welcomeView
            case .nickname:
                nicknameView
            case .placement:
                placementView
            case .placementResult:
                placementResultView
            case .goal:
                goalView
            case .topics:
                topicsView
            case .completion:
                completionView
            }
        }
        .task {
            prepareQuestionsIfNeeded()
        }
        .onChange(of: words.count) { _, _ in
            prepareQuestionsIfNeeded()
        }
        .animation(.easeInOut(duration: 0.28), value: step)
        .animation(.easeInOut(duration: 0.2), value: answerWasCorrect)
    }

    private var welcomeView: some View {
        onboardingContainer {
            Spacer()

            LexiNoteMark(size: 82)

            Text("歡迎來到 LexiNote")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)

            Text("先花一點時間告訴我們你的學習方向，之後每次學習都會更貼近你的需要。")
                .font(.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)

            Picker("App 語言", selection: $interfaceLanguage) {
                Text("繁體中文").tag("zh-Hant")
                Text("English").tag("en")
            }
            .pickerStyle(.segmented)

            Spacer()

            Button("開始設定") {
                step = .nickname
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .overlay(alignment: .topTrailing) {
            signOutButton
        }
    }

    /// 右上角的登出按鈕（Demo 時可以快速切換帳號）
    private var signOutButton: some View {
        Button {
            authSession.signOut()
        } label: {
            Label("登出", systemImage: "rectangle.portrait.and.arrow.right")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Palette.surface, in: Capsule())
                .overlay {
                    Capsule().stroke(Palette.hairline, lineWidth: 1)
                }
        }
        .padding(.top, 8)
        .padding(.trailing, 16)
    }

    private var nicknameView: some View {
        onboardingContainer {
            onboardingHeader(title: "先認識你", subtitle: "之後可以在「我的」頁面隨時修改。")

            TextField("輸入你的暱稱", text: $nickname)
                .textContentType(.nickname)
                .padding(14)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Palette.hairline, lineWidth: 1)
                }

            Spacer()

            Button("下一步") {
                profileNickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                step = .placement
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var placementView: some View {
        onboardingContainer {
            if let question = currentQuestion {
                onboardingHeader(
                    title: "快速測試你的程度",
                    subtitle: "第 \(questionIndex + 1) / \(questions.count) 題"
                )

                ProgressView(value: Double(questionIndex + 1), total: Double(questions.count))
                    .tint(Palette.primary)

                VStack(alignment: .leading, spacing: 10) {
                    Text(question.word.term)
                        .font(AppFont.headword(38))
                        .foregroundStyle(Palette.textPrimary)
                    Text("請選出最接近的中文意思")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(spacing: 10) {
                    ForEach(question.options, id: \.self) { option in
                        Button {
                            answerPlacement(option, for: question)
                        } label: {
                            HStack {
                                Text(option)
                                    .foregroundStyle(Palette.textPrimary)
                                Spacer()
                                if let answerWasCorrect {
                                    if option == question.correctAnswer {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Palette.mint)
                                    } else if selectedAnswer == option && !answerWasCorrect {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.red)
                                    }
                                } else if selectedAnswer == option {
                                    Image(systemName: "circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(Palette.primary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(
                                        optionBorderColor(option: option, question: question),
                                        lineWidth: selectedAnswer == option ? 2 : 1
                                    )
                            }
                        }
                        .buttonStyle(InteractivePlainButtonStyle())
                        .disabled(selectedAnswer != nil)
                    }
                }

                if let answerWasCorrect {
                    Label(
                        answerWasCorrect ? "答對了！" : "答案不對，再接再厲",
                        systemImage: answerWasCorrect ? "checkmark.circle.fill" : "arrow.counterclockwise"
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(answerWasCorrect ? Palette.mint : .red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer()
            } else {
                ProgressView("準備測驗…")
            }
        }
    }

    private var placementResultView: some View {
        onboardingContainer {
            Spacer()

            Image(systemName: "chart.bar.fill")
                .font(.system(size: 48))
                .foregroundStyle(Palette.primary)

            Text("初步程度：\(placementLevel)")
                .font(.title.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)

            Text("你答對了 \(correctAnswers) / \(questions.count) 題。這是起始建議，之後會依學習表現持續調整。")
                .font(.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)

            Spacer()

            Button("設定每日目標") {
                step = .goal
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private var goalView: some View {
        onboardingContainer {
            onboardingHeader(title: "設定每日目標", subtitle: "選一個你能穩定維持的步調。")

            HStack(spacing: 10) {
                TextField("輸入 5–100", text: $goalInput)
                    .keyboardType(.numberPad)
                    .onChange(of: goalInput) { _, newValue in
                        let digits = newValue.filter(\.isNumber)
                        if digits != newValue {
                            goalInput = digits
                        } else if let value = Int(digits), value > 100 {
                            goalInput = "100"
                        }
                    }
                    .padding(14)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Palette.hairline, lineWidth: 1)
                    }

                Text("每日 \(parsedGoal) 個單字")
                    .foregroundStyle(Palette.textSecondary)
            }

            Stepper(value: Binding(
                get: { parsedGoal },
                set: { goalInput = String($0) }
            ), in: 5...100) {
                Text("用加減調整")
                    .foregroundStyle(Palette.textSecondary)
            }

            Text("可自由設定 5 到 100 個單字")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)

            Spacer()

            Button("下一步") {
                dailyGoal = parsedGoal
                step = .topics
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private var topicsView: some View {
        onboardingContainer {
            onboardingHeader(title: "選擇感興趣的主題", subtitle: "至少選 5 個，最多 20 個，之後會優先安排相關字卡。")

            TextField("搜尋主題", text: $searchText)
                .padding(12)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Palette.hairline, lineWidth: 1)
                }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(filteredTopics, id: \.self) { topic in
                        Button {
                            toggleTopic(topic)
                        } label: {
                            HStack {
                                Text(localizedTopicName(topic, locale: locale))
                                    .foregroundStyle(Palette.textPrimary)
                                Spacer()
                                if selectedTopics.contains(topic) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Palette.primary)
                                }
                            }
                            .padding(12)
                            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(InteractivePlainButtonStyle())
                    }
                }
            }

            Text("已選 \(selectedTopics.count) / 20（至少 5 個）")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)

            Button("開始使用") {
                finishOnboarding()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(selectedTopics.count < 5)
        }
    }

    private var completionView: some View {
        onboardingContainer {
            Spacer()

            Image(systemName: "sparkles")
                .font(.system(size: 54))
                .foregroundStyle(Palette.primary)
                .scaleEffect(completionAnimationVisible ? 1 : 0.65)
                .opacity(completionAnimationVisible ? 1 : 0)

            Text("歡迎使用 LexiNote")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)
                .opacity(completionAnimationVisible ? 1 : 0)

            Text("\(profileNickname)，你的學習設定已完成。準備好開始今天的學習了嗎？")
                .font(.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .opacity(completionAnimationVisible ? 1 : 0)

            Spacer()

            Button("開始使用") {
                LexiTipConfiguration.resetTips()
                hasCompletedOnboarding = true
                // 完成引導後立刻把個人資料存到雲端，下次開啟 App 才不會被舊資料蓋回去
                if let userID = authSession.user?.uid {
                    Task { try? await CloudSyncService.saveProfile(userID: userID) }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .opacity(completionAnimationVisible ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                completionAnimationVisible = true
            }
        }
    }

    private func onboardingContainer<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 18, content: content)
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func onboardingHeader(title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func prepareQuestionsIfNeeded() {
        guard questions.isEmpty, words.count >= 10 else { return }

        let candidates = words.filter {
            !$0.term.isEmpty && !$0.meaningZH.isEmpty
        }.shuffled()

        guard candidates.count >= 10 else { return }

        let allMeanings = candidates.map(\.meaningZH)
        questions = Array(candidates.prefix(10)).map { word in
            let distractors = allMeanings
                .filter { $0 != word.meaningZH }
                .shuffled()
                .prefix(3)
            return PlacementQuestion(
                word: word,
                options: ([word.meaningZH] + distractors).shuffled(),
                correctAnswer: word.meaningZH
            )
        }
    }

    private func answerPlacement(_ answer: String, for question: PlacementQuestion) {
        guard selectedAnswer == nil else { return }

        selectedAnswer = answer
        let isCorrect = answer == question.correctAnswer
        answerWasCorrect = isCorrect
        if isCorrect {
            correctAnswers += 1
        }

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            selectedAnswer = nil
            answerWasCorrect = nil
            if questionIndex + 1 >= questions.count {
                placementLevel = estimatedLevel(correctAnswers: correctAnswers, total: questions.count)
                profileLevel = placementLevel
                step = .placementResult
            } else {
                questionIndex += 1
            }
        }
    }

    private func optionBorderColor(option: String, question: PlacementQuestion) -> Color {
        guard let answerWasCorrect else {
            return selectedAnswer == option ? Palette.primary : Palette.hairline
        }
        if option == question.correctAnswer { return Palette.mint }
        if selectedAnswer == option && !answerWasCorrect { return .red }
        return Palette.hairline
    }

    private func estimatedLevel(correctAnswers: Int, total: Int) -> String {
        let ratio = Double(correctAnswers) / Double(max(total, 1))
        switch ratio {
        case 0.85...: return "B2"
        case 0.65..<0.85: return "B1"
        case 0.4..<0.65: return "A2"
        default: return "A1"
        }
    }

    private func toggleTopic(_ topic: String) {
        if selectedTopics.contains(topic) {
            selectedTopics.remove(topic)
        } else if selectedTopics.count < 20 {
            selectedTopics.insert(topic)
        }
    }

    private func finishOnboarding() {
        let topics = selectedTopics.sorted()
        if let data = try? JSONEncoder().encode(topics),
           let json = String(data: data, encoding: .utf8) {
            profileInterestsJSON = json
        }
        step = .completion
        completionAnimationVisible = false
    }
}
