import 'dart:convert';

import '../../../core/time/local_date.dart';
import '../domain/captured_paper.dart';
import '../domain/paper_reading.dart';

/// Why a paper was not read.
enum ReadProblem {
  /// No connection, or the server could not be reached.
  offline,

  /// The server or Claude could not find a household paper in it.
  unreadable,

  /// Too many papers read in the last hour.
  busy,

  /// The paper is over the size the server takes.
  tooLarge,

  /// The server failed, timed out or is not set up for reading.
  unavailable,
}

/// The result of one read.
sealed class ReadOutcome {
  const ReadOutcome();
}

final class PaperRead extends ReadOutcome {
  const PaperRead(this.reading);

  final PaperReading reading;
}

final class ReadFailed extends ReadOutcome {
  const ReadFailed(this.problem);

  final ReadProblem problem;
}

/// Sends a paper to the reading server (`server/`) and returns its card.
abstract interface class PaperReader {
  /// [today] resolves a due date printed without a year; [language] (`en`
  /// or `ur`) is the language the title is written in.
  Future<ReadOutcome> read(
    CapturedPaper paper, {
    required LocalDate today,
    required String language,
  });
}

/// No reading: the web demo, tests, and builds without a server address.
final class NoPaperReader implements PaperReader {
  const NoPaperReader();

  @override
  Future<ReadOutcome> read(
    CapturedPaper paper, {
    required LocalDate today,
    required String language,
  }) async => const ReadFailed(ReadProblem.unavailable);
}

/// The `POST /read` body for [paper].
String readRequestBody(
  CapturedPaper paper, {
  required LocalDate today,
  required String language,
}) => jsonEncode({
  'mediaType': paper.format.mediaType,
  'data': base64.encode(paper.bytes),
  'today': today.toIso(),
  'language': language == 'ur' ? 'ur' : 'en',
});

/// Turns the server's answer into an outcome. The body is only parsed on
/// success; error bodies are never shown, since the app has its own words.
ReadOutcome readOutcomeFrom(int status, String body) {
  switch (status) {
    case 200:
      try {
        final reading = PaperReading.fromJson(jsonDecode(body));
        return reading == null
            ? const ReadFailed(ReadProblem.unreadable)
            : PaperRead(reading);
      } on FormatException {
        return const ReadFailed(ReadProblem.unavailable);
      }
    case 413:
      return const ReadFailed(ReadProblem.tooLarge);
    case 400 || 422:
      return const ReadFailed(ReadProblem.unreadable);
    case 429:
      return const ReadFailed(ReadProblem.busy);
    default:
      return const ReadFailed(ReadProblem.unavailable);
  }
}
