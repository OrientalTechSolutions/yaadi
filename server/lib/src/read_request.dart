import 'dart:convert';
import 'dart:typed_data';

/// Largest file the server accepts, after base64 decoding. A phone photo
/// downscaled to 2576 px is well under 2 MB; e-bills are rarely over 1 MB.
const maxFileBytes = 8 * 1024 * 1024;

/// Kinds of file the server reads, by media type.
const imageMediaTypes = {'image/jpeg', 'image/png', 'image/webp'};
const pdfMediaType = 'application/pdf';

/// Language the app shows, which the title is written in.
enum ReadLanguage { en, ur }

/// A validated `POST /read` body.
///
/// ```json
/// {"mediaType": "image/jpeg", "data": "<base64>", "today": "2026-12-01",
///  "language": "en"}
/// ```
class ReadRequest {
  const ReadRequest({
    required this.mediaType,
    required this.data,
    required this.today,
    required this.language,
  });

  /// Parses and checks [body]. Throws [FormatException] with a message that
  /// is safe to send back; it never quotes the file.
  factory ReadRequest.parse(String body) {
    final Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      throw const FormatException('The request is not valid JSON.');
    }
    if (json is! Map<String, Object?>) {
      throw const FormatException('The request must be a JSON object.');
    }

    final mediaType = json['mediaType'];
    if (mediaType is! String ||
        !(imageMediaTypes.contains(mediaType) || mediaType == pdfMediaType)) {
      throw const FormatException(
        'mediaType must be image/jpeg, image/png, image/webp or '
        'application/pdf.',
      );
    }

    final data = json['data'];
    if (data is! String || data.isEmpty) {
      throw const FormatException('data must be the file in base64.');
    }
    final Uint8List bytes;
    try {
      bytes = base64.decode(data);
    } on FormatException {
      throw const FormatException('data is not valid base64.');
    }
    if (bytes.length > maxFileBytes) {
      throw const FormatException('The file is larger than 8 MB.');
    }
    if (!_matchesMediaType(bytes, mediaType)) {
      throw const FormatException('The file does not match its mediaType.');
    }

    final today = json['today'];
    if (today is! String || parseIsoDate(today) == null) {
      throw const FormatException('today must be a date like 2026-12-01.');
    }

    final language = switch (json['language'] ?? 'en') {
      'en' => ReadLanguage.en,
      'ur' => ReadLanguage.ur,
      _ => throw const FormatException('language must be en or ur.'),
    };

    return ReadRequest(
      mediaType: mediaType,
      data: data,
      today: today,
      language: language,
    );
  }

  final String mediaType;

  /// The file in base64, passed to Claude as it came.
  final String data;

  /// The phone's local date, so "due 15 Dec" gets the right year.
  final String today;
  final ReadLanguage language;

  bool get isPdf => mediaType == pdfMediaType;
}

/// Parses `YYYY-MM-DD`, rejecting dates that do not exist (2026-02-30).
DateTime? parseIsoDate(String text) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return date;
}

/// Checks the file's first bytes, so a mislabelled upload fails here rather
/// than as a confusing upstream error.
bool _matchesMediaType(Uint8List bytes, String mediaType) {
  bool startsWith(List<int> prefix, [int offset = 0]) {
    if (bytes.length < offset + prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[offset + i] != prefix[i]) return false;
    }
    return true;
  }

  return switch (mediaType) {
    'image/jpeg' => startsWith([0xFF, 0xD8, 0xFF]),
    'image/png' => startsWith([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
    'image/webp' =>
      startsWith(ascii.encode('RIFF')) && startsWith(ascii.encode('WEBP'), 8),
    pdfMediaType => startsWith(ascii.encode('%PDF-')),
    _ => false,
  };
}
