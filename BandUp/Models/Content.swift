import Foundation

// MARK: - Skills

enum Skill: String, Codable, CaseIterable, Identifiable {
    case listening, reading, writing, speaking

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var short: String { String(title.prefix(1)) }

    var icon: String {
        switch self {
        case .listening: return "headphones"
        case .reading: return "book"
        case .writing: return "pencil.line"
        case .speaking: return "mic"
        }
    }
}

enum PracticeMode: String, Codable, CaseIterable, Identifiable {
    case practice, test
    var id: String { rawValue }
    var title: String { self == .practice ? "Practice" : "Test" }
    var detail: String {
        switch self {
        case .practice: return "No timer. Answer and explanation after each question."
        case .test: return "Timed, like the real exam. Results at the end."
        }
    }
}

// MARK: - Questions (shared by Reading and Listening)

enum QuestionStyle: String, Codable {
    /// Pick one option. Options come from the question, or from the group (TRUE / FALSE / NOT GIVEN).
    case choice
    /// Pick one item from a long shared list (headings, features, sentence endings).
    case select
    /// Type a short answer (form, note, table, summary, sentence completion).
    case text
}

struct Option: Codable, Hashable {
    let key: String
    let text: String

    /// What the test taker sees on a button, e.g. "B  The price fell".
    var label: String { key == text ? text : "\(key)  \(text)" }
}

struct Question: Codable, Identifiable, Hashable {
    let id: String
    let number: Int
    let prompt: String
    let options: [Option]?
    /// Every accepted answer. For choice/select these are option keys.
    let answers: [String]
    let explanation: String
    /// Exact words from the passage or script that prove the answer.
    let evidence: String?
}

struct QuestionGroup: Codable, Identifiable, Hashable {
    /// Analytics label, e.g. "True / False / Not Given".
    let kind: String
    let style: QuestionStyle
    let instructions: String
    let wordLimit: Int?
    let sharedOptions: [Option]?
    /// Plan or map for labelling questions.
    let map: MapSpec?
    let questions: [Question]

    var id: String { questions.first?.id ?? kind }
    var range: String {
        guard let first = questions.first?.number, let last = questions.last?.number else { return "" }
        return first == last ? "Question \(first)" : "Questions \(first)–\(last)"
    }

    func options(for q: Question) -> [Option] { q.options ?? sharedOptions ?? [] }
}

protocol QuestionSet {
    var id: String { get }
    var title: String { get }
    var topicName: String { get }
    var groups: [QuestionGroup] { get }
}

extension QuestionSet {
    var questions: [Question] { groups.flatMap(\.questions) }
    func group(of q: Question) -> QuestionGroup? { groups.first { $0.questions.contains(q) } }
}

// MARK: - Reading

struct Paragraph: Codable, Hashable {
    let label: String?
    let text: String
}

struct ReadingPassage: Codable, Identifiable, Hashable, QuestionSet {
    let id: String
    let test: Int?
    let title: String
    let subtitle: String?
    let topic: String
    let minutes: Int
    let paragraphs: [Paragraph]
    let groups: [QuestionGroup]

    var topicName: String { topic }
    var fullText: String { paragraphs.map(\.text).joined(separator: "\n\n") }
}

// MARK: - Listening

struct ScriptLine: Codable, Hashable {
    let speaker: String?
    /// Voice key: gb-f, gb-m, gb-m2, au-f, au-m, us-f, us-m, ie-f, narrator
    let voice: String
    let text: String
    /// Silence after the line in seconds (used for "you have some time to look at questions").
    let pause: Double?

    var isNarrator: Bool { voice == "narrator" }
}

struct ListeningPart: Codable, Identifiable, Hashable, QuestionSet {
    let id: String
    let test: Int?
    let part: Int
    let title: String
    let topic: String?
    let context: String
    let lines: [ScriptLine]
    let groups: [QuestionGroup]

    var topicName: String { topic ?? "General" }
    var transcript: String { lines.map(\.text).joined(separator: " ") }
}

// MARK: - Writing

struct ChartSeries: Codable, Hashable {
    let name: String
    let values: [Double]
}

struct ChartSpec: Codable, Hashable {
    /// bar, line, pie, table
    let type: String
    let title: String
    let unit: String?
    let categories: [String]
    let series: [ChartSeries]
}

struct ProcessStep: Codable, Hashable {
    let icon: String
    let title: String
    let detail: String
}

struct ProcessSpec: Codable, Hashable {
    let title: String
    let steps: [ProcessStep]
}

// MARK: - Maps (Listening labels and Writing Task 1)

/// Coordinates run 0...100 across and 0...height down. North is at the top.
struct MapSpec: Codable, Hashable {
    struct Shape: Codable, Hashable {
        let kind: String
        let x: Double
        let y: Double
        let w: Double
        let h: Double
        let label: String?
    }
    struct Marker: Codable, Hashable {
        let key: String
        let x: Double
        let y: Double
    }
    let title: String
    let height: Double
    let compass: Bool
    /// Read by VoiceOver in place of the drawing.
    let summary: String
    let shapes: [Shape]
    let markers: [Marker]
}

struct WritingTask: Codable, Identifiable, Hashable {
    let id: String
    let task: Int
    let topic: String
    let prompt: String
    let chart: ChartSpec?
    let process: ProcessSpec?
    let maps: [MapSpec]?
    let model: String?

    /// Bar chart, Line graph, Process, Maps... or the essay label.
    var format: String {
        if task == 2 { return "Essay" }
        if process != nil { return "Process" }
        if maps != nil { return "Maps" }
        switch chart?.type {
        case "bar": return "Bar chart"
        case "line": return "Line graph"
        case "pie": return "Pie charts"
        case "table": return "Table"
        default: return "Chart"
        }
    }
    var title: String { "Task \(task) · \(topic)" }
    var minutes: Int { task == 1 ? 20 : 40 }
    var minWords: Int { task == 1 ? 150 : 250 }
}

// MARK: - Speaking

struct SpeakingTopic: Codable, Identifiable, Hashable {
    let id: String
    let topic: String
    let questions: [String]
}

struct CueCard: Codable, Identifiable, Hashable {
    let id: String
    let topic: String
    let prompt: String
    let bullets: [String]
    let closing: String
    let discussion: [String]
}

struct SpeakingBank: Codable {
    let part1: [SpeakingTopic]
    let part2: [CueCard]
}

// MARK: - Vocabulary

struct VocabWord: Codable, Identifiable, Hashable {
    let word: String
    let pos: String
    let definition: String
    let arabic: String
    let example: String
    let topic: String

    var id: String { word.lowercased() }
}

// MARK: - Quotes and placement check

struct Quote: Codable, Hashable {
    let lang: String
    let text: String
    let author: String
    var isArabic: Bool { lang == "ar" }
}

struct PlacementContent: Codable {
    let listening: ListeningPart
    let reading: ReadingPassage
    let writingPrompt: String
    let writingMinWords: Int
    let writingMinutes: Int
    let speakingPrompt: String
    let speakingSeconds: Int
}
