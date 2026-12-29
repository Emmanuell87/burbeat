// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../settings/widgets/playback_settings_rows.dart' show sizeLabel;
import '../state/library_sync.dart';

/// A device of the shared library (a paired phone on the PC, the PC on a
/// phone): its name and state; a tap opens what it said about itself.
class DeviceRow extends StatefulWidget {
  const DeviceRow({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.online,
    required this.details,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String status;

  /// Whether it's connected now (its status shows in green).
  final bool online;

  /// Label and value of each detail; empty values are left out.
  final List<(String, String?)> details;
  final List<Widget> actions;

  @override
  State<DeviceRow> createState() => _DeviceRowState();
}

class _DeviceRowState extends State<DeviceRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<CustomColors>()!;
    final shown = [
      for (final (label, value) in widget.details)
        if (value != null && value.isNotEmpty) (label, value),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => setState(() => _open = !_open),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(widget.icon, size: 22, color: colors.textSecondary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            color: colors.textPrimary,
                            fontSize: AppTextSize.rowTitle,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.status,
                          style: TextStyle(
                            color: widget.online
                                ? colors.success
                                : colors.textSecondary,
                            fontSize: AppTextSize.rowSubtitle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(52, 0, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (label, value) in shown)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 140,
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    color: colors.textSecondary,
                                    fontSize: AppTextSize.rowSubtitle,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  value,
                                  style: TextStyle(
                                    color: colors.textPrimary,
                                    fontSize: AppTextSize.rowSubtitle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (widget.actions.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.actions,
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Seen within the last few minutes: it's syncing every two.
bool seenNow(DateTime? at) =>
    at != null && DateTime.now().difference(at) < const Duration(minutes: 3);

/// "just now", "5 min ago", "3 h ago", "2 d ago".
String agoLabel(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return tr.justNow;
  if (d.inHours < 1) return tr.minutesAgo(d.inMinutes);
  if (d.inDays < 1) return tr.hoursAgo(d.inHours);
  return tr.daysAgo(d.inDays);
}

/// "18 Dec 2026, 4:38 a.m."
String dateLabel(DateTime? at) {
  if (at == null) return '';
  final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final m = at.minute.toString().padLeft(2, '0');
  return '${at.day} ${tr.monthsShort[at.month - 1]} ${at.year}, $h:$m '
      '${at.hour < 12 ? 'a.m.' : 'p.m.'}';
}

/// "Tailscale · 100.64.0.5", or the address alone off Tailscale.
String connectionLabel(String? address) {
  if (address == null || address.isEmpty) return '';
  return isTailscale(address) ? 'Tailscale · $address' : address;
}

/// Whether [address] is one of Tailscale's.
bool isTailscale(String address) {
  final parts = address.split('.').map(int.tryParse).toList();
  return (parts.length == 4 &&
          parts[0] == 100 &&
          parts[1] != null &&
          parts[1]! >= 64 &&
          parts[1]! < 128) ||
      address.toLowerCase().startsWith('fd7a:115c:a1e0') ||
      address.toLowerCase().endsWith('.ts.net');
}

/// "38 of 44 songs · 1.9 GB".
String? downloadedLabel(DeviceDetails d) {
  final n = d.downloaded;
  if (n == null) return null;

  final size = d.downloadedBytes == null || n == 0
      ? ''
      : ' · ${sizeLabel(d.downloadedBytes!)}';
  return '${tr.downloadedOf(n, d.songs)}$size';
}

/// "6 songs · 210 MB".
String? recentLabel(DeviceDetails d) {
  final n = d.recent;
  if (n == null) return null;
  if (n == 0) return tr.none;
  final size = d.recentBytes == null ? '' : ' · ${sizeLabel(d.recentBytes!)}';
  return '${tr.songs(n)}$size';
}

/// "Samsung SM-A546E · Android 14".
String? systemLabel(DeviceDetails d) {
  final parts = [?d.model, ?d.os];
  return parts.isEmpty ? null : parts.join(' · ');
}
