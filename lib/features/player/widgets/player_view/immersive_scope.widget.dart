// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:burbeat/core/platform/app_window.dart';
import 'package:burbeat/features/player/state/immersive.model.dart';
import 'package:burbeat/features/player/state/player_state.model.dart';

/// Gives [child] the [ImmersiveModel]: on with the player open on the whole
/// screen, and told of every touch of the mouse and the keyboard. With the
/// controls hidden the mouse's arrow is too, and a click only brings them
/// back.
class ImmersiveScope extends StatefulWidget {
  const ImmersiveScope({super.key, required this.child});

  final Widget child;

  @override
  State<ImmersiveScope> createState() => _ImmersiveScopeState();
}

class _ImmersiveScopeState extends State<ImmersiveScope> {
  final _immersive = ImmersiveModel();
  final _full = AppWindow.instance.isFullScreen;
  late final PlayerStateModel _player;

  @override
  void initState() {
    super.initState();
    _player = context.read<PlayerStateModel>()..addListener(_update);
    _full.addListener(_update);
    HardwareKeyboard.instance.addHandler(_onKey);
    _immersive.isBusy = () =>
        mounted && !(ModalRoute.of(context)?.isCurrent ?? true);
    _update();
  }

  void _update() => _immersive.setOn(
    _full.value && !_player.isMinimized && _player.currentFile != null,
  );

  bool _onKey(KeyEvent event) {
    _immersive.touched();
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _full.removeListener(_update);
    _player.removeListener(_update);
    _immersive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider<ImmersiveModel>.value(
        value: _immersive,
        child: Listener(
          onPointerHover: (e) => _immersive.mouseAt(e.position),
          onPointerMove: (e) => _immersive.mouseAt(e.position),
          onPointerSignal: (_) => _immersive.touched(),
          onPointerDown: (_) => _immersive.hold(),
          onPointerUp: (_) => _immersive.release(),
          onPointerCancel: (_) => _immersive.release(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              Selector<ImmersiveModel, bool>(
                selector: (_, immersive) => immersive.isHidden,
                builder: (_, hidden, _) => hidden
                    ? const MouseRegion(cursor: SystemMouseCursors.none)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
}

/// Fades out with the player's controls (see [ImmersiveModel]).
class ImmersiveFade extends StatelessWidget {
  const ImmersiveFade({super.key, required this.child});

  static const Duration duration = Duration(milliseconds: 250);

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: context.watch<ImmersiveModel?>()?.isHidden ?? false ? 0 : 1,
    duration: duration,
    child: child,
  );
}
