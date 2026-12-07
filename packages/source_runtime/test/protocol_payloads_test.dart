// Tests supervisor-side request encoding, strict reply decoding through real
// frame bytes (encodeFrame -> FrameDecoder -> fromJson), SettingsPayload
// scoping, and SourceFailure wire encoding.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:test/scaffolding.dart';

/// Above 2^53: a JSON number would lose it, a decimal string must not.
const String bigSourceId = '9223372036854775807';

const artifact = ArtifactBinding(sha256: 'ab12', kind: 'jar', version: '1.4.2');
const source = SourceIdentity(ecosystem: 'tachi', packageId: 'eu.kanade.x', sourceId: bigSourceId, artifact: artifact);

Future<ProtocolFrame> _throughBytes(ProtocolFrame frame) async =>
    Stream<List<int>>.value(encodeFrame(frame)).transform(const FrameDecoder()).single;

Future<Map<String, Object?>> _asRequest(
  ProtocolPayload payload,
  String op, {
  FrameType type = FrameType.request,
}) async {
  final ProtocolFrame frame = await _throughBytes(
    ProtocolFrame(type: type, id: '7-1', generation: 7, op: op, payload: payload.toJson()),
  );
  check(frame.op).equals(op);
  return frame.payload!;
}

Future<Map<String, Object?>> _asReply(ProtocolPayload payload) async {
  final ProtocolFrame frame = await _throughBytes(
    ProtocolFrame(type: FrameType.response, id: '7-1', generation: 7, ok: payload.toJson()),
  );
  return frame.ok!;
}

String _json(ProtocolPayload p) => jsonEncode(p.toJson());

Future<R> _roundTripReply<R extends ProtocolPayload>(WorkerRequest<R> request, R reply) async {
  await _asRequest(request, request.operation.wire);
  final R decoded = request.decodeResponse(await _asReply(reply));
  check(_json(decoded)).equals(_json(reply));
  return decoded;
}

void main() {
  final settings = SettingsPayload(
    values: const <String, Object>{'lang': 'en', 'nsfw': false, 'pageSize': 20},
    secrets: const <String, String>{'token': 's3cr3t'},
    revision: 'rev-1',
  );
  const ref = NativeMangaRef(
    source: source,
    mangaId: '/manga/onimai',
    settingsRevision: 'rev-1',
    context: <String, Object?>{'url': '/manga/onimai', 'initialized': true},
  );

  group('worker requests and replies through frame bytes', () {
    test('handshake and worker-reported limits (KTD25)', () async {
      final HandshakeResponse r = await _roundTripReply(
        const HandshakeRequest(protocolVersions: <int>[1], maxFrameBytes: protocolMaxFrameBytes),
        HandshakeResponse(
          protocolVersion: 1,
          worker: 'tachi-jvm',
          workerVersion: '0.1.0',
          pid: 4242,
          capabilities: WorkerCapabilities(apiFamilies: const <String>{'tachi-1.5', 'tachi-1.4'}, browser: true),
          limits: WorkerReportedLimits(
            poolSize: 2,
            operationDeadline: const Duration(milliseconds: 6000),
            cancelGrace: const Duration(milliseconds: 1800),
            interactionTimeout: const Duration(minutes: 5),
            shutdownGrace: const Duration(milliseconds: 1800),
          ),
        ),
      );
      check(r.capabilities.apiFamilies).deepEquals(<String>{'tachi-1.4', 'tachi-1.5'});
      check(r.capabilities.browser).isTrue();
      check(r.limits!.poolSize).equals(2);
      check(r.limits!.operationDeadline).equals(const Duration(seconds: 6));

      final additive = HandshakeResponse.fromJson(
        jsonDecode('''
{
          "protocolVersion": 1, "worker": "tachi-jvm", "workerVersion": "0.1.0", "pid": 7,
          "capabilities": {"apiFamilies": ["tachi-1.5"], "browser": true},
          "limits": {"poolSize": 2, "operationDeadlineMs": 6000, "cancelGraceMs": 1800,
                     "interactionTimeoutMs": 300000, "shutdownGraceMs": 1800},
          "networkMode": "replay", "javaVersion": "21.0.13"
        }''') as Map<String, Object?>,
      );
      check(additive.limits!.cancelGrace).equals(const Duration(milliseconds: 1800));
    });

    test('malformed limits fail decoding', () {
      for (final bad in <Object?>[0, -5, '2000', 1.5]) {
        check(
          () => WorkerReportedLimits.fromJson(<String, Object?>{'operationDeadlineMs': bad}),
        ).throws<FormatException>();
      }
    });

    test('artifact.prepare normalizes trusted signers and decodes reply', () async {
      const signer = 'AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89';
      const signerHex = 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';
      final req = ArtifactPrepareRequest(
        artifact: const ArtifactBinding(sha256: 'apk1', kind: 'apk', version: '1.4.2'),
        inputPath: '/staging/in.apk',
        outputPath: '/staging/out.jar',
        trustedSigners: const <String>[signer, signerHex],
      );
      check(req.trustedSigners).deepEquals(<String>[signerHex]);
      final ArtifactPrepareResponse reply = await _roundTripReply(
        req,
        const ArtifactPrepareResponse(artifact: artifact, producer: 'tachi-dex2jar', converterVersion: '2.4'),
      );
      check(reply.artifact).equals(artifact);
    });

    test('package.load, search, details, settings.update, dispose, unload, shutdown', () async {
      final PackageLoadResponse loaded = await _roundTripReply(
        PackageLoadRequest(artifact: artifact, path: '/staging/x.jar', settings: settings),
        PackageLoadResponse(
          sources: <LoadedSource>[
            LoadedSource(
              sourceId: bigSourceId,
              name: 'X (EN)',
              language: 'en',
              capabilities: SourceCapabilities(
                operations: const <SourceOperation>{SourceOperation.search, SourceOperation.mangaDetails},
                apiFamilies: const <String>{'tachi-1.6'},
              ),
            ),
          ],
        ),
      );
      check(loaded.sources.single.sourceId).equals(bigSourceId);

      final WorkerSearchResponse searched = await _roundTripReply(
        const WorkerSearchRequest(
          source: source,
          settingsRevision: 'rev-1',
          request: SearchRequest(query: 'Onimai', cursor: '2'),
        ),
        WorkerSearchResponse(
          hits: <WorkerSearchHit>[
            const WorkerSearchHit(
              hit: SearchHit(ref: ref, title: 'Onimai'),
              handle: 'h-1',
            ),
          ],
          nextCursor: '3',
          warnings: const <String>['partial'],
        ),
      );
      check(searched.hits.single.handle).equals('h-1');
      check(searched.nextCursor).equals('3');

      final WorkerDetailsResponse details = await _roundTripReply(
        const WorkerDetailsRequest(source: source, settingsRevision: 'rev-1', ref: ref, handle: 'h-1'),
        WorkerDetailsResponse(
          metadata: const MangaMetadata(title: 'Onimai', authors: <String>['Nekotofu']),
          chapters: const <NativeChapter>[
            NativeChapter(chapterId: '/ch/1', sourceOrder: 0, chapterNumber: 1, title: 'Ch 1'),
          ],
        ),
      );
      check(details.metadata.title).equals('Onimai');
      check(details.chapters.single.chapterId).equals('/ch/1');

      await _roundTripReply(SettingsUpdateRequest(settings: settings), const EmptyPayload());
      await _roundTripReply(DisposeRequest(source: source, handles: const <String>['h-1']), const EmptyPayload());
      await _roundTripReply(const PackageUnloadRequest(), const EmptyPayload());
      await _roundTripReply(const ShutdownRequest(), const EmptyPayload());
    });

    test('SettingsPayload resolves scoped overrides as SettingsSnapshot does', () async {
      final snapshot = SettingsSnapshot(
        values: const <String, Object>{'lang': 'en', 'nsfw': false},
        secrets: const <String, String>{'token': 'pkg'},
        sources: <String, SourceScopedSettings>{
          bigSourceId: SourceScopedSettings(
            values: const <String, Object>{'lang': 'ja'},
            secrets: const <String, String>{'token': 'src'},
          ),
        },
      );
      final payload = SettingsPayload.fromJson(
        await _asRequest(SettingsPayload.fromSnapshot(snapshot), 'settings'),
      );
      for (final id in <String>[bigSourceId, 'other']) {
        check(payload.valuesFor(id)).deepEquals(snapshot.valuesFor(id));
        check(payload.secretsFor(id)).deepEquals(snapshot.secretsFor(id));
      }
      check(payload.allSecretValues.toSet()).deepEquals(<String>{'pkg', 'src'});
    });
  });

  group('error objects', () {
    test('every failure code round-trips through an err object', () async {
      final failures = <SourceFailure>[
        const TimeoutFailure('t'),
        const CancelledFailure('c'),
        const UnsupportedApiFailure('u'),
        const InteractionRequiredFailure('i'),
        const StaleReferenceFailure('s'),
        const ArtifactIncompatibleFailure('a'),
        const TrustFailure(TrustFailureReason.firstSeen, 'f'),
        const TrustFailure(TrustFailureReason.changed, 'g'),
        const TrustFailure(TrustFailureReason.refused, 'h'),
        const WorkerRestartedFailure('w'),
        const SourceErrorFailure('e'),
        const CapabilityUnavailableFailure('host.browser.show', 'no display'),
        const ProtocolViolationFailure('p'),
        const RuntimeUnavailableFailure('r'),
      ];
      for (final failure in failures) {
        final ProtocolFrame frame = await _throughBytes(
          ProtocolFrame(type: FrameType.response, id: '1', generation: 1, error: failure.toWire()),
        );
        final decoded = SourceFailure.fromJson(frame.error!);
        check(decoded.runtimeType).equals(failure.runtimeType);
        check(decoded.toString()).equals(failure.toString());
      }
    });

    test('withMessage keeps the subtype and extra fields', () {
      check(const TrustFailure(TrustFailureReason.refused, 'secret').withMessage('[redacted]')).isA<TrustFailure>()
        ..has((TrustFailure f) => f.reason, 'reason').equals(TrustFailureReason.refused)
        ..has((TrustFailure f) => f.message, 'message').equals('[redacted]');
      check(const CapabilityUnavailableFailure('host.browser.show', 'x').withMessage('y'))
          .isA<CapabilityUnavailableFailure>()
          .has((CapabilityUnavailableFailure f) => f.operation, 'operation')
          .equals('host.browser.show');
    });
  });

  group('strict decoding', () {
    test('missing or mistyped fields fail with FormatException', () {
      check(
        () => HandshakeResponse.fromJson(const <String, Object?>{'protocolVersion': 1, 'worker': 'x'}),
      ).throws<FormatException>().has((FormatException e) => e.message, 'message').contains('capabilities');
      check(
        () => WorkerDetailsResponse.fromJson(const <String, Object?>{'chapters': <Object?>[]}),
      ).throws<FormatException>();
      check(
        () => LoadedSource.fromJson(<String, Object?>{
          'sourceId': 1,
          'name': 'n',
          'capabilities': <String, Object?>{'operations': <Object?>[]},
        }),
      ).throws<FormatException>();
      check(
        () => WorkerSearchResponse.fromJson(const <String, Object?>{'hits': 'none'}),
      ).throws<FormatException>();
    });
  });
}
