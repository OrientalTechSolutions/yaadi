import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaadi/core/time/local_date.dart';
import 'package:yaadi/features/capture/data/http_paper_reader_io.dart';
import 'package:yaadi/features/capture/data/paper_reader.dart';

import '../../../support/fake_capture.dart';

void main() {
  final today = LocalDate(2026, 11, 2);

  group('readOutcomeFrom', () {
    test('a card is read', () {
      final outcome = readOutcomeFrom(200, jsonEncode(lescoCard));
      expect(outcome, isA<PaperRead>());
    });

    test('nothing readable is unreadable', () {
      expect(
        readOutcomeFrom(200, '{"readable":false,"kind":null,"fields":{}}'),
        isA<ReadFailed>().having(
          (f) => f.problem,
          'problem',
          ReadProblem.unreadable,
        ),
      );
    });

    test('statuses map to problems', () {
      ReadProblem problem(int status, [String body = '{}']) =>
          (readOutcomeFrom(status, body) as ReadFailed).problem;
      expect(problem(200, 'not json'), ReadProblem.unavailable);
      expect(problem(400), ReadProblem.unreadable);
      expect(problem(401), ReadProblem.unavailable);
      expect(problem(413), ReadProblem.tooLarge);
      expect(problem(422), ReadProblem.unreadable);
      expect(problem(429), ReadProblem.busy);
      expect(problem(502), ReadProblem.unavailable);
      expect(problem(503), ReadProblem.unavailable);
      expect(problem(504), ReadProblem.unavailable);
    });
  });

  test('the request body is what the server expects', () {
    final body = jsonDecode(
      readRequestBody(photoPaper(), today: today, language: 'ur'),
    ) as Map<String, Object?>;
    expect(body['mediaType'], 'image/jpeg');
    expect(base64.decode(body['data']! as String), fakeJpeg);
    expect(body['today'], '2026-11-02');
    expect(body['language'], 'ur');

    final pdf = jsonDecode(
      readRequestBody(pdfPaper(), today: today, language: 'fr'),
    ) as Map<String, Object?>;
    expect(pdf['mediaType'], 'application/pdf');
    expect(pdf['language'], 'en');
  });

  group('HttpPaperReader', () {
    late HttpServer server;
    late List<({String path, String? key, Map<String, Object?> body})> seen;
    var status = 200;
    Object answer = lescoCard;

    setUp(() async {
      // flutter_test answers every HttpClient request with 400 unless the
      // real one is put back.
      HttpOverrides.global = null;
      seen = [];
      status = 200;
      answer = lescoCard;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final text = await utf8.decoder.bind(request).join();
        seen.add((
          path: request.uri.path,
          key: request.headers.value('x-yaadi-key'),
          body: jsonDecode(text) as Map<String, Object?>,
        ));
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(answer));
        await request.response.close();
      });
    });

    tearDown(() => server.close(force: true));

    Uri address() => Uri.parse('http://127.0.0.1:${server.port}/');

    test('posts the paper to /read with the app key', () async {
      final reader = HttpPaperReader(address(), appKey: 'test-key');
      final outcome = await reader.read(
        photoPaper(),
        today: today,
        language: 'en',
      );
      expect(outcome, isA<PaperRead>());
      expect(seen.single.path, '/read');
      expect(seen.single.key, 'test-key');
      expect(seen.single.body['today'], '2026-11-02');
    });

    test('sends no key when there is none', () async {
      await HttpPaperReader(address())
          .read(photoPaper(), today: today, language: 'en');
      expect(seen.single.key, isNull);
    });

    test('a rate limit is busy', () async {
      status = 429;
      answer = {'error': 'Too many'};
      final outcome = await HttpPaperReader(address())
          .read(photoPaper(), today: today, language: 'en');
      expect((outcome as ReadFailed).problem, ReadProblem.busy);
    });

    test('no server is offline', () async {
      final port = server.port;
      await server.close(force: true);
      final outcome = await HttpPaperReader(
        Uri.parse('http://127.0.0.1:$port/'),
      ).read(photoPaper(), today: today, language: 'en');
      expect((outcome as ReadFailed).problem, ReadProblem.offline);
    });
  });
}
