import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../items/presentation/item_routes.dart';
import '../application/capture_providers.dart';
import '../domain/captured_paper.dart';
import 'capture_preview_screen.dart';

/// What the Add button does: straight to the editor where nothing can be
/// captured, otherwise a choice of scanning, a PDF or typing.
Future<void> openAdd(BuildContext context, WidgetRef ref) async {
  if (!ref.read(captureAvailableProvider)) return openItemEditor(context);

  final l10n = AppLocalizations.of(context);
  final choice = await showModalBottomSheet<_AddChoice>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.document_scanner_outlined),
            title: Text(l10n.captureScan),
            subtitle: Text(l10n.captureScanHint),
            onTap: () => Navigator.pop(context, _AddChoice.scan),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text(l10n.capturePdf),
            subtitle: Text(l10n.capturePdfHint),
            onTap: () => Navigator.pop(context, _AddChoice.pdf),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(l10n.captureTypeIn),
            onTap: () => Navigator.pop(context, _AddChoice.type),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  final gateway = ref.read(captureGatewayProvider);
  final outcome = switch (choice) {
    _AddChoice.type => null,
    _AddChoice.scan => await gateway.scan(),
    _AddChoice.pdf => await gateway.pickPdf(),
  };
  if (!context.mounted) return;
  if (outcome == null) return openItemEditor(context);
  return showCaptureOutcome(context, outcome);
}

enum _AddChoice { scan, pdf, type }

/// Opens a captured paper, says why there is none, or does nothing when the
/// user backed out.
Future<void> showCaptureOutcome(
  BuildContext context,
  CaptureOutcome outcome,
) async {
  if (!context.mounted) return;
  switch (outcome) {
    case Captured(:final paper):
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => CapturePreviewScreen(paper: paper),
        ),
      );
    case CaptureCancelled():
      return;
    case CaptureFailed(:final problem):
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(switch (problem) {
              CaptureProblem.unavailable => l10n.captureProblemUnavailable,
              CaptureProblem.tooLarge => l10n.captureProblemTooLarge,
              CaptureProblem.unsupported => l10n.captureProblemUnsupported,
              CaptureProblem.severalFiles => l10n.captureProblemSeveral,
            }),
          ),
        );
  }
}
