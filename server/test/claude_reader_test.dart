import 'dart:convert';

import 'package:test/test.dart';
import 'package:yaadi_reader/yaadi_reader.dart';

import 'support.dart';

void main() {
  ClaudeReader reader(String body, {int status = 200, List<Sent>? sent}) =>
      ClaudeReader(
        apiKey: 'test-key',
        model: 'claude-opus-5-5',
        effort: 'medium',
        client: fakeAnthropic(body, status: status, sent: sent),
      );

  ReadRequest request({String mediaType = 'image/jpeg', String? language}) =>
      ReadRequest.parse(
        readBody(
          mediaType: mediaType,
          bytes: mediaType == 'application/pdf' ? pdfBytes : null,
          language: language,
        ),
      );

  test('sends an image block, the schema, effort and fallbacks', () async {
    final sent = <Sent>[];
    await reader(messageWith(lescoAnswer()), sent: sent).read(request());

    final json = sent.single.json;
    final headers = sent.single.request.headers;
    expect(headers['x-api-key'], 'test-key');
    expect(headers['anthropic-version'], '2026-10-21');
    expect(headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
    expect(json['model'], 'claude-opus-5-5');
    expect(json['fallbacks'], 'default');
    expect(json.containsKey('thinking'), isFalse);
    expect(json.containsKey('temperature'), isFalse);

    final outputConfig = json['output_config']! as Map<String, Object?>;
    expect(outputConfig['effort'], 'medium');
    expect(outputConfig['format'], {
      'type': 'json_schema',
      'schema': claudeSchema,
    });

    final content =
        ((json['messages']! as List).single as Map)['content'] as List;
    expect(content.first, {
      'type': 'image',
      'source': {
        'type': 'base64',
        'media_type': 'image/jpeg',
        'data': base64.encode(jpegBytes),
      },
    });
    expect((content.last as Map)['text'], contains('Today is 2026-12-01'));
    expect((content.last as Map)['text'], contains('in English'));
  });

  test('sends a PDF as a document block, and asks for Urdu titles', () async {
    final sent = <Sent>[];
    await reader(
      messageWith(lescoAnswer()),
      sent: sent,
    ).read(request(mediaType: 'application/pdf', language: 'ur'));

    final content =
        ((sent.single.json['messages']! as List).single as Map)['content']
            as List;
    expect((content.first as Map)['type'], 'document');
    expect(
      ((content.first as Map)['source'] as Map)['media_type'],
      'application/pdf',
    );
    expect((content.last as Map)['text'], contains('in Urdu'));
  });

  test('returns the normalized card and token usage', () async {
    final result = await reader(messageWith(lescoAnswer())).read(request());

    expect(result.card['kind'], 'bill');
    final fields = result.card['fields']! as Map;
    expect((fields['amountMinor'] as Map)['value'], 845000);
    expect((fields['dueOn'] as Map)['value'], '2026-12-10');
    expect(result.usage.inputTokens, 1800);
    expect(result.usage.outputTokens, 240);
    expect(result.usage.model, 'claude-opus-5-5');
  });

  test('a refusal becomes a 422 that asks the user to type it in', () {
    expect(
      reader(messageWith('', stopReason: 'refusal')).read(request()),
      throwsA(
        isA<ReaderException>()
            .having((e) => e.status, 'status', 422)
            .having((e) => e.logDetail, 'logDetail', 'refusal'),
      ),
    );
  });

  test('a cut-off answer is an error, not a half card', () {
    expect(
      reader(
        messageWith('{"readable": tr', stopReason: 'max_tokens'),
      ).read(request()),
      throwsA(isA<ReaderException>().having((e) => e.status, 'status', 502)),
    );
  });

  test('text that is not JSON is an error', () {
    expect(
      reader(messageWith('Here is the bill:')).read(request()),
      throwsA(isA<ReaderException>()),
    );
  });

  test('upstream errors never leak the body, only the error type', () async {
    const body =
        '{"type":"error","error":{"type":"invalid_request_error",'
        '"message":"secret details about the request"}}';
    try {
      await reader(body, status: 400).read(request());
      fail('should throw');
    } on ReaderException catch (error) {
      expect(error.status, 502);
      expect(error.logDetail, 'HTTP 400 invalid_request_error');
      expect(error.toString(), isNot(contains('secret')));
      expect(error.message, isNot(contains('secret')));
    }
  });

  test('overload and rate limits become a 503 "busy"', () async {
    for (final status in [429, 529]) {
      await expectLater(
        reader('{}', status: status).read(request()),
        throwsA(
          isA<ReaderException>()
              .having((e) => e.status, 'status', 503)
              .having((e) => e.message, 'message', contains('busy')),
        ),
      );
    }
  });
}
