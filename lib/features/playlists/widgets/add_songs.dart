// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/song.dart';
import '../../../core/platform/form_factor.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/text_search.dart';
import '../../library/state/library_model.dart';
import '../../library/widgets/song_tile.dart';
import '../state/playlists_model.dart';

/// "Add songs" to the open playlist: on the phone a page, on desktop a
/// dialog, both with [AddSongsList].
///
/// [context] must outlive it (the screen's, not a list row's).
Future<void> showAddSongs(BuildContext context, int playlistId, String name) {
  if (FormFactor.isMobile) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) {
          final colors = Theme.of(context).extension<CustomColors>()!;
          return Scaffold(
            backgroundColor: colors.background,
            appBar: AppBar(
              backgroundColor: colors.background,
              title: Text(tr.addTo(name), overflow: TextOverflow.ellipsis),
            ),
            body: AddSongsList(playlistId: playlistId),
          );
        },
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr.addTo(name), overflow: TextOverflow.ellipsis),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      content: SizedBox(
        width: 520,
        height: 520,
        child: AddSongsList(playlistId: playlistId),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr.done),
        ),
      ],
    ),
  );
}

/// Picking library songs to add to a playlist: a filter field and the
/// songs, each with + (or ✓ once it's in the playlist).
class AddSongsList extends StatefulWidget {
  const AddSongsList({super.key, required this.playlistId});

  final int playlistId;

  @override
  State<AddSongsList> createState() => _AddSongsListState();
}

class _AddSongsListState extends State<AddSongsList> {
  String _query = '';

  /// Songs being added right now (so a quick second tap doesn't add twice).
  final _adding = <int>{};

  Future<void> _add(Song song) async {
    final id = song.id;
    if (id == null || !_adding.add(id)) return;
    setState(() {});
    try {
      await context.read<PlaylistsModel>().addSong(widget.playlistId, id);
    } finally {
      if (mounted) setState(() => _adding.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final library = context.watch<LibraryModel>();
    final inPlaylist = context
        .watch<PlaylistsModel>()
        .openSongs
        .map((s) => s.id)
        .toSet();
    final matches = textMatcher(_query);
    final songs = library.songs
        .where((s) => matches('${s.title} ${s.author}'))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SizedBox(
            height: 44,
            child: TextField(
              onChanged: (t) => setState(() => _query = t),
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: AppTextSize.rowTitle,
              ),
              cursorColor: colors.secondary,
              decoration: InputDecoration(
                hintText: tr.filterByTitleOrArtist,
                hintStyle: TextStyle(color: colors.textSecondary),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: AppIconSize.action,
                  color: colors.textSecondary,
                ),
                filled: true,
                fillColor: const Color(0xFF1E1A22),
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(8, 0, 0, 16),
            itemCount: songs.length,
            itemBuilder: (context, i) {
              final song = songs[i];
              final added = inPlaylist.contains(song.id);
              final busy = _adding.contains(song.id);
              return SongTile(
                song: song,
                artSize: 48,
                onTap: added || busy ? () {} : () => _add(song),
                trailing: busy
                    ? const SizedBox.square(
                        dimension: 48,
                        child: Center(
                          child: SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : IconButton(
                        tooltip: added ? tr.inThisPlaylist : tr.add,
                        onPressed: added ? null : () => _add(song),
                        icon: Icon(
                          added ? LucideIcons.check : LucideIcons.plus,
                          size: AppIconSize.action,
                          color: added
                              ? colors.secondary
                              : colors.textSecondary,
                        ),
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}
