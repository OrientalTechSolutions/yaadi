import 'dart:io';

import 'package:test/test.dart';
import 'package:yaadi_reader/yaadi_reader.dart';

void main() {
  test('defaults', () {
    final config = ReaderConfig.fromEnvironment({});
    expect(config.host, '0.0.0.0');
    expect(config.port, 8080);
    expect(config.anthropicKey, isNull);
    expect(config.appKey, isNull);
    expect(config.claudeModel, 'claude-opus-5-5');
    expect(config.claudeEffort, 'medium');
    expect(config.readsPerHour, 30);
  });

  test('reads every variable and treats blanks as unset', () {
    final config = ReaderConfig.fromEnvironment({
      'HOST': '127.0.0.1',
      'PORT': '9000',
      'ANTHROPIC_API_KEY': ' sk-test ',
      'APP_KEY': '',
      'CLAUDE_MODEL': 'claude-sonnet-5-5',
      'CLAUDE_EFFORT': 'low',
      'READS_PER_HOUR': '5',
    });
    expect(config.host, '127.0.0.1');
    expect(config.port, 9000);
    expect(config.anthropicKey, 'sk-test');
    expect(config.appKey, isNull);
    expect(config.claudeModel, 'claude-sonnet-5-5');
    expect(config.claudeEffort, 'low');
    expect(config.readsPerHour, 5);
  });

  test('an unknown effort stops the server at start', () {
    expect(
      () => ReaderConfig.fromEnvironment({'CLAUDE_EFFORT': 'extreme'}),
      throwsFormatException,
    );
  });

  test('.env files: comments, quotes, missing file', () {
    final dir = Directory.systemTemp.createTempSync('yaadi_env');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/.env')
      ..writeAsStringSync('# comment\nA=1\nB="two words"\n\nbroken\nC=\n');
    expect(readDotEnv(file), {'A': '1', 'B': 'two words', 'C': ''});
    expect(readDotEnv(File('${dir.path}/missing')), isEmpty);
  });
}
