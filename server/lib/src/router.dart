import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'claude_reader.dart';
import 'rate_limiter.dart';
import 'read_request.dart';

/// Largest `POST /read` body: an 8 MB file in base64 plus a little JSON.
const maxBodyBytes = (maxFileBytes * 4 ~/ 3) + 4096;

/// Builds the server's HTTP handler.
///
/// Nothing about a paper is logged or kept: [log] receives only the outcome,
/// the media type, the size in kilobytes, the time taken and token counts.
Handler buildHandler({
  required PaperReader? reader,
  required RateLimiter limiter,
  String? appKey,
  void Function(String message) log = _noLog,
}) {
  Future<Response> read(Request request) async {
    if (appKey != null && request.headers['x-yaadi-key'] != appKey) {
      return _json({'error': 'This app is not allowed to read papers.'}, 401);
    }
    if (reader == null) {
      return _json({'error': 'Reading is not set up on this server.'}, 503);
    }
    if (!limiter.allow(_clientAddress(request))) {
      log('read: rate limited');
      return _json({
        'error': 'Too many papers read in the last hour. Try again later.',
      }, 429);
    }

    final body = await _readBody(request);
    if (body == null) {
      return _json({'error': 'The file is larger than 8 MB.'}, 413);
    }

    final ReadRequest readRequest;
    try {
      readRequest = ReadRequest.parse(body);
    } on FormatException catch (error) {
      return _json({'error': error.message}, 400);
    }

    final kilobytes = body.length * 3 ~/ 4 ~/ 1024;
    final started = DateTime.now();
    try {
      final result = await reader.read(readRequest);
      final usage = result.usage;
      log(
        'read: ok ${readRequest.mediaType} ${kilobytes}KB '
        '${DateTime.now().difference(started).inMilliseconds}ms '
        '${usage.model} in=${usage.inputTokens} out=${usage.outputTokens} '
        'kind=${result.card['kind']}',
      );
      return _json(result.card, 200);
    } on ReaderException catch (error) {
      log(
        'read: failed ${readRequest.mediaType} ${kilobytes}KB '
        '${DateTime.now().difference(started).inMilliseconds}ms '
        '${error.status} ${error.logDetail ?? ''}',
      );
      return _json({'error': error.message}, error.status);
    }
  }

  final router = Router()
    ..get(
      '/health',
      (Request request) => _json({'status': 'ok', 'reading': reader != null}),
    )
    ..post('/read', read);

  return router.call;
}

/// The caller's address. Cloud Run puts the client first in
/// `x-forwarded-for`; locally there is only the socket.
String _clientAddress(Request request) {
  final forwarded = request.headers['x-forwarded-for'];
  if (forwarded != null && forwarded.trim().isNotEmpty) {
    return forwarded.split(',').first.trim();
  }
  final info = request.context['shelf.io.connection_info'];
  return info is HttpConnectionInfo ? info.remoteAddress.address : 'unknown';
}

/// Reads the body as UTF-8, or returns null once it passes [maxBodyBytes],
/// so an oversized upload is never held in memory.
Future<String?> _readBody(Request request) async {
  if ((request.contentLength ?? 0) > maxBodyBytes) return null;

  final bytes = BytesBuilder(copy: false);
  await for (final chunk in request.read()) {
    bytes.add(chunk);
    if (bytes.length > maxBodyBytes) return null;
  }
  return utf8.decode(bytes.takeBytes(), allowMalformed: true);
}

Response _json(Object body, [int status = 200]) => Response(
  status,
  body: jsonEncode(body),
  headers: const {'content-type': 'application/json'},
);

void _noLog(String message) {}
