// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../app/navigation/app_navigator.dart';
import '../../core/config/app_config.dart';
import '../../core/database/settings_service.dart';
import '../../core/l10n/language.dart';
import '../../core/platform/form_factor.dart';
import '../../core/platform/local_server.dart';
import '../../core/theme/custom_colors.dart';
import '../../core/theme/icon_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../metrics/widgets/listening_history_row.dart';
import '../sync/state/library_sync.dart';
import '../sync/widgets/shared_library_rows.dart';
import '../backup/widgets/library_backup_section.dart';
import '../downloads/data/download_service.dart';
import '../updates/state/new_version.dart';
import '../updates/widgets/new_version_card.dart';
import 'widgets/playback_settings_rows.dart';
import 'widgets/settings_row.dart';

/// Settings' categories, each with its own page.
enum SettingsCategory {
  playback(LucideIcons.play),
  quality(LucideIcons.audioLines),
  storage(LucideIcons.hardDrive),
  shared(LucideIcons.monitorSmartphone),
  server(LucideIcons.server),
  backup(LucideIcons.archive),
  about(LucideIcons.info);

  const SettingsCategory(this.icon);

  final IconData icon;

  // Desktop has no mobile data: there it's only storage.
  String get title => switch (this) {
    playback => tr.playback,
    quality => tr.mediaQuality,
    storage => FormFactor.isMobile ? tr.dataAndStorage : tr.storage,
    shared => tr.sharedLibrary,
    server => tr.server,
    backup => tr.libraryBackup,
    about => tr.about,
  };

  String get subtitle => switch (this) {
    playback => tr.playbackAbout,
    quality => tr.mediaQualityAbout,
    storage => FormFactor.isMobile ? tr.dataAndStorageAbout : tr.storageAbout,
    shared => tr.sharedLibraryAbout,
    backup => tr.libraryBackupAbout,
    server || about => '',
  };
}

/// Settings as categories, like a music app's: a list whose rows open
/// their page, on the phone and on desktop alike. With room for both
/// ([_twoFrom]) the page is beside the list instead. Each page is a place in
/// the history ([NavEntry.settingsPage]), so back (the gesture, the arrow,
/// the mouse's back button) returns to the list.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  /// The cards' widest on desktop.
  static const double _maxWidth = 560;

  static const double _inset = 16;

  // The list and the page side by side, centered.
  static const double _listWidth = 300;
  static const double _gap = 24;
  static const double _pageWidth = 640;

  /// The content's narrowest for the two: the page at 520.
  static const double _twoFrom = _listWidth + _gap + 520 + 2 * _inset;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  void _show(SettingsCategory c) => context.read<AppNavigator>().go(
    NavEntry(AppRoute.settings, settingsPage: c.name),
  );

  @override
  Widget build(BuildContext context) => FormFactor.isMobile
      ? _one(context)
      : LayoutBuilder(
          builder: (context, box) => box.maxWidth >= SettingsScreen._twoFrom
              ? _two(context)
              : _one(context),
        );

  /// The list, and beside it the page open: the first one until another is
  /// picked.
  Widget _two(BuildContext context) {
    final page = context.watch<AppNavigator>().current.settingsPage;
    final open =
        SettingsCategory.values.asNameMap()[page] ??
        SettingsCategory.values.first;
    const padding = EdgeInsets.only(bottom: 24);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth:
              SettingsScreen._listWidth +
              SettingsScreen._gap +
              SettingsScreen._pageWidth +
              2 * SettingsScreen._inset,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SettingsScreen._inset,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: SettingsScreen._listWidth,
                child: ListView(
                  padding: padding,
                  children: [
                    _Header(title: tr.settings, inset: 0),
                    SettingsGroup(
                      child: Column(
                        children: [
                          const _NewVersionRow(),
                          for (final c in SettingsCategory.values) ...[
                            if (c == SettingsCategory.about)
                              const _LanguageRow(),
                            _CategoryTile(
                              category: c,
                              onTap: () {
                                if (c != open) _show(c);
                              },
                              beside: true,
                              selected: c == open,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SettingsScreen._gap),
              Expanded(
                child: ListView(
                  // Another page starts from its top.
                  key: ValueKey(open),
                  padding: padding,
                  children: [
                    _Header(title: open.title, inset: 0),
                    _Page(category: open),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The list, or the page open.
  Widget _one(BuildContext context) {
    final bottom = 24 + MediaQuery.paddingOf(context).bottom;
    final nav = context.watch<AppNavigator>();
    final page = nav.current.settingsPage;
    final open = page == null
        ? null
        : SettingsCategory.values.asNameMap()[page];
    final desktop = !FormFactor.isMobile;

    // On desktop the cards keep to a readable width, from the left.
    Widget body(Widget child) {
      final padded = Padding(
        padding: const EdgeInsets.symmetric(horizontal: SettingsScreen._inset),
        child: child,
      );
      if (!desktop) return padded;
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: SettingsScreen._maxWidth + 2 * SettingsScreen._inset,
          ),
          child: padded,
        ),
      );
    }

    final tiles = [
      const _NewVersionRow(),
      for (final c in SettingsCategory.values) ...[
        // Not a page of its own: whoever can't read this language finds it
        // at a glance.
        if (c == SettingsCategory.about) const _LanguageRow(),
        _CategoryTile(category: c, onTap: () => _show(c)),
      ],
    ];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: Offset(child.key == const ValueKey('list') ? -0.3 : 1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: open == null
          ? ListView(
              key: const ValueKey('list'),
              padding: EdgeInsets.only(bottom: bottom),
              children: [
                _Header(
                  title: tr.settings,
                  // Desktop's top bar has its own arrows.
                  onBack: !desktop && nav.canGoBack ? nav.back : null,
                ),
                const SizedBox(height: 8),
                if (desktop)
                  body(SettingsGroup(child: Column(children: tiles)))
                else
                  ...tiles,
              ],
            )
          : ListView(
              key: ValueKey(open),
              padding: EdgeInsets.only(bottom: bottom),
              children: [
                _Header(
                  title: open.title,
                  onBack: nav.canGoBack ? nav.back : null,
                ),
                body(_Page(category: open)),
              ],
            ),
    );
  }
}

/// The page title, with a back arrow when there's [onBack] (a page; on
/// the phone the list too).
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    this.onBack,
    this.inset = SettingsScreen._inset,
  });

  final String title;
  final double inset;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final mobile = FormFactor.isMobile;
    final text = Text(
      title,
      style: TextStyle(
        color: colors.textPrimary,
        fontSize: mobile ? AppTextSize.pageTitle : AppTextSize.screenTitle,
        fontWeight: FontWeight.w700,
      ),
    );
    if (onBack == null && !mobile) {
      return Padding(
        padding: EdgeInsets.fromLTRB(inset, 12, 0, 0),
        child: text,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, SettingsScreen._inset, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: tr.back,
            onPressed: onBack,
            icon: Icon(
              LucideIcons.arrowLeft,
              size: AppIconSize.touch,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(child: text),
        ],
      ),
    );
  }
}

/// The app's language, each in its own words.
class _LanguageRow extends StatelessWidget {
  const _LanguageRow();

  @override
  Widget build(BuildContext context) {
    return SettingsRow(
      leading: const SettingsRowIcon(LucideIcons.languages),
      title: tr.language,
      trailingWidget: Choice<AppLanguage>(
        options: [for (final l in AppLanguage.values) (l, l.label)],
        value: AppLanguage.current.value,
        onChanged: (l) => l.choose(context.read<SettingsService>()),
      ),
    );
  }
}

/// A newer version of the app, first in the list while there's one: also
/// after its notice was closed.
class _NewVersionRow extends StatelessWidget {
  const _NewVersionRow();

  @override
  Widget build(BuildContext context) {
    final updates = context.watch<NewVersion?>();
    final version = updates?.available;
    if (updates == null || version == null) return const SizedBox.shrink();
    return SettingsRow(
      leading: const SettingsRowIcon(LucideIcons.sparkles, selected: true),
      title: tr.versionOut(version),
      subtitle: tr.youHaveVersion(updates.current),
      trailing: tr.download,
      selected: true,
      onTap: () => openNewVersion(context),
    );
  }
}

/// A category: its icon, name and what's inside.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.onTap,
    this.beside = false,
    this.selected = false,
  });

  final SettingsCategory category;
  final VoidCallback onTap;

  /// Its page shows beside the list: what's inside needn't be told.
  final bool beside;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return SettingsRow(
      leading: SettingsRowIcon(category.icon, selected: selected),
      title: category.title,
      selected: selected,
      subtitle: switch (category) {
        _ when beside => null,
        SettingsCategory.server => _serverSubtitle(context),
        SettingsCategory.about => null,
        _ => category.subtitle,
      },
      trailingWidget: category == SettingsCategory.about
          ? const _VersionText()
          : null,
      onTap: onTap,
    );
  }

  static String _serverSubtitle(BuildContext context) {
    final settings = context.read<SettingsService>();
    if (settings.ownServer) return tr.thisPhone;
    return (Uri.tryParse(settings.apiUrl) ?? Uri.parse(AppConfig.apiUrl))
        .authority;
  }
}

/// A category's page.
class _Page extends StatelessWidget {
  const _Page({required this.category});

  final SettingsCategory category;

  @override
  Widget build(BuildContext context) {
    final mobile = FormFactor.isMobile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (category) {
        SettingsCategory.playback => const [
          SettingsGroup(child: PlaybackRows()),
        ],
        SettingsCategory.quality => [
          SettingsNote(tr.qualityNextSong),
          SettingsGroup(
            title: tr.streaming,
            child: StreamingQualityRows(mobile: mobile),
          ),
          SettingsGroup(title: tr.downloads, child: DownloadQualityRows()),
        ],
        SettingsCategory.storage => [
          if (mobile)
            SettingsGroup(title: tr.mobileData, child: MobileDataRows()),
          SettingsGroup(
            title: mobile ? tr.storage : null,
            child: StorageRows(
              serverCache: !mobile || context.read<SettingsService>().ownServer,
            ),
          ),
          SettingsGroup(title: tr.history, child: ListeningHistoryRow()),
        ],
        SettingsCategory.shared => const [
          SettingsGroup(child: SharedLibraryRows()),
        ],
        SettingsCategory.server => const [SettingsGroup(child: _ServerRow())],
        SettingsCategory.backup => const [
          SettingsGroup(child: LibraryBackupSection()),
        ],
        SettingsCategory.about => const [
          SettingsGroup(
            child: Column(children: [_VersionRow(), _LicensesRow()]),
          ),
        ],
      },
    );
  }
}

/// A short note over a page's settings (an info icon before it).
class SettingsNote extends StatelessWidget {
  const SettingsNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Icon(LucideIcons.info, size: 14, color: colors.textSecondary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: AppTextSize.meta,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded card, with a heading over it when there's a [title].
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 8),
            child: Text(
              title!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: AppTextSize.compactTitle,
                fontWeight: FontWeight.w500,
              ),
            ),
          )
        else
          const SizedBox(height: 16),
        // A faint fill, not a theme color: it reads as a card both on the
        // phone's background and on the desktop's content panel.
        Material(
          color: colors.textPrimary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ],
    );
  }
}

/// Whether the server the music comes from answers, and its address (a tap
/// edits it). A phone with its own only says how it is: a tap starts it
/// again if it stopped, and the PC is in Shared library.
class _ServerRow extends StatefulWidget {
  const _ServerRow();

  @override
  State<_ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends State<_ServerRow> {
  bool? _online;
  bool _editing = false;
  TextEditingController? _ctrl;
  late final SettingsService _settings;
  late final DownloadService _download;

  @override
  void initState() {
    super.initState();
    _settings = context.read<SettingsService>();
    _download = context.read<DownloadService>();
    _server.state.addListener(_check);
    _check();
  }

  @override
  void dispose() {
    _server.state.removeListener(_check);
    _ctrl?.dispose();
    super.dispose();
  }

  final _server = LocalServer.instance;

  /// The server's address changed, or it's tried again.
  Future<void> _changed() async {
    setState(() => _online = null);
    final sync = context.read<LibrarySync?>();
    await _server.use(_settings.apiUrl);
    if (mounted) unawaited(_check());
    if (!_settings.ownServer) await sync?.pcChanged();
  }

  Future<void> _check() async {
    final online = await _download.checkHealth();
    if (mounted) setState(() => _online = online);
  }

  void _startEdit() {
    _ctrl = TextEditingController(text: _settings.serverAddress);
    setState(() => _editing = true);
  }

  void _cancelEdit() {
    _ctrl?.dispose();
    _ctrl = null;
    setState(() => _editing = false);
  }

  void _saveEdit() {
    final text = _ctrl?.text.trim() ?? '';
    _ctrl?.dispose();
    _ctrl = null;
    setState(() {
      _editing = false;
      _online = null;
    });
    if (text.isNotEmpty) {
      _settings.setApiUrl(text).then((_) async {
        if (mounted) await _changed();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                keyboardType: TextInputType.url,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'http://<ip>:${AppConfig.apiPort}',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onSubmitted: (_) => _saveEdit(),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.check),
              tooltip: tr.save,
              onPressed: _saveEdit,
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: tr.cancel,
              onPressed: _cancelEdit,
            ),
          ],
        ),
      );
    }

    final colors = Theme.of(context).extension<CustomColors>()!;
    final (label, color) = switch (_online) {
      null => (tr.checking, colors.textSecondary),
      true => (tr.connected, colors.success),
      false => (tr.offline, colors.danger),
    };
    final url = Uri.tryParse(_settings.apiUrl) ?? Uri.parse(AppConfig.apiUrl);
    final own = _settings.ownServer;
    return SettingsRow(
      leading: SizedBox.square(
        dimension: AppIconSize.touch,
        child: Center(
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
        ),
      ),
      title: label,
      subtitle: own ? tr.thisPhone : url.authority,
      trailing: own ? null : tr.edit,
      onTap: own ? _changed : _startEdit,
    );
  }
}

class _VersionRow extends StatefulWidget {
  const _VersionRow();

  @override
  State<_VersionRow> createState() => _VersionRowState();
}

class _VersionRowState extends State<_VersionRow> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _info,
      builder: (context, snapshot) => SettingsRow(
        title: tr.version,
        trailing: snapshot.data?.version ?? '',
      ),
    );
  }
}

/// Opens the licenses of what the app is made with.
class _LicensesRow extends StatelessWidget {
  const _LicensesRow();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return SettingsRow(
      title: tr.licenses,
      subtitle: tr.licensesAbout,
      trailingWidget: Icon(
        LucideIcons.chevronRight,
        size: AppIconSize.action,
        color: colors.textSecondary,
      ),
      onTap: () async {
        final info = await PackageInfo.fromPlatform();
        if (!context.mounted) return;
        showLicensePage(
          context: context,
          applicationName: info.appName,
          applicationVersion: info.version,
          applicationLegalese:
              'Copyright (C) 2025-2026 Emmanuell87\n'
              '${tr.ownLicense}\n'
              'https://github.com/Emmanuell87/burbeat',
        );
      },
    );
  }
}

/// The version, beside "About" in the list.
class _VersionText extends StatefulWidget {
  const _VersionText();

  @override
  State<_VersionText> createState() => _VersionTextState();
}

class _VersionTextState extends State<_VersionText> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return FutureBuilder<PackageInfo>(
      future: _info,
      builder: (context, snapshot) => Text(
        snapshot.data?.version ?? '',
        style: TextStyle(
          color: colors.textSecondary,
          fontSize: AppTextSize.body,
        ),
      ),
    );
  }
}
