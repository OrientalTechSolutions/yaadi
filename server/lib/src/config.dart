import 'dart:io';

const defaultClaudeModel = 'claude-opus-5-5';
const defaultClaudeEffort = 'medium';
const defaultReadsPerHour = 30;

/// Server settings, read from environment variables.
class ReaderConfig {
  const ReaderConfig({
    this.host = '0.0.0.0',
    this.port = 8080,
    this.anthropicKey,
    this.appKey,
    this.claudeModel = defaultClaudeModel,
    this.claudeEffort = defaultClaudeEffort,
    this.readsPerHour = defaultReadsPerHour,
  });

  /// Reads settings from [env]. Blank values count as unset.
  factory ReaderConfig.fromEnvironment(Map<String, String> env) {
    String? read(String name) {
      final value = env[name]?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final effort = read('CLAUDE_EFFORT') ?? defaultClaudeEffort;
    if (!const {'low', 'medium', 'high', 'xhigh', 'max'}.contains(effort)) {
      throw FormatException(
        'CLAUDE_EFFORT must be low, medium, high, xhigh '
        'or max, not "$effort".',
      );
    }

    return ReaderConfig(
      host: read('HOST') ?? '0.0.0.0',
      port: int.tryParse(read('PORT') ?? '') ?? 8080,
      anthropicKey: read('ANTHROPIC_API_KEY'),
      appKey: read('APP_KEY'),
      claudeModel: read('CLAUDE_MODEL') ?? defaultClaudeModel,
      claudeEffort: effort,
      readsPerHour:
          int.tryParse(read('READS_PER_HOUR') ?? '') ?? defaultReadsPerHour,
    );
  }

  /// `0.0.0.0` accepts connections on every IPv4 interface, which containers
  /// and phones on the same Wi-Fi need. `127.0.0.1` keeps it on this machine.
  final String host;
  final int port;
  final String? anthropicKey;

  /// Sent by the app in `x-yaadi-key`. Anyone can pull it out of the app, so
  /// it only keeps out casual traffic; the rate limit is the real guard.
  final String? appKey;

  final String claudeModel;
  final String claudeEffort;

  /// Reads allowed per client address in a rolling hour.
  final int readsPerHour;
}

/// Reads `KEY=value` lines from a `.env` file, if one exists.
///
/// For local development only. Real environment variables win.
Map<String, String> readDotEnv(File file) {
  if (!file.existsSync()) return const {};

  final values = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    final separator = trimmed.indexOf('=');
    if (separator <= 0) continue;

    final key = trimmed.substring(0, separator).trim();
    var value = trimmed.substring(separator + 1).trim();
    final isQuoted =
        value.length >= 2 &&
        (value[0] == '"' || value[0] == "'") &&
        value[value.length - 1] == value[0];
    if (isQuoted) value = value.substring(1, value.length - 1);

    values[key] = value;
  }
  return values;
}
