import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaadi/core/time/local_date.dart';
import 'package:yaadi/features/capture/data/paper_reader.dart';
import 'package:yaadi/features/capture/domain/captured_paper.dart';
import 'package:yaadi/features/capture/domain/paper_reading.dart';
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

  group('reading', () {
    Future<void> scanWith(
      WidgetTester tester,
      FakeStorageBackend vault,
      FakeReader reader,
    ) async {
      final capture = FakeCapture(scanOutcome: Captured(photoPaper()));
      await pumpApp(tester, vault, capture: capture, reader: reader);
      await openAddMenu(tester);
      await tester.tap(find.text('Scan a paper'));
      await tester.pumpAndSettle();
    }

    testWidgets('without a reading server only typing is offered', (
      tester,
    ) async {
      final capture = FakeCapture(scanOutcome: Captured(photoPaper()));
      await pumpApp(tester, FakeStorageBackend(), capture: capture);
      await openAddMenu(tester);
      await tester.tap(find.text('Scan a paper'));
      await tester.pumpAndSettle();
      expect(find.text('Read it for me'), findsNothing);
      expect(find.text('Type the details'), findsOneWidget);
    });

    testWidgets('asks once, then fills the editor to check and save', (
      tester,
    ) async {
      final vault = FakeStorageBackend();
      final reader = FakeReader();
      await scanWith(tester, vault, reader);

      await tester.tap(find.text('Read it for me'));
      await tester.pumpAndSettle();
      expect(find.text('Send this paper to be read?'), findsOneWidget);
      expect(find.textContaining('within 30 days'), findsOneWidget);
      await tester.tap(find.text('Send and read'));
      await tester.pumpAndSettle();

      expect(reader.requests, hasLength(1));
      expect(reader.requests.single.today, LocalDate(2026, 11, 2));
      expect(reader.requests.single.language, 'en');

      expect(find.byType(ItemEditorScreen), findsOneWidget);
      expect(find.text('Read from the paper'), findsOneWidget);
      expect(find.text('On the paper: “LESCO”'), findsOneWidget);
      // The due date was not read with confidence.
      expect(find.text('Not sure, check this'), findsOneWidget);
      // The reference number is named but never shown on the card.
      expect(
        find.text('On the paper: “REFERENCE NO 04 11135 1234567 U”'),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(ItemEditorScreen),
          matching: find.widgetWithText(TextField, 'LESCO electricity bill'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(ItemEditorScreen),
          matching: find.text('Save'),
        ),
      );
      await tester.pumpAndSettle();

      final item = (await vault.items.readAll()).single;
      expect(item.title, 'LESCO electricity bill');
      expect(item.amount?.minorUnits, 845000);
      expect(item.amount?.currency, 'PKR');
      expect(item.dueOn, LocalDate(2026, 11, 10));
      expect(item.reference, '04 11135 1234567 U');
      expect(await vault.items.papersOf(item.id), hasLength(1));

      // Agreed once: the next paper is read without asking.
      await openAddMenu(tester);
      await tester.tap(find.text('Scan a paper'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read it for me'));
      await tester.pumpAndSettle();
      expect(find.text('Send this paper to be read?'), findsNothing);
      expect(reader.requests, hasLength(2));
    });

    testWidgets('saying no to the question sends nothing', (tester) async {
      final reader = FakeReader();
      await scanWith(tester, FakeStorageBackend(), reader);
      await tester.tap(find.text('Read it for me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(reader.requests, isEmpty);
      expect(find.byType(CapturePreviewScreen), findsOneWidget);
    });

    testWidgets('a failed read explains and still offers typing', (
      tester,
    ) async {
      final reader = FakeReader(const ReadFailed(ReadProblem.offline));
      await scanWith(tester, FakeStorageBackend(), reader);
      await tester.tap(find.text('Read it for me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send and read'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          "Couldn't reach the reading server. Check your connection, or "
          'type the details.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Type the details'));
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditorScreen), findsOneWidget);
      expect(find.text('Read from the paper'), findsNothing);
    });

    testWidgets('a read can be cancelled while it runs', (tester) async {
      final reader = FakeReader()..pending = Completer<ReadOutcome>();
      await scanWith(tester, FakeStorageBackend(), reader);
      await tester.tap(find.text('Read it for me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send and read'));
      // The spinner never settles; wait out the dialog's closing.
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.text('Reading the paper. This can take up to a minute.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      await tester.pump();
      reader.pending!.complete(PaperRead(PaperReading.fromJson(lescoCard)!));
      await tester.pumpAndSettle();

      // The late answer is dropped.
      expect(find.byType(ItemEditorScreen), findsNothing);
      expect(find.text('Read it for me'), findsOneWidget);
    });

    testWidgets('Settings turns reading on only after the same question', (
      tester,
    ) async {
      await pumpApp(
        tester,
        FakeStorageBackend(),
        capture: FakeCapture(),
        reader: FakeReader(),
      );
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Read papers with Claude',
      );
      await tester.scrollUntilVisible(toggle, 200);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.textContaining('within 30 days'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send and read'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

      // Turning it off asks nothing.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    });

    testWidgets('leaving a read paper asks before throwing it away', (
      tester,
    ) async {
      await scanWith(tester, FakeStorageBackend(), FakeReader());
      await tester.tap(find.text('Read it for me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send and read'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ItemEditorScreen), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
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
