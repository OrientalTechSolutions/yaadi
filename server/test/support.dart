import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A tiny valid JPEG header followed by padding: enough for the media type
/// check, never decoded.
final jpegBytes = [0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(64, 0)];
final pdfBytes = utf8.encode('%PDF-1.7\n%fake\n');

String readBody({
  String mediaType = 'image/jpeg',
  List<int>? bytes,
  String today = '2026-12-01',
  String? language,
}) => jsonEncode({
  'mediaType': mediaType,
  'data': base64.encode(bytes ?? jpegBytes),
  'today': today,
  'language': ?language,
});

Map<String, Object?> field(Object? value, {Object? source, bool ok = true}) => {
  'value': value,
  'source': source ?? value,
  'confident': ok,
};

Map<String, Object?> nullField() => {
  'value': null,
  'source': null,
  'confident': false,
};

/// Claude's answer for a LESCO bill, in the schema's shape.
Map<String, Object?> lescoAnswer() => {
  'readable': true,
  'kind': 'bill',
  'category': 'electricity',
  'title': field('LESCO electricity bill', source: 'LESCO'),
  'amount': field('8450', source: 'Payable within due date 8,450'),
  'currency': field('PKR', source: 'Rs.'),
  'dueDate': field('2026-12-10', source: 'Due Date 10-DEC-26'),
  'dueTime': nullField(),
  'reference': field(
    '04 11135 1234567 U',
    source: 'REFERENCE NO 04 11135 1234567 U',
  ),
};

/// A Messages API response whose text block is [answer] as JSON.
String messageWith(
  Object answer, {
  String stopReason = 'end_turn',
  String model = 'claude-opus-5-5',
}) => jsonEncode({
  'id': 'msg_test',
  'type': 'message',
  'role': 'assistant',
  'model': model,
  'content': [
    {'type': 'thinking', 'thinking': '', 'signature': 'x'},
    {'type': 'text', 'text': answer is String ? answer : jsonEncode(answer)},
  ],
  'stop_reason': stopReason,
  'usage': {'input_tokens': 1800, 'output_tokens': 240},
});

/// A request sent to the fake Anthropic API.
typedef Sent = ({http.Request request, Map<String, Object?> json});

/// Answers every Messages request with [body] and records what was sent.
MockClient fakeAnthropic(String body, {int status = 200, List<Sent>? sent}) =>
    MockClient((request) async {
      sent?.add((
        request: request,
        json: jsonDecode(request.body) as Map<String, Object?>,
      ));
      return http.Response(body, status);
    });
