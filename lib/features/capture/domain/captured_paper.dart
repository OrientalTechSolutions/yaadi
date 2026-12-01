import 'dart:typed_data';

import 'package:meta/meta.dart';

/// Where a paper came from.
enum CaptureSource { scan, pdf, share }

/// What a paper is sent as. Photos are always re-encoded as JPEG.
enum PaperFormat {
  jpeg('image/jpeg'),
  pdf('application/pdf');

  const PaperFormat(this.mediaType);

  final String mediaType;
}

/// Largest file the reading server accepts (`server/lib/src/read_request.dart`).
const maxPaperBytes = 8 * 1024 * 1024;

/// Photos are scaled to fit this many pixels on the long edge, the most the
/// reading model looks at.
const maxPhotoEdge = 2576;

/// A paper ready to read: its bytes in memory, no file left behind.
@immutable
final class CapturedPaper {
  CapturedPaper({
    required this.bytes,
    required this.format,
    required this.source,
    this.pageCount = 1,
  }) : assert(bytes.isNotEmpty),
       assert(bytes.length <= maxPaperBytes),
       assert(pageCount >= 1);

  final Uint8List bytes;
  final PaperFormat format;
  final CaptureSource source;
  final int pageCount;

  /// Leaves out the bytes, which are the paper itself.
  @override
  String toString() =>
      'CapturedPaper(${format.name}, ${source.name}, $pageCount page(s), '
      '${bytes.length} bytes)';
}

/// Why a capture produced no paper.
enum CaptureProblem {
  /// The scanner, picker or Play services could not start.
  unavailable,

  /// The file is over [maxPaperBytes] even after scaling.
  tooLarge,

  /// Not a photo or PDF, or a damaged one.
  unsupported,

  /// Several files were shared; Yaadi reads one paper at a time.
  severalFiles,
}

/// The result of one capture attempt.
sealed class CaptureOutcome {
  const CaptureOutcome();
}

final class Captured extends CaptureOutcome {
  const Captured(this.paper);

  final CapturedPaper paper;
}

/// The user backed out. Nothing to say.
final class CaptureCancelled extends CaptureOutcome {
  const CaptureCancelled();
}

final class CaptureFailed extends CaptureOutcome {
  const CaptureFailed(this.problem);

  final CaptureProblem problem;
}
