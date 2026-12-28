import SwiftUI
import SwiftData
import TipKit

/// 今日測驗：從未熟悉的單字中，依模式進行選擇、填空或聽音拼字。
struct QuizView: View {
    @Environment(AuthSession.self) private var authSession
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage("quizCompletedCount") private var quizCompletedCount = 0
    @AppStorage("profileInterests") private var profileInterestsJSON = "[]"
    @Query(sort: \Word.term) private var storedWords: [Word]

    private var words: [Word] { storedWords.filter(authSession.canAccess) }

    @State private var mode: QuizMode?
    @State private var questions: [QuizQuestion] = []
    @State private var currentIndex = 0
    @State private var selectedAnswer: String?
    @State private var typedSpelling = ""
    @State private var hintCount = 0
    @State private var hintedPositions: Set<Int> = []
    @State private var spellingWasCorrect: Bool?
    @State private var isAnswerChecked = false
    @State private var correctCount = 0
    @State private var isCompleted = false
    @State private var answerResults: [UUID: Bool] = [:]
    @State private var quizTips = TipGroup(.ordered) {
        LexiTips.QuizChoice()
        LexiTips.QuizFillBlank()
        LexiTips.QuizSpelling()
    }

    private var currentQuestion: QuizQuestion? {
        guard questions.indices.contains(currentIndex) else { return nil }
        return questions[currentIndex]
    }

    var body: some View {
        NavigationStack {
            Group {
                if isCompleted {
                    completionView
                } else if let question = currentQuestion {
                    questionView(question)
                } else if mode == nil {
                    modeSelectionView
                } else {
                    emptyView
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appBackground()
            .navigationTitle("今日測驗")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("離開") { dismiss() }
                }
                if !isCompleted, !questions.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text("\(currentIndex + 1) / \(questions.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }
            }
        }
    }

    private var modeSelectionView: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("選一種方式開始")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Palette.textPrimary)
                Text("每次約 \(quizQuestionCount) 題，已熟悉的單字不會再出現。")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }

            VStack(spacing: 10) {
                modeButton(.choice, symbol: "checklist", description: "看單字或意思，選出正確答案")
                modeButton(.fillBlank, symbol: "text.badge.checkmark", description: "看句子，選出最適合的單字")
                modeButton(.spelling, symbol: "waveform", description: "聽發音，用字母拼出單字")
            }

            if quizCompletedCount > 0 {
                Text("你已完成 \(quizCompletedCount) 次測驗")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
        }
    }

    private func quizTip(for mode: QuizMode) -> (any Tip)? {
        switch mode {
        case .choice:
            quizTips.currentTip as? LexiTips.QuizChoice
        case .fillBlank:
            quizTips.currentTip as? LexiTips.QuizFillBlank
        case .spelling:
            quizTips.currentTip as? LexiTips.QuizSpelling
        }
    }

    private func modeButton(_ quizMode: QuizMode, symbol: String, description: LocalizedStringKey) -> some View {
        Button {
            mode = quizMode
            loadQuestions(for: quizMode)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(Palette.primary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(quizMode.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.textPrimary)
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.textSecondary)
            }
            .padding(16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).stroke(Palette.hairline, lineWidth: 1)
            }
        }
        .buttonStyle(InteractivePlainButtonStyle())
        .popoverTip(quizTip(for: quizMode), arrowEdge: .top)
    }

    private var quizQuestionCount: Int {
        10
    }

    private func loadQuestions(for selectedMode: QuizMode) {
        let eligibleWords = words.filter {
            $0.box < 5 && !$0.term.isEmpty && !$0.meaningZH.isEmpty
        }
        let usableWords: [Word]
        switch selectedMode {
        case .choice:
            usableWords = eligibleWords
        case .fillBlank:
            usableWords = eligibleWords.filter { !$0.allStoredExamples.isEmpty }
        case .spelling:
            usableWords = eligibleWords.filter { $0.term.rangeOfCharacter(from: .letters) != nil }
        }

        let now = Date()
        let newWords = prioritizeByInterest(usableWords.filter { $0.box == 0 && $0.lastStudied == nil })
        let reviewWords = usableWords
            .filter {
                $0.box > 0 &&
                $0.box < 5 &&
                ($0.nextReview.map { $0 <= now } ?? false)
            }
            .shuffled()

        let newTarget = min(5, newWords.count)
        let reviewTarget = min(5, reviewWords.count)
        var selected = Array(newWords.prefix(newTarget))
        selected += reviewWords.prefix(reviewTarget)

        if selected.count < quizQuestionCount {
            let selectedIDs = Set(selected.map(\.id))
            let remaining = usableWords
                .filter { !selectedIDs.contains($0.id) }
                .shuffled()
            selected += remaining.prefix(quizQuestionCount - selected.count)
        }

        selected = Array(selected.shuffled().prefix(min(quizQuestionCount, selected.count)))
        guard !selected.isEmpty else {
            questions = []
            return
        }

        questions = selected.map { word in
            let options: [QuizOption]
            switch selectedMode {
            case .choice:
                let asksForMeaning = Bool.random()
                let correct = asksForMeaning ? word.meaningZH : word.term
                let correctOption = QuizOption(
                    label: correct,
                    detail: asksForMeaning ? word.term : word.meaningZH,
                    wordID: word.id
                )
                let distractors = eligibleWords
                    .filter { $0.id != word.id }
                    .map {
                        QuizOption(
                            label: asksForMeaning ? $0.meaningZH : $0.term,
                            detail: asksForMeaning ? $0.term : $0.meaningZH,
                            wordID: $0.id
                        )
                    }
                    .filter { !$0.label.isEmpty && $0.label != correct }
                    .shuffled()
                options = Array(([correctOption] + Array(distractors.prefix(3))).shuffled())
                return QuizQuestion(
                    word: word,
                    mode: selectedMode,
                    prompt: asksForMeaning ? word.term : word.meaningZH,
                    options: options,
                    correctAnswer: correct,
                    asksForMeaning: asksForMeaning,
                    translation: ""
                )
            case .fillBlank:
                let sentence = word.allStoredExamples.first?.en ?? word.exampleEN
                let blanked = sentence.replacingOccurrences(
                    of: word.term,
                    with: "_____",
                    options: [.caseInsensitive]
                )
                let correctOption = QuizOption(
                    label: word.term,
                    detail: word.meaningZH,
                    wordID: word.id
                )
                let distractors = eligibleWords
                    .filter { $0.id != word.id }
                    .map { QuizOption(label: $0.term, detail: $0.meaningZH, wordID: $0.id) }
                    .filter { !$0.label.isEmpty && $0.label.lowercased() != word.term.lowercased() }
                    .shuffled()
                options = Array(([correctOption] + Array(distractors.prefix(3))).shuffled())
                return QuizQuestion(
                    word: word,
                    mode: selectedMode,
                    prompt: blanked,
                    options: options,
                    correctAnswer: word.term,
                    asksForMeaning: false,
                    translation: word.allStoredExamples.first?.zh ?? word.exampleZH
                )
            case .spelling:
                let letters = Array(word.term.lowercased()).filter { $0.isLetter || $0.isNumber }
                let distractorLetters = Array("aeiourstnld").shuffled().prefix(min(3, max(1, word.term.count / 3)))
                options = (letters + Array(distractorLetters))
                    .map { QuizOption(label: String($0), detail: "", wordID: nil) }
                    .shuffled()
                return QuizQuestion(
                    word: word,
                    mode: selectedMode,
                    prompt: "",
                    options: options,
                    correctAnswer: word.term.lowercased(),
                    asksForMeaning: false,
                    translation: ""
                )
            }
        }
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

    private func questionView(_ question: QuizQuestion) -> some View {
        VStack(spacing: 18) {
            ProgressView(value: Double(currentIndex + 1), total: Double(max(questions.count, 1)))
                .tint(Palette.primary)

            if question.mode == .spelling {
                spellingCard(question)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text(question.instruction)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.textSecondary)

                    Text(question.mode == .fillBlank && isAnswerChecked
                         ? question.prompt.replacingOccurrences(of: "_____", with: question.correctAnswer)
                         : question.prompt)
                        .font(question.mode == .fillBlank ? .title3 : AppFont.headword(38))
                        .foregroundStyle(Palette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if question.mode == .fillBlank && isAnswerChecked && !question.translation.isEmpty {
                        Text(question.translation)
                            .font(.subheadline)
                            .foregroundStyle(Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !question.word.partOfSpeech.isEmpty {
                        Text(localizedWordPartOfSpeech(question.word, locale: locale))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Palette.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .card()

                VStack(spacing: 10) {
                    ForEach(question.options) { option in
                        answerButton(option, question: question)
                    }
                }
            }

            if isAnswerChecked && question.mode != .spelling {
                Button(currentIndex + 1 == questions.count ? "完成" : "下一題") {
                    moveToNextQuestion()
                }
                .buttonStyle(PrimaryButtonStyle())
            } else if question.mode == .spelling && isAnswerChecked {
                Button(currentIndex + 1 == questions.count ? "完成" : "下一題") {
                    moveToNextQuestion()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .onAppear {
            if question.mode == .spelling {
                Speaker.shared.speak(question.word.term)
            }
        }
    }

    private func spellingCard(_ question: QuizQuestion) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(question.instruction)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.textSecondary)

            HStack {
                Spacer()
                SpeakButton(text: question.word.term)
                Spacer()
            }

            spellingInput(question)

            if !question.word.partOfSpeech.isEmpty {
                Text(localizedWordPartOfSpeech(question.word, locale: locale))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .card()
    }

    private func spellingInput(_ question: QuizQuestion) -> some View {
        let termCharacters = Array(question.word.term.lowercased())
        let correctLetters = spellingLetters(for: question)
        let slots = spellingSlots(for: question)

        return VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Array(termCharacters.enumerated()), id: \.offset) { index, character in
                    if character.isLetter || character.isNumber {
                        let letterIndex = termCharacters.prefix(index).filter { $0.isLetter || $0.isNumber }.count
                        let typedCharacter = slots[letterIndex].map { String($0).uppercased() } ?? "＿"
                        let isHinted = hintedPositions.contains(letterIndex)
                        let isWrong = isAnswerChecked
                            && slots[letterIndex] != nil
                            && slots[letterIndex] != correctLetters[letterIndex]

                        Text(typedCharacter)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(
                                isHinted
                                    ? Palette.primary
                                    : isWrong ? Palette.danger : Palette.textPrimary
                            )
                            .frame(minWidth: 22)
                    } else {
                        Text(verbatim: character.isWhitespace ? " " : String(character))
                            .frame(width: character.isWhitespace ? 10 : 14)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            TextField("輸入單字或片語", text: $typedSpelling)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .disabled(isAnswerChecked)
                .onChange(of: typedSpelling) { _, newValue in
                    let filtered = limitedSpellingInput(
                        newValue,
                        maxLetters: correctLetters.count
                    )
                    if filtered != newValue {
                        typedSpelling = filtered
                    }
                }

            if !isAnswerChecked {
                HStack(spacing: 8) {
                    Button("送出") {
                        checkSpelling(question)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(typedSpelling.filter { $0.isLetter || $0.isNumber }.isEmpty && hintedPositions.isEmpty)

                    Button("提示 \(hintCount)/3") {
                        applyHint(for: question)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(hintCount >= 3 || hintCount >= correctLetters.count)
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: spellingWasCorrect == true
                          ? "checkmark.circle.fill"
                          : "xmark.circle.fill")
                    Text(spellingWasCorrect == true ? "答對" : "答錯")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(spellingWasCorrect == true ? Palette.mint : Palette.danger)

                Text("\(question.correctAnswer) · \(question.word.meaningZH)")
                    .font(.caption)
                    .foregroundStyle(spellingWasCorrect == true
                                     ? Palette.textSecondary
                                     : Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func answerButton(_ option: QuizOption, question: QuizQuestion) -> some View {
        let isSelected = selectedAnswer == option.label
        let isCorrect = option.label == question.correctAnswer
        let shouldShowDetail = isAnswerChecked && (question.mode == .fillBlank || !isCorrect)

        let background: Color = !isAnswerChecked
            ? Palette.surface
            : isCorrect
                ? Palette.mint.opacity(0.18)
                : isSelected
                    ? Palette.danger.opacity(0.14)
                    : Palette.surface
        let foreground: Color = !isAnswerChecked
            ? Palette.textPrimary
            : isCorrect
                ? Palette.mint
                : isSelected
                    ? Palette.danger
                    : Palette.textSecondary

        return Button {
            choose(option.label, for: question)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(option.label)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if shouldShowDetail && !option.detail.isEmpty {
                    Text(option.detail)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .multilineTextAlignment(.trailing)
                }
            }
            .font(.body.weight(.medium))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(background, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected && !isAnswerChecked ? Palette.primary : Palette.hairline,
                            lineWidth: isSelected && !isAnswerChecked ? 2 : 1)
            }
        }
        .buttonStyle(InteractivePlainButtonStyle())
        .disabled(isAnswerChecked)
    }

    private func choose(_ answer: String, for question: QuizQuestion) {
        guard !isAnswerChecked else { return }
        selectedAnswer = answer
        isAnswerChecked = true
        finishAnswer(answer == question.correctAnswer, for: question)
    }

    private func applyHint(for question: QuizQuestion) {
        let correctLetters = spellingLetters(for: question)
        guard !isAnswerChecked, hintCount < 3, hintedPositions.count < correctLetters.count else { return }

        let preferredPositions = [
            0,
            max(0, correctLetters.count / 2),
            max(0, correctLetters.count - 1)
        ]
        guard let position = preferredPositions.first(where: { !hintedPositions.contains($0) }) else { return }

        hintedPositions.insert(position)
        hintCount += 1
    }

    private func checkSpelling(_ question: QuizQuestion) {
        guard !isAnswerChecked else { return }
        let correctLetters = spellingLetters(for: question)
        let guess = spellingSlots(for: question).compactMap { $0 }
        spellingWasCorrect = guess.count == correctLetters.count && guess == correctLetters
        isAnswerChecked = true
        finishAnswer(spellingWasCorrect == true, for: question)
    }

    private func spellingLetters(for question: QuizQuestion) -> [Character] {
        Array(question.word.term.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// 將輸入字母依序對齊；如果輸入的字母正好是提示字母，就消耗提示位置，不重複填入空格。
    private func spellingSlots(for question: QuizQuestion) -> [Character?] {
        let correctLetters = spellingLetters(for: question)
        let typedLetters = Array(typedSpelling.lowercased().filter { $0.isLetter || $0.isNumber })
        var result = Array<Character?>(repeating: nil, count: correctLetters.count)
        var position = 0

        for typedLetter in typedLetters {
            var matchedHint = false

            while position < correctLetters.count, hintedPositions.contains(position) {
                result[position] = correctLetters[position]
                if typedLetter == correctLetters[position] {
                    matchedHint = true
                    position += 1
                    break
                }
                position += 1
            }

            if matchedHint { continue }

            while position < correctLetters.count, hintedPositions.contains(position) {
                result[position] = correctLetters[position]
                position += 1
            }

            guard position < correctLetters.count else { break }
            result[position] = typedLetter
            position += 1
        }

        for index in hintedPositions where correctLetters.indices.contains(index) {
            result[index] = correctLetters[index]
        }
        return result
    }

    private func limitedSpellingInput(_ value: String, maxLetters: Int) -> String {
        var result = ""
        var letterCount = 0

        for character in value.lowercased() {
            if character.isLetter || character.isNumber {
                guard letterCount < maxLetters else { break }
                result.append(character)
                letterCount += 1
            } else if character.isWhitespace, !result.isEmpty, result.last != " " {
                result.append(" ")
            }
        }
        return result
    }

    private func finishAnswer(_ isCorrect: Bool, for question: QuizQuestion) {
        if isCorrect { correctCount += 1 }
        answerResults[question.word.id] = isCorrect

        Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }
            question.word.recordQuizResult(isCorrect: isCorrect, in: modelContext)
            modelContext.scheduleDeferredSave()
        }
    }

    private func moveToNextQuestion() {
        if currentIndex + 1 >= questions.count {
            isCompleted = true
            quizCompletedCount += 1
            Task { @MainActor in
                await Task.yield()
                try? modelContext.save()
            }
        } else {
            currentIndex += 1
            selectedAnswer = nil
            typedSpelling = ""
            hintCount = 0
            hintedPositions = []
            spellingWasCorrect = nil
            isAnswerChecked = false
        }
    }

    private var completionView: some View {
        let wrongCount = max(questions.count - correctCount, 0)
        let accuracy = questions.isEmpty ? 0 : Int((Double(correctCount) / Double(questions.count) * 100).rounded())

        return VStack(spacing: 16) {
            Image(systemName: "flag.checkered")
                .font(.system(size: 60))
                .foregroundStyle(Palette.primary)

            Text("測驗完成")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)

            HStack(spacing: 6) {
                resultMetric(title: "答對", value: "\(correctCount)", color: Palette.mint)
                resultMetric(title: "答錯", value: "\(wrongCount)", color: Palette.danger)
                resultMetric(title: "正確率", value: "\(accuracy)%", color: Palette.primary)
            }

            Text("答錯的單字會更早再次出現。")
                .font(.subheadline)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionLabel(title: "本次測驗結果", symbol: "checkmark.seal")
                    Spacer()
                    Text("\(questions.count) 題")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.primary)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(questions, id: \.word.id) { question in
                            let isCorrect = answerResults[question.word.id] == true
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundStyle(isCorrect ? Palette.mint : Palette.danger)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(question.word.term)
                                        .font(AppFont.headword(20))
                                        .foregroundStyle(Palette.textPrimary)
                                    Text(question.word.meaningZH)
                                        .font(.caption)
                                        .foregroundStyle(Palette.textSecondary)
                                        .lineLimit(2)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 4) {
                                    Text(question.word.primaryCEFRLevel)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Palette.primary)
                                    Text(isCorrect ? "答對" : "答錯・已安排複習")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(isCorrect ? Palette.mint : Palette.danger)
                                        .multilineTextAlignment(.trailing)
                                }
                            }
                            .padding(.vertical, 9)
                            if question.word.id != questions.last?.word.id {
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func resultMetric(title: LocalizedStringKey, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(AppFont.number(20))
                .foregroundStyle(color)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).stroke(Palette.hairline, lineWidth: 1)
        }
    }

    private var emptyView: some View {
        ContentUnavailableView(
            "目前沒有可測驗的單字",
            systemImage: "checkmark.circle",
            description: Text("先學習一些尚未熟悉的單字；已熟悉的單字會自動排除。")
        )
    }
}

private enum QuizMode {
    case choice
    case fillBlank
    case spelling

    var title: LocalizedStringKey {
        switch self {
        case .choice: "單字選擇"
        case .fillBlank: "句子填空"
        case .spelling: "聽音拼字"
        }
    }
}

private struct QuizOption: Identifiable {
    let id = UUID()
    let label: String
    let detail: String
    let wordID: UUID?
}

private struct QuizQuestion {
    let word: Word
    let mode: QuizMode
    let prompt: String
    let options: [QuizOption]
    let correctAnswer: String
    let asksForMeaning: Bool
    let translation: String

    var instruction: LocalizedStringKey {
        switch mode {
        case .choice:
            return asksForMeaning ? "這個單字的中文意思是？" : "哪個英文單字符合這個意思？"
        case .fillBlank:
            return "選出最適合填入句子的單字"
        case .spelling:
            return "聽發音，直接在字母格輸入單字"
        }
    }
}
