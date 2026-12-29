// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/ui/character.dart';
import '../../core/ui/character_life.dart';
import '../../features/handoff/state/handoff.dart';
import '../../features/player/state/player_state.model.dart';
import '../../features/updates/state/new_version.dart';

/// The app's character peeking over the mini player ([child]), holding on to
/// its edge: it moves while music plays, sleeps paused and hops a little when
/// another song starts. Touches go through it, to the list behind.
class PeekingCharacter extends StatefulWidget {
  const PeekingCharacter({super.key, required this.child});

  final Widget child;

  static const double radius = 23;

  @override
  State<PeekingCharacter> createState() => _PeekingCharacterState();
}

class _PeekingCharacterState extends State<PeekingCharacter>
    with SingleTickerProviderStateMixin {
  static const _r = PeekingCharacter.radius;

  /// From the player's right end to the middle of the character: over
  /// nothing but the end of the titles.
  static const double _fromRight = 66;

  /// How far under the edge the middle of its head is, in head radiuses.
  static const _under = 0.12;

  /// Of its box, over the edge: the head and its wave.
  static const _over = 2.3 * _r;
  static const _half = 1.15 * _r;

  static const double _hopReach = 7;

  late final _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  String? _song;

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  Widget _painted(CharacterPose pose, CharacterParts parts) => CustomPaint(
    size: Size.infinite,
    painter: CharacterPainter(
      pose: pose,
      center: const Offset(_half, _over + _under * _r),
      radius: _r,
      parts: parts,
    ),
  );

  Widget _box(Widget child) => Positioned(
    right: _fromRight - _half,
    top: -_over,
    width: 2 * _half,
    height: _over + _r,
    child: IgnorePointer(child: child),
  );

  @override
  Widget build(BuildContext context) {
    final (playing, minimized, song) = context
        .select<PlayerStateModel, (bool, bool, String?)>(
          (p) => (p.isPlaying, p.isMinimized, p.id),
        );
    // Another device's music, or a new version, is offered right there: out
    // of its way.
    final offered = context.select<Handoff?, bool>((h) => h?.offer != null);
    final told = context.select<NewVersion?, bool>((v) => v?.notice != null);
    final away = offered || told;
    final still = MediaQuery.disableAnimationsOf(context);
    if (song != _song) {
      if (_song != null && song != null && minimized && !still) {
        _hop.forward(from: 0);
      }
      _song = song;
    }
    final pose = CharacterPose(
      eyes: const Offset(0, -0.42),
      asleep: playing ? 0 : 1,
      wave: playing ? 1 : 0,
      hands: const (Offset(-0.7, -_under), Offset(0.7, -_under)),
      grip: 1,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: away ? 0 : 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, up, child) => Stack(
        clipBehavior: Clip.none,
        children: [
          // Behind the player: hidden, it only goes down.
          if (up > 0)
            _box(
              CharacterLife(
                on: playing && minimized && !away && !still,
                builder: (motion) => TweenAnimationBuilder<CharacterPose>(
                  tween: CharacterPoseTween(end: pose),
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  builder: (_, pose, _) => AnimatedBuilder(
                    animation: _hop,
                    builder: (_, child) => Transform.translate(
                      offset: Offset(
                        0,
                        (1 - up) * _over -
                            _hopReach * math.sin(math.pi * _hop.value),
                      ),
                      child: child,
                    ),
                    child: RepaintBoundary(
                      child: ValueListenableBuilder(
                        valueListenable: motion,
                        builder: (_, motion, _) =>
                            _painted(pose.moved(motion), CharacterParts.head),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          child!,
          if (up > 0)
            _box(
              _painted(
                CharacterPose(hands: pose.hands, grip: up),
                CharacterParts.hands,
              ),
            ),
        ],
      ),
      child: widget.child,
    );
  }
}
