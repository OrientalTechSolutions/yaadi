import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:yaadi/core/time/local_date.dart';
import 'package:yaadi/features/capture/data/capture_gateway.dart';
import 'package:yaadi/features/capture/data/paper_reader.dart';
import 'package:yaadi/features/capture/domain/captured_paper.dart';
import 'package:yaadi/features/capture/domain/paper_reading.dart';

/// A real 2 by 2 JPEG: widget tests do decode images.
final fakeJpeg = base64.decode(
  '/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDwOeea6uJbi4lkmnlcvJJIxZnYnJJJ5JJ70UUUAf/Z',
);
final fakePdf = Uint8List.fromList('%PDF-1.7\n%fake'.codeUnits);

CapturedPaper photoPaper({CaptureSource source = CaptureSource.scan}) =>
    CapturedPaper(bytes: fakeJpeg, format: PaperFormat.jpeg, source: source);

CapturedPaper pdfPaper({int pages = 2}) => CapturedPaper(
  bytes: fakePdf,
  format: PaperFormat.pdf,
  source: CaptureSource.pdf,
  pageCount: pages,
);

/// Answers scans and PDF picks with set outcomes and lets a test share a
/// paper as the phone would.
class FakeCapture implements CaptureGateway {
  FakeCapture({
    this.scanOutcome = const CaptureCancelled(),
    this.pdfOutcome = const CaptureCancelled(),
    this.initialShare,
  });

  CaptureOutcome scanOutcome;
  CaptureOutcome pdfOutcome;
  CaptureOutcome? initialShare;
  int scans = 0;
  int pdfPicks = 0;

  final _shares = StreamController<CaptureOutcome>.broadcast();

  void share(CaptureOutcome outcome) => _shares.add(outcome);

  @override
  Future<CaptureOutcome> scan() async {
    scans++;
    return scanOutcome;
  }

  @override
  Future<CaptureOutcome> pickPdf() async {
    pdfPicks++;
    return pdfOutcome;
  }

  @override
  Future<CaptureOutcome?> takeInitialShare() async {
    final outcome = initialShare;
    initialShare = null;
    return outcome;
  }

  @override
  Stream<CaptureOutcome> get shares => _shares.stream;
}

/// The README's LESCO bill, as the reading server sends it.
const lescoCard = {
  'readable': true,
  'kind': 'bill',
  'category': 'electricity',
  'fields': {
    'title': {
      'value': 'LESCO electricity bill',
      'source': 'LESCO',
      'confident': true,
    },
    'amountMinor': {
      'value': 845000,
      'source': 'Payable within due date 8,450',
      'confident': true,
    },
    'currency': {'value': 'PKR', 'source': 'Rs.', 'confident': true},
    'dueOn': {
      'value': '2026-11-10',
      'source': 'Due Date 10-NOV-26',
      'confident': false,
    },
    'reference': {
      'value': '04 11135 1234567 U',
      'source': 'REFERENCE NO 04 11135 1234567 U',
      'confident': true,
    },
  },
};

/// Answers every read with [outcome], counting reads, or waits for
/// [pending] when it is set.
class FakeReader implements PaperReader {
  FakeReader([this.outcome]);

  ReadOutcome? outcome;
  Completer<ReadOutcome>? pending;
  final requests =
      <({CapturedPaper paper, LocalDate today, String language})>[];

  @override
  Future<ReadOutcome> read(
    CapturedPaper paper, {
    required LocalDate today,
    required String language,
  }) {
    requests.add((paper: paper, today: today, language: language));
    final pending = this.pending;
    if (pending != null) return pending.future;
    return Future.value(
      outcome ?? PaperRead(PaperReading.fromJson(lescoCard)!),
    );
  }
}
