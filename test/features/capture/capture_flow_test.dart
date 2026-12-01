import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaadi/features/capture/domain/captured_paper.dart';
import 'package:yaadi/features/capture/presentation/capture_preview_screen.dart';
import 'package:yaadi/features/items/presentation/item_details_screen.dart';
import 'package:yaadi/features/items/presentation/item_editor_screen.dart';
import 'package:yaadi/features/items/presentation/paper_photo_screen.dart';

import '../../support/fake_capture.dart';
import '../../support/fake_storage.dart';
import '../../support/pump_app.dart';

void main() {
  Future<void> openAddMenu(WidgetTester tester) async {
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
  }

  testWidgets('without capture, Add goes straight to the editor', (
    tester,
  ) async {
    await pumpApp(tester, FakeStorageBackend());
    await openAddMenu(tester);
    expect(find.byType(ItemEditorScreen), findsOneWidget);
    expect(find.text('Scan a paper'), findsNothing);
  });

  testWidgets('Add offers scanning, a PDF or typing', (tester) async {
    await pumpApp(tester, FakeStorageBackend(), capture: FakeCapture());
    await openAddMenu(tester);

    expect(find.text('Scan a paper'), findsOneWidget);
    expect(
      find.text('With the camera, or a photo from the gallery'),
      findsOneWidget,
    );
    expect(find.text('Choose a PDF'), findsOneWidget);
    expect(find.text('Type it in'), findsOneWidget);

    await tester.tap(find.text('Type it in'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemEditorScreen), findsOneWidget);
  });

  testWidgets('a scanned photo is shown, then the details are typed', (
    tester,
  ) async {
    final capture = FakeCapture(scanOutcome: Captured(photoPaper()));
    await pumpApp(tester, FakeStorageBackend(), capture: capture);
    await openAddMenu(tester);
    await tester.tap(find.text('Scan a paper'));
    await tester.pumpAndSettle();

    expect(capture.scans, 1);
    expect(find.byType(CapturePreviewScreen), findsOneWidget);
    expect(find.text('Check the paper'), findsOneWidget);
    expect(find.bySemanticsLabel('Photo of the paper'), findsOneWidget);

    await tester.tap(find.text('Type the details'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemEditorScreen), findsOneWidget);
    // The editor replaced the preview, so closing it goes back home.
    expect(find.byType(CapturePreviewScreen), findsNothing);
  });

  testWidgets('saving keeps the scanned photo with the new item', (
    tester,
  ) async {
    final vault = FakeStorageBackend();
    final capture = FakeCapture(scanOutcome: Captured(photoPaper()));
    await pumpApp(tester, vault, capture: capture);
    await openAddMenu(tester);
    await tester.tap(find.text('Scan a paper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type the details'));
    await tester.pumpAndSettle();

    Finder field(String label) => find.descendant(
      of: find.byType(ItemEditorScreen),
      matching: find.widgetWithText(TextField, label),
    );
    await tester.enterText(field('Title'), 'LESCO bill');
    await tester.tap(
      find
          .ancestor(of: find.text('Due date'), matching: find.byType(InkWell))
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ItemEditorScreen),
        matching: find.text('Save'),
      ),
    );
    await tester.pumpAndSettle();

    final papers = await vault.items.papersOf('new-1');
    expect(papers, hasLength(1));
    expect(papers.single.format, PaperFormat.jpeg);
    expect(papers.single.bytes, fakeJpeg);

    await tester.tap(find.text('LESCO bill').first);
    await tester.pumpAndSettle();
    expect(find.byType(ItemDetailsScreen), findsOneWidget);
    expect(find.text('Paper'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Photo of the paper'));
    await tester.pumpAndSettle();
    expect(find.byType(PaperPhotoScreen), findsOneWidget);
  });

  testWidgets('leaving the editor without saving keeps nothing', (
    tester,
  ) async {
    final vault = FakeStorageBackend();
    final capture = FakeCapture(scanOutcome: Captured(photoPaper()));
    await pumpApp(tester, vault, capture: capture);
    await openAddMenu(tester);
    await tester.tap(find.text('Scan a paper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type the details'));
    await tester.pumpAndSettle();

    // The phone's back gesture; nothing was typed, so nothing is asked.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ItemEditorScreen), findsNothing);
    expect(await vault.items.readAll(), isEmpty);
  });

  testWidgets('a PDF shows its page count', (tester) async {
    final capture = FakeCapture(pdfOutcome: Captured(pdfPaper(pages: 2)));
    await pumpApp(tester, FakeStorageBackend(), capture: capture);
    await openAddMenu(tester);
    await tester.tap(find.text('Choose a PDF'));
    await tester.pumpAndSettle();

    expect(capture.pdfPicks, 1);
    expect(find.text('2-page PDF'), findsOneWidget);
  });

  testWidgets('backing out of the scanner changes nothing', (tester) async {
    await pumpApp(tester, FakeStorageBackend(), capture: FakeCapture());
    await openAddMenu(tester);
    await tester.tap(find.text('Scan a paper'));
    await tester.pumpAndSettle();

    expect(find.byType(CapturePreviewScreen), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('each problem is explained', (tester) async {
    final capture = FakeCapture();
    await pumpApp(tester, FakeStorageBackend(), capture: capture);

    final messages = {
      CaptureProblem.unavailable:
          'The scanner could not start. Update Google Play services, or '
          'type it in.',
      CaptureProblem.tooLarge: 'This file is larger than 8 MB.',
      CaptureProblem.unsupported: 'Yaadi can read photos and PDFs only.',
      CaptureProblem.severalFiles: 'Share one paper at a time.',
    };
    for (final MapEntry(key: problem, value: message) in messages.entries) {
      capture.scanOutcome = CaptureFailed(problem);
      await openAddMenu(tester);
      await tester.tap(find.text('Scan a paper'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget, reason: problem.name);
      expect(find.byType(CapturePreviewScreen), findsNothing);
    }
  });

  testWidgets('a paper shared while Yaadi runs opens the preview', (
    tester,
  ) async {
    final capture = FakeCapture();
    await pumpApp(tester, FakeStorageBackend(), capture: capture);

    capture.share(Captured(photoPaper(source: CaptureSource.share)));
    await tester.pumpAndSettle();
    expect(find.byType(CapturePreviewScreen), findsOneWidget);
  });

  testWidgets('a paper shared to start Yaadi opens once', (tester) async {
    final capture = FakeCapture(initialShare: Captured(pdfPaper(pages: 1)));
    await pumpApp(tester, FakeStorageBackend(), capture: capture);

    expect(find.text('1-page PDF'), findsOneWidget);
    expect(capture.initialShare, isNull);
  });

  testWidgets('sharing several files explains one at a time', (tester) async {
    final capture = FakeCapture();
    await pumpApp(tester, FakeStorageBackend(), capture: capture);

    capture.share(const CaptureFailed(CaptureProblem.severalFiles));
    await tester.pumpAndSettle();
    expect(find.text('Share one paper at a time.'), findsOneWidget);
  });

  testWidgets('the Add menu reads in Urdu', (tester) async {
    await pumpApp(
      tester,
      FakeStorageBackend(settings: {'language': 'ur'}),
      capture: FakeCapture(),
    );
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('کاغذ اسکین کریں'), findsOneWidget);
    expect(find.text('پی ڈی ایف منتخب کریں'), findsOneWidget);
    expect(find.text('خود لکھیں'), findsOneWidget);
  });
}
