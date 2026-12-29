// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// How the app's character is: its head is a circle of radius 1 at the
/// origin, and everything else is placed from it.
@immutable
class CharacterPose {
  const CharacterPose({
    this.eyes = const Offset(0, -0.04),
    this.wide = 0,
    this.asleep = 0,
    this.wave = 1,
    this.peaks = const (1, 1, 1),
    this.lean = 0,
    this.mirrored = false,
    this.shine = -2.48,
    this.hands = const (Offset.zero, Offset.zero),
    this.grip = 0,
  });

  /// The middle point between the eyes.
  final Offset eyes;

  /// The eyes: from normal (0) to wide open (1), and to closed ([asleep]).
  final double wide;
  final double asleep;

  /// The sound wave it has for hair: from almost flat (0) to up (1), and how
  /// far it leans (radians).
  final double wave;
  final double lean;

  /// How much of [wave] each of its peaks reaches (0 to 1), from the tallest:
  /// apart, it moves as sound does.
  final (double, double, double) peaks;

  /// Left and right swapped in all but the eyes and the hands: the tallest
  /// wave, and the light, on the right.
  final bool mirrored;

  /// Where on the head the light shines: its angle (radians).
  final double shine;

  /// The hands, and how much of them shows (0: none).
  final (Offset, Offset) hands;
  final double grip;

  static CharacterPose lerp(CharacterPose a, CharacterPose b, double t) =>
      CharacterPose(
        eyes: Offset.lerp(a.eyes, b.eyes, t)!,
        wide: lerpDouble(a.wide, b.wide, t)!,
        asleep: lerpDouble(a.asleep, b.asleep, t)!,
        wave: lerpDouble(a.wave, b.wave, t)!,
        peaks: (
          lerpDouble(a.peaks.$1, b.peaks.$1, t)!,
          lerpDouble(a.peaks.$2, b.peaks.$2, t)!,
          lerpDouble(a.peaks.$3, b.peaks.$3, t)!,
        ),
        lean: lerpDouble(a.lean, b.lean, t)!,
        mirrored: t < 0.5 ? a.mirrored : b.mirrored,
        shine: lerpDouble(a.shine, b.shine, t)!,
        hands: (
          Offset.lerp(a.hands.$1, b.hands.$1, t)!,
          Offset.lerp(a.hands.$2, b.hands.$2, t)!,
        ),
        grip: lerpDouble(a.grip, b.grip, t)!,
      );

  /// The same pose, alive: its peaks where [motion] has them, and its eyes
  /// closed if it blinks.
  CharacterPose moved(CharacterMotion motion) => CharacterPose(
    eyes: eyes,
    wide: wide,
    asleep: math.max(asleep, motion.blink),
    wave: wave,
    peaks: motion.peaks,
    lean: lean,
    mirrored: mirrored,
    shine: shine,
    hands: hands,
    grip: grip,
  );

  @override
  bool operator ==(Object other) =>
      other is CharacterPose &&
      other.eyes == eyes &&
      other.wide == wide &&
      other.asleep == asleep &&
      other.wave == wave &&
      other.peaks == peaks &&
      other.lean == lean &&
      other.mirrored == mirrored &&
      other.shine == shine &&
      other.hands == hands &&
      other.grip == grip;

  @override
  int get hashCode => Object.hash(
    eyes,
    wide,
    asleep,
    wave,
    peaks,
    lean,
    mirrored,
    shine,
    hands,
    grip,
  );
}

/// What moves by itself while music plays.
@immutable
class CharacterMotion {
  const CharacterMotion({this.peaks = const (1, 1, 1), this.blink = 0});

  /// [seconds] into the music. Each peak goes up and down at its own pace,
  /// not the song's, so they are seldom all up at once.
  factory CharacterMotion.at(double seconds, {double blink = 0}) {
    double peak(double every, double from) =>
        1 -
        _depth * (0.5 - 0.5 * math.cos(2 * math.pi * (seconds / every + from)));
    return CharacterMotion(
      peaks: (peak(1.7, 0), peak(1.3, 0.4), peak(1.05, 0.75)),
      blink: blink,
    );
  }

  /// How far down a peak goes: up is as far as its window lets it.
  static const _depth = 0.6;

  /// As [CharacterPose.peaks].
  final (double, double, double) peaks;

  /// As [CharacterPose.asleep].
  final double blink;

  @override
  bool operator ==(Object other) =>
      other is CharacterMotion && other.peaks == peaks && other.blink == blink;

  @override
  int get hashCode => Object.hash(peaks, blink);
}

/// Goes from one [CharacterPose] to another.
class CharacterPoseTween extends Tween<CharacterPose> {
  CharacterPoseTween({super.begin, super.end});

  @override
  CharacterPose lerp(double t) => CharacterPose.lerp(begin!, end!, t);
}

/// See [CharacterPainter.parts].
enum CharacterParts { all, head, hands }

/// Draws the app's character: a bubble with a sound wave for hair. Its colors
/// are its own, the same as in the app's icon. No blurs on purpose, only
/// gradients: over a game, painting it has to cost little.
class CharacterPainter extends CustomPainter {
  const CharacterPainter({
    required this.pose,
    required this.center,
    required this.radius,
    this.outlined = true,
    this.detailed = true,
    this.parts = CharacterParts.all,
  });

  final CharacterPose pose;

  /// The head, where it's painted.
  final Offset center;
  final double radius;

  /// With a line around everything, so it shows over light windows too.
  final bool outlined;

  /// With its cheeks, the light in its eyes and the little bubbles inside,
  /// which only blur it when it's small.
  final bool detailed;

  /// What of it is painted: apart, something goes between the two.
  final CharacterParts parts;

  static const _ink = Color(0xFF2A0D44);
  static const _outline = Color(0xFF5B1E8C);
  static const _outlineWidth = 0.055;

  /// Of a hand that shows whole.
  static const handRadius = 0.24;

  static const _body = RadialGradient(
    colors: [
      Color(0xFFFFFAFF),
      Color(0xFFE9C9FF),
      Color(0xFFBD7DF2),
      Color(0xFF8A44D2),
    ],
    stops: [0, 0.36, 0.72, 1],
  );
  static const _glow = RadialGradient(
    colors: [Color(0xA6FF8FE0), Color(0x73FF8FE0), Color(0x00FF8FE0)],
    stops: [0, 0.45, 1],
  );
  static const _rim = RadialGradient(
    colors: [Color(0x00FFC0F3), Color(0xC0FFC0F3), Color(0x59FFC0F3)],
    stops: [0.56, 0.74, 1],
  );
  static const _cheek = RadialGradient(
    colors: [Color(0x99FF62BD), Color(0x80FF62BD), Color(0x00FF62BD)],
    stops: [0, 0.5, 1],
  );
  static const _hand = RadialGradient(
    center: Alignment(-0.3, -0.35),
    radius: 0.7,
    colors: [Colors.white, Color(0xFFF4E2FF), Color(0xFFC799F0)],
    stops: [0, 0.55, 1],
  );

  /// The corners of the wave, from where it leaves the head to where it's
  /// back, and how round each one is: up, and almost flat.
  static const _up = [
    (Offset(-0.509, -0.881), 0.0),
    (Offset(-0.29, -2.11), 0.113),
    (Offset(-0.016, -0.875), 0.056),
    (Offset(0.156, -1.594), 0.081),
    (Offset(0.363, -0.844), 0.056),
    (Offset(0.516, -1.313), 0.072),
    (Offset(0.681, -0.753), 0.0),
  ];
  static const _flat = [
    (Offset(-0.509, -0.881), 0.0),
    (Offset(-0.281, -1.375), 0.094),
    (Offset(-0.047, -0.922), 0.05),
    (Offset(0.156, -1.281), 0.072),
    (Offset(0.375, -0.859), 0.05),
    (Offset(0.525, -1.109), 0.063),
    (Offset(0.681, -0.753), 0.0),
  ];

  /// The head and its wave, in one piece.
  static Path shape(CharacterPose pose) {
    double up(int corner) =>
        pose.wave *
        switch (corner) {
          1 => pose.peaks.$1,
          3 => pose.peaks.$2,
          5 => pose.peaks.$3,
          _ => 1,
        };
    final corners = [
      for (final (i, (at, round)) in _flat.indexed)
        (
          Offset.lerp(at, _up[i].$1, up(i))!,
          lerpDouble(round, _up[i].$2, up(i))!,
        ),
    ];
    // From the first corner and the last, the line to the head only touches
    // it: it goes on along the circle with no bump.
    double touches(Offset corner, int side) =>
        corner.direction + side * math.acos(1 / corner.distance);
    final from = touches(corners.first.$1, -1);
    final to = touches(corners.last.$1, 1);
    final points = [
      Offset.fromDirection(from),
      for (final (at, _) in corners) at,
      Offset.fromDirection(to),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final (i, (corner, round)) in corners.indexed) {
      final before = points[i] - corner;
      final after = points[i + 2] - corner;
      final half =
          math.acos(
            (before.dx * after.dx + before.dy * after.dy) /
                (before.distance * after.distance),
          ) /
          2;
      // How far from the corner it starts to turn.
      final turn = switch (i) {
        0 => before.distance,
        _ when i == corners.length - 1 => after.distance,
        _ => round / math.tan(half),
      };
      final start = corner + before / before.distance * turn;
      final end = corner + after / after.distance * turn;
      path
        ..lineTo(start.dx, start.dy)
        ..conicTo(corner.dx, corner.dy, end.dx, end.dy, math.sin(half));
    }
    path
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: 1),
        to,
        2 * math.pi - (to - from),
        false,
      )
      ..close();
    return path.transform(
      (Matrix4.diagonal3Values(
        pose.mirrored ? -1 : 1,
        1,
        1,
      )..rotateZ(pose.lean)).storage,
    );
  }

  /// How much smaller all is for its outline to end at the head's radius.
  double get _inside => outlined ? 1 - _outlineWidth : 1;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(radius);
    if (parts != CharacterParts.hands) {
      _paintBody(canvas);
      paintEyes(canvas);
    }
    if (parts != CharacterParts.head && pose.grip > 0) _paintHands(canvas);
    canvas.restore();
  }

  void _paintBody(Canvas canvas) {
    final all = shape(pose);
    Paint light(Gradient gradient, Offset at, double radius) => Paint()
      ..shader = gradient.createShader(
        Rect.fromCircle(center: at, radius: radius),
      );
    canvas
      ..save()
      ..scale(_inside);
    if (outlined) {
      canvas.drawPath(
        all,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * _outlineWidth / _inside
          ..strokeJoin = StrokeJoin.round
          ..color = _outline,
      );
    }
    canvas.save();
    if (pose.mirrored) canvas.scale(-1, 1);
    canvas.rotate(pose.lean);
    final upright = shape(CharacterPose(wave: pose.wave, peaks: pose.peaks));
    canvas
      ..drawPath(upright, light(_body, const Offset(-0.34, -0.53), 1.81))
      ..drawPath(upright, light(_glow, const Offset(0.16, 0.6), 0.85))
      ..drawPath(upright, light(_rim, const Offset(0.07, 0.07), 1.45));
    if (detailed) _paintBubbles(canvas);
    _paintWaveShine(canvas);
    canvas
      ..rotate(-pose.lean)
      ..drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 0.8),
        pose.shine - 0.3,
        0.6,
        false,
        _line(0.12, 0.95),
      )
      ..restore();
    if (detailed) _paintCheeks(canvas, all);
    canvas.restore();
  }

  static Paint _line(double width, double opacity) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..color = Colors.white.withValues(alpha: opacity);

  void _paintBubbles(Canvas canvas) {
    for (final (at, radius) in [
      (const Offset(0.64, -0.48), 0.078),
      (const Offset(0.78, -0.25), 0.047),
      (const Offset(0.44, -0.69), 0.041),
      (const Offset(-0.24, -1.0), 0.047),
      (const Offset(0.03, -0.77), 0.031),
    ]) {
      canvas
        ..drawCircle(
          at,
          radius,
          Paint()..color = Colors.white.withValues(alpha: 0.43),
        )
        ..drawCircle(at, radius, _line(0.022, 0.95));
    }
  }

  /// On its two tallest peaks; lying flat they are too small.
  void _paintWaveShine(Canvas canvas) {
    void shine(double up, Offset top, Offset bottom, double falls) {
      final down = Offset(0, falls * (1 - up));
      canvas.drawLine(
        top + down,
        Offset.lerp(bottom, top + down, 0.35 * (1 - up))!,
        _line(0.053, 0.85 * up.clamp(0, 1)),
      );
    }

    shine(
      pose.wave * pose.peaks.$1,
      const Offset(-0.325, -1.47),
      const Offset(-0.34, -1.2),
      0.35,
    );
    shine(
      pose.wave * pose.peaks.$2,
      const Offset(0.125, -1.27),
      const Offset(0.115, -1.1),
      0.15,
    );
  }

  void _paintHands(Canvas canvas) {
    for (final hand in [pose.hands.$1, pose.hands.$2]) {
      final all = Rect.fromCircle(center: hand, radius: handRadius * pose.grip);
      if (outlined) canvas.drawOval(all, Paint()..color = _outline);
      final inside = outlined
          ? all.deflate(math.min(_outlineWidth, all.width / 2))
          : all;
      canvas.drawOval(inside, Paint()..shader = _hand.createShader(all));
    }
  }

  /// Under the eyes, when it isn't holding on to anything.
  void _paintCheeks(Canvas canvas, Path head) {
    final size = (1 - pose.grip).clamp(0.0, 1.0);
    if (size == 0) return;
    canvas
      ..save()
      ..clipPath(head);
    for (final side in [-1, 1]) {
      final at = pose.eyes + Offset(0.56 * side, 0.27);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(0.17 * size, 0.1 * size)
        ..drawCircle(
          Offset.zero,
          1,
          Paint()
            ..shader = _cheek.createShader(
              Rect.fromCircle(center: Offset.zero, radius: 1),
            ),
        )
        ..restore();
    }
    canvas.restore();
  }

  /// The eyes alone. The canvas has the head at its origin, 1 big.
  void paintEyes(Canvas canvas) {
    final apart = 0.27 + 0.02 * pose.wide;
    for (final side in [-1, 1]) {
      final at = pose.eyes + Offset(apart * side, 0);
      if (pose.asleep > 0.6) {
        canvas.drawPath(
          Path()
            ..moveTo(at.dx - 0.15, at.dy)
            ..quadraticBezierTo(at.dx, at.dy + 0.17, at.dx + 0.15, at.dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.095
            ..strokeCap = StrokeCap.round
            ..color = _ink,
        );
        continue;
      }
      final open = 1 - pose.asleep;
      canvas.drawOval(
        Rect.fromCenter(
          center: at,
          width: 0.29 + 0.05 * pose.wide,
          height: (0.46 + 0.085 * pose.wide) * open,
        ),
        Paint()..color = _ink,
      );
      if (detailed) {
        canvas.drawCircle(
          at + Offset(-0.045, -0.1 * open),
          (0.052 + 0.013 * pose.wide) * open,
          Paint()..color = Colors.white,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CharacterPainter old) =>
      old.pose != pose ||
      old.center != center ||
      old.radius != radius ||
      old.outlined != outlined ||
      old.detailed != detailed ||
      old.parts != parts;
}

/// The character's head as the app's logo, [size] tall with its wave.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size});

  final double size;

  /// Of its height, in head radiuses: the wave over it, and all of it.
  static const _over = 1.68;
  static const _tall = _over + 1;

  @override
  Widget build(BuildContext context) {
    final radius = size / _tall;
    return CustomPaint(
      size: Size(radius * 2, size),
      painter: CharacterPainter(
        pose: const CharacterPose(),
        center: Offset(radius, radius * _over),
        radius: radius,
        outlined: false,
        detailed: false,
      ),
    );
  }
}
