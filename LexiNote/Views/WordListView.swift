import SwiftUI
import SwiftData
import TipKit

enum WordFilter: String, CaseIterable, Identifiable {
    case all, new, addedToday, learning, mastered, favorite

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "全部"
        case .new: "待學習"
        case .addedToday: "今日加入"
        case .learning: "學習中"
        case .mastered: "已熟悉"
        case .favorite: "收藏"
        }
    }
}

struct WordListView: View {
    @Binding var filter: WordFilter

    init(filter: Binding<WordFilter> = .constant(.all)) {
        _filter = filter
    }

    var body: some View {
        NavigationStack {
            WordListContent(filter: $filter)
                .navigationDestination(for: Word.self) { WordDetailView(word: $0) }
        }
    }
}

struct WordListContent: View {
    @Environment(\.modelContext) private var context
    @Environment(\.locale) private var locale
    @Environment(AuthSession.self) private var authSession
    @Query(sort: \Word.term) private var storedWords: [Word]

    private var words: [Word] { storedWords.filter(authSession.canAccess) }

    @Binding var filter: WordFilter
    @State private var search = ""
    @State private var selectedTopics: Set<String> = []
    @State private var showingTopicPicker = false
    @State private var showingFilters = false

    init(filter: Binding<WordFilter> = .constant(.all)) {
        _filter = filter
    }

    private var topics: [String] {
        Array(Set(words.flatMap(\.topics).filter { $0 != TopicTaxonomy.fallbackTopic })).sorted()
    }

    private var filtered: [Word] {
        words
            .filter { word in
                switch filter {
                case .all: true
                case .new: word.status == .new
                case .addedToday:
                    word.sourceRaw != "pack" && Calendar.current.isDateInToday(word.createdAt)
                case .learning: word.status == .learning
                case .mastered: word.status == .mastered
                case .favorite: word.isFavorite
                }
            }
            .filter { word in
                selectedTopics.isEmpty || !Set(word.topics).isDisjoint(with: selectedTopics)
            }
            .filter { word in
                search.isEmpty
                    || word.term.localizedCaseInsensitiveContains(search)
                    || word.meaningZH.localizedCaseInsensitiveContains(search)
                    || word.definitionEN.localizedCaseInsensitiveContains(search)
                    || word.topics.contains { topic in
                        topic.localizedCaseInsensitiveContains(search)
                            || TopicTaxonomy.englishTopic(for: topic).localizedCaseInsensitiveContains(search)
                    }
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WordFilter.allCases) { item in
                        FilterChip(title: item.title, isSelected: filter == item) {
                            withAnimation(.snappy) { filter = item }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }

            classificationFilters

            List {
                Section {
                    ForEach(filtered) { word in
                        NavigationLink(value: word) {
                            WordRow(word: word)
                        }
                        .listRowBackground(Palette.surface)
                        .listRowSeparatorTint(Palette.hairline)
                        .swipeActions(edge: .leading) {
                            Button {
                                word.isFavorite.toggle()
                            } label: {
                                Label("收藏", systemImage: word.isFavorite ? "heart.slash" : "heart")
                            }
                            .tint(Palette.danger)
                        }
                        .swipeActions(edge: .trailing) {
                            if word.sourceRaw != "pack" {
                                Button(role: .destructive) {
                                    context.delete(word)
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                            }
                        }
                    }
                } footer: {
                    Text("共 \(filtered.count) 個單字")
                }
            }
            .scrollContentBackground(.hidden)
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView(
                        "沒有符合的單字",
                        systemImage: "tray",
                        description: Text("換個條件，或到「查詢」頁新增單字。")
                    )
                }
            }
        }
        .appBackground()
        .navigationTitle("單字本")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "搜尋單字")
        .sheet(isPresented: $showingTopicPicker) {
            TopicPickerSheet(
                topics: topics,
                words: words,
                selections: $selectedTopics
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var classificationFilters: some View {
        DisclosureGroup(isExpanded: $showingFilters) {
            HStack(alignment: .center, spacing: 8) {
                Text("主題")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .frame(width: 36, alignment: .leading)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChip(title: "全部主題", isSelected: selectedTopics.isEmpty) {
                            selectedTopics.removeAll()
                        }

                        ForEach(topics, id: \.self) { topic in
                            Button {
                                if selectedTopics.contains(topic) {
                                    selectedTopics.remove(topic)
                                } else {
                                    selectedTopics.insert(topic)
                                }
                            } label: {
                                Text(locale.identifier.lowercased().hasPrefix("en")
                                     ? TopicTaxonomy.englishTopic(for: topic)
                                     : topic)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Palette.primary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        selectedTopics.contains(topic)
                                            ? Palette.primary.opacity(0.14)
                                            : Palette.surfaceMuted,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    showingTopicPicker = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Palette.primary)
                .accessibilityLabel("搜尋並選擇主題")
            }
            .padding(.top, 8)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .foregroundStyle(Palette.primary)
                Text(showingFilters ? "收起篩選" : "篩選主題")
                if !selectedTopics.isEmpty {
                    Text("\(selectedTopics.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.primary)
                }
            }
        }
        .tint(Palette.textSecondary)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .popoverTip(LexiTips.Wordbook(), arrowEdge: .top)
    }
}

private struct TopicPickerSheet: View {
    let topics: [String]
    let words: [Word]
    @Binding var selections: Set<String>
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var search = ""
    @State private var showingTopicManager = false

    private var filteredTopics: [String] {
        topics.filter {
            search.isEmpty
                || $0.localizedCaseInsensitiveContains(search)
                || TopicTaxonomy.englishTopic(for: $0).localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Button {
                    showingTopicManager = true
                } label: {
                    Label("管理主題分類", systemImage: "folder.badge.gearshape")
                }
                .foregroundStyle(Palette.primary)

                Button {
                    selections.removeAll()
                } label: {
                    HStack {
                        Text("全部主題")
                        Spacer()
                        if selections.isEmpty {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                .foregroundStyle(Palette.textPrimary)

                ForEach(filteredTopics, id: \.self) { topic in
                    Button {
                        if selections.contains(topic) {
                            selections.remove(topic)
                        } else {
                            selections.insert(topic)
                        }
                    } label: {
                        HStack {
                            Text(locale.identifier.lowercased().hasPrefix("en")
                                 ? TopicTaxonomy.englishTopic(for: topic)
                                 : topic)
                            Spacer()
                            if selections.contains(topic) {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .foregroundStyle(Palette.textPrimary)
                }
            }
            .navigationTitle("選擇主題")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "搜尋主題")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar(.visible, for: .navigationBar)
            .sheet(isPresented: $showingTopicManager) {
                TopicManagerSheet(words: words)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }
}

struct WordRow: View {
    let word: Word
    @Environment(\.locale) private var locale
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(word.term)
                        .font(AppFont.headword(19))
                        .foregroundStyle(Palette.textPrimary)
                    Text(localizedWordPartOfSpeech(word, locale: locale))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Palette.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Palette.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
                    TagLabel(text: "CEFR \(word.level)")
                }
                Text(word.localizedMeaning)
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if word.isFavorite {
                FavoriteMark(isSelected: true)
            }
            Circle()
                .fill(word.status.color)
                .frame(width: 9, height: 9)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(isHovered ? Palette.surfaceMuted : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        .scaleEffect(isHovered ? 1.008 : 1)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onHover { isHovered = $0 }
    }
}
