import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../core/money/money.dart';
import '../../../core/money/money_format.dart';
import '../../../core/time/local_date.dart';
import '../../../core/time/time_format.dart';
import '../../../core/widgets/user_text.dart';
import '../../../l10n/app_localizations.dart';
import '../../items/domain/item_kind.dart';
import '../domain/paper_reading.dart';

/// The top of the editor after a paper is read: what was found, the words
/// on the paper each value came from, and which ones need a second look.
///
/// The values themselves are already in the fields below, where the user
/// changes them. The reference number is only named, never shown, since it
/// is masked everywhere else too.
class PaperReadingCard extends StatelessWidget {
  const PaperReadingCard({required this.reading, super.key});

  final PaperReading reading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final found = reading.found;

    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.readReviewTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(l10n.readReviewBody, style: theme.textTheme.bodyMedium),
            for (final MapEntry(key: field, value: read) in found.entries)
              _FoundRow(
                label: _label(l10n, field),
                value: field == ReadField.reference
                    ? null
                    : _format(l10n, field, read.value),
                source: field == ReadField.reference ? null : read.source,
                status: read.value == null
                    ? l10n.readReviewMissing
                    : read.needsCheck
                    ? l10n.readReviewCheck
                    : null,
              ),
            if (reading.kind == ItemKind.medicine) ...[
              const SizedBox(height: 12),
              Text(
                l10n.readMedicineNote,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _label(AppLocalizations l10n, ReadField field) => switch (field) {
    ReadField.title => l10n.fieldTitle,
    ReadField.amount => l10n.fieldAmount,
    ReadField.dueOn => switch (reading.kind) {
      ItemKind.bill => l10n.fieldDueDate,
      ItemKind.expiry => l10n.fieldExpiresOn,
      _ => l10n.fieldDate,
    },
    ReadField.dueTime => l10n.fieldTime,
    ReadField.reference => l10n.fieldReference,
  };

  String? _format(AppLocalizations l10n, ReadField field, Object? value) {
    if (value == null) return null;
    final locale = l10n.localeName;
    return switch (field) {
      ReadField.title => value as String,
      ReadField.amount => formatMoney(
        Money(value as int, reading.currency?.value ?? 'PKR'),
        locale,
      ),
      ReadField.dueOn => DateFormat.yMMMd(
        locale,
      ).format((value as LocalDate).toDateTime()),
      ReadField.dueTime => formatMinute(value as int, locale),
      ReadField.reference => null,
    };
  }
}

class _FoundRow extends StatelessWidget {
  const _FoundRow({
    required this.label,
    required this.value,
    required this.source,
    required this.status,
  });

  final String label;
  final String? value;
  final String? source;

  /// Why to look twice, or null when the reader was sure.
  final String? status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final value = this.value;
    final source = this.source;
    final status = this.status;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelLarge),
            if (value != null)
              UserText(value, style: theme.textTheme.bodyLarge),
            if (source != null)
              Text(l10n.readReviewSource(source), style: muted),
            if (status != null)
              Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 18,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      status,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
