import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'read_request.dart';
import 'reading.dart';

/// A failure with a [message] that is safe to show in the app.
///
/// Upstream bodies are never copied into [message] or [logDetail]: they can
/// echo parts of the request, and the server keeps no trace of a paper.
class ReaderException implements Exception {
  const ReaderException(this.message, {this.status = 502, this.logDetail});

  final String message;

  /// HTTP status the router answers with.
  final int status;

  /// Short, content-free detail for the server log (an HTTP status or an
  /// error type name).
  final String? logDetail;

  @override
  String toString() =>
      'ReaderException($status): $message'
      '${logDetail == null ? '' : ' [$logDetail]'}';
}

/// What one read cost, for the server log.
typedef ReadUsage = ({int inputTokens, int outputTokens, String model});

/// Something that reads a paper. The router depends on this, so tests can
/// swap in a fake.
abstract interface class PaperReader {
  Future<({Map<String, Object?> card, ReadUsage usage})> read(
    ReadRequest request,
  );
}

const _systemPrompt = '''
You read household papers for Yaadi, a reminder app used in Pakistan and the UK: utility bills (LESCO, IESCO, K-Electric, SNGPL, SSGC, PTCL, WASA, British Gas, Thames Water and others), school fee vouchers, rent receipts, appointment slips, ID cards, passports, licences, warranties, prescriptions and notices. Papers may be in English, Urdu or both, printed or handwritten, photographed at an angle or as PDFs.

Fill the schema from what is printed on the paper. Rules:
- Copy each source exactly as written, in its own language and script, including Urdu. Never translate a source.
- Never guess. If a value is not on the paper, give null for both value and source. If it is unclear or there are several candidates, give your best reading with confident false.
- kind: bill for anything to pay; appointment for a visit at a date (and time); expiry for a document that runs out (ID card, passport, licence, warranty, insurance); medicine for a prescription or medicine label; task for anything else to do by a date; unknown when it fits none.
- amount: for a bill, the amount payable within the due date, not the late-payment amount. Western digits, no commas.
- dueDate: for a bill the due date, for an expiry the expiry date, for an appointment or task its date. Resolve a date without a year from today's date. Read day-first dates (12/03/2026 is 12 March) unless the paper is clearly American.
- dueTime: only for an appointment, and only if a time is printed.
- For medicine, give only the title (the medicine's name as written). Leave amount, dueDate, dueTime and reference null: the user types dose times themselves.
- reference: one number only; for a bill prefer the consumer or reference number, for an ID card the ID number.
- title: short, like "LESCO electricity bill", "Passport", "Dentist appointment".''';

/// Reads papers with the Anthropic Messages API.
class ClaudeReader implements PaperReader {
  ClaudeReader({
    required String apiKey,
    required this.model,
    required this.effort,
    http.Client? client,
    this.timeout = const Duration(seconds: 120),
  }) : _apiKey = apiKey,
       _client = client ?? http.Client();

  static final _endpoint = Uri.parse('https://api.anthropic.com/v1/messages');

  final String _apiKey;
  final String model;
  final String effort;
  final Duration timeout;
  final http.Client _client;

  @override
  Future<({Map<String, Object?> card, ReadUsage usage})> read(
    ReadRequest request,
  ) async {
    final titleLanguage = switch (request.language) {
      ReadLanguage.en => 'English',
      ReadLanguage.ur => 'Urdu',
    };

    final http.Response response;
    try {
      response = await _client
          .post(
            _endpoint,
            headers: {
              'x-api-key': _apiKey,
              'anthropic-version': '2026-10-21',
              // If a safety classifier declines, Anthropic retries on its
              // recommended fallback model within the same request.
              'anthropic-beta': 'server-side-fallback-2026-07-01',
              'content-type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': 16000,
              'fallbacks': 'default',
              'system': _systemPrompt,
              'output_config': {
                'effort': effort,
                'format': {'type': 'json_schema', 'schema': claudeSchema},
              },
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': request.isPdf ? 'document' : 'image',
                      'source': {
                        'type': 'base64',
                        'media_type': request.mediaType,
                        'data': request.data,
                      },
                    },
                    {
                      'type': 'text',
                      'text':
                          'Today is ${request.today}. Read this paper. Write '
                          'the title in $titleLanguage.',
                    },
                  ],
                },
              ],
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ReaderException(
        'Reading took too long. Try again.',
        status: 504,
        logDetail: 'timeout',
      );
    } on Exception catch (error) {
      throw ReaderException(
        'Could not reach the reading service. Try again.',
        logDetail: error.runtimeType.toString(),
      );
    }

    if (response.statusCode != 200) {
      throw ReaderException(
        switch (response.statusCode) {
          429 || 529 => 'The reading service is busy. Try again shortly.',
          >= 500 => 'The reading service is having problems. Try again.',
          _ => 'The reading service could not read this file.',
        },
        status: response.statusCode == 429 || response.statusCode == 529
            ? 503
            : 502,
        logDetail: 'HTTP ${response.statusCode} ${_errorType(response.body)}',
      );
    }

    final Map<String, Object?> message;
    try {
      message = jsonDecode(response.body) as Map<String, Object?>;
    } on Object {
      throw const ReaderException(
        'The reading service sent an unexpected answer.',
        logDetail: 'body is not JSON',
      );
    }

    switch (message['stop_reason']) {
      case 'refusal':
        throw const ReaderException(
          'This file could not be read. Type the details in instead.',
          status: 422,
          logDetail: 'refusal',
        );
      case 'max_tokens':
        throw const ReaderException(
          'The reading service sent an unexpected answer.',
          logDetail: 'max_tokens',
        );
    }

    final text = [
      for (final block in (message['content'] as List<Object?>? ?? const []))
        if (block case {'type': 'text', 'text': final String text}) text,
    ].join();

    final Map<String, Object?> answer;
    try {
      answer = jsonDecode(text) as Map<String, Object?>;
    } on Object {
      throw const ReaderException(
        'The reading service sent an unexpected answer.',
        logDetail: 'answer is not JSON',
      );
    }

    final usage = message['usage'];
    return (
      card: normalizeReading(answer, today: parseIsoDate(request.today)!),
      usage: (
        inputTokens: usage is Map && usage['input_tokens'] is int
            ? usage['input_tokens'] as int
            : 0,
        outputTokens: usage is Map && usage['output_tokens'] is int
            ? usage['output_tokens'] as int
            : 0,
        model: message['model'] is String ? message['model']! as String : model,
      ),
    );
  }
}

/// The `error.type` of an Anthropic error body, such as
/// `invalid_request_error`, and nothing else from it.
String _errorType(String body) {
  try {
    final json = jsonDecode(body);
    if (json case {'error': {'type': final String type}}) return type;
  } on Object {
    // Not JSON; say nothing about it.
  }
  return '';
}
