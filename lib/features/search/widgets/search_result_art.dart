// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../library/widgets/song_tile.dart';

/// Artwork of a search result, from the web (or a file saved on the device:
/// a streamed song's): the placeholder while it loads and if it fails. A
/// failed load from the web (a weak connection) is tried once more.
class SearchResultArt extends StatefulWidget {
  const SearchResultArt({super.key, required this.url, required this.size});

  final String? url;

  /// Side of the square, placeholder included.
  final double size;

  @override
  State<SearchResultArt> createState() => _SearchResultArtState();
}

class _SearchResultArtState extends State<SearchResultArt> {
  static const Duration _retryDelay = Duration(seconds: 2);

  Timer? _retry;
  bool _retried = false;

  @override
  void didUpdateWidget(SearchResultArt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url == widget.url) return;
    _retry?.cancel();
    _retry = null;
    _retried = false;
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  void _scheduleRetry() {
    if (_retried || _retry != null) return;
    _retry = Timer(_retryDelay, () {
      setState(() {
        _retry = null;
        _retried = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    final placeholder = SongArtPlaceholder(size: widget.size);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: url == null
          ? placeholder
          : !url.startsWith('http')
          ? Image.file(
              File(url),
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            )
          : Image.network(
              url,
              // A new key loads the image again.
              key: ValueKey((url, _retried)),
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              frameBuilder: (_, child, frame, sync) =>
                  sync || frame != null ? child : placeholder,
              errorBuilder: (_, _, _) {
                _scheduleRetry();
                return placeholder;
              },
            ),
    );
  }
}
