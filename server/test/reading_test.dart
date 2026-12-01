import 'package:test/test.dart';
import 'package:yaadi_reader/yaadi_reader.dart';

import 'support.dart';

void main() {
  final today = DateTime.utc(2026, 12, 1);

  Map<String, Object?> fieldsOf(Map<String, Object?> answer) =>
      normalizeReading(answer, today: today)['fields']! as Map<String, Object?>;

  Object? valueOf(Map<String, Object?> answer, String name) =>
      (fieldsOf(answer)[name] as Map?)?['value'];

  test('a bill keeps its amount in minor units, date and reference', () {
    final card = normalizeReading(lescoAnswer(), today: today);
    expect(card['readable'], isTrue);
    expect(card['kind'], 'bill');
    expect(card['category'], 'electricity');

    final fields = card['fields']! as Map<String, Object?>;
    expect(
      fields.keys,
      unorderedEquals([
        'title',
        'amountMinor',
        'currency',
        'dueOn',
        'reference',
      ]),
    );
    expect(fields['amountMinor'], {
      'value': 845000,
      'source': 'Payable within due date 8,450',
      'confident': true,
    });
    expect((fields['reference'] as Map)['value'], '04 11135 1234567 U');
  });

  test('amounts: decimals, and anything with commas or signs is dropped', () {
    Map<String, Object?> withAmount(String text) => {
      ...lescoAnswer(),
      'amount': field(text),
    };

    expect(valueOf(withAmount('8450.5'), 'amountMinor'), 845050);
    expect(valueOf(withAmount('8450.50'), 'amountMinor'), 845050);
    expect(valueOf(withAmount('0.99'), 'amountMinor'), 99);
    for (final bad in ['8,450', 'Rs 8450', '-12', '8450.505', '1e3', '']) {
      expect(valueOf(withAmount(bad), 'amountMinor'), isNull, reason: bad);
    }
  });

  test('a dropped value keeps its source and is never confident', () {
    final fields = fieldsOf({
      ...lescoAnswer(),
      'amount': field('8,450', source: 'Rs. 8,450/-'),
    });
    expect(fields['amountMinor'], {
      'value': null,
      'source': 'Rs. 8,450/-',
      'confident': false,
    });
  });

  test('only PKR, GBP and USD are kept', () {
    Map<String, Object?> withCurrency(String code) => {
      ...lescoAnswer(),
      'currency': field(code),
    };
    expect(valueOf(withCurrency('pkr'), 'currency'), 'PKR');
    expect(valueOf(withCurrency('GBP'), 'currency'), 'GBP');
    expect(valueOf(withCurrency('EUR'), 'currency'), isNull);
  });

  test('dates must exist and be within 2 years back and 20 ahead', () {
    Map<String, Object?> withDate(String text) => {
      ...lescoAnswer(),
      'dueDate': field(text),
    };
    expect(valueOf(withDate('2028-02-29'), 'dueOn'), '2028-02-29');
    expect(valueOf(withDate('2045-06-30'), 'dueOn'), '2045-06-30');
    expect(valueOf(withDate('2025-01-15'), 'dueOn'), '2025-01-15');
    for (final bad in [
      '2027-02-29',
      '2026-13-01',
      '10-12-2026',
      '2024-11-30',
      '2047-01-01',
    ]) {
      expect(valueOf(withDate(bad), 'dueOn'), isNull, reason: bad);
    }
  });

  test('appointments keep their time as minutes after midnight', () {
    final answer = {
      ...lescoAnswer(),
      'kind': 'appointment',
      'category': 'health',
      'title': field('Dentist appointment'),
      'dueTime': field('16:30', source: '4:30 PM'),
    };
    final fields = fieldsOf(answer);
    expect((fields['dueMinute'] as Map)['value'], 990);
    expect(fields.containsKey('amountMinor'), isFalse);
    expect(fields.containsKey('currency'), isFalse);

    for (final bad in ['24:00', '4:30', '16.30', '16:60']) {
      expect(
        valueOf({...answer, 'dueTime': field(bad)}, 'dueMinute'),
        isNull,
        reason: bad,
      );
    }
  });

  test('medicine keeps only its name: never doses, times or dates', () {
    final fields = fieldsOf({
      ...lescoAnswer(),
      'kind': 'medicine',
      'category': 'health',
      'title': field('Amlodipine 5mg'),
      'dueDate': field('2026-12-02'),
      'dueTime': field('08:00'),
    });
    expect(fields.keys, ['title']);
  });

  test('titles and references are trimmed and length-checked', () {
    final fields = fieldsOf({
      ...lescoAnswer(),
      'title': field('  LESCO \n electricity   bill '),
      'reference': field('1' * 41),
    });
    expect((fields['title'] as Map)['value'], 'LESCO electricity bill');
    expect((fields['reference'] as Map)['value'], isNull);

    expect(
      valueOf({...lescoAnswer(), 'title': field('x' * 121)}, 'title'),
      isNull,
    );
  });

  test('long sources are clipped', () {
    final fields = fieldsOf({
      ...lescoAnswer(),
      'title': field('LESCO', source: 'a' * 300),
    });
    final source = (fields['title'] as Map)['source'] as String;
    expect(source.length, 201);
    expect(source, endsWith('…'));
  });

  test('unreadable or unknown papers give an empty card', () {
    for (final answer in [
      {...lescoAnswer(), 'readable': false},
      {...lescoAnswer(), 'kind': 'unknown'},
      {...lescoAnswer(), 'kind': 'lottery'},
      <String, Object?>{},
    ]) {
      final card = normalizeReading(answer, today: today);
      expect(card['kind'], isNull);
      expect(card['fields'], isEmpty);
    }
  });

  test('an unknown category becomes other', () {
    final card = normalizeReading({
      ...lescoAnswer(),
      'category': 'groceries',
    }, today: today);
    expect(card['category'], 'other');
  });

  test('malformed fields are treated as missing', () {
    final fields = fieldsOf({
      ...lescoAnswer(),
      'amount': 'not a field',
      'currency': field(42),
    });
    expect((fields['amountMinor'] as Map)['value'], isNull);
    expect((fields['currency'] as Map)['value'], isNull);
  });

  test('the schema requires every property and allows no others', () {
    final properties = claudeSchema['properties']! as Map<String, Object?>;
    expect(claudeSchema['required'], unorderedEquals(properties.keys));
    expect(claudeSchema['additionalProperties'], isFalse);
    for (final entry in properties.entries) {
      final property = entry.value! as Map<String, Object?>;
      if (property['type'] == 'object') {
        expect(property['additionalProperties'], isFalse, reason: entry.key);
        expect(property['required'], ['value', 'source', 'confident']);
      }
    }
  });
}
