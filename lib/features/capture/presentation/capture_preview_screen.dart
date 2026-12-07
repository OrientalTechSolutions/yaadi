import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../../l10n/app_localizations.dart';
import '../../items/presentation/item_editor_screen.dart';
import '../../settings/application/settings_controller.dart';
import '../application/capture_providers.dart';
import '../data/paper_reader.dart';
import '../domain/captured_paper.dart';
import '../domain/paper_reading.dart';

/// Shows a captured paper before anything is done with it.
///
/// The paper lives only in memory here: leaving this screen, or the editor
/// without saving, drops it. Saving keeps it with the new item, inside the
/// vault. Read it for me sends it to the reading server, after the user
/// agrees to that once, and opens the editor filled in from the answer.
class CapturePreviewScreen extends ConsumerStatefulWidget {
  const CapturePreviewScreen({required this.paper, super.key});

  final CapturedPaper paper;

  @override
  ConsumerState<CapturePreviewScreen> createState() =>
      _CapturePreviewScreenState();
}

class _CapturePreviewScreenState extends ConsumerState<CapturePreviewScreen> {
  var _reading = false;

  /// Bumped by every read and by Cancel, so a late answer is dropped.
  var _attempt = 0;

  ReadProblem? _problem;

  void _openEditor({PaperReading? reading}) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ItemEditorScreen(paper: widget.paper, reading: reading),
      ),
    );
  }

  Future<void> _read() async {
    if (!ref.read(appSettingsProvider).readingAgreed) {
      final agreed = await _askToSend();
      if (agreed != true || !mounted) return;
      await ref.read(settingsProvider.notifier).setReadingAgreed(true);
      if (!mounted) return;
    }

    final attempt = ++_attempt;
    setState(() {
      _reading = true;
      _problem = null;
    });
    final language = AppLocalizations.of(context).localeName;
    final outcome = await ref
        .read(paperReaderProvider)
        .read(widget.paper, today: ref.read(todayProvider), language: language);
    if (!mounted || attempt != _attempt) return;
    switch (outcome) {
      case PaperRead(:final reading):
        _openEditor(reading: reading);
      case ReadFailed(:final problem):
        setState(() {
          _reading = false;
          _problem = problem;
        });
    }
  }

  void _cancelRead() => setState(() {
    _attempt++;
    _reading = false;
  });

  Future<bool?> _askToSend() {
    final l10n = AppLocalizations.of(context);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.readConsentTitle),
        content: SingleChildScrollView(child: Text(l10n.readConsentBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.readConsentAgree),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final paper = widget.paper;
    final canRead = ref.watch(readingAvailableProvider);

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

    final problem = switch (_problem) {
      null => null,
      ReadProblem.offline => l10n.readProblemOffline,
      ReadProblem.unreadable => l10n.readProblemUnreadable,
      ReadProblem.busy => l10n.readProblemBusy,
      ReadProblem.tooLarge => l10n.captureProblemTooLarge,
      ReadProblem.unavailable => l10n.readProblemUnavailable,
    };

    const typeIcon = Icon(Icons.edit_outlined);
    final typeLabel = Text(l10n.captureTypeDetails);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.capturePreviewTitle)),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: preview),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (problem != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        problem,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_reading) ...[
                    Semantics(
                      liveRegion: true,
                      child: Row(
                        children: [
                          const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 3),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: Text(l10n.readingProgress)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _cancelRead,
                      child: Text(l10n.cancel),
                    ),
                  ] else if (canRead) ...[
                    FilledButton.icon(
                      onPressed: _read,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: Text(l10n.readPaper),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _openEditor,
                      icon: typeIcon,
                      label: typeLabel,
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: _openEditor,
                      icon: typeIcon,
                      label: typeLabel,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
