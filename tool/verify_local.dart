// ignore_for_file: avoid_print
// Local stand-in for the disabled GitHub Actions CI (docs/CI.md).
//
//   dart run tool/verify_local.dart [--list] [--only a,b] [--skip a,b]
//
// Runs the Windows or Linux portion of the local verification in order (run
// `melos bootstrap` first) and prints a pass/fail summary. Every step runs
// even after a failure; the exit code is 1 when any step failed. macOS and
// iOS steps are listed in docs/CI.md and are not run here.
import 'dart:io';

import 'package:args/args.dart';

/// Packages whose `test/` directory runs with `flutter test` from the root.
const List<String> _testPackages = <String>[
  'manga_backup_core',
  'mangabackupconverter_cli',
  'aidoku_plugin_loader',
  'paperback_plugin_loader',
  'source_runtime',
  'source_runtime_testing',
  'source_loaders',
  'tachi_plugin_loader',
  'quickjs',
  'wasm3',
  'assets',
  'constants',
  'source_runtime_android',
  'source_runtime_ios',
];

final class _Step {
  const _Step(
    this.name,
    this.command, {
    this.dir,
    this.os,
    this.noOutput = false,
  });

  final String name;
  final List<String> command;

  /// Working directory relative to the repository root.
  final String? dir;

  /// `windows` or `linux`; null runs on both.
  final String? os;

  /// Fails when the command prints anything (a drift check).
  final bool noOutput;
}

List<_Step> _steps(String os) {
  final gradlew = os == 'windows' ? 'gradlew.bat' : './gradlew';
  final smokeReceipt = os == 'windows'
      ? 'build/package-smoke-windows.json'
      : 'build/package-smoke-linux-x64.json';
  return <_Step>[
    const _Step('format', <String>['melos', 'run', 'verify_format']),
    const _Step('analyze', <String>['dart', 'analyze', '--fatal-infos']),
    const _Step('aidoku-fixtures', <String>[
      'dart',
      'run',
      'tool/generate_android_aidoku_fixtures.dart',
      '--check',
    ]),
    // Tachi loader and e2e tests need the installed worker and fixture JARs.
    _Step('gradle', <String>[
      gradlew,
      '--offline',
      'test',
      'installDist',
      'fixtureJar_prefs',
      'fixtureJar_cloudflare',
    ], dir: 'tools/tachi-source-runner'),
    const _Step('test:root', <String>['flutter', 'test', 'test', '--no-pub']),
    for (final p in _testPackages)
      _Step('test:$p', <String>[
        'flutter',
        'test',
        'packages/$p/test',
        '--no-pub',
      ]),
    // The root does not depend on wasmer_runner, so its build hook asset is
    // only found when the tests run from the package.
    const _Step('test:wasmer_runner', <String>[
      'flutter',
      'test',
      '--no-pub',
    ], dir: 'packages/wasmer_runner'),
    const _Step('test:desktop_webview', <String>[
      'flutter',
      'test',
      'packages/desktop_webview/test',
      '--no-pub',
      '--concurrency',
      '1',
    ]),
    const _Step('cargo:desktop_webview', <String>[
      'cargo',
      'test',
    ], dir: 'packages/desktop_webview/helper'),
    const _Step('cargo:scraper', <String>[
      'cargo',
      'test',
    ], dir: 'packages/scraper/rust'),
    const _Step('evidence-receipts', <String>[
      'dart',
      'run',
      'tool/check_evidence_receipts.dart',
    ]),
    const _Step('benchmark-results', <String>[
      'dart',
      'run',
      'tool/check_benchmark_results.dart',
    ]),
    const _Step('notices:ios', <String>[
      'dart',
      'run',
      'scripts/generate_notices.dart',
      'ios',
      '--check',
    ]),
    const _Step('jnigen:jsoup', <String>['melos', 'run', 'jnigen']),
    const _Step('drift:jsoup', <String>[
      'git',
      'status',
      '--porcelain',
      '--',
      'packages/jsoup_jni/lib/src/bindings',
    ], noOutput: true),
    const _Step('cli:package', <String>[
      'dart',
      'run',
      'scripts/package_cli.dart',
    ]),
    _Step('cli:smoke', <String>[
      if (os == 'linux') ...<String>['xvfb-run', '-a'],
      'dart',
      'run',
      'scripts/smoke_packaged_cli.dart',
      '--receipt',
      smokeReceipt,
    ]),
    _Step('cli:receipt', <String>[
      'dart',
      'run',
      'tool/check_evidence_receipts.dart',
      smokeReceipt,
    ]),
    _Step('build:$os', <String>['flutter', 'build', os, '--release']),
    const _Step('web:sqflite', <String>[
      'dart',
      'run',
      'sqflite_common_ffi_web:setup',
      '--force',
    ], dir: 'packages/mangabackupconverter_cli'),
    const _Step('build:web', <String>['flutter', 'build', 'web', '--release']),
    const _Step('build:apk-debug', <String>[
      'flutter',
      'build',
      'apk',
      '--debug',
    ], os: 'windows'),
    const _Step('build:apk-release', <String>[
      'flutter',
      'build',
      'apk',
      '--release',
    ], os: 'windows'),
    const _Step('jnigen:android', <String>[
      'melos',
      'run',
      'jnigen:android',
    ], os: 'windows'),
    const _Step(
      'drift:android',
      <String>[
        'git',
        'status',
        '--porcelain',
        '--',
        'packages/source_runtime_android/lib/src/bindings',
      ],
      noOutput: true,
      os: 'windows',
    ),
    const _Step('notices:android', <String>[
      'dart',
      'run',
      'scripts/generate_notices.dart',
      'android',
      '--check',
    ], os: 'windows'),
    const _Step('apk-check', <String>[
      'python',
      '-I',
      'scripts/android_package_check.py',
      'build/app/outputs/flutter-apk/app-release.apk',
      'build/android-package-check.json',
      '--build-dir',
      'build',
    ], os: 'windows'),
    // `web_test` split in two, so a stalled Flutter half (seen with some
    // Windows Chrome installs) does not hide the Dart half's result.
    const _Step('test:web-dart', <String>['melos', 'run', 'dart_web_test']),
    const _Step('test:web-flutter', <String>[
      'melos',
      'run',
      'flutter_web_test',
    ]),
  ].where((s) => s.os == null || s.os == os).toList();
}

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addFlag('list', negatable: false, help: 'List the steps and exit.')
    ..addMultiOption('only', help: 'Run only these steps.')
    ..addMultiOption('skip', help: 'Skip these steps.');
  final ArgResults opts = parser.parse(args);
  final String os = Platform.isWindows
      ? 'windows'
      : Platform.isLinux
      ? 'linux'
      : throw UnsupportedError(
          'Windows or Linux only; see docs/CI.md for macOS.',
        );
  final List<String> only = opts.multiOption('only');
  final List<String> skip = opts.multiOption('skip');
  final List<_Step> steps = _steps(os)
      .where(
        (s) =>
            (only.isEmpty || only.contains(s.name)) && !skip.contains(s.name),
      )
      .toList();
  if (opts.flag('list')) {
    for (final s in steps) {
      print('${s.name.padRight(32)} ${s.dir ?? '.'}\$ ${s.command.join(' ')}');
    }
    return;
  }

  final String root = File.fromUri(Platform.script).parent.parent.path;
  final results = <(String, String, Duration)>[];
  for (final s in steps) {
    print('\n=== ${s.name}: ${s.command.join(' ')}');
    final watch = Stopwatch()..start();
    int code;
    try {
      if (s.noOutput) {
        final ProcessResult r = await Process.run(
          s.command.first,
          s.command.skip(1).toList(),
          workingDirectory: root,
        );
        stdout.write(r.stdout);
        stderr.write(r.stderr);
        code = r.exitCode != 0
            ? r.exitCode
            : ((r.stdout as String).trim().isEmpty ? 0 : 1);
        results.add((
          s.name,
          code == 0 ? 'PASS' : 'FAIL ($code)',
          watch.elapsed,
        ));
        continue;
      }
      final Process process = await Process.start(
        s.command.first,
        s.command.skip(1).toList(),
        workingDirectory: s.dir == null ? root : '$root/${s.dir}',
        runInShell: Platform.isWindows,
        mode: ProcessStartMode.inheritStdio,
      );
      code = await process.exitCode;
    } on ProcessException catch (e) {
      print(e.message);
      code = -1;
    }
    results.add((s.name, code == 0 ? 'PASS' : 'FAIL ($code)', watch.elapsed));
  }

  print('\n=== Summary ($os)');
  for (final (name, outcome, elapsed) in results) {
    print('${outcome.padRight(10)} ${name.padRight(32)} ${elapsed.inSeconds}s');
  }
  final int failed = results.where((r) => r.$2 != 'PASS').length;
  print('${results.length - failed} passed, $failed failed');
  exitCode = failed == 0 ? 0 : 1;
}
