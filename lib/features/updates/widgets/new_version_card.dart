// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/platform/open_link.dart';
import '../../../core/ui/offer_card.dart';
import '../../handoff/state/handoff.dart';
import '../state/new_version.dart';

/// Opens the page to download the last version from; says so if it can't.
Future<bool> openNewVersion(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final opened = await openLink(NewVersion.page);
  if (!opened) {
    messenger?.showSnackBar(
      SnackBar(content: Text(tr.couldntOpenPage('${NewVersion.page}'))),
    );
  }
  return opened;
}

/// "Burbeat 1.1.0 is out — Download", where the offer to continue another
/// device's music goes (which comes first). Nothing when there's none, or it
/// was closed.
class NewVersionCard extends StatelessWidget {
  const NewVersionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final updates = context.watch<NewVersion?>();
    final offered = context.select<Handoff?, bool>((h) => h?.offer != null);
    final version = offered ? null : updates?.notice;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.bottomCenter,
      child: version == null || updates == null
          ? const SizedBox(width: double.infinity)
          : OfferCard(
              icon: LucideIcons.sparkles,
              title: tr.versionOut(version),
              subtitle: tr.youHaveVersion(updates.current),
              action: tr.download,
              onAction: () async {
                if (await openNewVersion(context)) await updates.dismiss();
              },
              onClose: updates.dismiss,
            ),
    );
  }
}
