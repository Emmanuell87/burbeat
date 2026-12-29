// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../settings/widgets/settings_row.dart';
import '../data/play_log.dart';
import '../state/listening_model.dart';

/// Settings: what was listened to here (plays, hours) and a button that
/// forgets it (Home and Search's rows go empty).
class ListeningHistoryRow extends StatefulWidget {
  const ListeningHistoryRow({super.key});

  @override
  State<ListeningHistoryRow> createState() => _ListeningHistoryRowState();
}

class _ListeningHistoryRowState extends State<ListeningHistoryRow> {
  ({int plays, Duration listened})? _totals;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final t = await PlayLog().totals();
      if (mounted) setState(() => _totals = t);
    } catch (_) {
      // The table isn't there (tests): nothing to show.
    }
  }

  static String _label(({int plays, Duration listened}) t) {
    if (t.plays == 0) return tr.nothingYet;
    final h = t.listened.inMinutes / 60;
    final time = h >= 1
        ? '${h.toStringAsFixed(h >= 10 ? 0 : 1)} h'
        : '${t.listened.inMinutes} min';
    return '${tr.plays(t.plays)} · $time';
  }

  Future<void> _clear() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr.clearHistoryQuestion),
        content: Text(tr.clearHistoryAbout),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr.clear),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await context.read<ListeningModel>().clear();
    await _read();
  }

  @override
  Widget build(BuildContext context) {
    final t = _totals;
    return SettingsRow(
      title: tr.listeningHistory,
      subtitle: tr.listeningHistoryAbout,
      trailing: t == null ? '…' : _label(t),
      trailingWidget: OutlinedButton(
        onPressed: t != null && t.plays > 0 ? _clear : null,
        child: Text(tr.clear),
      ),
    );
  }
}
