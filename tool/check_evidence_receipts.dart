// ignore_for_file: avoid_print
// Evidence-publication check (plan, *Evidence Identity*): run before a
// qualification receipt is committed, and in CI.
//
//   dart run tool/check_evidence_receipts.dart [file-or-directory ...]
//
// Without arguments it checks every JSON and JSON Lines file under
// docs/validation/source-runners/ (receipts, manifests, benchmark and package
// records alike; the .txt captures under desktop/captures/ are plain-text
// source dumps, not receipts, and are not read). A receipt holding a secret, a credential-bearing URL, a
// private title or query, or a raw worker diagnostic fails (exit code 1) with
// the offending JSON path. The few committed values the check misreads are
// listed in [_allowed], each by file, JSON path and rule, with the reason.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:source_runtime_testing/source_runtime_testing.dart'
    show EvidenceCheck, EvidenceViolation;

void main(List<String> args) {
  final String root = p.normalize(
    p.join(p.dirname(Platform.script.toFilePath()), '..'),
  );
  final List<File> files = args.isEmpty
      ? _defaultReceipts(root)
      : <File>[for (final String a in args) ..._jsonUnder(a)];
  const check = EvidenceCheck();
  var failed = 0;
  var allowed = 0;
  for (final f in files) {
    // A `.jsonl` receipt holds one JSON record per line; each line is checked
    // on its own and its violations are reported with the line number.
    final bool lines = f.path.endsWith('.jsonl');
    final found = <(String, EvidenceViolation)>[];
    try {
      if (lines) {
        for (final (int i, String line) in f.readAsLinesSync().indexed) {
          if (line.trim().isEmpty) continue;
          for (final EvidenceViolation v in check.check(jsonDecode(line))) {
            found.add(('line ${i + 1}: ', v));
          }
        }
      } else {
        for (final EvidenceViolation v in check.check(
          jsonDecode(f.readAsStringSync()),
        )) {
          found.add(('', v));
        }
      }
    } on FormatException catch (e) {
      print('FAIL ${p.relative(f.path, from: root)}: not JSON (${e.message})');
      failed++;
      continue;
    }
    final String rel = p.posix.joinAll(p.split(p.relative(f.path, from: root)));
    final rejected = <(String, EvidenceViolation)>[
      for (final (String at, EvidenceViolation v) in found)
        if (!_allowed.any((_Allowance a) => a.covers(rel, v))) (at, v),
    ];
    allowed += found.length - rejected.length;
    if (rejected.isEmpty) continue;
    failed++;
    print('FAIL ${p.relative(f.path, from: root)}');
    for (final (String at, EvidenceViolation v) in rejected) {
      print('  $at$v');
    }
  }
  print(
    '${files.length} receipt(s) checked, $failed rejected'
    '${allowed == 0 ? '' : ' ($allowed listed value(s) allowed)'}',
  );
  exitCode = failed == 0 ? 0 : 1;
}

List<File> _defaultReceipts(String root) =>
    _jsonUnder(p.join(root, 'docs', 'validation', 'source-runners'));

/// A committed value the check misreads: [rule] at a JSON path matching
/// [path] in files matching [file] (repository-relative, `/`-separated).
final class _Allowance {
  const _Allowance(this.file, this.path, this.rule, this.reason);

  final String file;
  final String path;
  final String rule;

  /// Why the value is not evidence of a leak (kept next to the entry).
  final String reason;

  bool covers(String rel, EvidenceViolation v) =>
      v.rule == rule &&
      RegExp('^$file\$').hasMatch(rel) &&
      RegExp('^$path\$').hasMatch(v.path);
}

const List<_Allowance> _allowed = <_Allowance>[
  _Allowance(
    r'docs/validation/source-runners/ios/(u15-package-iphone(os|simulator)\.json|u15-simulator-receipts\.jsonl)',
    r'\$\.pass',
    'secret-field',
    'a result flag (`"pass": true`) of the package check or a simulator case, '
        'not a password',
  ),
  _Allowance(
    r'docs/validation/source-runners/ios/(u16-simulator-[a-z-]+|u9-simulator-u16-gate-regression)\.json',
    r'\$(\.report)?\.wkwebview\.(pageReport\.(cookie|token)|cookies)',
    'secret-field',
    'the U16 gate page (integration_test/ios_runtime_gate_test.dart) sets the '
        'fixture cookie `fixture_clearance=ok` and reports a hash it computes '
        'as `token`; the receipt asserts they round-trip',
  ),
  _Allowance(
    r'docs/validation/source-runners/ios/u10-simulator-receipt\.json',
    r'\$\.(weebcentral|mangadex)\[\d+\]\.details\.firstChapter\.title',
    'private-text',
    'chapter titles ("Step 100") of the public Onimai series from the '
        'committed captures',
  ),
  _Allowance(
    r'docs/validation/source-runners/ios/u10-simulator-receipt\.json',
    r'\$\.mangadex\[\d+\]\.(search|details)\.failure\.message',
    'secret-value',
    "the bundle's `SyntaxError: unexpected token: '<'` matches the "
        'inline-secret pattern',
  ),
  _Allowance(
    r'docs/validation/source-runners/ios/u9-simulator-receipts\.jsonl',
    r'\$\.title',
    'private-text',
    'the browser-script-error case label ("no-glue:eval=null"), not a manga '
        'title',
  ),
];

List<File> _jsonUnder(String path) {
  if (File(path).existsSync()) return <File>[File(path)];
  return <File>[
    for (final FileSystemEntity e in Directory(path).listSync(recursive: true))
      if (e is File && (e.path.endsWith('.json') || e.path.endsWith('.jsonl')))
        e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
}
