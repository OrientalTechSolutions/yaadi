import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../core/time/local_date.dart';
import '../domain/captured_paper.dart';
import 'paper_reader.dart';

/// Reads papers with the server at [server].
PaperReader httpPaperReader(Uri server, {String? appKey}) =>
    HttpPaperReader(server, appKey: appKey);

/// Posts a paper to `/read` with `dart:io`.
///
/// Nothing is written to disk: the paper goes from memory into the request
/// body, and the answer is read back into memory.
final class HttpPaperReader implements PaperReader {
  HttpPaperReader(
    this.server, {
    this.appKey,
    this.timeout = const Duration(seconds: 150),
  });

  final Uri server;

  /// Sent as `x-yaadi-key` when the server checks one.
  final String? appKey;

  /// A little longer than the server's own 120 seconds for Claude, so its
  /// 504 arrives first.
  final Duration timeout;

  @override
  Future<ReadOutcome> read(
    CapturedPaper paper, {
    required LocalDate today,
    required String language,
  }) async {
    final body = utf8.encode(
      readRequestBody(paper, today: today, language: language),
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .postUrl(server.resolve('read'))
          .timeout(timeout);
      request.headers
        ..contentType = ContentType.json
        ..contentLength = body.length;
      final key = appKey;
      if (key != null && key.isNotEmpty) {
        request.headers.set('x-yaadi-key', key);
      }
      request.add(body);
      final response = await request.close().timeout(timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(timeout);
      return readOutcomeFrom(response.statusCode, text);
    } on SocketException {
      return const ReadFailed(ReadProblem.offline);
    } on HandshakeException {
      return const ReadFailed(ReadProblem.offline);
    } on HttpException {
      return const ReadFailed(ReadProblem.offline);
    } on TimeoutException {
      return const ReadFailed(ReadProblem.unavailable);
    } finally {
      client.close(force: true);
    }
  }
}
