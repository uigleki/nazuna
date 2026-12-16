class LyricLine {
  const LyricLine(this.time, this.text);

  /// Null in untimed lyrics.
  final Duration? time;
  final String text;
}

class Lyrics {
  const Lyrics(this.lines, {required this.timed});

  final List<LyricLine> lines;
  final bool timed;

  /// The last line that has started at [position], or -1 before the first.
  int lineAt(Duration position) {
    var low = 0;
    var high = lines.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (lines[mid].time! <= position) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low - 1;
  }

  static final _stamp = RegExp(r'\[(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\]');
  static final _wordStamp = RegExp(r'<\d+:\d{1,2}(?:[.:]\d{1,3})?>');
  static final _offset = RegExp(
    r'^\[offset:\s*([+-]?\d+)\s*\]',
    multiLine: true,
  );
  static final _header = RegExp(r'^\[[a-zA-Z#]+:.*\]$');

  /// Reads LRC text, or plain text when it holds no timestamps. Returns null
  /// when there is nothing to show.
  static Lyrics? parse(String? text) {
    if (text == null) return null;
    final rows = text.replaceAll('﻿', '').split(RegExp(r'\r\n|\r|\n'));
    // A positive offset makes the lyrics appear sooner.
    final offset = int.tryParse(_offset.firstMatch(text)?[1] ?? '') ?? 0;
    final timed = <(int, int, String)>[];
    for (final row in rows) {
      final trimmed = row.trim();
      var at = 0;
      final times = <int>[];
      for (
        var match = _stamp.matchAsPrefix(trimmed, at);
        match != null;
        match = _stamp.matchAsPrefix(trimmed, at)
      ) {
        final fraction = (match[3] ?? '').padRight(3, '0');
        final ms =
            int.parse(match[1]!) * 60000 +
            int.parse(match[2]!) * 1000 +
            int.parse(fraction);
        times.add(ms - offset < 0 ? 0 : ms - offset);
        at = match.end;
      }
      final line = trimmed.substring(at).replaceAll(_wordStamp, '').trim();
      for (final time in times) {
        timed.add((time, timed.length, line));
      }
    }
    if (timed.isNotEmpty) {
      timed.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      // Lines sharing a timestamp are the original and its translation.
      final lines = <LyricLine>[];
      for (final (ms, _, line) in timed) {
        final time = Duration(milliseconds: ms);
        if (lines.isNotEmpty && lines.last.time == time) {
          final before = lines.removeLast().text;
          lines.add(
            LyricLine(
              time,
              [before, line].where((t) => t.isNotEmpty).join('\n'),
            ),
          );
        } else {
          lines.add(LyricLine(time, line));
        }
      }
      if (lines.any((line) => line.text.isNotEmpty)) {
        return Lyrics(lines, timed: true);
      }
      return null;
    }
    final plain = [
      for (final row in rows)
        if (!_header.hasMatch(row.trim())) LyricLine(null, row.trimRight()),
    ];
    while (plain.isNotEmpty && plain.first.text.isEmpty) {
      plain.removeAt(0);
    }
    while (plain.isNotEmpty && plain.last.text.isEmpty) {
      plain.removeLast();
    }
    return plain.isEmpty ? null : Lyrics(plain, timed: false);
  }
}
