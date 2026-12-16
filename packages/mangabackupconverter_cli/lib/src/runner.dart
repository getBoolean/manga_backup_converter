import 'package:args/command_runner.dart';

import 'package:mangabackupconverter_cli/src/commands/convert_command.dart';
import 'package:mangabackupconverter_cli/src/commands/merge_command.dart';
import 'package:mangabackupconverter_cli/src/commands/serve_command.dart';

Future<void> runApp(List<String> arguments) async {
  final runner = CommandRunner<void>('mangabackuputil', 'A utility cli for managing manga backups.')
    ..addCommand(ConvertCommand())
    ..addCommand(MergeCommand())
    ..addCommand(ServeCommand());
  await runner.run(arguments);
}
