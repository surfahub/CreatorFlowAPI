# CreatorFlow API

**Verified locally: Swift 6.4, Vapor 4.121.4, macOS arm64.**

Independent server-side Swift exercise: a REST API for fictional editorial
plans. Not integrated with the CreatorFlow client or any social platform.

- Swift 6 and Vapor 4: routes, validated DTOs, HTTP status contracts.
- Actor-isolated in-memory storage; bounded pagination in ascending ID order.
- Revision-checked full replacement prevents stale clients silently overwriting
  each other. Server owns ID and revision.
- Swift Testing/VaporTesting route cases and concurrent-writer regression.

## Run on a Swift-enabled host

The exact dependency lock requires Swift 6.4 or newer; tested on macOS 27.3 arm64. Package manifest targets macOS 14+, and Linux compatibility has not been runtime-tested. Initial
network access to resolve SwiftPM dependencies. Vapor 4.121.4 is pinned; the checked-in Package.resolved records 29 resolved dependency versions from the verified run.

```sh
swift --version
swift package resolve
swift build
swift test
swift run CreatorFlowAPI serve --hostname 127.0.0.1 --port 8080
```

Use the explicit loopback address for this unauthenticated demo. There is no
deployed service. Records reset to three fictional examples on restart.

## REST examples

```sh
curl http://127.0.0.1:8080/health
curl 'http://127.0.0.1:8080/v1/plans?limit=2&offset=0'
curl 'http://127.0.0.1:8080/v1/plans?status=ready'
curl http://127.0.0.1:8080/v1/plans/1

curl -i -X POST http://127.0.0.1:8080/v1/plans \
  -H 'Content-Type: application/json' \
  -d '{"title":"A creative ritual","caption":"Try a different perspective.","format":"post","status":"ready","scheduledDay":"2028-02-29"}'

# Full replacement with expectedRevision from preceding GET.
# On fresh demo data record 1 starts at revision 1.
curl -i -X PUT http://127.0.0.1:8080/v1/plans/1 \
  -H 'Content-Type: application/json' \
  -d '{"expectedRevision":1,"plan":{"title":"Revised studio plan","caption":"Updated caption.","format":"story","status":"draft","scheduledDay":"2027-01-10"}}'
```

| Route | Contract |
|---|---|
| GET /health | 200 status |
| GET /v1/plans | 200 items, total, offset, limit, optional nextOffset |
| GET /v1/plans/:id | 200 plan or 404 |
| POST /v1/plans | 201 new ID, revision 1, Location, JSON |
| PUT /v1/plans/:id | 200 replacement; 409 stale revision |

Validation errors are 400, non-JSON writes 415. Body collection limited to
16 KB. Max 1000 records, offset 0–1000, limit 1–50. Formats: post/video/story;
status: idea/draft/ready/published. Ready/published require a caption;
published is a plan label, never a real publishing operation. Response
records wrap client fields under `plan`.

## One-hour exercise

Read Models.swift and trace a POST (20 minutes); explain the revision
compare-and-replace inside the actor (15); run HTTP/actor tests (15); explain pagination and persistence tradeoffs (10).

## Verification and scope

Built as source against official references:
[Vapor routing](https://docs.vapor.codes/basics/routing/),
[content](https://docs.vapor.codes/basics/content/),
[testing](https://docs.vapor.codes/advanced/testing/),
[Vapor 4.121.4 manifest](https://github.com/vapor/vapor/blob/4.121.4/Package.swift),
[Swift actors](https://docs.swift.org/swift-book/LanguageGuide/Concurrency.html).

See [design and verification](docs/design-and-verification.md). On macOS 27.3 arm64 with Apple Swift 6.4, dependency resolution and build succeeded; all 4 Swift Testing cases passed, and 14 actual loopback HTTP requests matched expected status and state assertions. The temporary server was stopped. Linux runtime and production deployment were not tested.

Teaching app only: no account, auth, durable database, external systems,
media, production security hardening, or deployment.

Vladislav Tugolukov — AI-assisted portfolio lab, independently reviewed and verified on macOS.
