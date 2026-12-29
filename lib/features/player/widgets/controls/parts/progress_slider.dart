// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../player_controls.widget.dart';

/// Thin, compact slider used under the transport controls.
/// - Millisecond precision for scrubbing
/// - Shows local drag value while scrubbing
/// - Seeks once on release (no live seek)
class _ProgressSlider extends StatefulWidget {
  const _ProgressSlider({required this.state, required this.colors});

  final PlayerStateModel state;
  final CustomColors colors;

  @override
  State<_ProgressSlider> createState() => _ProgressSliderState();
}

class _ProgressSliderState extends State<_ProgressSlider> {
  bool _isScrubbing = false;
  double? _dragValueMs; // temporary value while dragging (ms)

  // Hover (desktop/web only)
  bool _hovering = false;
  double _hoverX = 0; // local x within the slider parentBox
  double _hoverMs = 0; // time at hover x (ms)

  // Access the slider's render box to get the precise track rect
  final GlobalKey _sliderKey = GlobalKey();

  bool get _hoverSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  Widget build(BuildContext context) {
    final maxMs = widget.state.duration.inMilliseconds
        .clamp(1, 1 << 31)
        .toDouble();

    final currentMs = widget.state.position.inMilliseconds.toDouble().clamp(
      0,
      maxMs,
    );
    final double sliderValue =
        ((_isScrubbing && _dragValueMs != null) ? _dragValueMs! : currentMs)
            .clamp(0.0, maxMs)
            .toDouble();

    final leftDur = Duration(milliseconds: sliderValue.round());
    final rightDur = widget.state.duration;
    final colors = widget.colors;
    final bool highlight = _hovering || _isScrubbing;

    // Compact times: each box is as wide as the longest time this track can
    // show (e.g. "0:00" vs "1:00:00"), so the track gets the rest and the
    // labels don't jitter as digits change (tabular figures).
    final timeStyle = TextStyle(
      fontSize: AppTextSize.tiny,
      color: widget.colors.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final timeW = _timeLabelWidth(rightDur, timeStyle);
    const timeGap = 2.0;

    // Optical centering: a text box reserves room for accents above and
    // descenders below; digits have neither, so they look low next to the
    // track even when the box is centered. Lift them slightly.
    Widget time(String text, TextAlign align) => Transform.translate(
      offset: const Offset(0, -1),
      child: SizedBox(
        width: timeW,
        child: Text(text, textAlign: align, style: timeStyle),
      ),
    );

    return _StyledSliderTheme(
      colors: colors,
      highlight: highlight,
      // Track close to the times (default inset is 12px per side); just
      // enough for the hover thumb at the ends.
      trackInset: 4,
      // Spotify-style preview of where a click would jump to.
      hoverFraction: (_hovering && !_isScrubbing && maxMs > 0)
          ? (_hoverMs / maxMs).clamp(0.0, 1.0)
          : null,
      child: Row(
        children: [
          time(formatTimestamp(leftDur), TextAlign.right),
          const SizedBox(width: timeGap),

          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return MouseRegion(
                  onEnter: (_) {
                    if (_hoverSupported) setState(() => _hovering = true);
                  },
                  onExit: (_) {
                    if (_hoverSupported) setState(() => _hovering = false);
                  },
                  onHover: (event) {
                    if (!_hoverSupported) return;

                    final sliderCtx = _sliderKey.currentContext;
                    final box = sliderCtx?.findRenderObject() as RenderBox?;
                    if (box == null) return;

                    final sliderTheme = SliderTheme.of(sliderCtx!);
                    final trackShape = sliderTheme.trackShape!;
                    final trackRect = trackShape.getPreferredRect(
                      parentBox: box,
                      offset: Offset.zero,
                      sliderTheme: sliderTheme,
                      isEnabled: true,
                      isDiscrete: false,
                    );

                    final local = box.globalToLocal(event.position);

                    // Strict in-track detection; small vertical tolerance avoids flicker
                    final vPad = 3.0;
                    final insideX =
                        local.dx >= trackRect.left &&
                        local.dx <= trackRect.right;
                    final insideY =
                        local.dy >= (trackRect.top - vPad) &&
                        local.dy <= (trackRect.bottom + vPad);
                    final inside = insideX && insideY;

                    if (!inside) {
                      if (_hovering) setState(() => _hovering = false);
                      return;
                    }

                    final clampedX = local.dx.clamp(
                      trackRect.left,
                      trackRect.right,
                    );
                    final ratio =
                        ((clampedX - trackRect.left) / trackRect.width).clamp(
                          0.0,
                          1.0,
                        );
                    final ms = ratio * maxMs;

                    setState(() {
                      _hovering = true;
                      _hoverX = clampedX;
                      _hoverMs = ms;
                    });
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      KeyboardSliderWrapper(
                        value: sliderValue,
                        min: 0.0,
                        max: maxMs,
                        step: 1000,
                        fastStep: 5000,
                        enableGlobalFastArrows: true,
                        onChanged: (ms) {
                          setState(() {
                            _isScrubbing = false;
                            _dragValueMs = ms;
                          });
                          widget.state.seek(Duration(milliseconds: ms.round()));
                        },
                        child:
                            // The slider fills the stack; the key provides its render box
                            Slider(
                              key: _sliderKey,
                              min: 0,
                              max: maxMs,
                              value: sliderValue,
                              onChangeStart: (v) {
                                setState(() {
                                  _isScrubbing = true;
                                  _dragValueMs = v;
                                });
                              },
                              onChanged: (v) {
                                if (_isScrubbing) {
                                  setState(() => _dragValueMs = v);
                                }
                              },
                              onChangeEnd: (v) async {
                                setState(() {
                                  _isScrubbing = false;
                                  _dragValueMs = null;
                                });
                                await widget.state.seek(
                                  Duration(milliseconds: v.round()),
                                );
                              },
                            ),
                      ),

                      if (_hoverSupported && _hovering)
                        Builder(
                          builder: (context) {
                            // Recompute track rect and center the label on _hoverX
                            final sliderCtx = _sliderKey.currentContext;
                            final parentBox =
                                sliderCtx?.findRenderObject() as RenderBox?;
                            if (parentBox == null) {
                              return const SizedBox.shrink();
                            }

                            final sliderTheme = SliderTheme.of(sliderCtx!);
                            final trackShape = sliderTheme.trackShape!;
                            final trackRect = trackShape.getPreferredRect(
                              parentBox: parentBox,
                              offset: Offset.zero,
                              sliderTheme: sliderTheme,
                              isEnabled: true,
                              isDiscrete: false,
                            );

                            final label = formatTimestamp(
                              Duration(milliseconds: _hoverMs.round()),
                            );

                            // Centered over the cursor, a few px above the
                            // track; kept inside the slider's bounds.
                            final labelSize = _HoverTimeLabel.sizeOf(label);
                            final maxLeft = math.max(
                              0.0,
                              parentBox.size.width - labelSize.width,
                            );
                            final left = (_hoverX - labelSize.width / 2).clamp(
                              0.0,
                              maxLeft,
                            );
                            final top = trackRect.top - labelSize.height - 8;

                            return Positioned(
                              left: left,
                              top: top,
                              child: IgnorePointer(
                                ignoring: true,
                                child: _HoverTimeLabel(label),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ),

          const SizedBox(width: timeGap),
          time(formatTimestamp(rightDur), TextAlign.left),
        ],
      ),
    );
  }

  /// Width of the widest time label for a track of [duration] ("0:00",
  /// "00:00" or "0:00:00" shape), measured with every digit as "0".
  static double _timeLabelWidth(Duration duration, TextStyle style) {
    final shape = formatTimestamp(duration).replaceAll(RegExp(r'\d'), '0');
    final tp = TextPainter(
      text: TextSpan(text: shape, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return tp.width.ceilToDouble() + 2;
  }
}
