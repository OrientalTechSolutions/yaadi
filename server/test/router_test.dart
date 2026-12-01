import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';
import 'package:yaadi_reader/yaadi_reader.dart';

import 'support.dart';

class FakeReader implements PaperReader {
  FakeReader({this.error});

  final ReaderException? error;
  int calls = 0;

  @override
  Future<({Map<String, Object?> card, ReadUsage usage})> read(
    ReadRequest request,
  ) async {
    calls++;
    if (error case final error?) throw error;
    return (
      card: normalizeReading(lescoAnswer(), today: DateTime.utc(2026, 12, 1)),
      usage: (inputTokens: 1, outputTokens: 2, model: 'claude-opus-5-5'),
    );
  }
}

void main() {
  late List<String> logs;
  setUp(() => logs = []);

  Handler handler({
    PaperReader? reader,
    bool noReader = false,
    int limit = 30,
    String? appKey,
  }) => buildHandler(
    reader: noReader ? null : reader ?? FakeReader(),
    limiter: RateLimiter(limit: limit),
    appKey: appKey,
    log: logs.add,
  );

  Request post(
    String body, {
    Map<String, String> headers = const {},
    String ip = '203.0.113.7',
  }) => Request(
    'POST',
    Uri.parse('http://localhost/read'),
    body: body,
    headers: {'x-forwarded-for': '$ip, 10.0.0.1', ...headers},
  );

  Future<(int, Map<String, Object?>)> send(Handler h, Request r) async {
    final response = await h(r);
    final json =
        jsonDecode(await response.readAsString()) as Map<String, Object?>;
    return (response.statusCode, json);
  }

  test('health says whether reading is set up', () async {
    final get = Request('GET', Uri.parse('http://localhost/health'));
    expect((await send(handler(), get)).$2, {'status': 'ok', 'reading': true});
    expect((await send(handler(noReader: true), get)).$2, {
      'status': 'ok',
      'reading': false,
    });
  });

  test('a good request returns the card', () async {
    final (status, json) = await send(handler(), post(readBody()));
    expect(status, 200);
    expect(json['kind'], 'bill');
    expect(
      (json['fields']! as Map)['dueOn'],
      containsPair('value', '2026-12-10'),
    );
  });

  test('the log never contains the file or what was read', () async {
    await send(handler(), post(readBody()));
    final line = logs.single;
    expect(line, startsWith('read: ok image/jpeg'));
    expect(line, isNot(contains(base64.encode(jpegBytes))));
    expect(line, isNot(contains('LESCO')));
    expect(line, isNot(contains('8450')));
    expect(line, isNot(contains('1234567')));
  });

  test('without a reader, /read is 503', () async {
    final (status, _) = await send(handler(noReader: true), post(readBody()));
    expect(status, 503);
  });

  test('the app key is checked when set', () async {
    final h = handler(appKey: 'k1');
    expect((await send(h, post(readBody()))).$1, 401);
    expect(
      (await send(h, post(readBody(), headers: {'x-yaadi-key': 'nope'}))).$1,
      401,
    );
    expect(
      (await send(h, post(readBody(), headers: {'x-yaadi-key': 'k1'}))).$1,
      200,
    );
  });

  test('bad requests are 400 with a safe message', () async {
    final h = handler();
    final cases = {
      'not json': 'not valid JSON',
      '[]': 'JSON object',
      readBody(mediaType: 'image/gif'): 'mediaType',
      readBody(mediaType: 'application/pdf'): 'does not match',
      readBody(today: '2026-02-30'): 'today',
      readBody(language: 'fr'): 'language',
      jsonEncode({
        'mediaType': 'image/jpeg',
        'data': '***',
        'today': '2026-12-01',
      }): 'base64',
    };
    for (final MapEntry(key: body, value: message) in cases.entries) {
      final (status, json) = await send(h, post(body));
      expect(status, 400, reason: body);
      expect(json['error'], contains(message), reason: body);
    }
  });

  test('a body over the limit is 413 without reading it all', () async {
    final big = 'x' * (maxBodyBytes + 1);
    final (status, _) = await send(handler(), post(big));
    expect(status, 413);
  });

  test('a file over 8 MB is refused even inside the body limit', () async {
    final bytes = [0xFF, 0xD8, 0xFF, ...List.filled(maxFileBytes, 0)];
    final (status, json) = await send(handler(), post(readBody(bytes: bytes)));
    expect(status, anyOf(400, 413));
    expect(json['error'], contains('8 MB'));
  });

  test('reader failures pass through with their status and message', () async {
    final reader = FakeReader(
      error: const ReaderException(
        'This file could not be read. Type the details in instead.',
        status: 422,
        logDetail: 'refusal',
      ),
    );
    final (status, json) = await send(
      handler(reader: reader),
      post(readBody()),
    );
    expect(status, 422);
    expect(json['error'], contains('Type the details in'));
    expect(logs.single, contains('422 refusal'));
  });

  test('each client gets its own hourly limit', () async {
    final reader = FakeReader();
    final h = handler(reader: reader, limit: 2);
    expect((await send(h, post(readBody()))).$1, 200);
    expect((await send(h, post(readBody()))).$1, 200);
    expect((await send(h, post(readBody()))).$1, 429);
    expect((await send(h, post(readBody(), ip: '198.51.100.2'))).$1, 200);
    expect(reader.calls, 3);
  });

  test('unknown routes are 404', () async {
    final response = await handler()(
      Request('GET', Uri.parse('http://localhost/chat')),
    );
    expect(response.statusCode, 404);
  });
}
