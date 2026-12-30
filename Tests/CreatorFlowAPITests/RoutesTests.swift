@testable import CreatorFlowAPI
import Testing
import VaporTesting

@Suite("CreatorFlow API routes", .serialized)
struct RoutesTests {
    private let input = PlanInput(title: "  New fictional plan  ", caption: "A short caption.",
                                  format: .post, status: .ready, scheduledDay: "2028-02-29")

    @Test func healthAndDeterministicPagination() async throws {
        try await withApp(configure: configure) { app in
            try await app.testing().test(.GET, "health") { response async throws in
                #expect(response.status == .ok)
                #expect(try response.content.decode(HealthResponse.self).status == "ok")
            }
            try await app.testing().test(.GET, "v1/plans?limit=2&offset=0") { response async throws in
                #expect(response.status == .ok)
                let page = try response.content.decode(PlanPage.self)
                #expect(page.items.map(\.id) == [1, 2])
                #expect(page.total == 3)
                #expect(page.nextOffset == 2)
            }
            try await app.testing().test(.GET, "v1/plans?limit=2&offset=2") { response async throws in
                let page = try response.content.decode(PlanPage.self)
                #expect(response.status == .ok)
                #expect(page.items.map(\.id) == [3])
                #expect(page.nextOffset == nil)
            }
            try await app.testing().test(.GET, "v1/plans?status=ready") { response async throws in
                let page = try response.content.decode(PlanPage.self)
                #expect(response.status == .ok)
                #expect(page.items.map(\.id) == [3])
                #expect(page.total == 1)
            }
        }
    }

    @Test func createReadReplaceAndStaleConflict() async throws {
        try await withApp(configure: configure) { app in
            try await app.testing().test(.POST, "v1/plans", beforeRequest: { request in
                try request.content.encode(input)
            }, afterResponse: { response async throws in
                #expect(response.status == .created)
                #expect(response.headers.first(name: .location) == "/v1/plans/4")
                let created = try response.content.decode(Plan.self)
                #expect(created.id == 4)
                #expect(created.revision == 1)
                #expect(created.plan.title == "New fictional plan")
            })
            try await app.testing().test(.GET, "v1/plans/4") { response async throws in
                #expect(response.status == .ok)
                #expect(try response.content.decode(Plan.self).revision == 1)
            }

            let replacement = PlanInput(title: "Changed title", caption: "Updated caption.",
                                        format: .video, status: .draft, scheduledDay: "2028-03-01")
            let update = PlanUpdate(expectedRevision: 1, plan: replacement)
            try await app.testing().test(.PUT, "v1/plans/4", beforeRequest: { request in
                try request.content.encode(update)
            }, afterResponse: { response async throws in
                #expect(response.status == .ok)
                let plan = try response.content.decode(Plan.self)
                #expect(plan.id == 4)
                #expect(plan.revision == 2)
                #expect(plan.plan == replacement)
            })
            let stale = PlanUpdate(expectedRevision: 1, plan: input)
            try await app.testing().test(.PUT, "v1/plans/4", beforeRequest: { request in
                try request.content.encode(stale)
            }, afterResponse: { response async in
                #expect(response.status == .conflict)
            })
            try await app.testing().test(.GET, "v1/plans/4") { response async throws in
                let plan = try response.content.decode(Plan.self)
                #expect(plan.revision == 2)
                #expect(plan.plan == replacement)
            }
        }
    }

    @Test func invalidInputsAndNotFound() async throws {
        try await withApp(configure: configure) { app in
            for path in ["v1/plans?limit=0", "v1/plans?limit=51", "v1/plans?offset=-1",
                         "v1/plans?offset=1001", "v1/plans?limit=abc", "v1/plans?status=unknown",
                         "v1/plans/0", "v1/plans/not-a-number"] {
                try await app.testing().test(.GET, path) { response async in
                    #expect(response.status == .badRequest)
                }
            }
            try await app.testing().test(.GET, "v1/plans/999") { response async in
                #expect(response.status == .notFound)
            }
            try await app.testing().test(.POST, "v1/plans") { response async in
                #expect(response.status == .unsupportedMediaType)
            }
            try await app.testing().test(.POST, "v1/plans", beforeRequest: { request in
                try request.content.encode(["title": "Incomplete DTO"])
            }, afterResponse: { response async in
                #expect(response.status == .badRequest)
            })
            for invalid in [
                PlanInput(title: " ", caption: "text", format: .post, status: .draft, scheduledDay: "2027-02-01"),
                PlanInput(title: "Bad date", caption: "text", format: .post, status: .draft, scheduledDay: "2027-02-29"),
                PlanInput(title: "No caption", caption: " ", format: .video, status: .ready, scheduledDay: "2027-02-01"),
                PlanInput(title: String(repeating: "A", count: 121), caption: "text",
                          format: .story, status: .idea, scheduledDay: "2027-02-01")
            ] {
                try await app.testing().test(.POST, "v1/plans", beforeRequest: { request in
                    try request.content.encode(invalid)
                }, afterResponse: { response async in
                    #expect(response.status == .badRequest)
                })
            }
            try await app.testing().test(.GET, "v1/plans") { response async throws in
                #expect(try response.content.decode(PlanPage.self).total == 3)
            }
        }
    }
}

@Suite("Actor store")
struct StoreTests {
    @Test func concurrentWritersCannotBothReplaceSameRevision() async throws {
        let store = PlanStore()
        let first = try await store.find(1)
        let left = PlanUpdate(expectedRevision: 1,
            plan: PlanInput(title: "Left", caption: "", format: .story, status: .idea, scheduledDay: "2027-01-01"))
        let right = PlanUpdate(expectedRevision: 1,
            plan: PlanInput(title: "Right", caption: "", format: .story, status: .idea, scheduledDay: "2027-01-01"))
        let outcomes = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for update in [left, right] {
                group.addTask {
                    do {
                        _ = try await store.replace(first.id, with: update)
                        return true
                    } catch APIProblem.staleRevision {
                        return false
                    } catch {
                        Issue.record("Unexpected replacement error: \(error)")
                        return false
                    }
                }
            }
            var outcomes: [Bool] = []
            for await outcome in group { outcomes.append(outcome) }
            return outcomes
        }
        #expect(outcomes.filter { $0 }.count == 1)
        let final = try await store.find(first.id)
        #expect(final.revision == 2)
        #expect(final.plan == left.plan || final.plan == right.plan)
    }
}
