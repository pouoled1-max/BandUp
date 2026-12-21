import Foundation

/// `-screenshot <screen>` launch argument: opens a screen with demo data. Used only by the build server.
enum Screenshot {
    static var current: String? { UserDefaults.standard.string(forKey: "screenshot") }

    static func apply(_ shot: String, app: AppState, content: ContentStore, progress: ProgressStore, setup: () -> Void) {
        func practice(_ r: Route?) { app.tab = .practice; if let r { app.practicePath = [r] } }
        func progressTab(_ r: Route?) { app.tab = .progress; if let r { app.progressPath = [r] } }
        switch shot {
        case "setup", "setup-times", "setup-listening", "setup-writing", "setup-done": setup()
        case "week": app.todayPath = [.week]
        case "practice": practice(nil)
        case "skill-writing": practice(.skill(.writing))
        case "reading", "reading-word", "reading-review": practice(.reading(shot == "reading-review" ? "r5" : "r4"))
        case "listening": practice(.listening("lt3-1"))
        case "listening-map": practice(.listening("lt2-2"))
        case "listening-review": practice(.listening("lt2-1"))
        case "writing", "writing-finish": practice(.writing("w2-ai"))
        case "writing-chart": practice(.writing("w1-energy"))
        case "writing-process": practice(.writing("w1-water"))
        case "writing-maps": practice(.writing("w1-village"))
        case "revision": practice(progress.data.revisions.last.map { .revision($0.id) })
        case "revisions": practice(.revisions("w2-ai"))
        case "speaking": practice(.speakingPart2("p2-pressure"))
        case "speaking-review": practice(progress.data.speakingLogs.last.map { .speakingLog($0.id) })
        case "words": app.tab = .words
        case "words-card": app.tab = .words; app.wordsPath = [.wordReview]
        case "words-quiz": app.tab = .words; app.wordsPath = [.wordQuiz]
        case "progress", "progress-low": progressTab(nil)
        case "report": progressTab(.report)
        case "settings": progressTab(.settings)
        case "ai": progressTab(.aiSettings)
        case "widget": progressTab(.widgetHelp)
        case "driving": app.audio = .init(mix: .listening, autoplay: false)
        default: app.tab = .today
        }
    }
}

enum DemoData {
    static func seed(_ store: ProgressStore, content: ContentStore) {
        var d = ProgressData()
        let cal = Calendar.current
        func ago(_ days: Int) -> Date { cal.date(byAdding: .day, value: -days, to: Date()) ?? Date() }
        d.settings.onboarded = true
        d.settings.setupVersion = 2
        d.settings.sessionMinutes = 60
        d.settings.practiceTimes = [17 * 60, 20 * 60 + 30]
        d.settings.hasExamDate = true
        d.settings.examDate = cal.date(byAdding: .month, value: 22, to: Date()) ?? Date()
        d.settings.pteScore = 69
        d.baseline = ["listening": 7, "reading": 7, "writing": 6.5, "speaking": 6.5]

        for offset in 1...16 where offset != 13 {
            d.days[Day.key(ago(offset))] = DayRecord(plan: [], done: [], seconds: 1500 + (offset * 137) % 900, newWords: 8, completed: true)
        }
        let scores: [(String, Int, Int)] = [("l1", 6, 15), ("r1", 8, 14), ("l2", 7, 12), ("r2", 9, 10), ("l3", 7, 8), ("r3", 10, 6), ("l4", 8, 5), ("lt2-1", 9, 3), ("r1", 11, 2)]
        for (id, correct, days) in scores {
            guard let set = content.questionSet(id) else { continue }
            var answers: [String: String] = [:]
            let wrong = max(0, set.questions.count - correct)
            for (i, q) in set.questions.enumerated() where !((i * 3) % set.questions.count < wrong * 1) { answers[q.id] = q.answers.first ?? "" }
            let r = Scorer.score(set: set, answers: answers)
            d.attempts.append(Attempt(id: UUID(), date: ago(days), skill: id.hasPrefix("r") ? .reading : .listening, itemId: id, itemTitle: set.title,
                                      mode: .practice, correct: r.correct, total: r.total, seconds: 900, byKind: r.byKind, answers: answers, topic: set.topicName))
            if days < 7 {
                for m in r.missed { d.mistakes.append(Mistake(id: UUID(), date: ago(days), skill: id.hasPrefix("r") ? .reading : .listening, itemId: id, questionId: m.question.id, kind: m.kind, yourAnswer: "", reviewed: false)) }
            }
        }
        let first = "Nowadays, artificial intelligence is used in a lot of jobs. In my opinion the advantages is more than the disadvantages.\n\nFirstly, the computers can do the boring work, so the workers have more time. For example, in hospitals the software can check informations about patients.\n\nIn the other hand, some people will lose their jobs, and this is a big problem.\n\nIn conclusion, I think AI is good if we use it well."
        let second = "Artificial intelligence is now common in many workplaces. Although it creates some difficulties, I believe that its advantages are greater than its disadvantages.\n\nThe main benefit is that software can take over repetitive work, so employees have more time for tasks that need judgement. In hospitals, for example, a program can check information about patients and warn doctors about urgent cases.\n\nOn the other hand, some workers may lose their jobs, and this is a serious problem in areas with high unemployment. Companies should therefore offer training before they introduce new systems.\n\nIn conclusion, artificial intelligence brings clear benefits to the workplace, as long as employees are given the support they need."
        let feedback = AIFeedback(
            overall: 6.5,
            criteria: [.init(name: "Task Response", band: 6.5, comment: "Your position is clear, but the second body paragraph needs a developed example."),
                       .init(name: "Coherence and Cohesion", band: 7, comment: "One idea in each paragraph, linked naturally."),
                       .init(name: "Lexical Resource", band: 6.5, comment: "Good topic words such as “repetitive work”. Try for more precise verbs."),
                       .init(name: "Grammatical Range and Accuracy", band: 6.5, comment: "Accurate overall, with a good mix of sentence types.")],
            strengths: ["Clear position in the introduction and conclusion", "Relevant hospital example"],
            corrections: [.init(original: "as long as employees are given the support they need", better: "provided that employees receive adequate support", why: "More formal and precise")],
            priorities: ["Write at least 250 words", "Develop the example in paragraph 3", "Use two or three less common words for the topic"], improved: nil)
        let e1 = WritingRevision(id: UUID(), date: ago(9), taskId: "w2-ai", taskTitle: "Task 2 · AI at work", text: first, seconds: 1900,
                                 selfBands: ["Task Response": 5.5, "Coherence and Cohesion": 6, "Lexical Resource": 5.5, "Grammatical Range and Accuracy": 5.5])
        let e2 = WritingRevision(id: UUID(), date: ago(4), taskId: "w2-ai", taskTitle: "Task 2 · AI at work", text: second, seconds: 2210, selfBands: [:], feedback: feedback)
        d.revisions = [e1, e2]
        d.manualScores = [ManualScore(id: e1.id, date: e1.date, skill: .writing, itemId: "w2-ai", itemTitle: e1.taskTitle, band: 5.5, source: .selfRated),
                          ManualScore(id: e2.id, date: e2.date, skill: .writing, itemId: "w2-ai", itemTitle: e2.taskTitle, band: 6.5, source: .ai)]
        let log = SpeakingLog(id: UUID(), date: ago(2), itemId: "p1-study", title: "Part 1 · Work or studies", answers: [
            SpokenAnswer(question: "Do you work or are you a student?", file: nil, seconds: 21, transcript: "I'm a student at the moment. I'm in my third year of a paramedic course, and I also work part time as a research assistant, so my weeks are quite full but I really enjoy it."),
            SpokenAnswer(question: "Why did you choose your subject?", file: nil, seconds: 24, transcript: "Well, I've always wanted a job where I can help people directly. When I was at school my uncle had an accident, and um the way the ambulance crew stayed calm made a big impression on me.")],
            selfBands: ["Fluency and Coherence": 7, "Lexical Resource": 6.5, "Grammatical Range and Accuracy": 7, "Pronunciation": 7])
        d.speakingLogs = [log]
        d.manualScores.append(ManualScore(id: log.id, date: log.date, skill: .speaking, itemId: log.itemId, itemTitle: log.title, band: 7, source: .selfRated))
        d.manualScores.append(ManualScore(id: UUID(), date: ago(11), skill: .speaking, itemId: "p2-skill", itemTitle: "Parts 2 and 3", band: 6.5, source: .selfRated))
        for (i, w) in content.vocab.prefix(46).enumerated() {
            let interval = [6, 15, 6, 15, 38][i % 5]
            d.cards[w.id] = CardState(ease: 2.5, interval: interval, reps: interval == 6 ? 2 : (interval == 15 ? 3 : 4), due: i < 14 ? Date().addingTimeInterval(-60) : Day.start(byAdding: interval, to: Date()), reviews: 3)
        }
        d.customWords = [CustomWord(word: "evaporation", context: "Because the water travels under the surface, very little of it is lost to evaporation.", added: ago(3))]
        store.replaceForDemo(d)
        store.ensurePlan(content.catalog)
        if let steps = store.todayBatches.first?.steps { for s in steps.prefix(2) { store.complete(s.kind, itemId: s.itemId) } }
    }
}
