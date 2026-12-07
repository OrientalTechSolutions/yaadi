import 'package:drift/drift.dart';

import '../../capture/domain/captured_paper.dart';
import 'item_tables.dart';

/// Photos and PDFs kept with an item (schema v2), inside the encrypted
/// vault like everything else. Deleting the item deletes them.
@DataClassName('PaperRow')
@TableIndex(name: 'papers_item', columns: {#itemId})
class Papers extends Table {
  TextColumn get id => text()();
  TextColumn get itemId =>
      text().references(Items, #id, onDelete: KeyAction.cascade)();
  TextColumn get format => textEnum<PaperFormat>()();
  IntColumn get pageCount => integer()();
  BlobColumn get bytes => blob()();
  IntColumn get addedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (page_count >= 1)',
    // maxPaperBytes, written out: drift_dev reads these as plain literals.
    'CHECK (length(bytes) BETWEEN 1 AND 8388608)',
  ];
}
