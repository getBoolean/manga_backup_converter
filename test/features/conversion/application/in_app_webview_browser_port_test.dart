import 'package:flutter_test/flutter_test.dart';
import 'package:source_runtime_flutter/source_runtime_flutter.dart';

void main() {
  const source = SourceIdentity(
    ecosystem: 'paperback',
    packageId: 'pkg.test',
    sourceId: 'src.1',
    artifact: ArtifactBinding(sha256: 'abc', kind: 'bundle', version: '1.0'),
  );

  test('openSession refuses fenced generation, backgrounded state, cancellation, and disposal', () async {
    final port = InAppWebViewBrowserPort(
      config: const InAppWebViewBrowserConfig(allowInteraction: false),
    );

    await port.fence(3);
    expect(
      await port.openSession(
        const BrowserSessionRequest(source: source, generation: 2),
      ),
      isA<BrowserCancelled<BrowserSession>>(),
    );

    port.setBackgrounded(true);
    expect(port.isBackgrounded, isTrue);
    expect(
      await port.openSession(
        const BrowserSessionRequest(source: source, generation: 3),
      ),
      isA<BrowserCancelled<BrowserSession>>(),
    );
    port.setBackgrounded(false);
    expect(port.isBackgrounded, isFalse);

    final cancel = CancellationSource()..cancel('stopped');
    expect(
      await port.openSession(
        const BrowserSessionRequest(source: source, generation: 3),
        cancel: cancel.token,
      ),
      isA<BrowserCancelled<BrowserSession>>(),
    );

    await port.dispose();
    expect(
      await port.openSession(
        const BrowserSessionRequest(source: source, generation: 3),
      ),
      isA<BrowserCancelled<BrowserSession>>(),
    );
    expect(
      await port.wipeAllSourceData(),
      isA<BrowserCancelled<void>>(),
    );
  });
}
