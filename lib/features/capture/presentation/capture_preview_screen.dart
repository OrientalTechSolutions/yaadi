import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../items/presentation/item_editor_screen.dart';
import '../domain/captured_paper.dart';

/// Shows a captured paper before anything is done with it.
///
/// The paper lives only in memory here: leaving this screen, or the editor
/// without saving, drops it. Saving keeps it with the new item, inside the
/// vault.
class CapturePreviewScreen extends StatelessWidget {
  const CapturePreviewScreen({required this.paper, super.key});

  final CapturedPaper paper;

  void _typeDetails(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ItemEditorScreen(paper: paper),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final preview = switch (paper.format) {
      PaperFormat.jpeg => InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.memory(
            paper.bytes,
            semanticLabel: l10n.capturePhotoLabel,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
        ),
      ),
      PaperFormat.pdf => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.picture_as_pdf_outlined,
              size: 72,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              l10n.capturePdfPages(paper.pageCount),
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.capturePreviewTitle)),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: preview),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () => _typeDetails(context),
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.captureTypeDetails),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
