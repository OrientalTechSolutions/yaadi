import 'read_request.dart';

/// The item kinds Yaadi stores, by their stored names.
const itemKinds = ['bill', 'appointment', 'expiry', 'medicine', 'task'];

/// Yaadi's 11 categories, by their stored names.
const itemCategories = [
  'electricity',
  'gas',
  'water',
  'internet',
  'phone',
  'school',
  'rent',
  'health',
  'idDocument',
  'warranty',
  'other',
];

/// Currencies the app offers. All three have two minor digits.
const currencies = {'PKR', 'GBP', 'USD'};

/// Fields each kind of item can take from a paper. Everything else is
/// dropped, so a prescription never turns into dose times: Yaadi never
/// suggests a medicine time, it only keeps the ones the user types.
const fieldsByKind = {
  'bill': {'title', 'amountMinor', 'currency', 'dueOn', 'reference'},
  'appointment': {'title', 'dueOn', 'dueMinute', 'reference'},
  'expiry': {'title', 'dueOn', 'reference'},
  'medicine': {'title'},
  'task': {'title', 'dueOn', 'dueMinute'},
};

const _maxTitle = 120;
const _maxReference = 40;
const _maxSource = 200;

Map<String, Object?> _field(String description) => {
  'type': 'object',
  'description': description,
  'properties': {
    'value': {
      'anyOf': [
        {'type': 'string'},
        {'type': 'null'},
      ],
    },
    'source': {
      'anyOf': [
        {'type': 'string'},
        {'type': 'null'},
      ],
      'description':
          'The exact words on the paper this value was read from, copied as '
          'written (any language), or null when the value is not on it.',
    },
    'confident': {
      'type': 'boolean',
      'description':
          'False when the text is blurred, cut off, handwritten and unclear, '
          'or when there were several candidates.',
    },
  },
  'required': ['value', 'source', 'confident'],
  'additionalProperties': false,
};

/// The JSON schema Claude's answer must follow (`output_config.format`).
final Map<String, Object?> claudeSchema = {
  'type': 'object',
  'properties': {
    'readable': {
      'type': 'boolean',
      'description':
          'False when the file is not a household paper, or too unclear to '
          'read anything from.',
    },
    'kind': {
      'type': 'string',
      'enum': [...itemKinds, 'unknown'],
    },
    'category': {'type': 'string', 'enum': itemCategories},
    'title': _field('A short name the household would recognise.'),
    'amount': _field(
      'Amount payable by the due date, digits with an optional dot and two '
      'decimals, like 8450 or 8450.50. No commas, no currency sign.',
    ),
    'currency': _field('ISO 4217 code of the amount, like PKR, GBP or USD.'),
    'dueDate': _field(
      'YYYY-MM-DD: the due date of a bill, the date of an appointment or '
      'task, or the expiry date of a document.',
    ),
    'dueTime': _field('HH:MM, 24-hour: the time of an appointment.'),
    'reference': _field(
      'The single most useful reference: consumer, account, customer or '
      'document number.',
    ),
  },
  'required': [
    'readable',
    'kind',
    'category',
    'title',
    'amount',
    'currency',
    'dueDate',
    'dueTime',
    'reference',
  ],
  'additionalProperties': false,
};

/// Turns Claude's answer into the card the app shows.
///
/// Claude's JSON is checked again here rather than trusted: values that do
/// not fit Yaadi's rules become null (keeping their source and marked not
/// confident), and fields the kind does not use are dropped.
Map<String, Object?> normalizeReading(
  Map<String, Object?> answer, {
  required DateTime today,
}) {
  final readable = answer['readable'] == true;
  final kind = answer['kind'];
  final category = answer['category'];

  if (!readable || kind is! String || !itemKinds.contains(kind)) {
    return {'readable': readable, 'kind': null, 'category': null, 'fields': {}};
  }

  final wanted = fieldsByKind[kind]!;
  final fields = <String, Map<String, Object?>>{};

  void put(String name, Object? raw, Object? Function(String text) parse) {
    if (!wanted.contains(name)) return;
    final field = raw is Map<String, Object?> ? raw : const <String, Object?>{};
    final text = field['value'] is String
        ? (field['value']! as String).trim()
        : null;
    final source = _clip(field['source'], _maxSource);
    final value = text == null || text.isEmpty ? null : parse(text);
    fields[name] = {
      'value': value,
      'source': source,
      'confident': field['confident'] == true && value != null,
    };
  }

  put('title', answer['title'], (text) {
    final collapsed = text.replaceAll(RegExp(r'\s+'), ' ');
    return collapsed.length <= _maxTitle ? collapsed : null;
  });
  put('amountMinor', answer['amount'], _parseMinorUnits);
  put('currency', answer['currency'], (text) {
    final code = text.toUpperCase();
    return currencies.contains(code) ? code : null;
  });
  put('dueOn', answer['dueDate'], (text) {
    final date = parseIsoDate(text);
    if (date == null) return null;
    // Old papers are read too (a bill paid last year), but a date decades
    // out is a misread digit.
    final earliest = DateTime.utc(today.year - 2, today.month, today.day);
    final latest = DateTime.utc(today.year + 20, today.month, today.day);
    return date.isBefore(earliest) || date.isAfter(latest) ? null : text;
  });
  put('dueMinute', answer['dueTime'], (text) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(text);
    return match == null
        ? null
        : int.parse(match[1]!) * 60 + int.parse(match[2]!);
  });
  put('reference', answer['reference'], (text) {
    final collapsed = text.replaceAll(RegExp(r'\s+'), ' ');
    return collapsed.length <= _maxReference ? collapsed : null;
  });

  return {
    'readable': true,
    'kind': kind,
    'category': category is String && itemCategories.contains(category)
        ? category
        : 'other',
    'fields': fields,
  };
}

/// `8450` → 845000, `8450.5` → 845050. Anything else is null.
int? _parseMinorUnits(String text) {
  final match = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(text);
  if (match == null) return null;
  final whole = int.parse(match[1]!);
  final fraction = (match[2] ?? '').padRight(2, '0');
  return whole * 100 + int.parse(fraction);
}

String? _clip(Object? value, int max) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return trimmed.length <= max ? trimmed : '${trimmed.substring(0, max)}…';
}
