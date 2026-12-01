import 'dart:typed_data';

import '../domain/captured_paper.dart';

/// Re-encodes a photo as an upright JPEG that fits [maxEdge] on its long
/// side, with no EXIF (so no location or camera details). Returns null when
/// the image cannot be decoded.
typedef PhotoEncoder = Future<Uint8List?> Function(
  Uint8List photo, {
  required int maxEdge,
});

/// Turns raw file bytes from the scanner, the picker or a share into a
/// [CapturedPaper], or says why not.
///
/// Pure apart from [encodePhoto], so it is tested without plugins.
class PaperPreparer {
  const PaperPreparer(this.encodePhoto);

  final PhotoEncoder encodePhoto;

  /// [mediaType] is what the source claimed; the bytes decide.
  Future<CaptureOutcome> prepare(
    Uint8List bytes, {
    required CaptureSource source,
    String? mediaType,
    int pageCount = 1,
  }) async {
    if (bytes.isEmpty) return const CaptureFailed(CaptureProblem.unsupported);

    if (_isPdf(bytes)) {
      if (bytes.length > maxPaperBytes) {
        return const CaptureFailed(CaptureProblem.tooLarge);
      }
      return Captured(
        CapturedPaper(
          bytes: bytes,
          format: PaperFormat.pdf,
          source: source,
          pageCount: pageCount < 1 ? 1 : pageCount,
        ),
      );
    }

    // HEIC from iPhones shared over WhatsApp has no magic number worth
    // checking here; the encoder decides what it can read.
    final looksLikeImage =
        _isJpeg(bytes) ||
        _isPng(bytes) ||
        _isWebp(bytes) ||
        (mediaType?.startsWith('image/') ?? false);
    if (!looksLikeImage) return const CaptureFailed(CaptureProblem.unsupported);

    final Uint8List? jpeg;
    try {
      jpeg = await encodePhoto(bytes, maxEdge: maxPhotoEdge);
    } on Exception {
      return const CaptureFailed(CaptureProblem.unsupported);
    }
    if (jpeg == null || jpeg.isEmpty || !_isJpeg(jpeg)) {
      return const CaptureFailed(CaptureProblem.unsupported);
    }
    if (jpeg.length > maxPaperBytes) {
      return const CaptureFailed(CaptureProblem.tooLarge);
    }
    return Captured(
      CapturedPaper(bytes: jpeg, format: PaperFormat.jpeg, source: source),
    );
  }
}

bool _startsWith(Uint8List bytes, List<int> prefix, [int offset = 0]) {
  if (bytes.length < offset + prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[offset + i] != prefix[i]) return false;
  }
  return true;
}

bool _isPdf(Uint8List b) =>
    _startsWith(b, const [0x25, 0x50, 0x44, 0x46, 0x2D]);
bool _isJpeg(Uint8List b) => _startsWith(b, const [0xFF, 0xD8, 0xFF]);
bool _isPng(Uint8List b) =>
    _startsWith(b, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
bool _isWebp(Uint8List b) =>
    _startsWith(b, const [0x52, 0x49, 0x46, 0x46]) &&
    _startsWith(b, const [0x57, 0x45, 0x42, 0x50], 8);
