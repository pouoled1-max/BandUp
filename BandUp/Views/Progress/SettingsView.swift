import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import Security
import WidgetKit

struct SettingsView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    @State private var exporting = false
    @State private var importing = false
    @State private var importError: String?
    @State private var importDone = false
    @State private var voicesVersion = 0
    @State private var showSetup = false

    var body: some View {
        Form {
            Section {
                MinutesPicker(minutes: planned(\.sessionMinutes))
                    .onChange(of: progress.settings.sessionMinutes) { _, value in matchTimes(value) }
                Toggle("More time as the exam gets closer", isOn: planned(\.autoIncrease))
                Stepper("New words a day: \(progress.settings.newWordsPerDay)", value: progress.setting(\.newWordsPerDay), in: 0...40, step: 5)
            } header: {
                Text("Minutes each day")
            } footer: {
                Text(DailyTime.describe(Planner.minutes(daily: progress.settings.sessionMinutes, phase: progress.phase, autoIncrease: progress.settings.autoIncrease))
                     + " You're in the \(progress.phase.title.lowercased()) phase.")
            }

            Section {
                Toggle("Practice reminders", isOn: progress.setting(\.reminderEnabled))
                if progress.settings.reminderEnabled {
                    ForEach(progress.settings.practiceTimes.indices, id: \.self) { i in
                        DatePicker(progress.settings.practiceTimes.count == 1 ? "Time" : "Batch \(i + 1)", selection: MinuteOfDay.binding(time(i)), displayedComponents: .hourAndMinute)
                    }
                    Toggle("Protect my streak in the evening", isOn: progress.setting(\.streakNudge))
                }
            } header: {
                Text("Reminders")
            } footer: {
                Text("If reminders don't arrive, allow notifications for BandUp in the iPhone Settings app.")
            }

            Section("Goal") {
                bandPicker("Target overall", \.targetBand)
                bandPicker("No skill below", \.minimumSkillBand)
                bandPicker("Minimum I need", \.requiredBand)
                Toggle("Exam date", isOn: planned(\.hasExamDate))
                if progress.settings.hasExamDate {
                    DatePicker("Date", selection: planned(\.examDate), displayedComponents: .date)
                }
                Button("Do the placement check again") { showSetup = true }
            }

            Section {
                NavigationLink(value: Route.aiSettings) { Label("AI feedback", systemImage: "sparkles") }
                NavigationLink(value: Route.widgetHelp) { Label("Home Screen widget", systemImage: "square.grid.2x2") }
            }

            Section {
                Picker("Practice speed", selection: progress.setting(\.speechRate)) {
                    ForEach([0.75, 0.9, 1.0, 1.1, 1.25], id: \.self) { Text(PlayerBar.rateLabel($0)).tag($0) }
                }
                ForEach(VoiceLibrary.accents.prefix(4)) { accent in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(accent.name)
                            Text(qualityText(accent.language)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Test") {
                            SpeechPlayer.shared.speakNow("Good morning. Could you tell me your full name, please?", voice: "\(accent.id)-f")
                        }
                        .buttonStyle(.bordered)
                    }
                    .id("\(accent.id)-\(voicesVersion)")
                }
                Button("I downloaded new voices") {
                    VoiceLibrary.shared.reset()
                    voicesVersion += 1
                }
            } header: {
                Text("Voices")
            } footer: {
                Text("For natural Listening audio, download Enhanced or Premium English voices: Settings › Accessibility › Spoken Content › Voices › English (UK, Australia, US, Ireland). BandUp uses the best voice you have.")
            }

            Section {
                Button("Export backup file") { exporting = true }
                Button("Restore from backup file") { importing = true }
                if let last = progress.data.lastExport {
                    LabeledContent("Last export", value: last.formatted(date: .abbreviated, time: .shortened))
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("Your progress is stored only on this iPhone. Keep this app installed and let SideStore refresh it, and export a backup to iCloud Drive now and then. Weekly copies are also kept in Files › On My iPhone › BandUp › Backups.")
            }

            Section("About") {
                LabeledContent("Version", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") (build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"))")
                LabeledContent("Reading passages", value: "\(content.reading.count)")
                LabeledContent("Listening parts", value: "\(content.listening.count)")
                LabeledContent("Writing tasks", value: "\(content.writing.count)")
                LabeledContent("Speaking sets", value: "\(content.speaking.part1.count + content.speaking.part2.count)")
                LabeledContent("Words", value: "\(content.vocab.count)")
                Text("All practice material was written for BandUp in the style of the test. It isn't official IELTS material.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showSetup) { SetupView { showSetup = false } }
        .fileExporter(isPresented: $exporting, document: BackupDocument(data: progress.exportData()),
                      contentType: .json, defaultFilename: "BandUp-backup-\(Day.key(Date()))") { result in
            if case .success = result { progress.markExported() }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    let raw = try Data(contentsOf: url)
                    try progress.importData(raw)
                    progress.ensurePlan(content.catalog)
                    importDone = true
                } catch {
                    importError = "This file isn't a BandUp backup."
                }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
        .alert("Backup restored", isPresented: $importDone) { Button("OK", role: .cancel) {} }
        .alert("Couldn't restore", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(importError ?? "") }
    }

    /// Settings that change the plan rebuild it straight away.
    private func planned<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { progress.settings[keyPath: keyPath] }, set: { value in
            progress.update { $0.settings[keyPath: keyPath] = value }
            progress.rebuildPlan(content.catalog)
        })
    }

    private func bandPicker(_ title: String, _ keyPath: WritableKeyPath<AppSettings, Double>) -> some View {
        Picker(title, selection: planned(keyPath)) {
            ForEach(Bands.scale.filter { $0 >= 5 }, id: \.self) { Text(Bands.format($0)).tag($0) }
        }
    }

    private func time(_ i: Int) -> Binding<Int> {
        Binding(get: { progress.settings.practiceTimes.indices.contains(i) ? progress.settings.practiceTimes[i] : 20 * 60 },
                set: { value in
                    progress.update { if $0.settings.practiceTimes.indices.contains(i) { $0.settings.practiceTimes[i] = value } }
                    progress.refreshReminders()
                })
    }

    private func matchTimes(_ minutes: Int) {
        let count = Planner.batchLengths(dailyMinutes: minutes).count
        progress.update { d in
            while d.settings.practiceTimes.count < count { d.settings.practiceTimes.append(min(23 * 60, (d.settings.practiceTimes.last ?? 17 * 60) + 90)) }
            if d.settings.practiceTimes.count > count { d.settings.practiceTimes = Array(d.settings.practiceTimes.prefix(count)) }
        }
        progress.refreshReminders()
    }

    private func qualityText(_ language: String) -> String {
        _ = voicesVersion
        switch VoiceLibrary.shared.bestQuality(language: language) {
        case .premium?: return "Premium voice installed"
        case .enhanced?: return "Enhanced voice installed"
        case .default?: return "Basic voice · download a better one"
        default: return "Not installed"
        }
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - AI feedback

struct AISettingsView: View {
    @Environment(ProgressStore.self) private var progress
    @State private var key = ""
    @State private var hasKey = false
    @State private var test: TestState = .idle

    private enum TestState: Equatable { case idle, running, ok, failed(String) }

    var body: some View {
        Form {
            Section {
                Picker("Service", selection: Binding(get: { progress.settings.aiProvider }, set: { value in
                    progress.update {
                        $0.settings.aiProvider = value
                        $0.settings.aiModel = value.defaultModel
                    }
                    refresh()
                })) {
                    ForEach(AIProvider.allCases) { Text($0.title).tag($0) }
                }
                if progress.settings.aiProvider == .openAICompatible {
                    TextField("https://api.openai.com/v1", text: progress.setting(\.aiBaseURL))
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityLabel("Service address")
                }
                TextField("Model name", text: progress.setting(\.aiModel)).textInputAutocapitalization(.never).autocorrectionDisabled()
            } footer: {
                Text("AI feedback is optional. Everything else works offline without it. The service may charge you for each answer it marks.")
            }
            Section {
                if hasKey {
                    LabeledContent("Key", value: "Saved")
                    Button("Test the key") { runTest() }.disabled(test == .running || progress.settings.aiModel.isEmpty)
                    Button("Remove key", role: .destructive) {
                        Keychain.delete(account: progress.settings.aiProvider.rawValue)
                        refresh()
                    }
                } else {
                    SecureField("Paste your API key", text: $key)
                    Button("Save key") {
                        let status = Keychain.set(key, account: progress.settings.aiProvider.rawValue)
                        key = ""
                        refresh()
                        if status != errSecSuccess { test = .failed("The key couldn't be saved in Keychain (\(status)).") }
                    }
                    .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                switch test {
                case .idle: EmptyView()
                case .running: HStack(spacing: 10) { ProgressView(); Text("Testing") }
                case .ok: Label("The key works", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good)
                case .failed(let m): Text(m).foregroundStyle(Theme.bad)
                }
            } header: {
                Text("API key")
            } footer: {
                Text("The key is stored only in this iPhone's Keychain. It is never part of backups. When you ask for feedback, your answer and the task are sent to the service you chose. Recordings are never sent.")
            }
        }
        .navigationTitle("AI feedback")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
    }

    private func refresh() {
        hasKey = Keychain.get(account: progress.settings.aiProvider.rawValue) != nil
        test = .idle
    }

    private func runTest() {
        guard let config = AIConfig.current(progress.settings) else { return }
        test = .running
        Task { @MainActor in
            do {
                _ = try await AIClient(config: config).send("Reply with the word OK.", maxTokens: 1000)
                test = .ok
            } catch {
                test = .failed(error.localizedDescription)
            }
        }
    }
}

// MARK: - Widget

struct WidgetHelpView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let snapshot = WidgetBridge.snapshot(progress: progress, content: content)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add the widget").font(.headline)
                    ForEach(Array(["Press and hold an empty area of the Home Screen", "Tap Edit, then Add Widget", "Search for BandUp and choose a size"].enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(i + 1)").font(.system(.subheadline, design: .rounded).weight(.bold)).foregroundStyle(Color.accentColor)
                            Text(step).font(.subheadline)
                        }
                    }
                }
                .card()
                if AppGroup.containerURL == nil && !progress.demo {
                    Text("The widget can't read your progress yet. When you install BandUp with SideStore, choose to keep app extensions, then refresh the app.")
                        .font(.subheadline).foregroundStyle(Theme.bad).card()
                }
                preview(snapshot, .light)
                preview(snapshot, .dark)
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Home Screen widget")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func preview(_ s: WidgetSnapshot, _ scheme: ColorScheme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(scheme == .light ? "Light" : "Dark").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            tile(s, .systemMedium, width: 338)
            HStack(spacing: 14) {
                tile(s, .systemSmall, width: 158)
                Spacer(minLength: 0)
            }
        }
        .environment(\.colorScheme, scheme)
    }

    private func tile(_ s: WidgetSnapshot, _ family: WidgetFamily, width: CGFloat) -> some View {
        BandUpWidgetView(snapshot: s, date: Date(), family: family)
            .padding(16)
            .frame(maxWidth: width)
            .frame(height: 158)
            .background(WidgetBackgroundView())
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.gray.opacity(0.3)))
    }
}
