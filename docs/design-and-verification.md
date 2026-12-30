# Design and verification

## Boundaries

Routes translate HTTP to typed inputs and use one store per application.
PlanInput validates title/caption length, ready/published caption presence,
and an exact Gregorian calendar day. Update wraps input with expectedRevision.
The actor owns snapshots, IDs and revisions; validates writes; and compares
revision and replaces synchronously, with no await between check and mutation.

Pagination validates bounds before use, filters first, sorts immutable numeric
IDs, then calculates a page and filtered total. Offset pagination does not
guarantee a multi-request snapshot if filter membership changes. PUT is a
revision-checked full replacement, not PATCH. Codable may ignore unknown JSON
keys; input DTOs prevent these keys mutating server-owned ID/revision.
An in-memory actor has no durability, cross-process coordination or access
control. Loopback binding and fictional fixtures do not make this safe for
public deployment.

## Executed tests

VaporTesting's in-memory request path exercises registered routing, content
coding and status handling, not a TCP socket. Each helper creates a fresh
application and store.

1. Health, first/second ordered page, status filter.
2. POST 201/Location/trimmed title, GET, revision-checked PUT, stale PUT 409,
   replacement remains intact.
3. Invalid queries, IDs, unsupported media, incomplete/invalid DTOs, 404,
   and no insertion on rejection.
4. Concurrent replacement attempts at one revision: exactly one success,
   final revision 2, winner deliberately unspecified.

All four Swift Testing cases in two suites passed on macOS 27.3 arm64. Vapor emitted expected warning-level messages for intentional 400/404/409/415 responses. This is functional evidence, not a performance benchmark.

## Verified environment and commands

Initial cloud Linux verification was blocked: Swift was absent (build/test
returned exit 127); Docker and Podman were absent. The exact private source
checkpoint was restored on a Swift-enabled Mac and executed without changing
the four Swift source files or test file.

December 29, 2026: Apple Swift 6.4, Xcode 27.0, macOS 27.3 arm64.

- `swift package --jobs 2 resolve` succeeded: Package.resolved has 29 pins.
- `swift build --jobs 2` succeeded; elapsed 130.59 seconds for this initial
  local dependency build (not a benchmark).
- `swift test --jobs 2` succeeded: 4 tests passed in 2 suites.
- The compiled binary served 14 actual HTTP requests on a loopback-only
  temporary server. Assertions matched 200 healthy/list/detail, ordered
  pagination/filter, 201 plus Location, revision increment, 409 stale revision
  without overwriting current state, 404 missing, 400 invalid input/page,
  415 media type, 413 oversized body, and unchanged total after rejections.
  See [loopback smoke output](loopback-smoke.txt). Server stopped at end;
  no listener remained on its test port.

Commands ran with low scheduling priority and two build jobs. No real data, credentials, external application services or production deployment
were used. Network access was used only to resolve public SwiftPM dependencies.

Not tested: Linux runtime, deployment, durable storage, authentication,
production security/availability, cross-process concurrency or performance.
