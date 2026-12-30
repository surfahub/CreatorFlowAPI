import Vapor

func configure(_ app: Application) async throws {
    // Intentional local-only demo. CLI flags may override the bind configuration.
    app.http.server.configuration.hostname = "127.0.0.1"
    app.routes.defaultMaxBodySize = "16kb"
    let store = PlanStore()

    app.get("health") { _ in HealthResponse(status: "ok") }

    let plans = app.grouped("v1", "plans")
    plans.get { request async throws -> PlanPage in
        let query: PlanQuery
        do { query = try request.query.decode(PlanQuery.self) }
        catch { throw APIProblem.invalid("Malformed list query.") }
        return await store.list(try query.validated())
    }
    plans.get(":id") { request async throws -> Plan in
        try await store.find(try planID(request))
    }
    plans.post { request async throws -> Response in
        let input = try decodeJSON(PlanInput.self, request: request)
        let created = try await store.create(input)
        let response = Response(status: .created)
        response.headers.replaceOrAdd(name: .location, value: "/v1/plans/\(created.id)")
        try response.content.encode(created, as: .json)
        return response
    }
    plans.put(":id") { request async throws -> Plan in
        let id = try planID(request)
        let update = try decodeJSON(PlanUpdate.self, request: request)
        return try await store.replace(id, with: update)
    }
}

private func planID(_ request: Request) throws -> Int {
    guard let id = request.parameters.get("id", as: Int.self), id > 0 else {
        throw APIProblem.invalid("Plan ID must be a positive integer.")
    }
    return id
}

private func decodeJSON<T: Content>(_ type: T.Type, request: Request) throws -> T {
    guard let contentType = request.headers.contentType,
          contentType.type.lowercased() == "application",
          contentType.subType.lowercased() == "json" else {
        throw Abort(.unsupportedMediaType, reason: "Send application/json.")
    }
    do { return try request.content.decode(type) }
    catch { throw APIProblem.invalid("Malformed JSON or invalid field types.") }
}
