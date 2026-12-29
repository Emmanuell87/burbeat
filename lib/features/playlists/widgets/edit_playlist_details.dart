// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/models/playlist.dart';
import '../../../core/platform/form_factor.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/icon_sizes.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/ui/options_sheet.dart';
import '../../../core/utils/logging.dart';
import '../state/playlists_model.dart';
import 'playlist_cover.dart';
import 'playlists_view.dart' show playlistColor;

/// Changing [playlist]'s name, description and cover: a page of its own on
/// the phone, a dialog on the desktop.
///
/// [context] must outlive it (the screen's, not a list row's).
Future<void> showEditPlaylistDetails(BuildContext context, Playlist playlist) {
  if (FormFactor.isMobile) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => EditPlaylistDetails(playlist: playlist, wide: false),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => EditPlaylistDetails(playlist: playlist, wide: true),
  );
}

/// The editor: the cover (tap it to pick an image, or go back to the one
/// made from the songs), the name (required) and the description.
/// [wide]: the desktop's dialog, cover beside the fields; otherwise the
/// phone's page, cover above them.
class EditPlaylistDetails extends StatefulWidget {
  const EditPlaylistDetails({
    super.key,
    required this.playlist,
    required this.wide,
  });

  final Playlist playlist;
  final bool wide;

  @override
  State<EditPlaylistDetails> createState() => _EditPlaylistDetailsState();
}

class _EditPlaylistDetailsState extends State<EditPlaylistDetails> {
  late final _name = TextEditingController(text: widget.playlist.name);
  late final _description = TextEditingController(
    text: widget.playlist.description ?? '',
  );

  /// An image just picked, not saved yet.
  String? _picked;

  /// Back to the cover made from the songs.
  bool _songCovers = false;

  bool _nameMissing = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  List<String> get _preview {
    final picked = _picked;
    if (picked != null) return [picked];
    return _songCovers ? widget.playlist.coverArt : widget.playlist.coverImages;
  }

  /// There's a picked image (saved or not) to go back from.
  bool get _hasOwnCover =>
      _picked != null || (!_songCovers && widget.playlist.coverPath != null);

  Future<void> _pickImage() async {
    final path = await context.read<PlaylistsModel>().pickCover();
    if (path == null || !mounted) return;
    setState(() {
      _picked = path;
      _songCovers = false;
    });
  }

  void _useSongCovers() => setState(() {
    _picked = null;
    _songCovers = true;
  });

  Future<void> _coverOptions() async {
    if (!_hasOwnCover) return _pickImage();
    await showOptionsSheet(
      context,
      header: SheetTitleHeader(title: tr.cover),
      options: [
        SheetOption(
          icon: LucideIcons.image,
          label: tr.chooseImage,
          onTap: _pickImage,
        ),
        SheetOption(
          icon: LucideIcons.layoutGrid,
          label: tr.useSongsCovers,
          onTap: _useSongCovers,
        ),
      ],
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await context.read<PlaylistsModel>().editDetails(
        widget.playlist.id!,
        name: name,
        description: _description.text,
        newCover: _picked,
        songCovers: _songCovers,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      logW('[Playlists] could not save details: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      messenger?.showSnackBar(SnackBar(content: Text(tr.couldntSaveChanges)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final fields = _Fields(
      name: _name,
      description: _description,
      nameMissing: _nameMissing,
      onNameChanged: () {
        if (_nameMissing) setState(() => _nameMissing = false);
      },
      onSubmit: _save,
      colors: colors,
    );

    if (widget.wide) {
      return AlertDialog(
        title: Text(tr.editDetails),
        content: SizedBox(
          width: 460,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DesktopCoverMenu(
                hasOwnCover: _hasOwnCover,
                onPick: _pickImage,
                onSongCovers: _useSongCovers,
                child: _CoverPreview(
                  art: _preview,
                  id: widget.playlist.id ?? 0,
                  size: 160,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: fields),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: Text(tr.cancel),
          ),
          FilledButton(onPressed: _saving ? null : _save, child: Text(tr.save)),
        ],
      );
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        leading: IconButton(
          tooltip: tr.close,
          icon: const Icon(LucideIcons.x, size: AppIconSize.touch),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(tr.editDetails),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(
              tr.save,
              style: TextStyle(
                color: colors.brand,
                fontSize: AppTextSize.title,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Center(
            child: GestureDetector(
              onTap: _coverOptions,
              child: _CoverPreview(
                art: _preview,
                id: widget.playlist.id ?? 0,
                size: 180,
              ),
            ),
          ),
          const SizedBox(height: 24),
          fields,
        ],
      ),
    );
  }
}

/// The cover as it will be, with "Change" over it.
class _CoverPreview extends StatelessWidget {
  const _CoverPreview({
    required this.art,
    required this.id,
    required this.size,
  });

  final List<String> art;
  final int id;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr.changeCover,
      child: SizedBox.square(
        dimension: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PlaylistCover(art: art, fallbackColor: playlistColor(id)),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.image,
                            size: AppIconSize.small,
                            color: Colors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            tr.change,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: AppTextSize.meta,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// On the desktop, clicking the cover: picks an image at once, or, with
/// one picked already, offers to pick another or go back to the songs'.
class _DesktopCoverMenu extends StatelessWidget {
  const _DesktopCoverMenu({
    required this.hasOwnCover,
    required this.onPick,
    required this.onSongCovers,
    required this.child,
  });

  final bool hasOwnCover;
  final VoidCallback onPick;
  final VoidCallback onSongCovers;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(LucideIcons.image, size: AppIconSize.action),
          onPressed: onPick,
          child: Text(tr.chooseImage),
        ),
        MenuItemButton(
          leadingIcon: const Icon(
            LucideIcons.layoutGrid,
            size: AppIconSize.action,
          ),
          onPressed: onSongCovers,
          child: Text(tr.useSongsCovers),
        ),
      ],
      builder: (context, menu, _) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () {
            if (!hasOwnCover) return onPick();
            menu.isOpen ? menu.close() : menu.open();
          },
          child: child,
        ),
      ),
    );
  }
}

/// The name (required) and the description.
class _Fields extends StatelessWidget {
  const _Fields({
    required this.name,
    required this.description,
    required this.nameMissing,
    required this.onNameChanged,
    required this.onSubmit,
    required this.colors,
  });

  final TextEditingController name;
  final TextEditingController description;
  final bool nameMissing;
  final VoidCallback onNameChanged;
  final VoidCallback onSubmit;
  final CustomColors colors;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: name,
          autofocus: false,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => onNameChanged(),
          onSubmitted: (_) => onSubmit(),
          decoration: InputDecoration(
            labelText: tr.name,
            errorText: nameMissing ? tr.giveItAName : null,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: description,
          minLines: 2,
          maxLines: 4,
          maxLength: Playlist.maxDescription,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: tr.description,
            hintText: tr.addADescription,
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
  }
}
