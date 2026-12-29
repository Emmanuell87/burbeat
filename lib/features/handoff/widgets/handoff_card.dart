// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/ui/offer_card.dart';
import '../state/handoff.dart';

/// "Playing on Desk · Song · 1:27 — Continue here": what another device
/// plays, offered here (above the mini player on a phone, over the bottom
/// of the content on the PC). Nothing when there's no offer.
class HandoffCard extends StatelessWidget {
  const HandoffCard({super.key});

  static String time(Duration d) {
    final s = d.inSeconds;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
    return '${h > 0 ? '$h:' : ''}$mm:${sec.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final handoff = context.watch<Handoff?>();
    final o = handoff?.offer;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.bottomCenter,
      child: o == null || handoff == null
          ? const SizedBox(width: double.infinity)
          : OfferCard(
              icon: o.device == 'pc'
                  ? LucideIcons.monitor
                  : LucideIcons.smartphone,
              title: o.playing ? tr.playingOn(o.name) : tr.pausedOn(o.name),
              subtitle: '${o.title} · ${time(o.position)}',
              action: tr.continueHere,
              busy: handoff.isContinuing,
              onAction: () async {
                final messenger = ScaffoldMessenger.maybeOf(context);
                final why = await handoff.continueHere();
                if (why != null) {
                  messenger?.showSnackBar(SnackBar(content: Text(why)));
                }
              },
              onClose: handoff.dismiss,
            ),
    );
  }
}
