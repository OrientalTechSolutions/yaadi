import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaadi/features/capture/application/paper_preparer.dart';
import 'package:yaadi/features/capture/domain/captured_paper.dart';

import '../../support/fake_capture.dart';

void main() {
  final encodedJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDB, 1, 2, 3]);
  final png = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, //
  ]);

  late List<(Uint8List, int)> encoded;
  setUp(() => encoded = []);

  PaperPreparer preparer({
    Uint8List? Function(Uint8List photo)? encode,
    bool throws = false,
  }) => PaperPreparer((photo, {required maxEdge}) async {
    encoded.add((photo, maxEdge));
    if (throws) throw Exception('decoder');
    return encode == null ? encodedJpeg : encode(photo);
  });

  test('a PDF is kept as it is, with its page count', () async {
    final outcome = await preparer().prepare(
      fakePdf,
      source: CaptureSource.scan,
      pageCount: 3,
    );
    final paper = (outcome as Captured).paper;
    expect(paper.format, PaperFormat.pdf);
    expect(paper.bytes, fakePdf);
    expect(paper.pageCount, 3);
    expect(paper.source, CaptureSource.scan);
    expect(encoded, isEmpty);
  });

  test('the bytes decide, not the claimed media type', () async {
    final outcome = await preparer().prepare(
      fakePdf,
      source: CaptureSource.share,
      mediaType: 'image/jpeg',
    );
    expect((outcome as Captured).paper.format, PaperFormat.pdf);
  });

  test('a PDF over 8 MB is too large', () async {
    final big = Uint8List(maxPaperBytes + 1)..setAll(0, fakePdf);
    expect(
      await preparer().prepare(big, source: CaptureSource.pdf),
      isA<CaptureFailed>().having(
        (f) => f.problem,
        'problem',
        CaptureProblem.tooLarge,
      ),
    );
  });

  test('photos are re-encoded to fit 2576 px, as JPEG', () async {
    for (final photo in [fakeJpeg, png]) {
      encoded.clear();
      final outcome = await preparer().prepare(
        photo,
        source: CaptureSource.share,
      );
      final paper = (outcome as Captured).paper;
      expect(paper.format, PaperFormat.jpeg);
      expect(paper.bytes, encodedJpeg);
      expect(encoded.single, (photo, maxPhotoEdge));
    }
    expect(maxPhotoEdge, 2576);
  });

  test('an image type without a known header is still tried (HEIC)', () async {
    final heic = Uint8List.fromList(List.filled(16, 3));
    final outcome = await preparer().prepare(
      heic,
      source: CaptureSource.share,
      mediaType: 'image/heic',
    );
    expect(outcome, isA<Captured>());
    expect(encoded, hasLength(1));
  });

  test('anything else is refused without decoding', () async {
    final text = Uint8List.fromList('hello'.codeUnits);
    for (final (bytes, type) in [
      (text, 'text/plain'),
      (text, null),
      (Uint8List(0), 'image/jpeg'),
    ]) {
      expect(
        await preparer().prepare(
          bytes,
          source: CaptureSource.share,
          mediaType: type,
        ),
        isA<CaptureFailed>().having(
          (f) => f.problem,
          'problem',
          CaptureProblem.unsupported,
        ),
      );
    }
    expect(encoded, isEmpty);
  });

  test('a photo the decoder cannot read is unsupported', () async {
    for (final prepare in [
      preparer(encode: (_) => null),
      preparer(encode: (_) => Uint8List(0)),
      preparer(encode: (_) => png), // not a JPEG out
      preparer(throws: true),
    ]) {
      expect(
        await prepare.prepare(fakeJpeg, source: CaptureSource.scan),
        isA<CaptureFailed>().having(
          (f) => f.problem,
          'problem',
          CaptureProblem.unsupported,
        ),
      );
    }
  });

  test('a photo still over 8 MB after encoding is too large', () async {
    final huge = Uint8List(maxPaperBytes + 1)..setAll(0, encodedJpeg);
    expect(
      await preparer(encode: (_) => huge)
          .prepare(fakeJpeg, source: CaptureSource.scan),
      isA<CaptureFailed>().having(
        (f) => f.problem,
        'problem',
        CaptureProblem.tooLarge,
      ),
    );
  });

  test('a paper never prints its bytes', () {
    final text = photoPaper().toString();
    expect(text, contains('jpeg'));
    expect(text, isNot(contains('255')));
  });
}
