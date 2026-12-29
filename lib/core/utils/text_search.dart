// Copyright (C) 2025-2026 Emmanuell87
// SPDX-License-Identifier: GPL-3.0-only

/// Accented letters and their plain form, for [foldForSearch].
final Map<int, int> _plain = () {
  const src = 'áàäâãåéèëêíìïîóòöôõøúùüûñçÁÀÄÂÃÅÉÈËÊÍÌÏÎÓÒÖÔÕØÚÙÜÛÑÇ';
  const dst = 'aaaaaaeeeeiiiioooooouuuuncaaaaaaeeeeiiiioooooouuuunc';
  final srcR = src.runes.toList();
  final dstR = dst.runes.toList();
  return {for (var i = 0; i < srcR.length; i++) srcR[i]: dstR[i]};
}();

/// [s] lowercased and without accents, so filters and sorting treat
/// "Canción" and "cancion" alike.
String foldForSearch(String s) {
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().runes) {
    buf.writeCharCode(_plain[ch] ?? ch);
  }
  return buf.toString();
}

/// Whether a text has every word of [query], in any order and wherever they
/// are (see [foldForSearch]). Any text does when [query] is empty. Made once
/// for a whole list.
bool Function(String text) textMatcher(String query) {
  final words = foldForSearch(query).trim().split(RegExp(r'\s+'));
  return (text) {
    final folded = foldForSearch(text);
    return words.every(folded.contains);
  };
}
