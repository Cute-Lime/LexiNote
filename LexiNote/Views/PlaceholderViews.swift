import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import TipKit

/// 查詢分頁（下一階段加入 AI 查詞與翻譯）
struct LookupPlaceholderView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "AI 查詞與翻譯",
                systemImage: "magnifyingglass",
                description: Text("輸入單字、片語或句子，取得意思與用法。下一階段加入。")
            )
            .appBackground()
            .navigationTitle("查詢")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// 我的分頁：先提供本機個人化設定，登入與雲端同步之後再接入。
struct ProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(AuthSession.self) private var authSession
    @AppStorage("profileNickname") private var nickname = ""
    @AppStorage("profileLevel") private var profileLevel = "B1"
    @AppStorage("profileInterests") private var profileInterestsJSON = "[]"
    @AppStorage("dailyGoal") private var dailyGoal = 10
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("quizCompletedCount") private var quizCompletedCount = 0
    @AppStorage("aiBackend") private var backendRawValue = AIBackend.local.rawValue
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("interfaceLanguage") private var interfaceLanguage = "zh-Hant"
    @AppStorage("profileAvatarData") private var profileAvatarData = ""
    @State private var groqAPIKey = GroqAIService.loadAPIKey() ?? ""
    @State private var keySaveMessage: String?
    @State private var showingResetConfirmation = false
    @State private var showingProfileResetConfirmation = false
    @State private var showingTopicManager = false
    @State private var showingInterestPicker = false
    @State private var draftInterests: Set<String> = []
    @State private var avatarItem: PhotosPickerItem?
    @State private var avatarCropDraft: AvatarCropDraft?
    @State private var showingAvatarActions = false
    @State private var showingPhotoPicker = false
    @State private var tipResetMessage: LocalizedStringKey?
    @Query private var storedWords: [Word]

    private var words: [Word] { storedWords.filter(authSession.canAccess) }
    private var learningWordCount: Int { words.filter { $0.status == .learning }.count }
    private var masteredWordCount: Int { words.filter { $0.status == .mastered }.count }
    private var selectedInterestSummary: String {
        selectedInterestTopics.sorted()
            .map { localizedTopicName($0, locale: locale) }
            .joined(separator: locale.identifier.lowercased().hasPrefix("en") ? ", " : "、")
    }

    var body: some View {
        NavigationStack {
            profileWithAvatarHandling
        }
    }

    private var profileList: some View {
        List {
            headerSection
            summarySection
            appearanceSection
            personalLearningSection
            aiSection
            topicSection
            localDataSection
            accountSection
        }
            .scrollContentBackground(.hidden)
            .appBackground()
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
    }

    private var profileWithResetDialogs: some View {
        profileList
            .confirmationDialog(
                "確定要重置本機資料嗎？",
                isPresented: $showingResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("重置並重新載入", role: .destructive) {
                    StarterPack.resetLocalData(context: modelContext)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("這項操作無法復原，但不會影響 Groq API Key。")
            }
            .confirmationDialog(
                "確定要清除個人資料嗎？",
                isPresented: $showingProfileResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("清除並重新開始", role: .destructive) {
                    resetProfileData()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("App 會回到首次開啟流程，但不會刪除內建單字或學習紀錄。")
            }
    }

    private var profileWithSheets: some View {
        profileWithResetDialogs
            .sheet(isPresented: $showingTopicManager) {
                TopicManagerSheet(words: words)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingInterestPicker) {
                InterestPickerSheet(
                    selectedTopics: $draftInterests,
                    storedTopicsJSON: $profileInterestsJSON
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $avatarCropDraft) { draft in
                AvatarCropSheet(image: draft.image) { data in
                    profileAvatarData = data.base64EncodedString()
                }
                .presentationDragIndicator(.visible)
            }
    }

    private var profileWithAvatarHandling: some View {
        profileWithSheets
            .confirmationDialog("頭像", isPresented: $showingAvatarActions) {
                Button("更換圖片") { showingPhotoPicker = true }
                if !profileAvatarData.isEmpty {
                    Button("移除頭像", role: .destructive) { profileAvatarData = "" }
                }
                Button("取消", role: .cancel) {}
            }
            .photosPicker(isPresented: $showingPhotoPicker, selection: $avatarItem, matching: .images)
            .onChange(of: avatarItem) { _, item in
                guard let item else { return }
                Task { @MainActor in
                    defer { avatarItem = nil }
                    guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                    let prepared = await Task.detached(priority: .userInitiated) {
                        AvatarCropDraft.preparedImage(from: data)
                    }.value
                    guard let prepared else { return }

                    if showingPhotoPicker {
                        showingPhotoPicker = false
                    }
                    // 等系統相簿收合動畫完成再開啟裁切 sheet，避免首次開啟被系統轉場衝突吃掉或顯示空白
                    try? await Task.sleep(for: .milliseconds(300))
                    avatarCropDraft = AvatarCropDraft(image: prepared)
                }
            }
            .onDisappear {
                guard let userID = authSession.user?.uid else { return }
                Task { try? await CloudSyncService.saveProfile(userID: userID) }
            }
    }

    private var headerSection: some View {
        Section {
            profileHeader
                .popoverTip(LexiTips.Profile(), arrowEdge: .top)
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        .listRowBackground(Palette.surface)
    }

    private var summarySection: some View {
        Section("學習摘要") {
            learningSummaryView
        }
        .listRowBackground(Palette.surface)
    }

    private var appearanceSection: some View {
        Section("外觀與語言") {
            Picker("顯示模式", selection: $appearanceMode) {
                Text("跟隨系統").tag("system")
                Text("淺色").tag("light")
                Text("深色").tag("dark")
            }

            Picker("App 語言", selection: $interfaceLanguage) {
                Text("繁體中文").tag("zh-Hant")
                Text("English").tag("en")
                Text("跟隨系統").tag("system")
            }

            Button("重置教學提示") {
                LexiTipConfiguration.requestResetOnNextLaunch()
                tipResetMessage = "下次開啟 App 時會重新顯示教學提示。"
            }

            if let tipResetMessage {
                Text(tipResetMessage)
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .listRowBackground(Palette.surface)
    }

    private var aiSection: some View {
        Section("AI 設定") {
            Picker("AI 來源", selection: $backendRawValue) {
                ForEach(AIBackend.allCases) { item in
                    Text(item.title).tag(item.rawValue)
                }
            }

            if backendRawValue == AIBackend.groq.rawValue {
                SecureField("Groq API Key（gsk_...）", text: $groqAPIKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                HStack(spacing: 10) {
                    Button("儲存 Key") {
                        do {
                            try GroqAIService.saveAPIKey(groqAPIKey)
                            keySaveMessage = "API Key 已儲存"
                        } catch {
                            keySaveMessage = error.localizedDescription
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(groqAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("清除") {
                        GroqAIService.removeAPIKey()
                        groqAPIKey = ""
                        keySaveMessage = "API Key 已清除"
                    }
                    .buttonStyle(.bordered)
                }

                if let keySaveMessage {
                    Text(keySaveMessage)
                        .font(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }

                Text("Groq Cloud 需要網路連線；API Key 只會儲存在本機 Keychain。")
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .listRowBackground(Palette.surface)
    }

    private var topicSection: some View {
        Section("主題分類") {
            Button {
                showingTopicManager = true
            } label: {
                Label("管理主題分類", systemImage: "folder.badge.gearshape")
            }
        }
        .listRowBackground(Palette.surface)
    }

    private var localDataSection: some View {
        Section("本機資料") {
            Button("重置單字本與學習紀錄", role: .destructive) {
                showingResetConfirmation = true
            }
            Text("會刪除目前的單字、收藏與學習紀錄，並重新載入內建單字包。Groq API Key 不會被刪除。")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
        .listRowBackground(Palette.surface)
    }

    private var profileHeader: some View {
        HStack(spacing: 14) {
            Button {
                if profileAvatarData.isEmpty {
                    showingPhotoPicker = true
                } else {
                    showingAvatarActions = true
                }
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        if let data = Data(base64Encoded: profileAvatarData),
                           let image = UIImage(data: data) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Circle()
                                .fill(Palette.primary.opacity(0.14))
                            Text(nickname.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init) ?? "我")
                                .font(AppFont.number(26))
                                .foregroundStyle(Palette.primary)
                        }
                    }
                    .frame(width: 58, height: 58)
                    .clipShape(Circle())

                    Circle()
                        .fill(Palette.primary)
                        .frame(width: 21, height: 21)
                        .overlay {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .offset(x: 2, y: 2)
                }
                .frame(width: 64, height: 64)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                TextField("你的暱稱", text: $nickname)
                    .textContentType(.nickname)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Palette.textPrimary)
            }
        }
    }

    private func profileStat(title: LocalizedStringKey, value: String, symbol: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol)
                    .foregroundStyle(Palette.primary)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            Text(value)
                .font(AppFont.number(20))
                .foregroundStyle(Palette.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: 42, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accountIdentityView: some View {
        HStack(spacing: 10) {
            if authSession.isGoogleUser {
                Image("GoogleMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            } else {
                Image(systemName: "envelope.fill")
                    .foregroundStyle(Palette.primary)
                    .frame(width: 20, height: 20)
            }
            Text(authSession.accountEmail)
                .foregroundStyle(Palette.textSecondary)
        }
    }

    private var learningSummaryView: some View {
        HStack {
            profileStat(title: "單字總數", value: "\(words.count)", symbol: "books.vertical")
            Spacer()
            profileStat(title: "學習中", value: "\(learningWordCount)", symbol: "book")
            Spacer()
            profileStat(title: "已熟悉", value: "\(masteredWordCount)", symbol: "checkmark.circle")
        }
    }

    private var accountSection: some View {
        Section("帳號") {
            if authSession.user != nil {
                accountIdentityView
                Button("登出", role: .destructive) { authSession.signOut() }
            }
            Button("清除個人資料並重新開始", role: .destructive) {
                showingProfileResetConfirmation = true
            }
            Text("這會清除暱稱、程度、每日目標、興趣與導覽狀態，但不會刪除內建單字、學習紀錄或 API Key。")
                .font(.caption)
                .foregroundStyle(Palette.textSecondary)
        }
        .listRowBackground(Palette.surface)
    }

    private var personalLearningSection: some View {
        Section("個人化學習") {
            Picker("目前程度", selection: $profileLevel) {
                ForEach(["A1", "A2", "B1", "B2", "C1", "C2"], id: \.self) { level in
                    Text(level).tag(level)
                }
            }
            Stepper("每日目標 \(dailyGoal) 個單字", value: $dailyGoal, in: 5...100, step: 1)
            Button {
                draftInterests = selectedInterestTopics
                showingInterestPicker = true
            } label: {
                HStack {
                    Label("感興趣的主題", systemImage: "square.grid.2x2")
                    Spacer()
                    Text(selectedInterestTopics.isEmpty ? "尚未選擇" : "已選 \(selectedInterestTopics.count) 個")
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            if !selectedInterestTopics.isEmpty {
                Text(selectedInterestSummary)
                    .font(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        .listRowBackground(Palette.surface)
    }

    private var selectedInterestTopics: Set<String> {
        get {
            guard let data = profileInterestsJSON.data(using: .utf8),
                  let topics = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return Set(topics.map { TopicTaxonomy.canonicalTopic(for: $0) })
        }
        set {
            let topics = Set(newValue.map { TopicTaxonomy.canonicalTopic(for: $0) }).sorted()
            guard let data = try? JSONEncoder().encode(topics),
                  let json = String(data: data, encoding: .utf8) else { return }
            profileInterestsJSON = json
        }
    }

    private func resetProfileData() {
        nickname = ""
        profileLevel = "B1"
        dailyGoal = 10
        profileInterestsJSON = "[]"
        quizCompletedCount = 0
        hasCompletedOnboarding = false
        appearanceMode = "system"
        interfaceLanguage = "zh-Hant"
        profileAvatarData = ""
    }
}

private struct AvatarCropDraft: Identifiable {
    let id = UUID()
    let image: UIImage

    nonisolated static func preparedImage(from data: Data, maxDimension: CGFloat = 1200) -> UIImage? {
        guard let rawImage = UIImage(data: data) else { return nil }
        let size = rawImage.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        if rawImage.imageOrientation == .up && scale == 1 {
            return rawImage
        }
        let targetSize = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            rawImage.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

private struct AvatarCropSheet: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let onSave: (Data) -> Void
    @State private var offset: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var lastOffset: CGSize = .zero
    @State private var lastScale: CGFloat = 1

    private let canvasSize: CGFloat = 260

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(scale)
                    .offset(offset)
                    .frame(width: canvasSize, height: canvasSize)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Palette.primary, lineWidth: 2))
                    .contentShape(Circle())
                    .gesture(
                        DragGesture()
                            .onChanged { value in offset = CGSize(width: lastOffset.width + value.translation.width, height: lastOffset.height + value.translation.height) }
                            .onEnded { _ in lastOffset = offset }
                    )
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in scale = min(max(lastScale * value.magnification, 1), 4) }
                            .onEnded { _ in lastScale = scale }
                    )

                Text("拖移圖片，或用雙指縮放")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appBackground()
            .navigationTitle("調整頭像")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("使用") {
                        onSave(croppedData())
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar(.visible, for: .navigationBar)
        }
    }

    private func croppedData() -> Data {
        guard let cgImage = image.cgImage else { return image.jpegData(compressionQuality: 0.85) ?? Data() }
        let width = CGFloat(cgImage.width)
        let height = CGFloat(cgImage.height)
        let fillScale = max(canvasSize / width, canvasSize / height) * scale
        let cropWidth = canvasSize / fillScale
        let cropHeight = canvasSize / fillScale
        let centerX = width / 2 - offset.width / fillScale
        let centerY = height / 2 - offset.height / fillScale
        let originX = min(max(centerX - cropWidth / 2, 0), width - cropWidth)
        let originY = min(max(centerY - cropHeight / 2, 0), height - cropHeight)
        let rect = CGRect(x: originX, y: originY, width: cropWidth, height: cropHeight).integral
        guard let cropped = cgImage.cropping(to: rect) else { return image.jpegData(compressionQuality: 0.85) ?? Data() }
        return UIImage(cgImage: cropped).jpegData(compressionQuality: 0.85) ?? Data()
    }
}

private struct InterestPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Binding var selectedTopics: Set<String>
    @Binding var storedTopicsJSON: String
    @State private var searchText = ""

    private var filteredTopics: [String] {
        let topics = TopicTaxonomy.builtInTopics
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return topics }
        return topics.filter {
            $0.localizedCaseInsensitiveContains(query)
                || TopicTaxonomy.englishTopic(for: $0).localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("選擇你感興趣的主題") {
                    ForEach(filteredTopics, id: \.self) { topic in
                        Button {
                            if selectedTopics.contains(topic) {
                                selectedTopics.remove(topic)
                            } else {
                                selectedTopics.insert(topic)
                            }
                        } label: {
                            HStack {
                                Text(localizedTopicName(topic, locale: locale))
                                    .foregroundStyle(Palette.textPrimary)
                                Spacer()
                                if selectedTopics.contains(topic) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Palette.primary)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "搜尋主題")
            .navigationTitle("感興趣的主題")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("儲存") {
                        let topics = selectedTopics.sorted()
                        if let data = try? JSONEncoder().encode(topics),
                           let json = String(data: data, encoding: .utf8) {
                            storedTopicsJSON = json
                        }
                        dismiss()
                    }
                        .fontWeight(.semibold)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar(.visible, for: .navigationBar)
        }
    }
}

struct TopicManagerSheet: View {
    let words: [Word]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var newTopic = ""
    @State private var customTopics = TopicTaxonomy.customTopics

    var body: some View {
        NavigationStack {
            List {
                Section("新增自訂主題") {
                    HStack {
                        TextField("例如：藝術", text: $newTopic)
                        Button("新增") {
                            let topic = newTopic.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !topic.isEmpty else { return }
                            TopicTaxonomy.addCustomTopic(topic)
                            customTopics = TopicTaxonomy.customTopics
                            newTopic = ""
                        }
                        .disabled(newTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("內建主題") {
                    ForEach(TopicTaxonomy.builtInTopics, id: \.self) { topic in
                        Text(localizedTopicName(topic, locale: locale))
                            .foregroundStyle(Palette.textSecondary)
                    }
                }

                Section {
                    if customTopics.isEmpty {
                        Text("目前沒有自訂主題")
                            .foregroundStyle(Palette.textSecondary)
                    } else {
                        ForEach(customTopics, id: \.self) { topic in
                            Text(localizedTopicName(topic, locale: locale))
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                TopicTaxonomy.removeCustomTopic(customTopics[index], words: words)
                            }
                            modelContext.scheduleDeferredSave()
                            customTopics = TopicTaxonomy.customTopics
                        }
                    }
                } header: {
                    Text("自訂與 AI 主題")
                } footer: {
                    Text("「其他」只會在沒有任何可辨識主題時使用，不會出現在主題選項中。")
                    Text("自訂主題可向右滑動刪除。")
                }
            }
            .navigationTitle("主題分類")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar(.visible, for: .navigationBar)
        }
    }
}
