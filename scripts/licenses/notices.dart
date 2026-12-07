// Third-party licence texts for shipped Rust crates in the desktop CLI package
// (scripts/package_cli.dart).
//
// Sources: `cargo metadata --locked --filter-platform <triple>`; each crate's
// published licence files, or, for a crate that publishes none, the canonical
// text of each licence in its SPDX expression (scripts/licenses/<id>.txt; MIT
// with the crate's authors as holders). Fails closed when no text is found.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// One licence or notice file of a component.
class LicenseText {
  LicenseText(this.fileName, this.content, {this.source});

  /// The file's name where it came from (`LICENSE-MIT`, `META-INF/LICENSE`).
  final String fileName;
  final String content;

  /// The file on disk the text was read from verbatim, when there is one
  /// (copied byte for byte into the desktop package).
  final File? source;
}

/// One shipped third-party component and its licence texts.
class Component {
  Component({
    required this.id,
    required this.name,
    required this.version,
    required this.license,
    required this.texts,
    required this.origin,
  });

  /// Stable identity: `crate:<name>@<version>`.
  final String id;
  final String name;
  final String version;

  /// The declared licence (an SPDX expression where one is known).
  final String license;
  final List<LicenseText> texts;

  /// Where the texts came from, for the generated listing.
  final String origin;
}

/// Licence and notice files a crate publishes (`LICENSE-MIT`, `COPYING`,
/// `NOTICE.txt`, ...).
final RegExp licenseFileName = RegExp(
  r'^(licen[cs]e|copying|notice|unlicense|copyright)([-._].*)?$',
  caseSensitive: false,
);

String _canonical(String root, String id) =>
    p.join(root, 'scripts', 'licenses', '$id.txt');

/// The crates of [manifest]'s tree linked for any of [triples], with their
/// licence texts. Crates under [ownCrates] (directory prefix -> licence file)
/// get that file (this repository's crates get its LICENSE.md).
Future<List<Component>> rustComponents({
  required String root,
  required String manifest,
  required List<String> triples,
  Map<String, String> ownCrates = const <String, String>{},
}) async {
  final packages = <String, Map<String, Object?>>{};
  for (final triple in triples) {
    final ProcessResult r = await Process.run('cargo', <String>[
      'metadata',
      '--locked',
      '--format-version',
      '1',
      '--filter-platform',
      triple,
      '--manifest-path',
      manifest,
    ]);
    if (r.exitCode != 0) {
      throw StateError(
        'cargo metadata failed for $manifest ($triple): ${r.stderr}',
      );
    }
    final meta = jsonDecode(r.stdout as String) as Map<String, Object?>;
    final linked = <String>{
      for (final Object? n
          in (meta['resolve']! as Map<String, Object?>)['nodes']!
              as List<Object?>)
        (n! as Map<String, Object?>)['id']! as String,
    };
    for (final Map<String, Object?> pkg
        in (meta['packages']! as List<Object?>).cast<Map<String, Object?>>()) {
      if (linked.contains(pkg['id'])) {
        packages['${pkg['name']} ${pkg['version']}'] = pkg;
      }
    }
  }
  final owned = <String, String>{
    p.join(root, 'packages'): p.join(root, 'LICENSE.md'),
    ...ownCrates,
  };
  final result = <Component>[];
  for (final String key in packages.keys.toList()..sort()) {
    final Map<String, Object?> pkg = packages[key]!;
    final name = pkg['name']! as String;
    final version = pkg['version']! as String;
    final declared = pkg['license'] as String?;
    final String dir = p.dirname(pkg['manifest_path']! as String);
    final published = <File>[
      for (final FileSystemEntity e in Directory(dir).listSync())
        if (e is File && licenseFileName.hasMatch(p.basename(e.path))) e,
    ]..sort((File a, File b) => a.path.compareTo(b.path));
    final String? ownedLicense = owned.entries
        .where(
          (MapEntry<String, String> e) =>
              p.equals(dir, e.key) || p.isWithin(e.key, dir),
        )
        .map((MapEntry<String, String> e) => e.value)
        .firstOrNull;
    final List<LicenseText> texts;
    final String how;
    if (ownedLicense != null) {
      final f = File(ownedLicense);
      texts = <LicenseText>[
        LicenseText(p.basename(f.path), _readText(f), source: f),
      ];
      how = p.relative(f.path, from: root);
    } else if (published.isNotEmpty) {
      texts = <LicenseText>[
        for (final f in published)
          LicenseText(p.basename(f.path), _readText(f), source: f),
      ];
      how = published.map((File f) => p.basename(f.path)).join(', ');
    } else {
      final List<String> ids = licencesToShip(root, declared, name, version);
      final String authors =
          (pkg['authors'] as List<Object?>? ?? const <Object?>[])
              .map((Object? a) => '$a'.replaceAll(RegExp(r'\s*<[^>]*>'), ''))
              .join(', ');
      texts = <LicenseText>[
        for (final id in ids)
          LicenseText(
            'LICENSE-$id',
            File(
              _canonical(root, id),
            ).readAsStringSync().replaceAll(
              '{{holders}}',
              authors.isEmpty ? 'the $name authors' : authors,
            ),
          ),
      ];
      how =
          'canonical ${ids.join(', ')} text (the crate publishes no licence file)';
    }
    result.add(
      Component(
        id: 'crate:$name@$version',
        name: name,
        version: version,
        license: declared ?? 'UNDECLARED',
        texts: texts,
        origin: how,
      ),
    );
  }
  return result;
}

/// The licences whose canonical texts ship for a crate that publishes no
/// licence file: every `AND` term of its SPDX expression, and for each term
/// that offers a choice (`OR`, or Cargo's older `/`) the first option with a
/// text in `scripts/licenses/` (the recipient may take any one). Fails when a
/// term has no option with a text.
List<String> licencesToShip(
  String root,
  String? declared,
  String name,
  String version,
) {
  final String expression = (declared ?? '').replaceAll(RegExp('[()]'), ' ');
  final terms = <String>[
    for (final String t in expression.split(RegExp(r'\s+AND\s+')))
      if (t.trim().isNotEmpty) t.trim(),
  ];
  if (terms.isEmpty) {
    throw StateError(
      '$name $version declares no licence and publishes no licence file',
    );
  }
  bool hasText(String id) => File(_canonical(root, id)).existsSync();
  return <String>[
    for (final String term in terms)
      <String>[
        for (final String option in term.split(RegExp(r'\s*(?:/|\bOR\b)\s*')))
          if (option.trim().isNotEmpty) option.trim(),
      ].firstWhere(
        hasText,
        orElse: () => throw StateError(
          '$name $version: no canonical text in scripts/licenses/ for any of "$term"',
        ),
      ),
  ];
}

/// A published licence file as text; a file that is not valid UTF-8 (an old
/// Latin-1 notice) keeps its readable parts instead of failing the build.
String _readText(File f) =>
    utf8.decode(f.readAsBytesSync(), allowMalformed: true);
