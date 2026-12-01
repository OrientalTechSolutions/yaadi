import '../domain/captured_paper.dart';

/// The phone's ways of getting a paper in. `main.dart` puts the real one in
/// on Android; the web demo and tests keep [NoCapture] or a fake.
abstract interface class CaptureGateway {
  /// Opens the document scanner (camera, or a photo from the gallery).
  Future<CaptureOutcome> scan();

  /// Opens the system file picker for one PDF.
  Future<CaptureOutcome> pickPdf();

  /// A paper shared to Yaadi before it started, taken once.
  Future<CaptureOutcome?> takeInitialShare();

  /// Papers shared to Yaadi while it runs.
  Stream<CaptureOutcome> get shares;
}

/// No capture: the web demo, iOS until it has a build, and tests.
final class NoCapture implements CaptureGateway {
  const NoCapture();

  @override
  Future<CaptureOutcome> scan() async =>
      const CaptureFailed(CaptureProblem.unavailable);

  @override
  Future<CaptureOutcome> pickPdf() async =>
      const CaptureFailed(CaptureProblem.unavailable);

  @override
  Future<CaptureOutcome?> takeInitialShare() async => null;

  @override
  Stream<CaptureOutcome> get shares => const Stream.empty();
}
