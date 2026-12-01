import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart' as picker;
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../application/paper_preparer.dart';
import '../domain/captured_paper.dart';
import 'capture_gateway.dart';

/// Capture on Android: the ML Kit document scanner (Google Play services),
/// the system file picker and the share sheet.
///
/// Every file the plugins leave in the cache is read into memory and
/// deleted at once, so no copy of a paper outlives the capture. Nothing is
/// saved to the gallery.
final class DeviceCaptureGateway implements CaptureGateway {
  DeviceCaptureGateway({PaperPreparer? preparer})
    : _preparer = preparer ?? const PaperPreparer(encodePhotoAsJpeg);

  final PaperPreparer _preparer;

  /// Up to four pages; more than one comes back as a PDF.
  static const _pageLimit = 4;

  @override
  Future<CaptureOutcome> scan() async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: const {DocumentFormat.jpeg, DocumentFormat.pdf},
        pageLimit: _pageLimit,
        mode: ScannerMode.full,
        isGalleryImport: true,
      ),
    );
    final DocumentScanningResult result;
    try {
      result = await scanner.scanDocument();
    } on PlatformException catch (error) {
      // The plugin reports a closed scanner as an error.
      final cancelled =
          error.message?.toLowerCase().contains('cancel') ?? false;
      return cancelled
          ? const CaptureCancelled()
          : const CaptureFailed(CaptureProblem.unavailable);
    } finally {
      unawaited(scanner.close());
    }

    final images = result.images ?? const <String>[];
    final pdf = result.pdf;
    try {
      if (images.isEmpty && pdf == null) return const CaptureCancelled();
      // One page reads best as a photo; several go together as the PDF.
      if (images.length == 1 || (images.isNotEmpty && pdf == null)) {
        return await _preparer.prepare(
          await File(images.first).readAsBytes(),
          source: CaptureSource.scan,
          mediaType: 'image/jpeg',
        );
      }
      return await _preparer.prepare(
        await File(pdf!.uri).readAsBytes(),
        source: CaptureSource.scan,
        mediaType: 'application/pdf',
        pageCount: pdf.pageCount,
      );
    } on FileSystemException {
      return const CaptureFailed(CaptureProblem.unsupported);
    } finally {
      await _deleteAll([...images, ?pdf?.uri]);
    }
  }

  @override
  Future<CaptureOutcome> pickPdf() async {
    final picker.PlatformFile? file;
    try {
      file = await picker.FilePicker.pickFile(
        type: picker.FileType.custom,
        allowedExtensions: const ['pdf'],
      );
    } on PlatformException {
      return const CaptureFailed(CaptureProblem.unavailable);
    }
    if (file == null) return const CaptureCancelled();
    try {
      final length = await file.length();
      if (length != null && length > maxPaperBytes) {
        return const CaptureFailed(CaptureProblem.tooLarge);
      }
      return await _preparer.prepare(
        await file.readAsBytes(),
        source: CaptureSource.pdf,
        mediaType: 'application/pdf',
      );
    } on Exception {
      return const CaptureFailed(CaptureProblem.unsupported);
    } finally {
      // Any copy the picker made in the cache.
      unawaited(
        picker.FilePicker.clearTemporaryFiles().catchError((Object _) {}),
      );
    }
  }

  @override
  Future<CaptureOutcome?> takeInitialShare() async {
    final List<SharedMediaFile> files;
    try {
      files = await ReceiveSharingIntent.instance.getInitialMedia();
    } on PlatformException {
      return null;
    }
    if (files.isEmpty) return null;
    // Taken once: a later resume must not open it again.
    unawaited(ReceiveSharingIntent.instance.reset());
    return _fromShare(files);
  }

  @override
  Stream<CaptureOutcome> get shares => ReceiveSharingIntent.instance
      .getMediaStream()
      .where((files) => files.isNotEmpty)
      .asyncMap(_fromShare);

  Future<CaptureOutcome> _fromShare(List<SharedMediaFile> files) async {
    final paths = [
      for (final file in files)
        if (file.type == SharedMediaType.image ||
            file.type == SharedMediaType.file)
          file.path,
    ];
    try {
      if (files.length > 1) {
        return const CaptureFailed(CaptureProblem.severalFiles);
      }
      final file = files.single;
      if (paths.isEmpty) return const CaptureFailed(CaptureProblem.unsupported);
      final bytes = File(file.path);
      if (await bytes.length() > maxPaperBytes * 4) {
        // A photo this big may still shrink, but not a 40 MB file.
        return const CaptureFailed(CaptureProblem.tooLarge);
      }
      return await _preparer.prepare(
        await bytes.readAsBytes(),
        source: CaptureSource.share,
        mediaType: file.mimeType,
      );
    } on FileSystemException {
      return const CaptureFailed(CaptureProblem.unsupported);
    } finally {
      await _deleteAll(paths);
    }
  }
}

/// Encodes [photo] as an upright JPEG whose long edge is at most [maxEdge],
/// dropping EXIF.
///
/// The plugin scales so that the short edge reaches its bound, so the bound
/// passed is the short edge that gives [maxEdge] on the long one. Size is
/// read from the header without decoding the whole image.
Future<Uint8List?> encodePhotoAsJpeg(
  Uint8List photo, {
  required int maxEdge,
}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(photo);
  final ui.ImageDescriptor descriptor;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
  } on Object {
    buffer.dispose();
    return null;
  }
  final long = descriptor.width > descriptor.height
      ? descriptor.width
      : descriptor.height;
  final short = descriptor.width > descriptor.height
      ? descriptor.height
      : descriptor.width;
  descriptor.dispose();
  buffer.dispose();
  if (long == 0) return null;

  final bound = long <= maxEdge ? short : (maxEdge * short / long).floor();
  return FlutterImageCompress.compressWithList(
    photo,
    minWidth: bound < 1 ? 1 : bound,
    minHeight: bound < 1 ? 1 : bound,
    quality: 85,
    autoCorrectionAngle: true,
    keepExif: false,
  );
}

Future<void> _deleteAll(Iterable<String> paths) async {
  for (final path in paths) {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Left in the cache, which Android clears; nothing more to do.
    }
  }
}
