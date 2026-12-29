// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/logging.dart';
import '../../settings/widgets/settings_row.dart';
import '../data/library_backup.dart';
import '../state/library_backup_model.dart';

/// The exported file's name, down to the second: two exports never get the
/// same one.
@visibleForTesting
String backupFileName(DateTime t) {
  String two(int n) => '$n'.padLeft(2, '0');
  return 'burbeat-${t.year}-${two(t.month)}-${two(t.day)}_'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}.json';
}

/// '"Rock"', '"Rock" and "Study"', '"A", "B", "C" and 2 more'.
String _names(List<String> names) => tr.listOf([for (final n in names) '"$n"']);

/// Saving the library to a file and bringing it back from one, for
/// Settings; with a restore going on (or unfinished), how it goes.
class LibraryBackupSection extends StatelessWidget {
  const LibraryBackupSection({super.key});

  @override
  Widget build(BuildContext context) {
    final backup = context.watch<LibraryBackupModel>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (backup.left > 0 || backup.failed.isNotEmpty) _StatusRow(backup),
        SettingsRow(
          leading: const SettingsRowIcon(LucideIcons.fileOutput),
          title: tr.exportVerb,
          subtitle: tr.exportAbout,
          onTap: () => _export(context),
        ),
        SettingsRow(
          leading: const SettingsRowIcon(LucideIcons.fileInput),
          title: tr.importVerb,
          subtitle: tr.importAbout,
          onTap: () => _import(context),
        ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow(this.backup);

  final LibraryBackupModel backup;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final (title, subtitle) = _describe(backup);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsRow(
          leading: SettingsRowIcon(
            backup.isRunning ? LucideIcons.download : LucideIcons.triangleAlert,
          ),
          title: title,
          subtitle: subtitle,
          trailing: backup.isRunning ? tr.stop : tr.details,
          onTap: () => _showStatus(context),
        ),
        if (backup.isRunning)
          LinearProgressIndicator(
            value: backup.total == 0 ? null : backup.done / backup.total,
            minHeight: 2,
            backgroundColor: colors.textPrimary.withValues(alpha: 0.1),
          ),
      ],
    );
  }
}

(String, String) _describe(LibraryBackupModel backup) {
  if (backup.isRunning) {
    return (tr.restoringSongs, tr.doneOf(backup.done, backup.total));
  }
  if (backup.left > 0) {
    return (
      tr.restorePaused,
      backup.blocked
          ? tr.leftYoutubeBlocked(backup.left)
          : tr.leftServerAway(backup.left),
    );
  }
  return (tr.restoreFinished, tr.couldntBeRestored(backup.failed.length));
}

/// The restore's state, what failed, and stopping it or trying again.
Future<void> _showStatus(BuildContext context) async {
  final backup = context.read<LibraryBackupModel>();
  final running = backup.isRunning;
  final failed = backup.failed;
  final canRetry =
      !running && (backup.left > 0 || failed.any((s) => !s.isLocalImport));
  final (title, subtitle) = _describe(backup);
  final colors = Theme.of(context).extension<CustomColors>()!;
  final retry = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(running ? tr.stopRestoringQuestion : title),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(running ? tr.stopRestoringAbout : '$subtitle.'),
          if (!running)
            for (final s in failed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text.rich(
                  TextSpan(
                    text: s.title,
                    children: [
                      TextSpan(
                        text: s.isLocalImport
                            ? '\n${s.author} · ${tr.fromAFile}'
                            : '\n${s.author}',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: AppTextSize.meta,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
      actions: [
        if (running)
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr.keepGoing),
          ),
        if (canRetry)
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr.dismiss),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, canRetry),
          child: Text(
            running
                ? tr.stop
                : canRetry
                ? tr.tryAgain
                : tr.ok,
          ),
        ),
      ],
    ),
  );
  if (retry == null) return;
  await (retry ? backup.retry() : backup.discard());
}

Future<void> _export(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  final backup = context.read<LibraryBackupModel>();
  if (backup.left > 0) {
    // It would leave out the songs still to come.
    say(tr.waitForRestore);
    return;
  }
  try {
    final snapshot = await backup.snapshot();
    if (snapshot.songs.isEmpty && snapshot.playlists.isEmpty) {
      say(tr.libraryIsEmpty);
      return;
    }
    final now = DateTime.now();
    final saved = await FilePicker.saveFile(
      fileName: backupFileName(now),
      bytes: snapshot.encode(now),
      mimeType: 'application/json',
    );
    if (saved == null) return;
    say(tr.savedBackup(snapshot.songs.length, snapshot.playlists.length));
  } catch (e) {
    logW('[Backup] export failed: $e');
    say(tr.couldntSaveFile);
  }
}

Future<void> _import(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  final model = context.read<LibraryBackupModel>();
  try {
    // Any file: Android greys out a .json whose type it doesn't know.
    final path = (await FilePicker.pickFile())?.path;
    if (path == null) return;
    final backup = LibraryBackup.decode(await File(path).readAsBytes());
    final plan = await model.plan(backup);
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => ImportBackupDialog(plan),
    );
    if (confirmed != true) return;
    await model.restore(backup);
    if (plan.toDownload == 0) say(tr.libraryRestored);
  } on BackupFormatException catch (e) {
    say(e.message);
  } catch (e) {
    logW('[Backup] import failed: $e');
    say(tr.couldntImport);
  }
}

/// What importing a backup will do; pops true to go on.
class ImportBackupDialog extends StatelessWidget {
  const ImportBackupDialog(this.plan, {super.key});

  final BackupPlan plan;

  @override
  Widget build(BuildContext context) {
    final lines = [
      tr.backupHas(plan.songs, plan.playlists),
      if (plan.alreadyHere > 0) tr.alreadyHere(plan.alreadyHere),
      if (plan.toDownload > 0) tr.toDownload(plan.toDownload),
      if (plan.fromFiles > 0) tr.fromFiles(plan.fromFiles),
      if (plan.merging.length == 1) tr.mergingOne(_names(plan.merging)),
      if (plan.merging.length > 1) tr.mergingMany(_names(plan.merging)),
      if (plan.restoredInto case final name?) tr.restoredInto(name),
    ];
    return AlertDialog(
      scrollable: true,
      title: Text(tr.importLibraryQuestion),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(line),
            ),
          Text(tr.nothingDeleted),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr.importVerb),
        ),
      ],
    );
  }
}
