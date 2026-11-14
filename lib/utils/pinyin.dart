// 频道搜索用的拼音匹配
//
// 支持三种输入：
//   - 汉字：直接子串匹配
//   - 全拼：yingshijufeng
//   - 首字母：ysjf

import 'package:lpinyin/lpinyin.dart';

// 汉字转全拼（小写、无声调、去分隔符）
String pinyinFull(String text) {
  try {
    return PinyinHelper.getPinyinE(
      text,
      separator: '',
      defPinyin: '',
      format: PinyinFormat.WITHOUT_TONE,
    ).toLowerCase();
  } catch (_) {
    return '';
  }
}

// 汉字转拼音首字母（小写）
String pinyinInitials(String text) {
  try {
    return PinyinHelper.getShortPinyin(text).toLowerCase();
  } catch (_) {
    return '';
  }
}

// 缓存的检索键，避免每次输入都重算
class SearchKey {
  final String name; // 原名小写
  final String full; // 全拼
  final String initials; // 首字母

  SearchKey._(this.name, this.full, this.initials);

  factory SearchKey.of(String name) {
    final lower = name.toLowerCase();
    return SearchKey._(lower, pinyinFull(name), pinyinInitials(name));
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.contains(q)) return true;
    if (full.contains(q)) return true;
    if (initials.contains(q)) return true;
    return false;
  }
}
