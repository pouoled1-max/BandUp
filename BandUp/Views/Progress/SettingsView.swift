import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

struct SettingsView: View {
    @Environment(ContentStore.self) private var content
    @Environment(ProgressStore.self) private var progress

    @State private var exporting = false
    @State private var importing = false
    @State private var importError: String?
    @State private var importDone = false
    @State private var voicesVersion = 0

    var body: some View {
        Form {
            Section("Daily session") {
                Picker("Length", selection: Binding(
                    get: { progress.settings.sessionMinutes },
                    set: { value in
                        progress.update { $0.settings.sessionMinutes = value }
                        progress.rebuildTodayPlan(content: content)
                        progress.refreshReminders()
                    })) {
                    Text("15 min").tag(15)
                    Text("30 min").tag(30)
                    Text("45 min").tag(45)
                }
                .pickerStyle(.segmented)
                Stepper("New words a day: \(progress.settings.newWordsPerDay)", value: progress.setting(\.newWordsPerDay), in: 0...40, step: 5)
            }

            Section {
                Toggle("Daily reminder", isOn: progress.setting(\.reminderEnabled))
                if progress.settings.reminderEnabled {
                    DatePicker("Time", selection: ReminderTime.binding(progress), displayedComponents: .hourAndMinute)
                    Toggle("Evening streak reminder", isOn: progress.setting(\.streakNudge))
                }
            } header: {
                Text("Reminders")
            } footer: {
                Text("If reminders don't arrive, allow notifications for BandUp in the iPhone Settings app.")
            }

            Section("Goal") {
                Picker("Target band", selection: progress.setting(\.targetBand)) {
                    ForEach(Bands.scale.filter { $0 >= 6 }, id: \.self) { Text(Bands.format($0)).tag($0) }
                }
                Toggle("Exam date", isOn: progress.setting(\.hasExamDate))
                if progress.settings.hasExamDate {
                    DatePicker("Date", selection: progress.setting(\.examDate), displayedComponents: .date)
                }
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
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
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
                    progress.ensureTodayPlan(content: content)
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
