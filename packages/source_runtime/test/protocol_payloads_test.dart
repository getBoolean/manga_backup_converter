// Round-trips every protocol 1.3 payload through real frame bytes
// (encodeFrame → FrameDecoder → fromJson), so decoded JSON types
// (Map<String, dynamic>, List<dynamic>) are what the decoders see.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:source_runtime/source_runtime.dart';
import 'package:test/scaffolding.dart';

/// Above 2^53: a JSON number would lose it, a decimal string must not.
const String bigSourceId = '9223372036854775807';

const artifact = ArtifactBinding(sha256: 'ab12', kind: 'jar', version: '1.4.2');
const source = SourceIdentity(ecosystem: 'tachi', packageId: 'eu.kanade.x', sourceId: bigSourceId, artifact: artifact);

Future<ProtocolFrame> _throughBytes(ProtocolFrame frame) async =>
    Stream<List<int>>.value(encodeFrame(frame)).transform(const FrameDecoder()).single;

/// Sends [payload] as a request (`payload`) and returns what the peer decodes.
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

/// Sends [payload] as a reply (`ok`) and returns what the peer decodes.
Future<Map<String, Object?>> _asReply(ProtocolPayload payload, {FrameType type = FrameType.response}) async {
  final ProtocolFrame frame = await _throughBytes(
    ProtocolFrame(type: type, id: '7-1', generation: 7, ok: payload.toJson()),
  );
  return frame.ok!;
}

String _json(ProtocolPayload p) => jsonEncode(p.toJson());

/// Round-trips a worker request and its reply; returns the decoded pair.
Future<(WorkerRequest<ProtocolPayload>, ProtocolPayload)> _workerRoundTrip<R extends ProtocolPayload>(
  WorkerRequest<R> request,
  R reply,
) async {
  final WorkerOperation? op = WorkerOperation.fromWire(request.operation.wire);
  check(op).equals(request.operation);
  final WorkerRequest<ProtocolPayload> decoded = WorkerRequest.fromWire(op!, await _asRequest(request, op.wire));
  check(decoded.runtimeType).equals(request.runtimeType);
  check(_json(decoded)).equals(_json(request));
  final R decodedReply = request.decodeResponse(await _asReply(reply));
  check(_json(decodedReply)).equals(_json(reply));
  return (decoded, decodedReply);
}

/// Round-trips a reverse request and its reply; returns the decoded pair.
Future<(HostBrowserRequest<ProtocolPayload>, ProtocolPayload)> _browserRoundTrip<R extends ProtocolPayload>(
  HostBrowserRequest<R> request,
  R reply,
) async {
  final HostBrowserOperation? op = HostBrowserOperation.fromWire(request.operation.wire);
  check(op).equals(request.operation);
  final HostBrowserRequest<ProtocolPayload> decoded = HostBrowserRequest.fromWire(
    op!,
    await _asRequest(request, op.wire, type: FrameType.reverseRequest),
  );
  check(decoded.runtimeType).equals(request.runtimeType);
  check(_json(decoded)).equals(_json(request));
  final R decodedReply = request.decodeResponse(await _asReply(reply, type: FrameType.reverseResponse));
  check(_json(decodedReply)).equals(_json(reply));
  return (decoded, decodedReply);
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

  group('worker operations round-trip through frame bytes', () {
    test('every operation has a wire name and a typed request', () {
      check(WorkerOperation.values.map((WorkerOperation o) => o.wire).toList()).deepEquals(<String>[
        'handshake',
        'artifact.prepare',
        'package.load',
        'package.unload',
        'settings.update',
        'search',
        'details',
        'dispose',
        'shutdown',
      ]);
      check(WorkerOperation.fromWire('nope')).isNull();
    });

    test('handshake', () async {
      final (WorkerRequest<ProtocolPayload> req, ProtocolPayload reply) = await _workerRoundTrip(
        const HandshakeRequest(protocolVersions: <int>[1], protocolMinor: 1, maxFrameBytes: protocolMaxFrameBytes),
        HandshakeResponse(
          protocolVersion: 1,
          protocolMinor: 1,
          worker: 'tachi-jvm',
          workerVersion: '0.1.0',
          pid: 4242,
          capabilities: WorkerCapabilities(apiFamilies: const <String>{'tachi-1.5', 'tachi-1.4'}, browser: true),
        ),
      );
      check((req as HandshakeRequest).protocolMinor).equals(1);
      final r = reply as HandshakeResponse;
      check(r.protocolMinor).equals(1);
      check(r.capabilities.apiFamilies).deepEquals(<String>{'tachi-1.4', 'tachi-1.5'});
      check(r.capabilities.browser).isTrue();
      check(r.limits).isNull();
      check(r.sizing).isNull();
    });

    test('handshake limits and sizing (KTD25)', () async {
      final (_, ProtocolPayload reply) = await _workerRoundTrip(
        const HandshakeRequest(protocolVersions: <int>[1], protocolMinor: 1, maxFrameBytes: protocolMaxFrameBytes),
        HandshakeResponse(
          protocolVersion: 1,
          protocolMinor: 1,
          worker: 'tachi-jvm',
          capabilities: WorkerCapabilities(),
          limits: WorkerReportedLimits(
            poolSize: 2,
            operationDeadline: const Duration(milliseconds: 6000),
            cancelGrace: const Duration(milliseconds: 1800),
            interactionTimeout: const Duration(minutes: 5),
            shutdownGrace: const Duration(milliseconds: 1800),
          ),
          sizing: WorkerSizing(
            rule: const <String, Object?>{'source': 'docs/validation/source-runners/desktop/x.md', 'coresFactor': 0.5},
            inputs: const <String, Object?>{'cores': 8, 'maxHeapMiB': 512},
            derived: WorkerReportedLimits(poolSize: 4),
            overridden: const <String>{'poolSize'},
          ),
        ),
      );
      final r = reply as HandshakeResponse;
      check(r.limits!.poolSize).equals(2);
      check(r.limits!.operationDeadline).equals(const Duration(seconds: 6));
      check(r.limits!.interactionTimeout).equals(const Duration(minutes: 5));
      check(r.sizing!.rule!['coresFactor']).equals(0.5);
      check(r.sizing!.inputs['cores']).equals(8);
      check(r.sizing!.derived!.poolSize).equals(4);
      check(r.sizing!.overridden).deepEquals(<String>{'poolSize'});
    });

    test('the Tachi worker handshake decodes, including additive fields', () {
      final r = HandshakeResponse.fromJson(
        jsonDecode('''
{
          "protocolVersion": 1, "protocolMinor": 1, "worker": "tachi-jvm", "workerVersion": "0.1.0", "pid": 7,
          "capabilities": {"apiFamilies": ["tachi-1.5"], "browser": true},
          "limits": {"poolSize": 2, "operationDeadlineMs": 6000, "cancelGraceMs": 1800,
                     "interactionTimeoutMs": 300000, "shutdownGraceMs": 1800},
          "sizing": {"rule": null, "inputs": {"cores": 8, "maxHeapMiB": 512},
                     "derived": {"poolSize": 2, "operationDeadlineMs": 6000, "cancelGraceMs": 1800,
                                 "interactionTimeoutMs": 300000, "shutdownGraceMs": 1800},
                     "overridden": ["poolSize"]},
          "networkMode": "replay", "javaVersion": "21.0.13"
        }''') as Map<String, Object?>,
      );
      check(r.limits!.cancelGrace).equals(const Duration(milliseconds: 1800));
      check(r.sizing!.rule).isNull();
      check(r.sizing!.inputs['maxHeapMiB']).equals(512);
    });

    test('the Paperback worker handshake keeps its QuickJS limits uninterpreted', () {
      final r = HandshakeResponse.fromJson(<String, Object?>{
        'protocolVersion': 1,
        'worker': 'paperback',
        'capabilities': <String, Object?>{'apiFamilies': <String>[], 'browser': false},
        'limits': <String, Object?>{
          'memoryLimitBytes': 67108864,
          'maxStackBytes': 1048576,
          'operationDeadlineMicros': 30000000,
          'jobSliceMicros': 5000,
        },
      });
      check(r.protocolMinor).equals(0);
      check(r.limits!.operationDeadline).isNull();
      check(r.limits!.poolSize).isNull();
      check(r.limits!.fields['memoryLimitBytes']).equals(67108864);
    });

    test('a 1.0 handshake decodes as minor 0', () {
      check(
        HandshakeRequest.fromJson(const <String, Object?>{
          'protocolVersions': <int>[1],
          'maxFrameBytes': 1024,
        }).protocolMinor,
      ).equals(0);
    });

    test('malformed limits fail decoding', () {
      for (final bad in <Object?>[0, -5, '2000', 1.5]) {
        check(
          () => WorkerReportedLimits.fromJson(<String, Object?>{'operationDeadlineMs': bad}),
        ).throws<FormatException>();
      }
      check(
        () => HandshakeResponse.fromJson(<String, Object?>{
          'protocolVersion': 1,
          'protocolMinor': -1,
          'worker': 'w',
          'capabilities': <String, Object?>{'apiFamilies': <String>[], 'browser': false},
        }),
      ).throws<FormatException>();
    });

    const signer = 'AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89';
    const signerHex = 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';

    test('artifact.prepare carries the trusted signers', () async {
      final (WorkerRequest<ProtocolPayload> req, ProtocolPayload reply) = await _workerRoundTrip(
        ArtifactPrepareRequest(
          artifact: const ArtifactBinding(sha256: 'apk1', kind: 'apk', version: '1.4.2'),
          inputPath: '/staging/in.apk',
          outputPath: '/staging/out.jar',
          trustedSigners: const <String>[signer, signerHex],
        ),
        const ArtifactPrepareResponse(artifact: artifact, producer: 'tachi-dex2jar', converterVersion: '2.4'),
      );
      check((req as ArtifactPrepareRequest).artifact.kind).equals('apk');
      check(req.trustedSigners).deepEquals(<String>[signerHex]);
      check((reply as ArtifactPrepareResponse).artifact).equals(artifact);
    });

    test('artifact.prepare from a 1.0 supervisor decodes with no signers; bad fingerprints fail', () {
      final request = ArtifactPrepareRequest.fromJson(<String, Object?>{
        'artifact': artifact.toJson(),
        'inputPath': '/in',
        'outputPath': '/out',
      });
      check(request.trustedSigners).isEmpty();
      check(
        () => ArtifactPrepareRequest.fromJson(<String, Object?>{
          'artifact': artifact.toJson(),
          'inputPath': '/in',
          'outputPath': '/out',
          'trustedSigners': <String>['not-a-fingerprint'],
        }),
      ).throws<FormatException>();
    });

    test('artifact.prepare does not need a loaded package; search does', () {
      final prepare = ArtifactPrepareRequest(
        artifact: artifact,
        inputPath: '/in',
        outputPath: '/out',
        trustedSigners: const <String>[signerHex],
      );
      bool nothingLoaded(String _) => false;
      check(WorkerOperation.artifactPrepare.requiresLoadedPackage).isFalse();
      check(prepare.admissionFailure(packageId: 'eu.kanade.x', isLoaded: nothingLoaded)).isNull();
      check(
        const PackageUnloadRequest().admissionFailure(packageId: 'eu.kanade.x', isLoaded: nothingLoaded),
      ).isA<RuntimeUnavailableFailure>();
      check(
        PackageLoadRequest(
          artifact: artifact,
          path: '/p',
          settings: settings,
        ).admissionFailure(packageId: 'eu.kanade.x', isLoaded: nothingLoaded),
      ).isNull();
      check(
        const HandshakeRequest(
          protocolVersions: <int>[1],
          maxFrameBytes: 1,
        ).admissionFailure(packageId: null, isLoaded: nothingLoaded),
      ).isNull();
      check(prepare.admissionFailure(packageId: null, isLoaded: nothingLoaded)).isA<ProtocolViolationFailure>();
      const search = WorkerSearchRequest(
        source: source,
        settingsRevision: 'rev-1',
        request: SearchRequest(query: 'q'),
      );
      check(search.admissionFailure(packageId: 'eu.kanade.x', isLoaded: nothingLoaded))
          .isA<RuntimeUnavailableFailure>();
      check(search.admissionFailure(packageId: 'eu.kanade.x', isLoaded: (_) => true)).isNull();
    });

    test('package.load carries typed settings and secrets', () async {
      final (WorkerRequest<ProtocolPayload> req, ProtocolPayload reply) = await _workerRoundTrip(
        PackageLoadRequest(artifact: artifact, path: '/staging/x.jar', settings: settings),
        PackageLoadResponse(
          sources: <LoadedSource>[
            LoadedSource(
              sourceId: bigSourceId,
              name: 'X (EN)',
              language: 'en',
              capabilities: SourceCapabilities(
                operations: const <SourceOperation>{SourceOperation.search, SourceOperation.mangaDetails},
                requiresBrowser: true,
              ),
            ),
          ],
        ),
      );
      final SettingsPayload s = (req as PackageLoadRequest).settings;
      check(s.values['nsfw']).isA<bool>().isFalse();
      check(s.values['pageSize']).isA<int>().equals(20);
      check(s.secrets).deepEquals(<String, String>{'token': 's3cr3t'});
      final LoadedSource loaded = (reply as PackageLoadResponse).sources.single;
      check(loaded.sourceId).equals(bigSourceId);
      check(loaded.capabilities.requiresBrowser).isTrue();
    });

    test('package.unload', () async {
      await _workerRoundTrip(const PackageUnloadRequest(), const EmptyPayload());
    });

    test('settings.update', () async {
      final (WorkerRequest<ProtocolPayload> req, _) = await _workerRoundTrip(
        SettingsUpdateRequest(settings: settings),
        const EmptyPayload(),
      );
      check((req as SettingsUpdateRequest).settings.revision).equals('rev-1');
    });

    test('settings carry string sets and source scopes', () async {
      final scoped = SettingsPayload.fromSnapshot(
        SettingsSnapshot(
          values: const <String, Object>{
            'lang': 'en',
            'blockedGenres': <String>['romance', 'action', 'romance'],
          },
          secrets: const <String, String>{'token': 'pkg-token'},
          sources: <String, SourceScopedSettings>{
            bigSourceId: SourceScopedSettings(
              values: const <String, Object>{
                'lang': 'ja',
                'formats': <String>['webp'],
              },
              secrets: const <String, String>{'password': 'src-secret'},
            ),
          },
        ),
      );
      final (WorkerRequest<ProtocolPayload> req, _) = await _workerRoundTrip(
        SettingsUpdateRequest(settings: scoped),
        const EmptyPayload(),
      );
      final SettingsPayload s = (req as SettingsUpdateRequest).settings;
      check(s.values['blockedGenres']).isA<List<String>>().deepEquals(<String>['action', 'romance']);
      check(s.sources.keys).deepEquals(<String>[bigSourceId]);
      check(s.sources[bigSourceId]!.values['lang']).equals('ja');
      check(s.sources[bigSourceId]!.values['formats']).isA<List<String>>().deepEquals(<String>['webp']);
      check(s.sources[bigSourceId]!.secrets).deepEquals(<String, String>{'password': 'src-secret'});
      check(s.revision).equals(scoped.revision);
      check(s.needsProtocol11).isTrue();
      check(settings.needsProtocol11).isFalse();
    });

    test('settings from a 1.0 supervisor have no scopes; malformed scopes and arrays fail', () {
      final plain = SettingsPayload.fromJson(<String, Object?>{
        'values': <String, Object?>{'lang': 'en'},
        'secrets': <String, Object?>{},
        'revision': 'r',
      });
      check(plain.sources).isEmpty();
      check(jsonEncode(plain.toJson())).equals('{"values":{"lang":"en"},"secrets":{},"revision":"r"}');
      for (final bad in <Map<String, Object?>>[
        <String, Object?>{
          'values': <String, Object?>{
            'set': <Object?>['a', 1],
          },
          'secrets': <String, Object?>{},
          'revision': 'r',
        },
        <String, Object?>{
          'values': <String, Object?>{},
          'secrets': <String, Object?>{},
          'revision': 'r',
          'sources': <String, Object?>{'1': 'not an object'},
        },
        <String, Object?>{
          'values': <String, Object?>{},
          'secrets': <String, Object?>{},
          'revision': 'r',
          'sources': <String, Object?>{
            '1': <String, Object?>{
              'secrets': <String, Object?>{'k': 1},
            },
          },
        },
      ]) {
        check(() => SettingsPayload.fromJson(bad)).throws<FormatException>();
      }
    });

    test('settings payloads mirror a snapshot', () {
      final snapshot = SettingsSnapshot(
        values: const <String, Object>{'nsfw': true},
        secrets: const <String, String>{'password': 'p'},
      );
      final payload = SettingsPayload.fromSnapshot(snapshot);
      check(payload.revision).equals(snapshot.revision);
      check(payload.values).deepEquals(<String, Object>{'nsfw': true});
      check(payload.secrets).deepEquals(<String, String>{'password': 'p'});
    });

    test('search', () async {
      final (WorkerRequest<ProtocolPayload> req, ProtocolPayload reply) = await _workerRoundTrip(
        const WorkerSearchRequest(
          source: source,
          settingsRevision: 'rev-1',
          request: SearchRequest(query: 'onimai', cursor: 'page-2'),
        ),
        WorkerSearchResponse(
          hits: <WorkerSearchHit>[
            const WorkerSearchHit(
              hit: SearchHit(ref: ref, title: 'Onimai', coverUrl: 'https://x.test/c.jpg', authors: <String>['A']),
              handle: 'h-1',
            ),
            const WorkerSearchHit(
              hit: SearchHit(ref: ref, title: 'No handle'),
            ),
          ],
          nextCursor: 'page-3',
          warnings: const <String>['[CB] selector failed'],
        ),
      );
      check((req as WorkerSearchRequest).source.sourceId).equals(bigSourceId);
      check(req.request.cursor).equals('page-2');
      final r = reply as WorkerSearchResponse;
      check(r.hits.first.handle).equals('h-1');
      check(r.hits.first.hit.ref.source.sourceId).equals(bigSourceId);
      check(r.hits.first.hit.ref.context['initialized']).equals(true);
      check(r.hits.last.handle).isNull();
    });

    test('details', () async {
      final (WorkerRequest<ProtocolPayload> req, ProtocolPayload reply) = await _workerRoundTrip(
        const WorkerDetailsRequest(source: source, settingsRevision: 'rev-1', ref: ref, handle: 'h-1'),
        WorkerDetailsResponse(
          metadata: const MangaMetadata(
            title: 'Onimai',
            authors: <String>['Nekotofu'],
            status: PublishingStatus.ongoing,
            contentRating: ContentRatingLevel.suggestive,
          ),
          chapters: <NativeChapter>[
            NativeChapter(
              chapterId: '/c/1',
              sourceOrder: 0,
              chapterNumber: 1,
              scanlators: const <String>['A', 'B'],
              dateUploaded: DateTime.utc(2024, 1, 2),
            ),
          ],
        ),
      );
      check((req as WorkerDetailsRequest).ref.mangaId).equals('/manga/onimai');
      check(req.handle).equals('h-1');
      final r = reply as WorkerDetailsResponse;
      check(r.metadata.status).equals(PublishingStatus.ongoing);
      check(r.chapters.single.scanlators).deepEquals(<String>['A', 'B']);
      check(r.chapters.single.dateUploaded).equals(DateTime.utc(2024, 1, 2));
    });

    test('dispose, with and without explicit handles', () async {
      await _workerRoundTrip(DisposeRequest(source: source, handles: const <String>['h-1']), const EmptyPayload());
      final (WorkerRequest<ProtocolPayload> all, _) = await _workerRoundTrip(
        DisposeRequest(source: source),
        const EmptyPayload(),
      );
      check((all as DisposeRequest).handles).isNull();
    });

    test('shutdown', () async {
      await _workerRoundTrip(const ShutdownRequest(), const EmptyPayload());
    });
  });

  group('host.browser.* round-trip through frame bytes', () {
    test('every reverse operation has a wire name', () {
      check(HostBrowserOperation.values.map((HostBrowserOperation o) => o.wire).toList()).deepEquals(<String>[
        'host.browser.open',
        'host.browser.load',
        'host.browser.loadData',
        'host.browser.evaluate',
        'host.browser.setMessageHandler',
        'host.browser.getCookies',
        'host.browser.setCookie',
        'host.browser.setUserAgent',
        'host.browser.show',
        'host.browser.close',
        'host.browser.addPageStartScript',
        'host.browser.setRequestInterception',
        'host.browser.respond',
        'host.browser.endInteraction',
      ]);
      check(
        HostBrowserOperation.values.where((HostBrowserOperation o) => o.sinceMinor == 2).map((o) => o.wire).toList(),
      ).deepEquals(<String>[
        'host.browser.addPageStartScript',
        'host.browser.setRequestInterception',
        'host.browser.respond',
      ]);
      check(
        HostBrowserOperation.values.where((HostBrowserOperation o) => o.sinceMinor == 3).map((o) => o.wire).toList(),
      ).deepEquals(<String>['host.browser.endInteraction']);
    });

    test('open', () async {
      await _browserRoundTrip(
        const HostBrowserOpen(sourceId: bigSourceId, userAgent: 'UA/1'),
        const HostBrowserOpened(session: 's-1'),
      );
    });

    test('load and loadData', () async {
      final (HostBrowserRequest<ProtocolPayload> load, ProtocolPayload page) = await _browserRoundTrip(
        HostBrowserLoad(
          session: 's-1',
          url: Uri.parse('https://x.test/a?b=1'),
          headers: const <String, String>{'Referer': 'https://x.test/'},
        ),
        HostBrowserPage(finalUrl: Uri.parse('https://x.test/b'), status: 200),
      );
      check((load as HostBrowserLoad).headers).deepEquals(<String, String>{'Referer': 'https://x.test/'});
      check((page as HostBrowserPage).status).equals(200);
      await _browserRoundTrip(
        HostBrowserLoadData(session: 's-1', html: '<p>漫画</p>', baseUrl: Uri.parse('https://x.test/')),
        HostBrowserPage(finalUrl: Uri.parse('https://x.test/')),
      );
    });

    test('evaluate', () async {
      await _browserRoundTrip(
        const HostBrowserEvaluate(session: 's-1', script: 'document.title'),
        const HostBrowserEvaluated(result: '"ok"'),
      );
    });

    test('setMessageHandler, setUserAgent, show and close', () async {
      await _browserRoundTrip(
        const HostBrowserSetMessageHandler(session: 's-1', name: 'bridge', enabled: true),
        const EmptyPayload(),
      );
      await _browserRoundTrip(const HostBrowserSetUserAgent(session: 's-1', userAgent: 'UA/2'), const EmptyPayload());
      await _browserRoundTrip(const HostBrowserShow(session: 's-1'), const HostBrowserShown());
      await _browserRoundTrip(const HostBrowserClose(session: 's-1'), const EmptyPayload());
    });

    test('getCookies and setCookie', () async {
      final cookie = BrowserCookie(
        name: 'cf_clearance',
        value: 'v',
        domain: 'x.test',
        path: '/',
        expires: DateTime.utc(2030),
        secure: true,
        httpOnly: true,
      );
      final (_, ProtocolPayload cookies) = await _browserRoundTrip(
        HostBrowserGetCookies(session: 's-1', url: Uri.parse('https://x.test/')),
        HostBrowserCookies(cookies: <BrowserCookie>[cookie]),
      );
      check((cookies as HostBrowserCookies).cookies.single.expires).equals(DateTime.utc(2030));
      await _browserRoundTrip(
        HostBrowserSetCookie(session: 's-1', url: Uri.parse('https://x.test/'), cookie: cookie),
        const EmptyPayload(),
      );
    });

    test('the host.browser.message event', () async {
      const event = HostBrowserMessage(session: 's-1', name: 'bridge', message: '{"ready":true}');
      final Map<String, Object?> decoded = await _asRequest(event, HostBrowserMessage.op, type: FrameType.event);
      check(_json(HostBrowserMessage.fromJson(decoded))).equals(_json(event));
    });
  });

  group('host.browser.* 1.2 additions round-trip through frame bytes', () {
    test('open carries capabilities; a feature the peer does not list is unavailable', () async {
      final caps = BrowserCapabilities(
        available: const <BrowserFeature>{BrowserFeature.observeNavigations, BrowserFeature.pageStartScripts},
        unavailable: const <BrowserFeature, String>{BrowserFeature.replaceRequests: 'WebKit cannot substitute'},
      );
      final (_, ProtocolPayload reply) = await _browserRoundTrip(
        const HostBrowserOpen(sourceId: bigSourceId),
        HostBrowserOpened(session: 's-1', capabilities: caps),
      );
      final BrowserCapabilities decoded = (reply as HostBrowserOpened).effectiveCapabilities;
      check(decoded).equals(caps);
      check(decoded.interceptionTier).equals(BrowserInterceptionTier.observe);
      check(decoded.reasonFor(BrowserFeature.replaceRequests)).equals('WebKit cannot substitute');
      check(decoded.reasonFor(BrowserFeature.scriptErrors)).equals(BrowserCapabilities.notReported);
    });

    test('capabilities from a newer peer ignore unknown features; a 1.1 open reply reports none', () {
      final caps = BrowserCapabilities.fromJson(const <String, Object?>{
        'available': <Object?>['scriptErrors', 'teleport'],
        'unavailable': <String, Object?>{'warpDrive': 'no', 'observeSubresources': ''},
      });
      check(caps.available).deepEquals(<BrowserFeature>{BrowserFeature.scriptErrors});
      check(caps.reasonFor(BrowserFeature.observeSubresources)).isNotNull().isNotEmpty();
      final legacy = HostBrowserOpened.fromJson(const <String, Object?>{'session': 's'});
      check(legacy.capabilities).isNull();
      check(legacy.effectiveCapabilities.interceptionTier).equals(BrowserInterceptionTier.none);
      check(legacy.toJson().containsKey('capabilities')).isFalse();
      check(
        () => BrowserCapabilities.fromJson(const <String, Object?>{'available': 'all'}),
      ).throws<FormatException>();
    });

    test('evaluate replies carry a script error that a 1.1 peer reads as null', () async {
      final (_, ProtocolPayload reply) = await _browserRoundTrip(
        const HostBrowserEvaluate(session: 's-1', script: 'throw new Error("boom")'),
        const HostBrowserEvaluated.scriptError('Error: boom'),
      );
      final evaluated = reply as HostBrowserEvaluated;
      check(evaluated.result).equals('null');
      check(evaluated.toOutcome()).isA<BrowserScriptError<String>>();
      check(evaluated.toOutcome().androidCompatible.valueOrNull).equals('null');
      check(const HostBrowserEvaluated(result: '2').toJson()).deepEquals(<String, Object?>{'result': '2'});
      check(const HostBrowserEvaluated(result: 'null').toOutcome()).isA<BrowserCompleted<String>>();
    });

    test('addPageStartScript and setRequestInterception', () async {
      await _browserRoundTrip(
        const HostBrowserAddPageStartScript(session: 's-1', script: 'window.__x = 1'),
        const EmptyPayload(),
      );
      for (final HostBrowserInterception mode in HostBrowserInterception.values) {
        await _browserRoundTrip(HostBrowserSetRequestInterception(session: 's-1', mode: mode), const EmptyPayload());
      }
      check(
        () => HostBrowserSetRequestInterception.fromJson(const <String, Object?>{'session': 's', 'mode': 'all'}),
      ).throws<FormatException>();
    });

    test('respond carries a replacement or null, and refuses a redirect replacement', () async {
      final (HostBrowserRequest<ProtocolPayload> decoded, _) = await _browserRoundTrip(
        HostBrowserRespond(
          session: 's-1',
          requestId: 'q1',
          response: BrowserReplacement(
            status: 200,
            headers: const <String, String>{'content-type': 'text/plain'},
            body: const <int>[0, 255, 10],
          ),
        ),
        const EmptyPayload(),
      );
      check((decoded as HostBrowserRespond).response!.body).deepEquals(<int>[0, 255, 10]);
      await _browserRoundTrip(const HostBrowserRespond(session: 's-1', requestId: 'q2'), const EmptyPayload());
      for (final status in <int>[302, 99, 600]) {
        check(
          () => HostBrowserRespond.fromJson(<String, Object?>{
            'session': 's',
            'requestId': 'q',
            'response': <String, Object?>{'status': status},
          }),
        ).throws<FormatException>();
      }
    });

    test('the host.browser.request event forwards method, headers and body', () async {
      final event = HostBrowserRequestEvent(
        session: 's-1',
        requestId: 'q7',
        request: BrowserRequest(
          url: Uri.parse('https://mangafire.to/@waf/verify'),
          method: 'post',
          headers: const <String, String>{'sec-ch-ua': '"Chromium";v="130"', 'Content-Type': 'application/json'},
          body: utf8.encode('{"answer":42}'),
          context: BrowserRequestContext.fetch,
        ),
      );
      final Map<String, Object?> wire = await _asRequest(event, HostBrowserRequestEvent.op, type: FrameType.event);
      final decoded = HostBrowserRequestEvent.fromJson(wire);
      check(_json(decoded)).equals(_json(event));
      check(decoded.request.method).equals('POST');
      check(decoded.request.header('content-type')).equals('application/json');
      check(utf8.decode(decoded.request.body!)).equals('{"answer":42}');
      check(decoded.request.context).equals(BrowserRequestContext.fetch);
      check(HostBrowserRequestEvent.fromJson(<String, Object?>{...wire, 'context': 'beacon'}).request.context).equals(
        BrowserRequestContext.other,
      );
    });

    test('a body above the forwarding limit is omitted, never truncated', () {
      final big = HostBrowserRequestEvent.forward(
        session: 's',
        request: BrowserRequest(
          url: Uri.parse('https://x.test/upload'),
          method: 'POST',
          body: Uint8List(hostBrowserMaxForwardedBodyBytes + 1),
        ),
      );
      check(big.request.body).isNull();
      check(big.request.bodyOmitted).isTrue();
      check(big.toJson()['bodyBase64']).isNull();
      final small = HostBrowserRequestEvent.forward(
        session: 's',
        request: BrowserRequest(url: Uri.parse('https://x.test/'), method: 'POST', body: Uint8List(3)),
      );
      check(small.request.body).isNotNull().length.equals(3);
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

    test('a trust failure reads as artifact-incompatible to a peer that predates 1.3', () {
      const failure = TrustFailure(TrustFailureReason.changed, 'signer changed');
      final Map<String, Object?> err = failure.toWire();
      check(err).deepEquals(<String, Object?>{
        'code': 'artifact-incompatible',
        'message': 'signer changed',
        'trust': 'changed',
      });
      // A 1.2 reader passes only code and message.
      final old = SourceFailure.fromWire(err['code']! as String, err['message']! as String);
      check(old)
          .isA<ArtifactIncompatibleFailure>()
          .not((Subject<ArtifactIncompatibleFailure> it) => it.isA<TrustFailure>());
      // An unknown reason from a newer peer keeps the plain failure.
      check(SourceFailure.fromJson(<String, Object?>{...err, 'trust': 'revoked'}))
          .isA<ArtifactIncompatibleFailure>()
          .not((Subject<ArtifactIncompatibleFailure> it) => it.isA<TrustFailure>());
    });

    test('withMessage keeps the subtype and its extra fields', () {
      check(const TrustFailure(TrustFailureReason.refused, 'secret').withMessage('[redacted]')).isA<TrustFailure>()
        ..has((TrustFailure f) => f.reason, 'reason').equals(TrustFailureReason.refused)
        ..has((TrustFailure f) => f.message, 'message').equals('[redacted]');
      check(const CapabilityUnavailableFailure('host.browser.show', 'x').withMessage('y'))
          .isA<CapabilityUnavailableFailure>()
          .has((CapabilityUnavailableFailure f) => f.operation, 'operation')
          .equals('host.browser.show');
    });
  });

  group('protocol 1.3 additions round-trip through frame bytes', () {
    test('package.load carries apiFamily, and omits it when absent', () async {
      final (WorkerRequest<ProtocolPayload> req, _) = await _workerRoundTrip(
        PackageLoadRequest(artifact: artifact, path: '/p', settings: settings, apiFamily: 'paperback-0.9'),
        PackageLoadResponse(sources: const <LoadedSource>[]),
      );
      check((req as PackageLoadRequest).apiFamily).equals('paperback-0.9');
      final Map<String, Object?> old = await _asRequest(
        PackageLoadRequest(artifact: artifact, path: '/p', settings: settings),
        'package.load',
      );
      check(old.containsKey('apiFamily')).isFalse();
      check(PackageLoadRequest.fromJson(old).apiFamily).isNull();
    });

    test('the show reply carries its outcome; a pre-1.3 reply reads as unknown', () async {
      for (final BrowserInteractionEnd end in BrowserInteractionEnd.values) {
        final (_, ProtocolPayload reply) = await _browserRoundTrip(
          const HostBrowserShow(session: 's-1'),
          HostBrowserShown(outcome: end),
        );
        check((reply as HostBrowserShown).outcome).equals(end);
      }
      check(BrowserInteractionEnd.values.map((BrowserInteractionEnd e) => e.wire)).deepEquals(<String>[
        'closed',
        'completed',
      ]);
      check(HostBrowserShown.fromJson(const <String, Object?>{}).outcome).isNull();
      check(HostBrowserShown.fromJson(const <String, Object?>{'outcome': 'later'}).outcome).isNull();
    });

    test('endInteraction', () async {
      await _browserRoundTrip(const HostBrowserEndInteraction(session: 's-1'), const EmptyPayload());
    });

    test('interaction.started and interaction.ended events', () async {
      const started = WorkerInteractionStarted(of: '3-7', timeout: Duration(minutes: 5));
      final decodedStart = WorkerInteractionStarted.fromJson(
        await _asRequest(started, WorkerInteractionStarted.op, type: FrameType.event),
      );
      check(decodedStart.of).equals('3-7');
      check(decodedStart.timeout).equals(const Duration(minutes: 5));
      check(started.toJson()).deepEquals(<String, Object?>{'of': '3-7', 'timeoutMs': 300000});
      const ended = WorkerInteractionEnded(of: '3-7', paused: Duration(milliseconds: 1234));
      final decodedEnd = WorkerInteractionEnded.fromJson(
        await _asRequest(ended, WorkerInteractionEnded.op, type: FrameType.event),
      );
      check(decodedEnd.of).equals('3-7');
      check(decodedEnd.paused).equals(const Duration(milliseconds: 1234));
      check(() => WorkerInteractionEnded.fromJson(const <String, Object?>{'of': '3-7'})).throws<FormatException>();
    });

    test('SettingsPayload resolves one source exactly as SettingsSnapshot does', () async {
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
      check(payload.valuesFor(bigSourceId)).deepEquals(<String, Object>{'lang': 'ja', 'nsfw': false});
      check(payload.secretsFor('other')).deepEquals(<String, String>{'token': 'pkg'});
      check(payload.allSecretValues.toSet()).deepEquals(<String>{'pkg', 'src'});
      check(payload.needsProtocol11).isTrue();
    });
  });

  group('strict decoding', () {
    test('a missing required field is a FormatException', () {
      check(
        () => HandshakeResponse.fromJson(const <String, Object?>{'protocolVersion': 1, 'worker': 'x'}),
      ).throws<FormatException>().has((FormatException e) => e.message, 'message').contains('capabilities');
      check(() => HostBrowserLoad.fromJson(const <String, Object?>{'session': 's'})).throws<FormatException>();
      check(
        () => WorkerDetailsResponse.fromJson(const <String, Object?>{'chapters': <Object?>[]}),
      ).throws<FormatException>();
    });

    test('a source ID sent as a JSON number is rejected', () {
      check(
        () => WorkerSearchRequest.fromJson(<String, Object?>{
          'source': <String, Object?>{...source.toJson(), 'sourceId': 9223372036854775807},
          'settingsRevision': 'r',
          'query': 'q',
        }),
      ).throws<FormatException>();
      check(
        () => LoadedSource.fromJson(<String, Object?>{
          'sourceId': 1,
          'name': 'n',
          'capabilities': <String, Object?>{'operations': <Object?>[]},
        }),
      ).throws<FormatException>();
    });

    test('wrong JSON types are rejected, unknown fields are ignored', () {
      check(
        () => PackageLoadRequest.fromJson(<String, Object?>{
          'artifact': artifact.toJson(),
          'path': '/p',
          'settings': <String, Object?>{
            'values': <String, Object?>{'ratio': 1.5},
            'secrets': <String, Object?>{},
            'revision': 'r',
          },
        }),
      ).throws<FormatException>();
      check(
        () => WorkerSearchResponse.fromJson(const <String, Object?>{'hits': 'none'}),
      ).throws<FormatException>();
      final opened = HostBrowserOpened.fromJson(const <String, Object?>{
        'session': 's',
        'debug': 'extra',
      });
      check(opened.session).equals('s');
    });
  });
}
