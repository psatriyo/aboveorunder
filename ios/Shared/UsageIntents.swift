import AppIntents

struct LimitEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Limit"
    static let defaultQuery = LimitQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ limit: Limit) {
        id = limit.id
        name = limit.title
    }
}

struct LimitQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [LimitEntity] {
        LimitStore.load().limits.filter { identifiers.contains($0.id) }.map(LimitEntity.init)
    }

    func suggestedEntities() async throws -> [LimitEntity] {
        LimitStore.load().limits.map(LimitEntity.init)
    }
}

/// The widget's quick entry: moves the usage by a few percent.
struct AdjustUsageIntent: AppIntent {
    static let title: LocalizedStringResource = "Adjust usage"
    static let isDiscoverable = false

    @Parameter(title: "Limit") var limitID: String
    @Parameter(title: "Change") var change: Int

    init() {}

    init(limitID: UUID, change: Int) {
        self.limitID = limitID.uuidString
        self.change = change
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: limitID) {
            let now = Date()
            LimitStore.update(id) { limit in
                // Before a new window's first number, count from 0.
                limit.record((limit.currentUsed(at: now) ?? 0) + change, at: now)
            }
        }
        return .result()
    }
}

/// For Shortcuts and Siri: "Update usage" with a limit and a percentage.
struct SetUsageIntent: AppIntent {
    static let title: LocalizedStringResource = "Update usage"
    static let description = IntentDescription("Sets how much of a limit you have used and says whether you are on pace.")

    @Parameter(title: "Limit") var limit: LimitEntity
    @Parameter(title: "Used (%)", inclusiveRange: (0, 100)) var used: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Set \(\.$limit) to \(\.$used)% used")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = Date()
        let updated = LimitStore.update(limit.id) { $0.record(used, at: now) }
        guard let updated, let pace = Pace(limit: updated, now: now, daysOff: LimitStore.load().daysOff) else {
            return .result(dialog: "Saved.")
        }
        return .result(dialog: "\(pace.status.title). \(pace.advice(for: updated.window, now: now))")
    }
}
