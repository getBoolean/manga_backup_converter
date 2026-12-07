@TestOn('vm')
library;

import 'package:checks/checks.dart';
import 'package:desktop_webview/desktop_webview.dart';
import 'package:test/scaffolding.dart';

/// L5: the helper is launched with a scrubbed environment, like the workers.
void main() {
  test('the helper keeps profile and display variables and drops overrides', () {
    final Map<String, String> env = helperEnvironment(
      parent: const <String, String>{
        'LOCALAPPDATA': 'local',
        'DISPLAY': ':0',
        'TEMP': 'tmp',
        'WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS': '--proxy-server=evil:1',
        'WEBVIEW2_BROWSER_EXECUTABLE_FOLDER': 'evil',
        'HTTP_PROXY': 'http://evil:1',
        'https_proxy': 'http://evil:1',
        'LD_PRELOAD': 'evil.so',
        'SECRET_TOKEN': 'x',
      },
    );
    check(env).deepEquals(<String, String>{'TEMP': 'tmp', 'LOCALAPPDATA': 'local', 'DISPLAY': ':0'});
  });

  test('headless Linux wraps with xvfb-run when no display is set and xvfb-run exists', () {
    final HelperLaunchPlan plan = resolveHelperLaunch(
      '/opt/helper',
      const <String>['--data-root', '/tmp/wv'],
      isLinux: true,
      parentEnvironment: const <String, String>{'HOME': '/home/u', 'PATH': '/usr/bin', 'HTTP_PROXY': 'http://evil'},
      findXvfbRun: (_) => '/usr/bin/xvfb-run',
    );
    check(plan.usingVirtualDisplay).isTrue();
    check(plan.executable).equals('/usr/bin/xvfb-run');
    check(plan.arguments).deepEquals(<String>['-a', '--', '/opt/helper', '--data-root', '/tmp/wv']);
    check(plan.environment).deepEquals(<String, String>{'HOME': '/home/u', 'PATH': '/usr/bin'});
  });

  test('Linux with DISPLAY or without xvfb-run launches helper directly', () {
    final HelperLaunchPlan withDisplay = resolveHelperLaunch(
      '/opt/helper',
      const <String>['--offline'],
      isLinux: true,
      parentEnvironment: const <String, String>{'DISPLAY': ':0', 'HOME': '/home/u'},
      findXvfbRun: (_) => '/usr/bin/xvfb-run',
    );
    check(withDisplay.usingVirtualDisplay).isFalse();
    check(withDisplay.executable).equals('/opt/helper');
    check(withDisplay.arguments).deepEquals(<String>['--offline']);

    final HelperLaunchPlan noXvfb = resolveHelperLaunch(
      '/opt/helper',
      const <String>['--offline'],
      isLinux: true,
      parentEnvironment: const <String, String>{'HOME': '/home/u'},
      findXvfbRun: (_) => null,
    );
    check(noXvfb.usingVirtualDisplay).isFalse();
    check(noXvfb.executable).equals('/opt/helper');
  });
}
