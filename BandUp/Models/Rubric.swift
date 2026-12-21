import Foundation

/// Plain-language summary of the four marking criteria, written for self-review.
/// The official public descriptors are on ielts.org.
struct RubricCriterion: Identifiable, Hashable {
    struct Level: Hashable {
        let band: Double
        let text: String
    }
    let name: String
    let question: String
    let levels: [Level]
    var id: String { name }

    func text(for band: Double) -> String {
        levels.last { $0.band <= band }?.text ?? levels.first?.text ?? ""
    }
}

enum Rubric {
    static func writing(task: Int) -> [RubricCriterion] {
        [task == 1 ? taskAchievement : taskResponse, coherence, lexis, grammar]
    }

    static let speaking = [
        RubricCriterion(name: "Fluency and Coherence", question: "Did you keep talking and stay on the point?", levels: [
            .init(band: 5, text: "Kept going, but with repetition, self-correction or slow stretches."),
            .init(band: 6, text: "Willing to speak at length, with some lost threads or hesitation."),
            .init(band: 7, text: "Spoke at length without much effort and linked ideas in different ways."),
            .init(band: 8, text: "Fluent, with only occasional repetition or self-correction. Topics developed clearly and logically.")]),
        RubricCriterion(name: "Lexical Resource", question: "Did you have the words you needed?", levels: [
            .init(band: 5, text: "Managed most topics, but with limited flexibility. Rephrasing did not always work."),
            .init(band: 6, text: "Enough words to discuss the topic at length, with some wrong choices."),
            .init(band: 7, text: "Used some less common and idiomatic phrases, and rephrased well."),
            .init(band: 8, text: "Wide, precise vocabulary used flexibly, with occasional slips.")]),
        RubricCriterion(name: "Grammatical Range and Accuracy", question: "Did you mix simple and complex sentences correctly?", levels: [
            .init(band: 5, text: "Basic sentences were fairly accurate. Complex ones usually had errors."),
            .init(band: 6, text: "A mix of simple and complex forms. Complex ones often have mistakes, but these rarely confuse."),
            .init(band: 7, text: "Many sentences with no mistakes, and a range of complex forms."),
            .init(band: 8, text: "Most sentences were correct, with a wide range of forms.")]),
        RubricCriterion(name: "Pronunciation", question: "Listen back. Would a stranger understand every word?", levels: [
            .init(band: 5, text: "Understandable, but some sounds or words needed effort."),
            .init(band: 6, text: "Generally clear, with some unclear sounds or flat rhythm."),
            .init(band: 7, text: "Clear, with natural stress and rhythm most of the time."),
            .init(band: 8, text: "Easy to understand throughout. Accent has almost no effect.")])
    ]

    private static let taskAchievement = RubricCriterion(name: "Task Achievement", question: "Did you report the main features and give an overview?", levels: [
        .init(band: 5, text: "Mostly lists details. The overview is missing or unclear."),
        .init(band: 6, text: "Has an overview and picks out key features, though some detail is missing or wrong."),
        .init(band: 7, text: "Clear overview of the main trends, differences or stages, with key features highlighted."),
        .init(band: 8, text: "Every requirement covered. Key features well chosen and supported by data.")])

    private static let taskResponse = RubricCriterion(name: "Task Response", question: "Did you answer every part of the question with a clear position?", levels: [
        .init(band: 5, text: "Answers only part of the question, or ideas are not developed."),
        .init(band: 6, text: "All parts answered, but some ideas are thin or unclear."),
        .init(band: 7, text: "Clear position from start to finish. Main ideas extended and supported."),
        .init(band: 8, text: "All parts answered well, with relevant ideas that are extended and supported.")])

    private static let coherence = RubricCriterion(name: "Coherence and Cohesion", question: "Is it easy to follow from one paragraph to the next?", levels: [
        .init(band: 5, text: "Some organisation, but links are missing, repeated or wrong."),
        .init(band: 6, text: "Logical order, with linking words that are sometimes mechanical."),
        .init(band: 7, text: "One clear idea in each paragraph, with varied linking."),
        .init(band: 8, text: "Ideas follow a logical order. Linking and paragraphs are well managed.")])

    private static let lexis = RubricCriterion(name: "Lexical Resource", question: "Is your vocabulary precise and varied?", levels: [
        .init(band: 5, text: "Limited range. Spelling or word errors are noticeable."),
        .init(band: 6, text: "Enough range for the task, with some wrong choices."),
        .init(band: 7, text: "Some less common words, used with awareness of style."),
        .init(band: 8, text: "Wide, natural vocabulary with rare errors.")])

    private static let grammar = RubricCriterion(name: "Grammatical Range and Accuracy", question: "Do you mix sentence types with few mistakes?", levels: [
        .init(band: 5, text: "Complex sentences are tried but often have errors."),
        .init(band: 6, text: "Mix of simple and complex sentences, with some errors."),
        .init(band: 7, text: "Varied complex sentences. Many have no mistakes."),
        .init(band: 8, text: "Wide range of structures. Most sentences are error-free.")])

    static let bands: [Double] = [4, 4.5, 5, 5.5, 6, 6.5, 7, 7.5, 8, 8.5, 9]

    static func structure(task: Int) -> [String] {
        task == 1
            ? ["Introduction: say what the visual shows, in your own words",
               "Overview: the two or three main trends, changes or stages, without detailed figures",
               "Details 1: the first group of features, with figures",
               "Details 2: the second group, with comparisons",
               "Three minutes left to check numbers, tenses and articles"]
            : ["Introduction: the topic in your own words, and your position",
               "Body 1: one main idea, a reason and an example",
               "Body 2: a second idea or the other side, a reason and an example",
               "Conclusion: your answer again, no new ideas",
               "Five minutes left to check every part of the question is answered"]
    }

    static let commonErrors = [
        "Articles: “the government”, “an important issue”, but no “the” for general plurals (“students need sleep”)",
        "Subject and verb: “this shows”, “people are”, “the number of cars has risen”",
        "Countable or not: “less traffic”, “fewer cars”, “information” (never “informations”)",
        "Tenses: past for finished dates, present perfect for change up to now",
        "Run-on sentences: end the sentence instead of adding another comma",
        "Prepositions: “depend on”, “result in”, “an increase of 10%”, “an increase in sales”",
        "Spelling: “government”, “environment”, “which”, “their / there”, “effect / affect”"
    ]
}
