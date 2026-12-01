import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:yaadi_reader/yaadi_reader.dart';

Future<void> main() async {
  final config = ReaderConfig.fromEnvironment({
    ...readDotEnv(File('.env')),
    ...Platform.environment,
  });

  final reader = switch (config.anthropicKey) {
    final key? => ClaudeReader(
      apiKey: key,
      model: config.claudeModel,
      effort: config.claudeEffort,
    ),
    null => null,
  };

  if (reader == null) {
    _log('ANTHROPIC_API_KEY is not set: /read will answer 503.');
  } else {
    _log(
      'Reading with ${config.claudeModel} at ${config.claudeEffort} '
      'effort, ${config.readsPerHour} reads per hour per client.',
    );
  }
  if (config.appKey == null) {
    _log('APP_KEY is not set: any caller can use /read.');
  }

  // No request logging middleware: it would add nothing the read log lacks,
  // and keeping one log line per read makes "no payload logs" easy to check.
  final handler = buildHandler(
    reader: reader,
    limiter: RateLimiter(limit: config.readsPerHour),
    appKey: config.appKey,
    log: _log,
  );

  final server = await shelf_io.serve(handler, config.host, config.port);
  _log('Yaadi reader listening on ${server.address.address}:${server.port}');
}

void _log(String message) {
  stdout.writeln('${DateTime.now().toUtc().toIso8601String()}  $message');
}
