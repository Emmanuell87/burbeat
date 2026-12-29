// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

part of '../player_controls.widget.dart';

/// Compact volume control (0.0–1.0) that reuses the same slider styling.
class _VolumeControl extends StatefulWidget {
  const _VolumeControl({required this.state, required this.colors});

  final PlayerStateModel state;
  final CustomColors colors;

  @override
  State<_VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<_VolumeControl> {
  double? _drag; // local value while scrubbing
  bool _hovering = false; // for highlight
  bool _scrubbing = false;

  bool get _hoverSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS;

  double get _volNow {
    final v = widget.state.volume;
    return (_drag ?? v).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final highlight = _scrubbing || _hovering;

    const iconSize = AppIconSize.small;
    const btnSize = AppIconSize.small + 4;
    // The icon and the bar as in the miniplayer (picked by the user): close
    // enough to read as one, and the thumb at zero doesn't touch the icon.
    const inset = 6.0;
    // Grows linearly with the window between the two sizes the user picked:
    // a track of 48px at the 720px minimum window and of 96px maximized at
    // 1920px; clamped outside that range.
    const minW = 48.0 + 2 * inset, maxW = 96.0 + 2 * inset;
    const minWindow = 720.0, maxWindow = 1920.0;
    final t =
        ((MediaQuery.sizeOf(context).width - minWindow) /
                (maxWindow - minWindow))
            .clamp(0.0, 1.0);
    final sliderW = minW + (maxW - minW) * t;
    const nudgeX = -2.0;

    return MouseRegion(
      onEnter: (_) {
        if (_hoverSupported) setState(() => _hovering = true);
      },
      onExit: (_) {
        if (_hoverSupported) setState(() => _hovering = false);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Farther from the button before it than from its bar.
          const SizedBox(width: 8),
          SizedBox.square(
            dimension: btnSize,
            child: IconButton(
              tooltip: _volNow <= 0.0001 ? tr.unmute : tr.mute,
              icon: Icon(
                volumeIcon(_volNow),
                size: iconSize,
                color: c.textPrimary,
              ),
              iconSize: iconSize,
              onPressed: () async {
                await widget.state.toggleMute();
              },
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              style: IconButton.styleFrom(
                foregroundColor: c.textPrimary,
                shape: const CircleBorder(),
                padding: EdgeInsets.zero,
              ),
            ),
          ),

          Transform.translate(
            offset: const Offset(nudgeX, 0),
            child: SizedBox(
              width: sliderW,
              child: _StyledSliderTheme(
                colors: c,
                highlight: highlight,
                thumbRadius: 5,
                trackInset: inset,
                glow: false,
                child: KeyboardSliderWrapper(
                  value: _volNow,
                  min: 0.0,
                  max: 1.0,
                  step: 0.02,
                  fastStep: 0.10,
                  onChanged: (v) {
                    setState(() => _drag = v);
                    widget.state.setVolume(v);
                  },
                  child: Slider(
                    min: 0.0,
                    max: 1.0,
                    value: _volNow,
                    onChangeStart: (v) {
                      setState(() {
                        _scrubbing = true;
                        _drag = v;
                      });
                      widget.state.beginVolumeGesture(widget.state.volume);
                    },
                    onChanged: (v) {
                      setState(() => _drag = v);
                      widget.state.setVolume(v);
                    },
                    onChangeEnd: (v) async {
                      setState(() {
                        _scrubbing = false;
                        _drag = null;
                      });
                      widget.state.endVolumeGesture(v);
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
