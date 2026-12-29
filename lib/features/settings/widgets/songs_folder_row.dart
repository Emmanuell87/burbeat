// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/ui/menu_tile.dart';
import '../../backup/state/library_backup_model.dart';
import '../../downloads/state/downloads_upgrade.dart';
import '../../downloads/state/song_downloads.dart';
import '../../downloads/state/songs_folder.dart';
import 'settings_row.dart';

/// Where songs are saved, and moving them somewhere else (Windows; nothing
/// elsewhere). Anywhere but the usual folder, the button offers that one too.
class SongsFolderRow extends StatelessWidget {
  const SongsFolderRow({super.key, this.onMoved, this.pick = _pick});

  /// Told once the songs are in another folder.
  final VoidCallback? onMoved;

  /// Asks for a folder, starting at [from].
  final Future<String?> Function(String from) pick;

  static Future<String?> _pick(String from) async {
    final folder = await FilePicker.pickDirectory(
      dialogTitle: tr.whereToKeepSongs,
      initialDirectory: from,
    );
    return folder?.toFilePath();
  }

  /// Moves them to [usual], or to a folder it asks for.
  Future<void> _change(
    BuildContext context,
    SongsFolder folder, {
    String? usual,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

    // Read again after the dialogs: a download may start meanwhile.
    final songs = context.read<SongDownloads?>();
    final upgrade = context.read<DownloadsUpgrade?>();
    final restore = context.read<LibraryBackupModel?>();
    bool busy() {
      final now =
          (songs?.isBusy ?? false) ||
          (upgrade?.isRunning ?? false) ||
          (restore?.isRunning ?? false);
      if (now) say(tr.waitForDownloads);
      return now;
    }

    if (busy()) return;
    final picked = usual ?? await pick(p.dirname(folder.path));
    if (picked == null || !context.mounted) return;
    final to = SongsFolder.folderIn(picked);
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr.moveSongsQuestion),
        content: Text(tr.moveSongsAbout(to)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr.move),
          ),
        ],
      ),
    );
    if (sure != true || busy()) return;
    final problem = await folder.moveTo(picked);
    say(problem ?? tr.songsMoved);
    if (problem == null) onMoved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final folder = context.watch<SongsFolder?>();
    if (folder == null) return const SizedBox.shrink();
    final progress = folder.progress;
    return SettingsRow(
      title: tr.songsFolder,
      subtitle: folder.path,
      trailing: progress == null ? null : '${(progress * 100).floor()}%',
      trailingWidget: Builder(
        builder: (button) => OutlinedButton(
          onPressed: progress == null ? () => _where(button, folder) : null,
          child: Text(progress == null ? tr.change : tr.moving),
        ),
      ),
    );
  }

  /// The usual folder or another; there already, straight to another.
  Future<void> _where(BuildContext button, SongsFolder folder) async {
    if (folder.isUsual) return _change(button, folder);
    final box = button.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(button).context.findRenderObject()! as RenderBox;
    final usual = await showMenu<bool>(
      context: button,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset.zero, ancestor: overlay) & box.size,
        Offset.zero & overlay.size,
      ),
      items: [
        MenuTile(value: true, child: Text(tr.useMusicFolder)),
        MenuTile(value: false, child: Text(tr.chooseAnotherFolder)),
      ],
    );
    if (usual == null || !button.mounted) return;
    await _change(button, folder, usual: usual ? folder.usual : null);
  }
}
