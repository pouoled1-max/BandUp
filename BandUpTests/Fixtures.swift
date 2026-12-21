import Foundation
@testable import BandUp

enum Fixture {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    static func day(_ key: String) -> Date { Day.date(key)! }

    static func items(_ prefix: String, _ n: Int) -> [PlanCatalog.Item] {
        (1...n).map { .init(id: "\(prefix)\($0)", title: "Title \($0)", detail: "Detail \($0)") }
    }

    static let catalog = PlanCatalog(listening: items("l", 12), reading: items("r", 6), writing1: items("w1-", 8), writing2: items("w2-", 8),
                                     speaking1: items("p1-", 16), speaking2: items("p2-", 16))

    static func question(_ id: String, _ answers: [String], options: [Option]? = nil) -> Question {
        Question(id: id, number: 1, prompt: "______", options: options, answers: answers, explanation: "", evidence: nil)
    }

    static func group(_ style: QuestionStyle, limit: Int? = nil, shared: [Option]? = nil, _ questions: [Question]) -> QuestionGroup {
        QuestionGroup(kind: "Kind", style: style, instructions: "", wordLimit: limit, sharedOptions: shared, map: nil, questions: questions)
    }
}
