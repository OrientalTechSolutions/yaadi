import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../../capture/domain/captured_paper.dart';

/// A photo or PDF kept with an item, inside the encrypted vault.
@immutable
final class ItemPaper {
  const ItemPaper({
    required this.id,
    required this.itemId,
    required this.format,
    required this.bytes,
    required this.addedAt,
    this.pageCount = 1,
  });

  /// Keeps [paper] with the item [itemId].
  factory ItemPaper.from(
    CapturedPaper paper, {
    required String id,
    required String itemId,
    required DateTime addedAt,
  }) => ItemPaper(
    id: id,
    itemId: itemId,
    format: paper.format,
    bytes: paper.bytes,
    pageCount: paper.pageCount,
    addedAt: addedAt.toUtc(),
  );

  final String id;
  final String itemId;
  final PaperFormat format;
  final Uint8List bytes;
  final int pageCount;
  final DateTime addedAt;

  /// Whether the vault would refuse this paper.
  bool get isValid =>
      bytes.isNotEmpty && bytes.length <= maxPaperBytes && pageCount >= 1;

  /// Leaves out the bytes, which are the paper itself.
  @override
  String toString() =>
      'ItemPaper($id, ${format.name}, $pageCount page(s), '
      '${bytes.length} bytes)';
}

/// Oldest first.
int compareItemPapers(ItemPaper a, ItemPaper b) {
  final byTime = a.addedAt.compareTo(b.addedAt);
  return byTime != 0 ? byTime : a.id.compareTo(b.id);
}
