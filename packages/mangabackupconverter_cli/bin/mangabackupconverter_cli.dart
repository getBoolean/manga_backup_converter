import 'dart:io';

import 'package:mangabackupconverter_cli/src/commands/runtime_check.dart';
import 'package:mangabackupconverter_cli/src/runner.dart';

Future<void> main(List<String> arguments) async {
  // Packaging smoke test: start every bundled runtime offline, then close.
  if (arguments.isNotEmpty && arguments.first == runtimeCheckCommand) {
    return runRuntimeCheck(arguments.sublist(1));
  }
  stdout.write('Starting...\r');
  try {
    await runApp(arguments);
  } on Exception catch (e, stack) {
    stderr.writeln('Unexpected error: $e');
    stderr.writeln(stack);
    exitCode = 1;
  }
}
