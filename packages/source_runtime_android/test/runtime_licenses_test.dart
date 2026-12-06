// The Android licence page registers every library of the generated notices
// asset with its full licence text, and skips cleanly when the release-time
// notices asset is absent in a development build.

import 'dart:convert';
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:source_runtime_android/src/runtime_licenses.dart';
import 'package:test/scaffolding.dart';

class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);
  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final String? text = files[key];
    if (text == null) throw FlutterError('missing $key');
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));
  }
}

const String _notices =
    '{"format": 1, "components": ['
    '{"id": "maven:com.squareup.okhttp3:okhttp-android:5.4.0", "name": "com.squareup.okhttp3:okhttp-android 5.4.0", '
    '"license": "Apache-2.0", "texts": ["apache"]},'
    '{"id": "vendored:zstd", "name": "Zstandard", "license": "BSD-3-Clause", "texts": ["zstd"]}'
    '], "texts": {"apache": "Apache License, Version 2.0", "zstd": "BSD License for Zstandard software"}}';

void main() {
  setUp(LicenseRegistry.reset);

  test('registers each generated component with its full licence text', () async {
    registerSourceRuntimeLicenses(bundle: _Bundle(<String, String>{androidThirdPartyNoticesAsset: _notices}));
    final entries = <String, String>{
      for (final LicenseEntry e in await LicenseRegistry.licenses.toList())
        e.packages.single: e.paragraphs.map((LicenseParagraph p) => p.text).join('\n'),
    };
    check(entries['com.squareup.okhttp3:okhttp-android 5.4.0']).isNotNull().contains('Apache License');
    check(entries['Zstandard']).isNotNull().contains('BSD License');
  });

  test('skips cleanly when the release notices asset is absent', () async {
    registerSourceRuntimeLicenses(bundle: _Bundle(const <String, String>{}));
    check(await LicenseRegistry.licenses.toList()).isEmpty();
  });
}
