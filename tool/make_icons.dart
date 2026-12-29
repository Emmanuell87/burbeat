// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

// Draws the app's icons, with the same character as the app, over the ones
// in the project (Windows and Android):
//
//   flutter test tool/make_icons.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:burbeat/core/ui/character.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The icon is drawn 100 wide.
const _all = Rect.fromLTWH(0, 0, 100, 100);
const _sky = RadialGradient(
  center: Alignment(0, -0.16),
  radius: 0.7,
  colors: [Color(0xFFA24FE6), Color(0xFF6C25AB), Color(0xFF3C0C68)],
  stops: [0, 0.55, 1],
);
const _ledge = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF3A1160), Color(0xFF23083C), Color(0xFF19052C)],
  stops: [0, 0.35, 1],
);
const _ledgeTop = 74.0;

/// Peeking over the ledge, holding on to it.
const _head = Offset(50, 72);
const _radius = 32.0;
const _hands = (Offset(-1.03, 0.08), Offset(1.03, 0.08));
const _handsSize = 1.1;
const _peeking = CharacterPose(eyes: Offset(-0.02, -0.36), hands: _hands);

CharacterPainter _character(
  CharacterPose pose,
  Offset head,
  double radius, {
  bool detailed = true,
}) => CharacterPainter(
  pose: pose,
  center: head,
  radius: radius,
  outlined: false,
  detailed: detailed,
);

/// A soft round light, or shadow, of [color].
void _soft(Canvas canvas, Offset at, Size size, Color color) => canvas
  ..save()
  ..translate(at.dx, at.dy)
  ..scale(size.width / 2, size.height / 2)
  ..drawCircle(
    Offset.zero,
    1,
    Paint()
      ..shader = RadialGradient(
        colors: [color, color.withValues(alpha: 0)],
        stops: const [0.35, 1],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
  )
  ..restore();

/// The character behind the ledge, which goes [past] the icon's sides.
void _peek(Canvas canvas, {double past = 0, bool detailed = true}) {
  _soft(
    canvas,
    const Offset(50, 58),
    const Size(94, 86),
    const Color(0x66D58CFF),
  );
  _character(
    _peeking,
    _head,
    _radius,
    detailed: detailed,
  ).paint(canvas, _all.size);
  final ledge = Rect.fromLTRB(-past, _ledgeTop, 100 + past, 100 + past);
  canvas.drawRect(
    ledge,
    Paint()
      ..shader = _ledge.createShader(
        const Rect.fromLTRB(0, _ledgeTop, 100, 100),
      ),
  );
  canvas
    ..save()
    ..clipRect(ledge);
  for (final hand in [_hands.$1, _hands.$2]) {
    _soft(
      canvas,
      _head + hand * _radius + const Offset(0, 5),
      const Size(24, 14),
      const Color(0xB00D0218),
    );
  }
  canvas
    ..restore()
    ..save()
    ..clipPath(
      Path()
        ..addOval(_hand(_hands.$1))
        ..addOval(_hand(_hands.$2)),
    );
  _character(
    CharacterPose(eyes: _peeking.eyes, hands: _hands, grip: _handsSize),
    _head,
    _radius,
  ).paint(canvas, _all.size);
  canvas.restore();
}

Rect _hand(Offset at) => Rect.fromCircle(
  center: _head + at * _radius,
  radius: CharacterPainter.handRadius * _handsSize * _radius,
);

/// The whole icon, with round corners.
void _icon(Canvas canvas) {
  canvas
    ..clipRRect(RRect.fromRectAndRadius(_all, const Radius.circular(23)))
    ..drawRect(_all, Paint()..shader = _sky.createShader(_all));
  _peek(canvas);
}

/// At the smallest sizes, only the head, larger, to still recognize it.
void _smallIcon(Canvas canvas) {
  canvas
    ..clipRRect(RRect.fromRectAndRadius(_all, const Radius.circular(20)))
    ..drawRect(_all, Paint()..shader = _sky.createShader(_all));
  _character(
    const CharacterPose(eyes: Offset(0, -0.1)),
    const Offset(50, 78),
    42,
    detailed: false,
  ).paint(canvas, _all.size);
}

/// Android cuts the shape: its icon is 108 wide, 72 of them sure to show.
void _foreground(Canvas canvas) {
  canvas
    ..scale(100 / 108)
    ..translate(18 + 2, 18 + 2)
    ..scale(0.68);
  _peek(canvas, past: 40);
}

/// Of one color, for the status bar: the eyes are see-through.
void _silhouette(Canvas canvas) {
  const pose = CharacterPose();
  canvas
    ..translate(50, 62)
    ..scale(35)
    ..saveLayer(null, Paint())
    ..drawPath(
      CharacterPainter.shape(pose),
      Paint()..color = const Color(0xFFFFFFFF),
    )
    ..saveLayer(null, Paint()..blendMode = BlendMode.dstOut);
  _character(pose, Offset.zero, 1, detailed: false).paintEyes(canvas);
  canvas
    ..restore()
    ..restore();
}

Future<Uint8List> _png(void Function(Canvas) draw, int side) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(side / 100);
  draw(canvas);
  final image = await recorder.endRecording().toImage(side, side);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// A Windows icon with an image of each size.
Uint8List _ico(Map<int, Uint8List> images) {
  final head = ByteData(6 + 16 * images.length)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, images.length, Endian.little);
  var entry = 6;
  var at = head.lengthInBytes;
  for (final MapEntry(key: side, value: png) in images.entries) {
    head
      ..setUint8(entry, side == 256 ? 0 : side)
      ..setUint8(entry + 1, side == 256 ? 0 : side)
      ..setUint16(entry + 4, 1, Endian.little)
      ..setUint16(entry + 6, 32, Endian.little)
      ..setUint32(entry + 8, png.length, Endian.little)
      ..setUint32(entry + 12, at, Endian.little);
    entry += 16;
    at += png.length;
  }
  return (BytesBuilder()
        ..add(head.buffer.asUint8List())
        ..add([for (final png in images.values) ...png]))
      .toBytes();
}

void main() {
  testWidgets('icons', (tester) async {
    await tester.runAsync(() async {
      File('windows/runner/resources/app_icon.ico').writeAsBytesSync(
        _ico({
          for (final side in [16, 20, 24, 32, 40, 48, 64, 128, 256])
            side: await _png(side < 40 ? _smallIcon : _icon, side),
        }),
      );
      const res = 'android/app/src/main/res';
      for (final (density, scale) in [
        ('mdpi', 1.0),
        ('hdpi', 1.5),
        ('xhdpi', 2.0),
        ('xxhdpi', 3.0),
        ('xxxhdpi', 4.0),
      ]) {
        for (final (file, draw, side) in [
          ('mipmap-$density/ic_launcher.png', _icon, 48),
          ('mipmap-$density/ic_launcher_foreground.png', _foreground, 108),
          ('drawable-$density/ic_notification.png', _silhouette, 24),
        ]) {
          File('$res/$file')
            ..createSync(recursive: true)
            ..writeAsBytesSync(await _png(draw, (side * scale).round()));
        }
      }
    });
  });
}
