import 'package:flutter_test/flutter_test.dart';
import 'package:yaadi/core/time/local_date.dart';
import 'package:yaadi/features/capture/domain/paper_reading.dart';
import 'package:yaadi/features/items/domain/item_category.dart';
import 'package:yaadi/features/items/domain/item_kind.dart';
import 'package:yaadi/features/items/domain/recurrence.dart';

import '../../../support/fake_capture.dart';

void main() {
  group('fromJson', () {
    test("reads the server README's bill", () {
      final reading = PaperReading.fromJson(lescoCard)!;
      expect(reading.kind, ItemKind.bill);
      expect(reading.category, ItemCategory.electricity);
      expect(reading.title?.value, 'LESCO electricity bill');
      expect(reading.title?.source, 'LESCO');
      expect(reading.amountMinor?.value, 845000);
      expect(reading.currency?.value, 'PKR');
      expect(reading.dueOn?.value, LocalDate(2026, 11, 10));
      expect(reading.dueOn?.needsCheck, isTrue);
      expect(reading.reference?.value, '04 11135 1234567 U');
      expect(reading.dueMinute, isNull);
    });

    test('nothing readable is null', () {
      expect(
        PaperReading.fromJson({
          'readable': false,
          'kind': null,
          'category': null,
          'fields': <String, Object?>{},
        }),
        isNull,
      );
      expect(
        PaperReading.fromJson({'readable': true, 'kind': 'unknown'}),
        isNull,
      );
    });

    test('an answer that is not a card throws', () {
      expect(() => PaperReading.fromJson([1]), throwsFormatException);
    });

    test('values that break the rules are kept as sources only', () {
      final reading = PaperReading.fromJson({
        'readable': true,
        'kind': 'appointment',
        'category': 'nonsense',
        'fields': {
          'title': {'value': '  ', 'source': 'Dr. Aslam', 'confident': true},
          'dueOn': {
            'value': '2026-02-30',
            'source': '30 Feb',
            'confident': true,
          },
          'dueMinute': {'value': 1500, 'source': '25:00', 'confident': true},
          'currency': {'value': 'EUR', 'source': '€', 'confident': true},
        },
      })!;
      expect(reading.category, ItemCategory.other);
      expect(reading.title?.value, isNull);
      expect(reading.title?.source, 'Dr. Aslam');
      expect(reading.title?.confident, isFalse);
      expect(reading.dueOn?.value, isNull);
      expect(reading.dueMinute?.value, isNull);
      expect(reading.currency?.value, isNull);
    });
  });

  group('found', () {
    test('lists fields in card order and drops empty ones', () {
      final reading = PaperReading.fromJson({
        ...lescoCard,
        'fields': {
          ...lescoCard['fields']! as Map<String, Object?>,
          'title': {'value': null, 'source': null, 'confident': false},
        },
      })!;
      expect(reading.found.keys, [
        ReadField.amount,
        ReadField.dueOn,
        ReadField.reference,
      ]);
    });

    test('an amount in an unsure currency needs a check', () {
      final reading = PaperReading.fromJson({
        ...lescoCard,
        'fields': {
          ...lescoCard['fields']! as Map<String, Object?>,
          'currency': {'value': 'GBP', 'source': '£', 'confident': false},
        },
      })!;
      expect(reading.found[ReadField.amount]!.needsCheck, isTrue);
    });
  });

  group('toDraft', () {
    test('fills a bill', () {
      final draft = PaperReading.fromJson(lescoCard)!
          .toDraft(householdCurrency: 'GBP');
      expect(draft.kind, ItemKind.bill);
      expect(draft.title, 'LESCO electricity bill');
      expect(draft.category, ItemCategory.electricity);
      expect(draft.currency, 'PKR');
      expect(draft.amountText, '8450');
      expect(draft.dueOn, LocalDate(2026, 11, 10));
      expect(draft.reference, '04 11135 1234567 U');
    });

    test('a medicine keeps only its name and still asks for times', () {
      final draft = PaperReading.fromJson({
        'readable': true,
        'kind': 'medicine',
        'category': 'health',
        'fields': {
          'title': {
            'value': 'Augmentin',
            'source': 'Augmentin',
            'confident': true,
          },
        },
      })!.toDraft(householdCurrency: 'PKR');
      expect(draft.kind, ItemKind.medicine);
      expect(draft.title, 'Augmentin');
      expect(draft.repeat, RepeatRule.doses);
      expect(draft.doseMinutes, isEmpty);
      expect(draft.dueOn, isNull);
    });

    test('an appointment keeps its time; missing values stay empty', () {
      final draft = PaperReading.fromJson({
        'readable': true,
        'kind': 'appointment',
        'category': 'health',
        'fields': {
          'title': {
            'value': 'Dr. Aslam',
            'source': 'Dr. Aslam',
            'confident': true,
          },
          'dueOn': {
            'value': '2026-11-20',
            'source': '20/11/2026',
            'confident': true,
          },
          'dueMinute': {'value': 630, 'source': '10:30 AM', 'confident': true},
          'reference': {'value': null, 'source': null, 'confident': false},
        },
      })!.toDraft(householdCurrency: 'PKR');
      expect(draft.dueOn, LocalDate(2026, 11, 20));
      expect(draft.dueMinute, 630);
      expect(draft.reference, '');
      expect(draft.amountText, '');
    });
  });

  test('toString leaves out what the paper says', () {
    final text = PaperReading.fromJson(lescoCard).toString();
    expect(text, isNot(contains('LESCO')));
    expect(text, isNot(contains('1234567')));
  });
}
