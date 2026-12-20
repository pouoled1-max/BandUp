import SwiftUI
import Observation

@main
struct BandUpApp: App {
    @State private var content: ContentStore
    @State private var progress: ProgressStore
    @State private var app = AppState()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let content = ContentStore()
        let demo = Screenshot.current != nil
        let store = ProgressStore(demo: demo)
        if demo { store.seedDemo(content: content) }
        _content = State(initialValue: content)
        _progress = State(initialValue: store)
        VoiceLibrary.warmUp()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(content)
                .environment(progress)
                .environment(app)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        progress.ensureTodayPlan(content: content)
                        progress.refreshReminders()
                    case .background:
                        progress.saveNow()
                    default:
                        break
                    }
                }
        }
    }
}

// MARK: - Navigation

@Observable
final class AppState {
    enum Tab: Hashable { case today, practice, progress, words }
    var tab: Tab = .today
    var todayPath: [Route] = []
    var practicePath: [Route] = []
    var progressPath: [Route] = []
    var wordsPath: [Route] = []
    var showDriving = false
}

enum Route: Hashable {
    case reading(String)
    case listening(String)
    case writing(String)
    case speakingPart1(String)
    case speakingPart2(String)
    case wordReview
    case wordList
    case dictation
    case mistakes
    case history
    case settings

    static func forStep(_ step: PlanStep) -> Route? {
        switch step.kind {
        case .words: return .wordReview
        case .reading: return step.itemId.map(Route.reading)
        case .listening: return step.itemId.map(Route.listening)
        case .writing: return step.itemId.map(Route.writing)
        case .speaking:
            guard let id = step.itemId else { return nil }
            return id.hasPrefix("p1") ? .speakingPart1(id) : .speakingPart2(id)
        }
    }
}

struct RouteView: View {
    let route: Route
    @Environment(ContentStore.self) private var content

    var body: some View {
        switch route {
        case .reading(let id):
            if let p = content.passage(id) { ReadingSessionView(passage: p) } else { missing }
        case .listening(let id):
            if let p = content.part(id) { ListeningSessionView(part: p) } else { missing }
        case .writing(let id):
            if let t = content.task(id) { WritingView(task: t) } else { missing }
        case .speakingPart1(let id):
            if let t = content.topic(id) { SpeakingPart1View(topic: t) } else { missing }
        case .speakingPart2(let id):
            if let c = content.card(id) { SpeakingPart2View(card: c) } else { missing }
        case .wordReview: WordReviewView()
        case .wordList: WordListView()
        case .dictation: DictationView()
        case .mistakes: MistakesView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }

    private var missing: some View {
        ContentUnavailableView("Not found", systemImage: "questionmark.folder", description: Text("This item is no longer in the app."))
    }
}

extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0) }
    }
}

// MARK: - Root

struct RootView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress
    @Environment(AppState.self) private var app
    @State private var showOnboarding = false

    var body: some View {
        @Bindable var app = app
        Group {
            if let error = content.loadError {
                ContentUnavailableView("Content could not load", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                TabView(selection: $app.tab) {
                    NavigationStack(path: $app.todayPath) { TodayView().withRoutes() }
                        .tabItem { Label("Today", systemImage: "sun.max") }
                        .tag(AppState.Tab.today)
                    NavigationStack(path: $app.practicePath) { PracticeView().withRoutes() }
                        .tabItem { Label("Practice", systemImage: "square.grid.2x2") }
                        .tag(AppState.Tab.practice)
                    NavigationStack(path: $app.progressPath) { ProgressTabView().withRoutes() }
                        .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                        .tag(AppState.Tab.progress)
                    NavigationStack(path: $app.wordsPath) { WordsView().withRoutes() }
                        .tabItem { Label("Words", systemImage: "rectangle.stack") }
                        .tag(AppState.Tab.words)
                }
            }
        }
        .fullScreenCover(isPresented: $app.showDriving) { DrivingView() }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView { showOnboarding = false }
                .interactiveDismissDisabled()
        }
        .onAppear {
            progress.ensureTodayPlan(content: content)
            if let shot = Screenshot.current {
                Screenshot.apply(shot, app: app, content: content) { showOnboarding = true }
            } else if !progress.settings.onboarded {
                showOnboarding = true
            }
        }
    }
}

// MARK: - Simulator screenshots

/// `-screenshot <screen>` launch argument: opens a screen with demo data. Used only by the build server.
enum Screenshot {
    static var current: String? { UserDefaults.standard.string(forKey: "screenshot") }

    static func apply(_ shot: String, app: AppState, content: ContentStore, onboarding: () -> Void) {
        switch shot {
        case "practice": app.tab = .practice
        case "reading", "reading-review":
            app.tab = .practice
            if let p = content.reading.first { app.practicePath = [.reading(p.id)] }
        case "listening":
            app.tab = .practice
            if let p = content.listening.first { app.practicePath = [.listening(p.id)] }
        case "writing":
            app.tab = .practice
            if let t = content.writing.first(where: { $0.task == 2 }) { app.practicePath = [.writing(t.id)] }
        case "writing-task1":
            app.tab = .practice
            if let t = content.writing.first(where: { $0.task == 1 }) { app.practicePath = [.writing(t.id)] }
        case "speaking":
            app.tab = .practice
            if let c = content.speaking.part2.first { app.practicePath = [.speakingPart2(c.id)] }
        case "words": app.tab = .words
        case "words-card":
            app.tab = .words
            app.wordsPath = [.wordReview]
        case "progress": app.tab = .progress
        case "settings":
            app.tab = .progress
            app.progressPath = [.settings]
        case "driving": app.showDriving = true
        case "onboarding": onboarding()
        default: app.tab = .today
        }
    }
}
