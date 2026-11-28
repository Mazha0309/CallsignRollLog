import 'package:lpinyin/lpinyin.dart';

class PinyinResult {
  final String pinyin;
  final String abbreviation;

  const PinyinResult({required this.pinyin, required this.abbreviation});
}

/// One matchable character of an entry: the raw character, its full pinyin
/// (or the character itself for Latin/digits) and the leading initial.
class PinyinUnit {
  const PinyinUnit({required this.text, required this.pinyin});

  final String text;
  final String pinyin;

  String get initial => pinyin.isEmpty ? '' : pinyin.substring(0, 1);
}

class DictionaryPinyinHelper {
  static final RegExp _hanChar = RegExp(r'[\u3400-\u9fff\uf900-\ufaff]');
  static final RegExp _separatorChar =
      RegExp(r"[\s_\-‐‑‒–—'’，。、,.()（）\[\]{}【】/\\]");
  static final Map<String, List<PinyinUnit>> _unitCache = {};

  /// Splits an entry into matchable units for mixed Chinese/pinyin input.
  /// Cached because the autocomplete calls this for every entry on each
  /// mixed query.
  static List<PinyinUnit> units(String raw) {
    final cached = _unitCache[raw];
    if (cached != null) return cached;
    final built = _buildUnits(raw);
    if (_unitCache.length >= 4096) _unitCache.clear();
    _unitCache[raw] = built;
    return built;
  }

  static List<PinyinUnit> _buildUnits(String raw) {
    final units = <PinyinUnit>[];
    for (final rune in raw.runes) {
      final char = String.fromCharCode(rune);
      if (_separatorChar.hasMatch(char)) continue;
      final lower = char.toLowerCase();
      final pinyin = _hanChar.hasMatch(char)
          ? PinyinHelper.getPinyinE(
              char,
              separator: '',
              format: PinyinFormat.WITHOUT_TONE,
            ).toLowerCase()
          : lower;
      units.add(
        PinyinUnit(
          text: lower,
          pinyin: pinyin.isEmpty ? lower : pinyin,
        ),
      );
    }
    return units;
  }

  static PinyinResult generate(String raw) {
    if (raw.trim().isEmpty) {
      return const PinyinResult(pinyin: '', abbreviation: '');
    }

    try {
      final tokens = raw.trim().split(RegExp(r'\s+'));

      final pinyinParts = <String>[];
      final abbreviationParts = <String>[];

      for (final token in tokens) {
        final pinyin = PinyinHelper.getPinyinE(
          token,
          separator: '',
          format: PinyinFormat.WITHOUT_TONE,
        ).toLowerCase();
        pinyinParts.add(pinyin);

        final abbreviation = PinyinHelper.getShortPinyin(
          token,
        ).toLowerCase().replaceAll(RegExp(r'[\s-]'), '');
        abbreviationParts.add(abbreviation);
      }

      return PinyinResult(
        pinyin: pinyinParts.join(' '),
        abbreviation: abbreviationParts.join(),
      );
    } catch (_) {
      final fallbackPinyin = raw.toLowerCase();
      final fallbackAbbreviation = raw.toLowerCase().replaceAll(
            RegExp(r'\s+'),
            '',
          );
      return PinyinResult(
        pinyin: fallbackPinyin,
        abbreviation: fallbackAbbreviation,
      );
    }
  }
}
