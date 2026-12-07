/// Test and tooling support: a yes/no trust adapter.
library;

import 'package:paperback_plugin_loader/src/provider.dart';
import 'package:source_runtime/source_contracts.dart';

/// A [PaperbackTrustCheck] from a yes/no decision (pinned digests in tests
/// and capture tools). A refusal cannot say whether the bundle was new or
/// changed, so it is reported as refused.
PaperbackTrustCheck yesNoTrust(Future<bool> Function(Uri trustKey, String fingerprint) decide) =>
    (Uri key, String fingerprint) async =>
        await decide(key, fingerprint) ? null : const TrustFailure(TrustFailureReason.refused, 'not trusted');
