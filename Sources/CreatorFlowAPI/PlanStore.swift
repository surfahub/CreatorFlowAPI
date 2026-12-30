import Vapor

/// Single-process value store. No suspension point exists inside a mutation.
actor PlanStore {
    private var plans: [Int: Plan]
    private var nextID: Int
    private let capacity = 1000

    init() {
        let fixtures = [
            PlanInput(title: "A morning in the studio", caption: "", format: .story,
                      status: .idea, scheduledDay: "2027-01-03"),
            PlanInput(title: "Three ways to frame a still life", caption: "Try changing the light.",
                      format: .video, status: .draft, scheduledDay: "2027-01-05"),
            PlanInput(title: "A small creative ritual", caption: "Make time to notice details.",
                      format: .post, status: .ready, scheduledDay: "2027-01-06")
        ]
        plans = Dictionary(uniqueKeysWithValues: fixtures.enumerated().map {
            ($0.offset + 1, Plan(id: $0.offset + 1, revision: 1, plan: $0.element))
        })
        nextID = fixtures.count + 1
    }

    func list(_ query: PageRequest) -> PlanPage {
        let matching = plans.values
            .filter { query.status == nil || $0.plan.status == query.status }
            .sorted { $0.id < $1.id }
        let items = Array(matching.dropFirst(query.offset).prefix(query.limit))
        let next = query.offset + items.count
        return PlanPage(items: items, total: matching.count, offset: query.offset,
                        limit: query.limit, nextOffset: next < matching.count ? next : nil)
    }

    func find(_ id: Int) throws -> Plan {
        guard let plan = plans[id] else { throw APIProblem.missing }
        return plan
    }

    func create(_ input: PlanInput) throws -> Plan {
        let valid = try input.validated()
        guard plans.count < capacity else { throw APIProblem.capacity }
        let plan = Plan(id: nextID, revision: 1, plan: valid)
        plans[nextID] = plan
        nextID += 1
        return plan
    }

    func replace(_ id: Int, with update: PlanUpdate) throws -> Plan {
        let valid = try update.plan.validated()
        guard update.expectedRevision > 0 else {
            throw APIProblem.invalid("expectedRevision must be positive.")
        }
        let current = try find(id)
        guard current.revision == update.expectedRevision else { throw APIProblem.staleRevision }
        guard current.revision < Int.max else { throw APIProblem.capacity }
        let replacement = Plan(id: id, revision: current.revision + 1, plan: valid)
        plans[id] = replacement
        return replacement
    }
}
