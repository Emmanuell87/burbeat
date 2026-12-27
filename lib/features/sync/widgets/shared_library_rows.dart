import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_config.dart';
import '../../../core/database/settings_service.dart';
import '../../../core/l10n/language.dart';
import '../../../core/platform/device_info.dart';
import '../../../core/theme/custom_colors.dart';
import '../../settings/widgets/settings_row.dart';
import '../state/library_sync.dart';
import 'device_row.dart';

/// Settings › Shared library. On the PC: a code to pair a phone and the
/// devices paired. On a paired device: the PC's state, keeping recent
/// songs, sync now, unpair. Otherwise: the code field to pair (and the PC's
/// address, on a phone with its own server: nothing else needs it).
class SharedLibraryRows extends StatelessWidget {
  const SharedLibraryRows({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<LibrarySync>();
    return switch (sync.role) {
      SyncRole.pc => const _PcRows(),
      SyncRole.paired => const _PairedRows(),
      SyncRole.off => const _PairRows(),
      SyncRole.unknown => SettingsRow(
        title: sync.isSyncing ? tr.lookingForPc : tr.cantReachPc,
        subtitle: context.read<SettingsService>().ownServer
            ? null
            : tr.serverAddressIn,
        trailingWidget: OutlinedButton(
          onPressed: sync.isSyncing ? null : sync.syncNow,
          child: Text(tr.retry),
        ),
      ),
    };
  }
}

/// "Synced just now", "Synced 5 min ago"…
String syncedLabel(LibrarySync sync) {
  if (sync.isSyncing) return tr.syncing;
  if (sync.error case final e?) return e;
  final at = sync.lastSync;
  if (at == null) return tr.notSyncedYet;
  final ago = DateTime.now().difference(at);
  return tr.synced(
    ago.inMinutes < 1
        ? tr.justNow
        : ago.inHours < 1
        ? tr.minutesAgo(ago.inMinutes)
        : tr.hoursAgo(ago.inHours),
  );
}

class _SyncNowRow extends StatelessWidget {
  const _SyncNowRow();

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<LibrarySync>();
    return SettingsRow(
      title: tr.syncNow,
      subtitle: syncedLabel(sync),
      trailingWidget: OutlinedButton(
        onPressed: sync.isSyncing ? null : sync.syncNow,
        child: Text(tr.sync),
      ),
    );
  }
}

/// The PC: pairing codes and the devices paired.
class _PcRows extends StatefulWidget {
  const _PcRows();

  @override
  State<_PcRows> createState() => _PcRowsState();
}

class _PcRowsState extends State<_PcRows> {
  String? _code;
  int _left = 0;
  Timer? _tick;
  List<PairedDevice>? _devices;

  /// Where a phone finds this PC (null: not known yet; empty: Tailscale,
  /// the only way in, isn't on).
  String? _address;

  @override
  void initState() {
    super.initState();
    _loadDevices();
    unawaited(_findAddress());
  }

  Future<void> _findAddress() async {
    final port =
        Uri.tryParse(context.read<SettingsService>().pcUrl ?? '')?.port ??
        AppConfig.apiPort;
    String? found;
    try {
      for (final card in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )) {
        for (final a in card.addresses) {
          if (isTailscale(a.address)) found = '${a.address}:$port';
        }
      }
    } catch (_) {
      return;
    }
    if (mounted) setState(() => _address = found ?? '');
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _loadDevices() async {
    final list = await context.read<LibrarySync>().devices();
    if (mounted) setState(() => _devices = list);
  }

  Future<void> _showCode() async {
    final sync = context.read<LibrarySync>();
    final code = await sync.newCode();
    if (!mounted) return;
    if (code == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr.couldntGetCode)));
      return;
    }
    _tick?.cancel();
    setState(() {
      _code = code.code;
      _left = code.seconds;
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        setState(() => _code = null);
      }
      // A device may have just paired with it.
      if (_left % 5 == 0) _loadDevices();
    });
  }

  Future<void> _unpair(PairedDevice d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr.unpairQuestion(d.name)),
        content: Text(tr.unpairAbout),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr.unpair),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<LibrarySync>().unpairDevice(d.id);
    await _loadDevices();
  }

  Future<void> _rename(PairedDevice d) async {
    final name = await showDialog<String>(
      context: context,
      builder: (c) => _RenameDialog(name: d.name),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final ok = await context.read<LibrarySync>().renameDevice(d.id, name);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr.couldntRename)));
    }
    await _loadDevices();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final code = _code;
    final devices = _devices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsRow(
          title: tr.pairAPhone,
          subtitle: code == null
              ? tr.pairAPhoneAbout
              : tr.enterOnPhone(
                  '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}',
                ),
          trailingWidget: OutlinedButton(
            onPressed: _showCode,
            child: Text(code == null ? tr.showCode : tr.newCode),
          ),
        ),
        if (code != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SelectableText(
              '${code.substring(0, 3)} ${code.substring(3)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 36,
                fontWeight: FontWeight.w600,
                letterSpacing: 6,
              ),
            ),
          ),
        if (code != null)
          if (_address case final at?)
            SettingsRow(
              title: at.isEmpty ? tr.noTailscale : tr.pcAddress,
              subtitle: at.isEmpty ? tr.noTailscaleAbout : at,
            ),
        for (final d in devices ?? const <PairedDevice>[])
          DeviceRow(
            key: ValueKey(d.id),
            icon: LucideIcons.smartphone,
            title: d.name,
            online: seenNow(d.lastSeen),
            status: seenNow(d.lastSeen)
                ? tr.connectedNow
                : tr.lastSeen(agoLabel(d.lastSeen)),
            details: [
              (tr.device, systemLabel(d.details)),
              (tr.appVersion, d.details.app),
              (tr.connectsThrough, connectionLabel(d.address)),
              (tr.pairedOn, dateLabel(d.pairedAt)),
              (tr.lastSync, d.lastSync == null ? null : agoLabel(d.lastSync!)),
              (tr.downloadedThere, downloadedLabel(d.details)),
              (tr.recentCopies, recentLabel(d.details)),
            ],
            actions: [
              OutlinedButton.icon(
                onPressed: () => _rename(d),
                icon: const Icon(LucideIcons.pencil, size: 16),
                label: Text(tr.rename),
              ),
              TextButton(
                onPressed: () => _unpair(d),
                style: TextButton.styleFrom(foregroundColor: colors.danger),
                child: Text(tr.unpair),
              ),
            ],
          ),
        if (devices != null && devices.isEmpty)
          SettingsRow(title: tr.noDevicesPaired),
        // Nothing to sync with until a device is paired.
        if (devices != null && devices.isNotEmpty) const _SyncNowRow(),
      ],
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _name.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr.renameDevice),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 40,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(hintText: tr.myPhone),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(tr.save)),
      ],
    );
  }
}

/// A paired device: the PC's state, keeping recent songs, unpairing.
class _PairedRows extends StatelessWidget {
  const _PairedRows();

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<LibrarySync>();
    final settings = context.read<SettingsService>();
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeviceRow(
          icon: LucideIcons.monitor,
          title: sync.pc?.details.model ?? 'PC',
          online: sync.pcReachable,
          status: sync.pcReachable
              ? tr.connectedAnd(syncedLabel(sync))
              : settings.ownServer
              ? tr.pcOutOfReachOwn
              : tr.pcOutOfReach,
          details: [
            (
              tr.computer,
              systemLabel(sync.pc?.details ?? const DeviceDetails()),
            ),
            (tr.appVersion, sync.pc?.details.app),
            (tr.connectsThrough, connectionLabel(sync.serverAddress)),
            (tr.pairedOn, dateLabel(sync.pc?.pairedAt)),
            (
              tr.pcLastSync,
              sync.pc?.lastSync == null ? null : agoLabel(sync.pc!.lastSync!),
            ),
            (
              tr.songsOnPc,
              downloadedLabel(sync.pc?.details ?? const DeviceDetails()),
            ),
          ],
        ),
        StatefulBuilder(
          builder: (context, setState) {
            final on = settings.syncKeepRecent ?? true;
            Future<void> set(bool v) async {
              await settings.setSyncKeepRecent(v);
              setState(() {});
            }

            return SettingsRow(
              title: tr.recentFromPc,
              subtitle: tr.recentFromPcAbout,
              onTap: () => set(!on),
              trailingWidget: Switch(value: on, onChanged: set),
            );
          },
        ),
        const _SyncNowRow(),
        if (settings.ownServer) const _PcAddressRow(),
        SettingsRow(
          title: tr.unpairThis,
          subtitle: tr.unpairThisAbout,
          trailingWidget: TextButton(
            style: TextButton.styleFrom(foregroundColor: colors.danger),
            onPressed: sync.unpair,
            child: Text(tr.unpair),
          ),
        ),
      ],
    );
  }
}

/// The PC's address, when the server the phone uses is its own.
class _PcAddressRow extends StatelessWidget {
  const _PcAddressRow();

  Future<void> _edit(BuildContext context) async {
    final settings = context.read<SettingsService>();
    final sync = context.read<LibrarySync>();
    final url = await showDialog<String>(
      context: context,
      builder: (_) => _PcAddressDialog(now: settings.pcUrl ?? ''),
    );
    if (url == null || url == settings.pcUrl) return;
    await settings.setApiUrl(url);
    await sync.pcChanged();
  }

  @override
  Widget build(BuildContext context) {
    // Again when it changes.
    context.watch<LibrarySync>();
    final url = context.read<SettingsService>().pcUrl;
    return SettingsRow(
      title: tr.pcAddress,
      subtitle: Uri.tryParse(url ?? '')?.authority ?? '',
      trailing: tr.edit,
      onTap: () => _edit(context),
    );
  }
}

class _PcAddressDialog extends StatefulWidget {
  const _PcAddressDialog({required this.now});

  final String now;

  @override
  State<_PcAddressDialog> createState() => _PcAddressDialogState();
}

class _PcAddressDialogState extends State<_PcAddressDialog> {
  late final _address = TextEditingController(
    text: Uri.tryParse(widget.now)?.authority ?? '',
  );
  bool _wrong = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _save() {
    final url = AppConfig.serverUrl(_address.text);
    if (url == null) return setState(() => _wrong = true);
    Navigator.pop(context, url);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr.pcAddress),
      content: TextField(
        controller: _address,
        autofocus: true,
        keyboardType: TextInputType.url,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          hintText: _addressHint,
          errorText: _wrong ? tr.wrongAddress : null,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(tr.save)),
      ],
    );
  }
}

const _addressHint = '100.64.0.5';

/// Not paired: the code field.
class _PairRows extends StatefulWidget {
  const _PairRows();

  @override
  State<_PairRows> createState() => _PairRowsState();
}

class _PairRowsState extends State<_PairRows> {
  final _code = TextEditingController();
  late final _settings = context.read<SettingsService>();
  late final _address = TextEditingController(
    text: Uri.tryParse(_settings.pcUrl ?? '')?.authority ?? '',
  );
  String? _error;
  String? _addressError;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    String? address;
    if (_settings.ownServer) {
      address = AppConfig.serverUrl(_address.text);
      if (address == null) {
        setState(() => _addressError = tr.wrongAddress);
        return;
      }
    }
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      setState(() => _error = tr.enterSixDigits);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final sync = context.read<LibrarySync>();
    final me = await deviceInfo();
    final error = await sync.pair(
      code,
      address: address,
      name:
          me.model ?? (Platform.isAndroid ? tr.phone : Platform.localHostname),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsRow(
          title: tr.pairWithPc,
          subtitle: _settings.ownServer
              ? tr.pairWithPcOwnAbout
              : tr.pairWithPcAbout,
        ),
        if (_settings.ownServer)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _address,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_addressError != null) setState(() => _addressError = null);
              },
              style: TextStyle(color: colors.textPrimary),
              decoration: InputDecoration(
                labelText: tr.pcAddress,
                hintText: _addressHint,
                errorText: _addressError,
                errorMaxLines: 3,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d ]')),
                    LengthLimitingTextInputFormatter(7),
                  ],
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _pair(),
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 20,
                    letterSpacing: 4,
                  ),
                  decoration: InputDecoration(
                    hintText: '000 000',
                    errorText: _error,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: FilledButton(
                  onPressed: _busy ? null : _pair,
                  child: Text(_busy ? tr.pairing : tr.pair),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
