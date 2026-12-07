import 'package:meta/meta.dart';

import '../../../core/money/money.dart';
import '../../../core/money/money_format.dart';
import '../../../core/time/local_date.dart';
import '../../items/domain/item_category.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_kind.dart';

/// One value the reading server found, with the words on the paper it came
/// from.
@immutable
final class ReadValue<T extends Object> {
  const ReadValue({this.value, this.source, this.confident = false});

  /// Null when the paper had something here that did not fit Yaadi's rules.
  final T? value;

  /// The words on the paper, copied as printed, or null.
  final String? source;

  /// False when the text was unclear or there were several candidates.
  final bool confident;

  /// Whether the user should look at this one twice.
  bool get needsCheck => value == null || !confident;

  @override
  bool operator ==(Object other) =>
      other is ReadValue<T> &&
      other.value == value &&
      other.source == source &&
      other.confident == confident;

  @override
  int get hashCode => Object.hash(value, source, confident);
}

/// The fields a reading can fill, in the order the review card lists them.
enum ReadField { title, amount, dueOn, dueTime, reference }

/// What the reading server made of a paper: a card for the user to check.
///
/// Built only from the server's answer (`server/README.md`, `POST /read`);
/// nothing here is saved until the user saves the item.
@immutable
final class PaperReading {
  const PaperReading({
    required this.kind,
    required this.category,
    this.title,
    this.amountMinor,
    this.currency,
    this.dueOn,
    this.dueMinute,
    this.reference,
  });

  /// Parses the server's card, or returns null when it found nothing to
  /// read. Throws [FormatException] when the answer is not a card at all.
  static PaperReading? fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('The answer is not a card.');
    }
    if (json['readable'] != true) return null;
    final kind = _byName(ItemKind.values, json['kind']);
    if (kind == null) return null;
    final fields = json['fields'];
    final map = fields is Map<String, Object?>
        ? fields
        : const <String, Object?>{};

    ReadValue<T>? field<T extends Object>(String name, T? Function(Object?) f) {
      final raw = map[name];
      if (raw is! Map<String, Object?>) return null;
      final source = raw['source'];
      final value = f(raw['value']);
      return ReadValue<T>(
        value: value,
        source: source is String && source.trim().isNotEmpty
            ? source.trim()
            : null,
        confident: raw['confident'] == true && value != null,
      );
    }

    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    int? whole(Object? value) => value is int ? value : null;

    return PaperReading(
      kind: kind,
      category:
          _byName(ItemCategory.values, json['category']) ?? ItemCategory.other,
      title: field('title', text),
      amountMinor: field('amountMinor', (value) {
        final minor = whole(value);
        return minor != null && minor >= 0 ? minor : null;
      }),
      currency: field('currency', (value) {
        final code = text(value);
        return code != null && _currencies.contains(code) ? code : null;
      }),
      dueOn: field(
        'dueOn',
        (value) => value is String ? LocalDate.tryParse(value) : null,
      ),
      dueMinute: field('dueMinute', (value) {
        final minute = whole(value);
        return minute != null && minute >= 0 && minute < 1440 ? minute : null;
      }),
      reference: field('reference', text),
    );
  }

  final ItemKind kind;
  final ItemCategory category;
  final ReadValue<String>? title;
  final ReadValue<int>? amountMinor;
  final ReadValue<String>? currency;
  final ReadValue<LocalDate>? dueOn;
  final ReadValue<int>? dueMinute;
  final ReadValue<String>? reference;

  /// The fields the paper had something for, in card order, each with
  /// whether it needs a second look.
  Map<ReadField, ReadValue<Object>> get found {
    final amount = amountMinor;
    return {
      ReadField.title: ?title,
      if (amount != null)
        ReadField.amount: ReadValue<Object>(
          value: amount.value,
          source: amount.source,
          // An amount without a sure currency is not sure either.
          confident: amount.confident && (currency?.confident ?? true),
        ),
      ReadField.dueOn: ?dueOn,
      ReadField.dueTime: ?dueMinute,
      ReadField.reference: ?reference,
    }..removeWhere((_, read) => read.value == null && read.source == null);
  }

  /// A new item's editor filled in from this reading. Values the server
  /// could not fit to Yaadi's rules stay empty for the user to type.
  ItemDraft toDraft({required String householdCurrency}) {
    final currency = this.currency?.value ?? householdCurrency;
    final minor = amountMinor?.value;
    final blank = ItemDraft.blank(currency: currency, kind: kind);
    final takesTime = takesTimeOfDay(kind);
    final date = dueOn?.value;
    return blank.copyWith(
      title: title?.value ?? '',
      category: category,
      amountText: kind == ItemKind.bill && minor != null
          ? formatMoneyInput(Money(minor, currency))
          : '',
      dueOn: date,
      dueMinute: takesTime && date != null ? dueMinute?.value : null,
      reference: kind == ItemKind.medicine ? '' : reference?.value ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PaperReading &&
      other.kind == kind &&
      other.category == category &&
      other.title == title &&
      other.amountMinor == amountMinor &&
      other.currency == currency &&
      other.dueOn == dueOn &&
      other.dueMinute == dueMinute &&
      other.reference == reference;

  @override
  int get hashCode => Object.hash(
    kind,
    category,
    title,
    amountMinor,
    currency,
    dueOn,
    dueMinute,
    reference,
  );

  /// Leaves out the values, which are the paper's contents.
  @override
  String toString() =>
      'PaperReading(${kind.name}, ${category.name}, '
      '${found.length} field(s))';
}

/// The currencies the app offers, which the server also checks.
final _currencies = {for (final info in CurrencyInfo.supported) info.code};

T? _byName<T extends Enum>(List<T> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}
