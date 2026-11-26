class Candidate {
  final DateTime start;
  final bool hasTime;
  final String snippet;
  Candidate(this.start, this.hasTime, this.snippet);
}

const _months = {'jan': 0, 'feb': 1, 'mar': 2, 'apr': 3, 'may': 4, 'jun': 5, 'jul': 6, 'aug': 7, 'sep': 8, 'oct': 9, 'nov': 10, 'dec': 11};
const _tz = {'UTC': 0, 'GMT': 0, 'EST': -300, 'EDT': -240, 'CST': -360, 'CDT': -300, 'MST': -420, 'MDT': -360, 'PST': -480, 'PDT': -420,
  'CET': 60, 'CEST': 120, 'EAT': 180, 'CAT': 120, 'WAT': 60, 'IST': 330, 'BST': 60};
const _mAlt = 'january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec';
const _wd = r'(?:(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?,?\s+)?';

class _D { final int i, e; final int? y; final int mo, d; _D(this.i, this.e, this.y, this.mo, this.d); }
class _T { final int i, e, h, min; final int? tz; _T(this.i, this.e, this.h, this.min, this.tz); }

int _mNum(String s) => _months[s.substring(0, 3).toLowerCase()]!;

List<Candidate> parseText(String text, {DateTime? now}) {
  now ??= DateTime.now();
  final dates = <_D>[];
  final times = <_T>[];

  void addDate(Match m, int? y, int mo, int d) {
    if (d >= 1 && d <= 31) dates.add(_D(m.start, m.end, y, mo, d));
  }

  for (final m in RegExp('\\b$_wd($_mAlt)\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?\\b', caseSensitive: false).allMatches(text)) {
    addDate(m, m[3] != null ? int.parse(m[3]!) : null, _mNum(m[1]!), int.parse(m[2]!));
  }
  for (final m in RegExp('\\b$_wd(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($_mAlt)\\.?(?:,?\\s+(\\d{4}))?\\b', caseSensitive: false).allMatches(text)) {
    addDate(m, m[3] != null ? int.parse(m[3]!) : null, _mNum(m[2]!), int.parse(m[1]!));
  }
  for (final m in RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b').allMatches(text)) {
    addDate(m, int.parse(m[1]!), int.parse(m[2]!) - 1, int.parse(m[3]!));
  }

  int? tzAfter(int end) {
    final s = text.substring(end, (end + 10).clamp(0, text.length));
    final t = RegExp(r'^\s*\(?([A-Z]{2,4})\b').firstMatch(s);
    return t != null ? _tz[t[1]] : null;
  }

  final seen12 = <int>{};
  for (final m in RegExp(r'\b(\d{1,2})(?::(\d{2}))?\s?([ap])\.?m\b\.?', caseSensitive: false).allMatches(text)) {
    final h12 = int.parse(m[1]!);
    if (h12 < 1 || h12 > 12) continue;
    final h = (h12 % 12) + (m[3]!.toLowerCase() == 'p' ? 12 : 0);
    seen12.add(m.start);
    times.add(_T(m.start, m.end, h, int.parse(m[2] ?? '0'), tzAfter(m.end)));
  }
  for (final m in RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b').allMatches(text)) {
    if (seen12.contains(m.start)) continue;
    times.add(_T(m.start, m.end, int.parse(m[1]!), int.parse(m[2]!), tzAfter(m.end)));
  }

  final today = DateTime(now.year, now.month, now.day);
  final out = <int, (Candidate, int)>{};
  for (final d in dates) {
    var y = d.y ?? now.year;
    if (d.y == null && DateTime(y, d.mo + 1, d.d).isBefore(today)) y++;
    _T? best;
    var bestDist = 150;
    for (final t in times) {
      final dist = t.i >= d.e ? t.i - d.e : (d.i >= t.e ? d.i - t.e : 0);
      if (dist < bestDist) { best = t; bestDist = dist; }
    }
    DateTime start;
    if (best != null) {
      start = best.tz != null
          ? DateTime.utc(y, d.mo + 1, d.d, best.h, best.min).subtract(Duration(minutes: best.tz!)).toLocal()
          : DateTime(y, d.mo + 1, d.d, best.h, best.min);
    } else {
      start = DateTime(y, d.mo + 1, d.d, 9, 0);
    }
    final snip = text.substring((d.i - 30).clamp(0, text.length), (d.e + 40).clamp(0, text.length)).replaceAll(RegExp(r'\s+'), ' ').trim();
    out.putIfAbsent(start.millisecondsSinceEpoch, () => (Candidate(start, best != null, snip), d.i));
  }
  final list = out.values.toList()
    ..sort((a, b) {
      final t = (b.$1.hasTime ? 1 : 0) - (a.$1.hasTime ? 1 : 0);
      return t != 0 ? t : a.$2 - b.$2;
    });
  return list.take(5).map((e) => e.$1).toList();
}
