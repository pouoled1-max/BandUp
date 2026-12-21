import SwiftUI
import Combine
import Observation
import UIKit

@main
struct BandUpApp: App {
    @State private var content: ContentStore
    @State private var progress: ProgressStore
    @State private var app = AppState.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let content = ContentStore()
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let store = ProgressStore(demo: Screenshot.current != nil || testing)
        if Screenshot.current != nil { DemoData.seed(store, content: content) }
        _content = State(initialValue: content)
        _progress = State(initialValue: store)
        VoiceLibrary.warmUp()
        Reminders.showWhileOpen()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(content)
                .environment(progress)
                .environment(app)
                .tint(.accentColor)
                .toggleStyle(SwitchToggleStyle(tint: .accentColor))
                .onOpenURL { app.open(url: $0) }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        progress.returnedToApp()
                        refreshDay()
                    case .background:
                        if !SpeechPlayer.shared.isPlaying && !Recorder.isCapturing { progress.leftApp() }
                        progress.saveNow()
                        WidgetBridge.update(progress: progress, content: content)
                    default:
                        break
                    }
                }
                // Midnight or a new time zone while the app is open.
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshDay() }
        }
    }

    private func refreshDay() {
        progress.ensurePlan(content.catalog)
        progress.refreshReminders()
        WidgetBridge.update(progress: progress, content: content)
    }
}

// MARK: - Navigation

@Observable
final class AppState {
    static let shared = AppState()

    enum Tab: Hashable { case today, practice, words, progress }
    enum Shortcut: String { case today, listen, speak, words }

    var tab: Tab = .today
    var todayPath: [Route] = []
    var practicePath: [Route] = []
    var progressPath: [Route] = []
    var wordsPath: [Route] = []
    /// Set to open the audio player with a round already playing.
    var audio: AudioRequest?

    struct AudioRequest: Identifiable, Equatable {
        let id = UUID()
        var mix: DrivingMix
        var autoplay: Bool
    }

    private var openPath: [Route] {
        switch tab {
        case .today: return todayPath
        case .practice: return practicePath
        case .words: return wordsPath
        case .progress: return progressPath
        }
    }

    /// Opens a screen on top of the current tab.
    func push(_ route: Route) {
        switch tab {
        case .today: todayPath.append(route)
        case .practice: practicePath.append(route)
        case .words: wordsPath.append(route)
        case .progress: progressPath.append(route)
        }
    }

    func open(url: URL) {
        guard url.scheme == "bandup", let s = Shortcut(rawValue: url.host ?? "") else { return }
        open(s)
    }

    func open(_ shortcut: Shortcut) {
        switch shortcut {
        case .today:
            // Tapping the widget is also a way back into the app, so a test or an audio round in progress stays open.
            if audio == nil && openPath.isEmpty { tab = .today }
        case .listen: audio = AudioRequest(mix: .listening, autoplay: true)
        case .speak: audio = AudioRequest(mix: .speaking, autoplay: true)
        case .words: audio = nil; tab = .words; wordsPath = [.wordReview]
        }
    }
}

enum Route: Hashable {
    case skill(Skill)
    case reading(String)
    case listening(String)
    case writing(String)
    case revisions(String)
    case revision(UUID)
    case speakingPart1(String)
    case speakingPart2(String)
    case quickSpeaking
    case speakingLogs
    case speakingLog(UUID)
    case wordReview
    case wordList
    case wordQuiz
    case dictation
    case mistakes
    case history
    case week
    case report
    case settings
    case aiSettings
    case widgetHelp

    static func forStep(_ step: PlanStep) -> Route {
        switch step.kind {
        case .words: return .wordReview
        case .dictation: return .dictation
        case .mistakes: return .mistakes
        case .reading: return step.itemId.map(Route.reading) ?? .skill(.reading)
        case .listening: return step.itemId.map(Route.listening) ?? .skill(.listening)
        case .writing: return step.itemId.map(Route.writing) ?? .skill(.writing)
        case .speaking:
            guard let id = step.itemId else { return .skill(.speaking) }
            return id.hasPrefix("p1") ? .speakingPart1(id) : .speakingPart2(id)
        }
    }
}

struct RouteView: View {
    let route: Route
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        switch route {
        case .skill(let s): SkillView(skill: s)
        case .reading(let id):
            if let p = content.passage(id) { ReadingSessionView(passage: p) } else { missing }
        case .listening(let id):
            if let p = content.part(id) { ListeningSessionView(part: p) } else { missing }
        case .writing(let id):
            if let t = content.task(id) { WritingView(task: t) } else { missing }
        case .revisions(let id):
            if let t = content.task(id) { RevisionsView(task: t) } else { missing }
        case .revision(let id):
            if let r = progress.data.revisions.first(where: { $0.id == id }), let t = content.task(r.taskId) {
                RevisionView(task: t, revisionId: id)
            } else { missing }
        case .speakingPart1(let id):
            if let t = content.topic(id) { SpeakingPart1View(topic: t) } else { missing }
        case .speakingPart2(let id):
            if let c = content.card(id) { SpeakingPart2View(card: c) } else { missing }
        case .quickSpeaking: QuickSpeakingView()
        case .speakingLogs: SpeakingLogsView()
        case .speakingLog(let id): SpeakingLogView(logId: id)
        case .wordReview: WordReviewView()
        case .wordList: WordListView()
        case .wordQuiz: WordQuizView()
        case .dictation: DictationView()
        case .mistakes: MistakesView()
        case .history: HistoryView()
        case .week: WeekPlanView()
        case .report: WeeklyReportView()
        case .settings: SettingsView()
        case .aiSettings: AISettingsView()
        case .widgetHelp: WidgetHelpView()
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
    @State private var showSetup = false

    var body: some View {
        @Bindable var app = app
        Group {
            if let error = content.loadError {
                ContentUnavailableView("Content could not load", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                tabs
            }
        }
        .fullScreenCover(item: $app.audio) { DrivingView(request: $0) }
        .fullScreenCover(isPresented: $showSetup) { SetupView { showSetup = false } }
        .alert("Storage", isPresented: Binding(get: { progress.storageNotice != nil }, set: { if !$0 { progress.storageNotice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(progress.storageNotice ?? "") }
        .onAppear {
            progress.ensurePlan(content.catalog)
            WidgetBridge.update(progress: progress, content: content)
            if let shot = Screenshot.current {
                Screenshot.apply(shot, app: app, content: content, progress: progress) { showSetup = true }
            } else if progress.settings.setupVersion < 2 {
                showSetup = true
            }
        }
    }

    private var tabs: some View {
        @Bindable var app = app
        return TabView(selection: $app.tab) {
            NavigationStack(path: $app.todayPath) { TodayView().withRoutes() }
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(AppState.Tab.today)
            NavigationStack(path: $app.practicePath) { PracticeView().withRoutes() }
                .tabItem { Label("Practice", systemImage: "square.grid.2x2") }
                .tag(AppState.Tab.practice)
            NavigationStack(path: $app.wordsPath) { WordsView().withRoutes() }
                .tabItem { Label("Words", systemImage: "rectangle.stack") }
                .tag(AppState.Tab.words)
            NavigationStack(path: $app.progressPath) { ProgressTabView().withRoutes() }
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppState.Tab.progress)
        }
    }
}
