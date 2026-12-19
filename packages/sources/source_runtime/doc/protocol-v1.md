# Source worker protocol, version 1

This protocol connects the supervisor (`WorkerSupervisor` in `package:source_runtime`) to a source worker: the shared Tachi JVM worker on desktop, the `:source_runtime` Android service process (over AIDL + Binder), or the in-VM OpenJDK Zero worker on iOS. It implements KTD4 and KTD20 of the source runners plan.

**The Protobuf schema and Dart types are the source of truth:**
- Schema: [`proto/worker_rpc.proto`](../../../proto/worker_rpc.proto) (`mangabackup.rpc.v1`)
- Dart framing & payloads: [`lib/src/backends/protocol.dart`](../lib/src/backends/protocol.dart), [`lib/src/backends/protocol_payloads.dart`](../lib/src/backends/protocol_payloads.dart), and generated [`lib/src/backends/proto/worker_rpc.pb.dart`](../lib/src/backends/proto/worker_rpc.pb.dart)
- Kotlin framing & payloads: `tools/tachi-source-runner/src/main/kotlin/protocol/{Wire.kt,Payloads.kt}` (`kotlinx-serialization-protobuf`)
- Cross-language verification: `packages/source_runtime/test/wire_vectors_test.dart` writes binary Protobuf golden frames to `fixtures/wire_vectors/worker_protocol.json`, which `tools/tachi-source-runner/src/test/kotlin/WireVectorsTest.kt` decodes and re-encodes.

## Transport & Framing

- **Byte streams (desktop stdin/stdout, iOS in-VM pipes):** each frame is a 4-byte big-endian `uint32` length prefix followed by that many bytes of a serialized `mangabackup.rpc.v1.RpcFrame`.
- **Android Binder IPC:** `ISourceRuntime` / `ISourceRuntimeReply` AIDL transfers each raw serialized `RpcFrame` inside `FramePayload` (inline for small frames, read-only `ParcelFileDescriptor` for large frames); `ServiceWorkerProcess` and `WorkerHost` add/strip the 4-byte length prefix at the process boundary.
- **Size limit:** a serialized `RpcFrame` body may be at most 16 MiB (`16,777,216` bytes), excluding the 4-byte length prefix. Larger frames fail visibly and are never truncated.
- **Logs & redaction:** logs go to stderr only (any unexpected stdout text fails the session as `protocol-violation`). The supervisor redacts stderr line by line before it reaches any log, removing `Cookie`, `Set-Cookie`, `Authorization` values, URL credentials, and every secret sent to the worker.
- **Environment:** the supervisor gives desktop worker subprocesses a scrubbed environment.

## Envelope (`RpcFrame`)

| Field | Tag | Type | Meaning |
|---|---|---|---|
| `version` | 1 | `int32` | Protocol version; always `1`. Any other value is a `protocol-violation`. |
| `type` | 2 | `FrameType` | `REQ`, `RES`, `CANCEL`, `RREQ`, `RRES`, or `EVENT`. |
| `id` | 3 | `string` | Opaque request ID (`"<gen>-<n>"` from supervisor; worker chooses `rreq` IDs). |
| `gen` | 4 | `int64` | Session generation; increments on every worker (re)start. |
| `op` | 5 | `optional string` | Operation name (`REQ`, `RREQ`, `EVENT`). |
| `pkg` | 6 | `optional string` | Package ID for per-package operations. |
| `of` | 7 | `optional string` | On `RREQ`: the `id` of the in-flight `REQ` that caused it. |
| `payload` | 8 | `optional bytes` | Serialized request/event Protobuf message (`REQ`, `RREQ`, `EVENT`). |
| `ok` | 9 | `optional bytes` | Serialized success Protobuf message (`RES`, `RRES`). |
| `err` | 10 | `optional RpcError` | Failure (`RES`, `RRES`): `{code, message, operation?, trust?}`. |

### Wire Compatibility Rules (`protoc --dart_out` ↔ `kotlinx-serialization-protobuf`)

1. Kotlin `@Serializable` classes use proto3 zero defaults (`0`, `0L`, `""`, `false`, empty collections, `null` for `optional`) so `ProtoBuf` (`encodeDefaults = false`) matches `protoc` output.
2. `HandshakeRequest.protocol_versions` uses `[packed = false]` to match `kotlinx-serialization-protobuf`'s default unpacked repeated primitives.
3. Empty serialized messages (0 bytes, e.g. `package.unload`, `shutdown`, empty `ok` replies) are treated as `emptyProtoBytes` when `err` is absent on `RES`/`RRES` or on payload-carrying frame types.

### Session Rules

- **Generations:** every frame from the worker must carry the current `gen`; any mismatch fails the session.
- **Replies:** each `REQ` gets exactly one `RES`. A `RES` for an unknown `id`, or an `ok` payload that fails Protobuf decoding / required-field validation, fails the whole session. A malformed `RREQ` payload is answered with `err.code = "protocol-violation"` and the session continues.
- **Reverse requests:** an `RREQ` is valid only while its originating request (`of`) is in flight; orphaned `RREQ`s fail the session. Late `RRES` replies from a fenced generation are discarded.
- **Cancellation:** on `CANCEL`, stop cooperatively and reply `cancelled`. If the operation does not settle within `cancelGraceMs`, the supervisor kills and restarts the worker.
- **Concurrency:** per-package operations serialize per package; distinct packages run concurrently up to `poolSize`. `handshake` and `shutdown` bypass package queues.
- **Deadlines & interaction pause:** operation deadlines start at dispatch (excluding queue wait) and pause while `host.browser.show` is active, bounded separately by `interactionTimeoutMs`. The supervisor notifies the worker with `interaction.started` / `interaction.ended` events so worker-side deadlines pause in sync.

### Error Codes (`RpcError.code`)

`timeout`, `cancelled`, `unsupported-api`, `interaction-required`, `stale-reference`, `artifact-incompatible` (with optional `trust`: `first-seen` | `changed` | `refused`), `worker-restarted`, `source-error`, `capability-unavailable` (with optional `operation`), `protocol-violation`, `runtime-unavailable`. Unknown codes decode as `source-error`.

## Operations (supervisor → worker)

| `op` | `pkg` | Request Protobuf message | Reply Protobuf message |
|---|---|---|---|
| `handshake` | — | `HandshakeRequest` | `HandshakeResponse` |
| `artifact.prepare` | yes (need not be loaded) | `ArtifactPrepareRequest` | `ArtifactPrepareResponse` |
| `package.load` | yes | `PackageLoadRequest` | `PackageLoadResponse` |
| `package.unload` | yes | *(empty)* | *(empty)* |
| `settings.update` | yes | `SettingsUpdateRequest` | *(empty)* |
| `search` | yes | `SearchRequest` | `SearchResponse` |
| `details` | yes | `DetailsRequest` | `DetailsResponse` |
| `dispose` | yes | `DisposeRequest` | *(empty)* |
| `shutdown` | — | *(empty)* | *(empty)*, then flush and exit |

## Reverse Requests (worker → supervisor, KTD20)

| `op` | Request Protobuf message | Reply Protobuf message |
|---|---|---|
| `host.browser.open` | `HostBrowserOpenRequest` | `HostBrowserOpenResponse` |
| `host.browser.load` | `HostBrowserLoadRequest` | `HostBrowserPageResponse` |
| `host.browser.loadData` | `HostBrowserLoadDataRequest` | `HostBrowserPageResponse` |
| `host.browser.evaluate` | `HostBrowserEvaluateRequest` | `HostBrowserEvaluateResponse` |
| `host.browser.setMessageHandler` | `HostBrowserSetMessageHandlerRequest` | *(empty)* |
| `host.browser.getCookies` | `HostBrowserGetCookiesRequest` | `HostBrowserCookiesResponse` |
| `host.browser.setCookie` | `HostBrowserSetCookieRequest` | *(empty)* |
| `host.browser.setUserAgent` | `HostBrowserSetUserAgentRequest` | *(empty)* |
| `host.browser.show` | `HostBrowserSessionRequest` | `HostBrowserShowResponse` |
| `host.browser.close` | `HostBrowserSessionRequest` | *(empty)* |
| `host.browser.endInteraction` | `HostBrowserSessionRequest` | *(empty)* |

## Events (supervisor → worker)

| `op` | Payload Protobuf message |
|---|---|
| `host.browser.message` | `HostBrowserMessageEvent` |
| `interaction.started` | `InteractionStartedEvent` |
| `interaction.ended` | `InteractionEndedEvent` |
