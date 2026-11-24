import 'package:flutter/foundation.dart';

/// Prints one aligned log line, e.g.
/// `[SEARCH] 10:41:02.120  #3 →  q="pas"         delay=2140 ms`
void logSearch(int id, String arrow, String query, String rest, {String? tag}) {
  final filter = (tag == null ? 'q="$query"' : 'tag="$tag"').padRight(14);
  debugPrint('[SEARCH] ${_time()}  #$id $arrow  $filter $rest');
}

void logTags(String arrow, String text) {
  debugPrint('[TAGS] ${_time()}  $arrow  $text');
}

String _time() {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}'
      '.${now.millisecond.toString().padLeft(3, '0')}';
}

/// 1 výsledok, 2–4 výsledky, 0 / 5+ výsledkov
String countResults(int n) {
  if (n == 1) return '1 výsledok';
  if (n >= 2 && n <= 4) return '$n výsledky';
  return '$n výsledkov';
}
