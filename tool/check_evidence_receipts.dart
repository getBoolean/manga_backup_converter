// ignore_for_file: avoid_print
// Evidence-publication check (plan, *Evidence Identity*): run before a
// qualification receipt is committed, and in CI.
//
//   dart run tool/check_evidence_receipts.dart [file-or-directory ...]
//
// Without arguments it checks every JSON file under
// docs/validation/source-runners/ (receipts, manifests, benchmark and package
// records alike). A receipt holding a secret, a credential-bearing URL, a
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
    final List<EvidenceViolation> found;
    try {
      found = check.check(jsonDecode(f.readAsStringSync()));
    } on FormatException catch (e) {
      print('FAIL ${p.relative(f.path, from: root)}: not JSON (${e.message})');
      failed++;
      continue;
    }
    final String rel = p.posix.joinAll(p.split(p.relative(f.path, from: root)));
    final rejected = <EvidenceViolation>[
      for (final v in found)
        if (!_allowed.any((_Allowance a) => a.covers(rel, v))) v,
    ];
    allowed += found.length - rejected.length;
    if (rejected.isEmpty) continue;
    failed++;
    print('FAIL ${p.relative(f.path, from: root)}');
    for (final v in rejected) {
      print('  $v');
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
    r'docs/validation/source-runners/ios/u15-package-iphone(os|simulator)\.json',
    r'\$\.pass',
    'secret-field',
    'the package check result flag (`"pass": true`), not a password',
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
];

List<File> _jsonUnder(String path) {
  if (File(path).existsSync()) return <File>[File(path)];
  return <File>[
    for (final FileSystemEntity e in Directory(path).listSync(recursive: true))
      if (e is File && e.path.endsWith('.json')) e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
}
