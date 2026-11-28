import 'package:openlogtool/utils/dictionary_pinyin_helper.dart';

/// Ordered by match strength so fuzzy initials never displace a literal hit.
enum DictionaryMatchKind { subsequence, substring, prefix, exact }

class DictionaryMatch {
  const DictionaryMatch(this.kind, this.score, {this.rawExact = false});

  final DictionaryMatchKind kind;
  final int score;

  /// True only when the query equals the entry text itself, not merely its
  /// pinyin or initials. Used to keep a fully typed entry at the top.
  final bool rawExact;
}

final _searchSeparators = RegExp(r"[\s_\-‐‑‒–—'’]+");
final _initialsQuery = RegExp(r'^[a-z0-9]+$');
final _hanQuery = RegExp(r'[\u3400-\u9fff\uf900-\ufaff]');
final _latinQuery = RegExp(r'[a-z0-9]');

String _compact(String value) =>
    value.trim().toLowerCase().replaceAll(_searchSeparators, '');

/// Literal text/full-pinyin matches plus ordered, bounded initials matching.
///
/// Only initials use subsequences: matching arbitrary letters across full
/// pinyin would make unrelated long entries match nearly every short query.
/// A query that mixes Chinese and Latin is aligned per character, so
/// `彭埠daq`, `pengbu大q` and `pengbu大桥` all reach the same entry.
DictionaryMatch? matchDictionaryText({
  required String query,
  required String raw,
  required String pinyin,
  required String abbreviation,
}) {
  final needle = _compact(query);
  if (needle.isEmpty) return null;
  DictionaryMatch? best;
  var rawExact = false;
  void consider(String value, int weight, {bool rawField = false}) {
    final text = _compact(value);
    final index = text.indexOf(needle);
    if (index < 0) return;
    final kind = text == needle
        ? DictionaryMatchKind.exact
        : index == 0
            ? DictionaryMatchKind.prefix
            : DictionaryMatchKind.substring;
    if (rawField && kind == DictionaryMatchKind.exact) rawExact = true;
    final candidate = DictionaryMatch(
      kind,
      weight * 100 - index.clamp(0, 99),
    );
    if (best == null ||
        candidate.kind.index > best!.kind.index ||
        (candidate.kind == best!.kind && candidate.score > best!.score)) {
      best = candidate;
    }
  }

  consider(raw, 2, rawField: true);
  consider(pinyin, 1);
  consider(abbreviation, 3);
  if (best != null) {
    return DictionaryMatch(best!.kind, best!.score, rawExact: rawExact);
  }

  if (_hanQuery.hasMatch(needle) && _latinQuery.hasMatch(needle)) {
    return _matchMixed(needle, raw)
        ? const DictionaryMatch(DictionaryMatchKind.substring, 150)
        : null;
  }
  if (needle.length < 2 || !_initialsQuery.hasMatch(needle)) return null;
  final initials = _compact(abbreviation);
  if (needle.length > initials.length) return null;

  // Keep the latest start for each matched prefix: O(entry * query), without
  // recursive/backtracking work even for long entries with repeated initials.
  final starts = List<int>.filled(needle.length, -1);
  int? closestSpan;
  for (var position = 0; position < initials.length; position++) {
    for (var index = needle.length - 1; index >= 0; index--) {
      if (initials.codeUnitAt(position) != needle.codeUnitAt(index)) continue;
      if (index == 0) {
        starts[0] = position;
      } else if (starts[index - 1] >= 0) {
        starts[index] = starts[index - 1];
      }
      if (index == needle.length - 1 && starts[index] >= 0) {
        final span = position - starts[index] + 1;
        if (closestSpan == null || span < closestSpan) closestSpan = span;
      }
    }
  }
  // A short query should not match scattered initials across an entire essay.
  if (closestSpan == null || closestSpan > needle.length * 4) return null;
  return DictionaryMatch(
    DictionaryMatchKind.subsequence,
    100 - (closestSpan - needle.length),
  );
}

/// Aligns alternating Chinese and Latin query segments against per-character
/// units. State is (query index, unit index, pinyin offset, skipped units).
bool _matchMixed(String needle, String raw) {
  final units = DictionaryPinyinHelper.units(raw);
  if (units.isEmpty) return false;
  final memo = <int>{};
  final maxSkip = needle.length * 4;

  bool match(int qi, int ui, int offset, int skipped) {
    if (qi >= needle.length) return true;
    if (ui >= units.length || skipped > maxSkip) return false;
    final offsetKey = offset < 15 ? offset : 15;
    final skipKey = skipped < 63 ? skipped : 63;
    final key =
        (((qi * (units.length + 1) + ui) * 16 + offsetKey) * 64) + skipKey;
    if (!memo.add(key)) return false;

    final unit = units[ui];
    final char = needle[qi];

    // Finish the current syllable before moving to the next query segment.
    if (offset > 0 && match(qi, ui + 1, 0, skipped)) return true;

    if (_hanQuery.hasMatch(char)) {
      if (char == unit.text) return match(qi + 1, ui + 1, 0, skipped);
      // Keep Chinese alignment precise; only Latin/digit units may be skipped.
      if (_hanQuery.hasMatch(unit.text)) return false;
      return match(qi, ui + 1, 0, skipped + 1);
    }

    if (offset == 0 && unit.text == char) {
      if (match(qi + 1, ui + 1, 0, skipped)) return true;
    }
    if (offset < unit.pinyin.length && unit.pinyin[offset] == char) {
      if (match(qi + 1, ui, offset + 1, skipped)) return true;
    }
    if (offset == 0) {
      // Substring semantics: a Latin run may start inside a syllable.
      for (var start = 1; start < unit.pinyin.length; start++) {
        if (unit.pinyin[start] == char &&
            match(qi + 1, ui, start + 1, skipped)) {
          return true;
        }
      }
    }
    return match(qi, ui + 1, 0, skipped + 1);
  }

  for (var start = 0; start < units.length; start++) {
    final unit = units[start];
    final first = needle[0];
    final canStart = _hanQuery.hasMatch(first)
        ? unit.text == first
        : unit.text == first || unit.pinyin.contains(first);
    if (canStart && match(0, start, 0, 0)) return true;
  }
  return false;
}
