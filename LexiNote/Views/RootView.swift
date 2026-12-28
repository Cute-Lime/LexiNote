import SwiftUI
import SwiftData
import TipKit

enum AppTab: Hashable {
    case today, lookup, words, profile
}

/// 四個分頁：iPhone 在下方，iPad 在上方並可展開側邊欄
struct RootView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("interfaceLanguage") private var interfaceLanguage = "zh-Hant"
    @State private var authSession = AuthSession()
    @State private var selectedTab: AppTab = .today
    @State private var wordListFilter: WordFilter = .all
    @State private var showingLearning = false
    @State private var showingQuiz = false
    @State private var showingLaunchScreen = true

    var body: some View {
        Group {
            if showingLaunchScreen {
                LaunchScreenView()
            } else if authSession.isLoading {
                ProgressView("準備登入…")
                    .tint(Palette.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .appBackground()
            } else if !authSession.isSignedIn {
                AuthView()
            } else if !hasCompletedOnboarding {
                OnboardingView()
            } else {
                mainTabView
            }
        }
        .task {
            StarterPack.seedIfNeeded(context: context)
            try? await Task.sleep(for: .seconds(1.1))
            showingLaunchScreen = false
        }
        .task(id: authSession.user?.uid) {
            guard let userID = authSession.user?.uid else { return }

            do {
                try await CloudSyncService.sync(userID: userID, context: context)
            } catch {
                // 登入不應因為暫時無法連線而失敗；下次登入或重新開啟 App 會再同步。
                print("Cloud sync failed: \(error.localizedDescription)")
            }
        }
        .environment(authSession)
        .environment(\.locale, appLocale)
        .preferredColorScheme(selectedColorScheme)
        .onOpenURL { url in
            _ = authSession.handleOpenURL(url)
        }
        // 重置個人資料（回到引導流程）或登出時，下次進入主畫面都要從「今日」開始
        .onChange(of: hasCompletedOnboarding) { _, completed in
            if !completed { resetNavigation() }
        }
        .onChange(of: authSession.isSignedIn) { _, signedIn in
            if !signedIn { resetNavigation() }
        }
    }

    /// 回到初始狀態：今日分頁、單字本不篩選、關閉學習與測驗
    private func resetNavigation() {
        selectedTab = .today
        wordListFilter = .all
        showingLearning = false
        showingQuiz = false
    }

    private var selectedColorScheme: ColorScheme? {
        switch appearanceMode {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    private var appLocale: Locale {
        switch interfaceLanguage {
        case "en":
            return Locale(identifier: "en")
        case "system":
            let systemLanguage = Locale.preferredLanguages.first ?? "zh-Hant"
            return systemLanguage.lowercased().hasPrefix("en")
                ? Locale(identifier: "en")
                : Locale(identifier: "zh-Hant")
        default:
            return Locale(identifier: "zh-Hant")
        }
    }

    private var mainTabView: some View {
        TabView(selection: $selectedTab) {
            Tab("今日", systemImage: "sun.max", value: AppTab.today) {
                TodayView(
                    onStartLearning: {
                        showingLearning = true
                    },
                    onStartQuiz: {
                        showingQuiz = true
                    }
                )
            }
            Tab("查詢", systemImage: "magnifyingglass", value: AppTab.lookup) {
                LookupView()
            }
            Tab("單字本", systemImage: "books.vertical", value: AppTab.words) {
                WordListView(filter: $wordListFilter)
            }
            Tab("我的", systemImage: "person.crop.circle", value: AppTab.profile) {
                ProfileView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tint(Palette.primary)
        .fullScreenCover(isPresented: $showingLearning) {
            LearningView()
        }
        .fullScreenCover(isPresented: $showingQuiz) {
            QuizView()
        }
    }
}

#Preview("Light") {
    RootView().modelContainer(for: [Word.self, StudyLog.self], inMemory: true)
}

#Preview("Dark") {
    RootView()
        .modelContainer(for: [Word.self, StudyLog.self], inMemory: true)
        .preferredColorScheme(.dark)
}
