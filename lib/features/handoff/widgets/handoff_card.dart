import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/language.dart';
import '../../../core/theme/custom_colors.dart';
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
    final colors = Theme.of(context).extension<CustomColors>()!;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.bottomCenter,
      child: o == null || handoff == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Color.alphaBlend(
                  colors.brand.withValues(alpha: 0.18),
                  colors.surface,
                ),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Icon(
                        o.device == 'pc'
                            ? LucideIcons.monitor
                            : LucideIcons.smartphone,
                        size: 20,
                        color: colors.brand,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              o.playing
                                  ? tr.playingOn(o.name)
                                  : tr.pausedOn(o.name),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '${o.title} · ${time(o.position)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      handoff.isContinuing
                          ? const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : FilledButton(
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.maybeOf(
                                  context,
                                );
                                final why = await handoff.continueHere();
                                if (why != null) {
                                  messenger?.showSnackBar(
                                    SnackBar(content: Text(why)),
                                  );
                                }
                              },
                              child: Text(tr.continueHere),
                            ),
                      IconButton(
                        tooltip: tr.notNow,
                        visualDensity: VisualDensity.compact,
                        onPressed: handoff.dismiss,
                        icon: Icon(
                          LucideIcons.x,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
