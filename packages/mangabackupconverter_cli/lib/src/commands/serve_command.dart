import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:mangabackupconverter_cli/src/commands/web_server.dart';

/// Runs the self-hosted HTTP API (and optional static Flutter Web server)
/// backed by the desktop source runners (Aidoku, Paperback, Tachi, WebView).
class ServeCommand extends Command<void> {
  ServeCommand() {
    argParser
      ..addOption(
        'host',
        help: 'Interface address to bind.',
        defaultsTo: '127.0.0.1',
      )
      ..addOption(
        'port',
        abbr: 'p',
        help: 'TCP port to listen on.',
        defaultsTo: '8080',
      )
      ..addOption(
        'web-dir',
        help: 'Optional directory containing built Flutter Web static assets.',
      )
      ..addOption(
        'cors-origin',
        help:
            'Allowed Access-Control-Allow-Origin header (defaults to "*" when '
            'no --web-dir is given, or same-origin when --web-dir is set).',
      )
      ..addOption(
        'vnc-url',
        help:
            'Optional live noVNC URL exposing the container Xvfb display for '
            'interactive Cloudflare challenge completion.',
      )
      ..addOption(
        'data-dir',
        help: 'Directory for plugin caches and repository trust store.',
      )
      ..addOption(
        'tachi-runtime',
        help: 'Explicit path to tachi-runtime.json.',
      )
      ..addOption(
        'webview-helper',
        help: 'Explicit path to the desktop WebView helper runtime-artifacts.json.',
      )
      ..addOption(
        'max-upload-mb',
        help: 'Maximum upload payload size in MiB.',
        defaultsTo: '64',
      );
  }

  @override
  final String name = 'serve';

  @override
  final String description = 'Run the HTTP conversion server (and optional Flutter Web UI) for browser clients.';

  @override
  Future<void> run() async {
    final String host = argResults!.option('host')!;
    final int? port = int.tryParse(argResults!.option('port')!);
    if (port == null || port < 0 || port > 65535) {
      usageException('Invalid --port: ${argResults!.option('port')}');
    }
    final int? maxMb = int.tryParse(argResults!.option('max-upload-mb')!);
    if (maxMb == null || maxMb <= 0) {
      usageException(
        'Invalid --max-upload-mb: ${argResults!.option('max-upload-mb')}',
      );
    }
    final String? webDirPath = argResults!.option('web-dir');
    final Directory? webDir = webDirPath == null ? null : Directory(webDirPath);
    if (webDir != null && !webDir.existsSync()) {
      usageException('--web-dir does not exist: $webDirPath');
    }
    final String? dataDirPath = argResults!.option('data-dir');
    final String? corsOrigin = argResults!.option('cors-origin') ?? (webDir == null ? '*' : null);

    final ConversionWebServer server = await ConversionWebServer.start(
      WebServerConfig(
        host: host,
        port: port,
        webDirectory: webDir,
        corsOrigin: corsOrigin,
        vncUrl: argResults!.option('vnc-url') ?? Platform.environment['MBC_VNC_URL'],
        dataDirectory: dataDirPath == null ? null : Directory(dataDirPath),
        tachiRuntimeManifest: argResults!.option('tachi-runtime'),
        webviewHelperManifest: argResults!.option('webview-helper'),
        maxUploadBytes: maxMb * 1024 * 1024,
        onLog: stderr.writeln,
      ),
    );

    stdout.writeln(
      'mangabackuputil serve listening on http://${server.address}:${server.port}'
      '${webDir != null ? ' (serving web assets from ${webDir.path})' : ''}',
    );

    final done = Completer<void>();
    void shutdown(ProcessSignal _) {
      if (!done.isCompleted) done.complete();
    }

    final StreamSubscription<ProcessSignal> sigint = ProcessSignal.sigint.watch().listen(shutdown);
    StreamSubscription<ProcessSignal>? sigterm;
    if (!Platform.isWindows) {
      sigterm = ProcessSignal.sigterm.watch().listen(shutdown);
    }
    try {
      await done.future;
    } finally {
      await sigint.cancel();
      await sigterm?.cancel();
      await server.close();
    }
  }
}
