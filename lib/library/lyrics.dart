import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/gbk.dart';

import 'utf16.dart';

/// The text of a lyrics file.
/// Older Chinese ones are often in GBK, which nothing in the file says.
String decodeLyrics(Uint8List bytes) {
  if (decodeUtf16(bytes) case final text?) return text;
  final text = utf8.decode(bytes, allowMalformed: true);
  var broken = 0;
  var whole = 0;
  for (final rune in text.runes) {
    if (rune == unicodeReplacementCharacterRune) {
      broken++;
    } else if (rune >= 0x80) {
      whole++;
    }
  }
  // UTF-8 with a few damaged bytes and Western text often pass for GBK too.
  if (broken <= whole || !_mostlyPairs(bytes)) return text;
  try {
    return gbk.decode(bytes);
  } on FormatException {
    return text;
  }
}

/// Whether most bytes beyond ASCII come in twos, as in Chinese, and not alone between letters, as in the code pages of the West.
bool _mostlyPairs(Uint8List bytes) {
  var pairs = 0;
  var alone = 0;
  for (var i = 0; i < bytes.length; i++) {
    if (bytes[i] < 0x80) continue;
    if (i + 1 < bytes.length && bytes[i + 1] >= 0x80) {
      pairs++;
      i++;
    } else {
      alone++;
    }
  }
  return pairs > alone;
}

/// Everything in a line before [at] has been sung by [time].
typedef LyricMark = ({Duration time, int at});

class LyricLine {
  const LyricLine(this.time, this.text, [this.marks = const []]);

  /// Null in untimed lyrics.
  final Duration? time;

  /// Holds its translation after a newline.
  final String text;

  /// When each word is sung, in order from the start of the line to the end of its last word.
  /// Empty when only the line has a time.
  final List<LyricMark> marks;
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
  static final _wordStamp = RegExp(
    r'[<\[](\d+):(\d{1,2})(?:[.:](\d{1,3}))?[>\]]',
  );
  static final _offset = RegExp(
    r'^\[offset:\s*([+-]?\d{1,9})\s*\]',
    multiLine: true,
  );
  static final _header = RegExp(r'^\[[a-zA-Z#]+:.*\]$');

  /// Reads LRC text, or plain text when it holds no timestamps.
  /// Returns null when there is nothing to show.
  static Lyrics? parse(String? text) {
    if (text == null) return null;
    final rows = text.replaceAll('﻿', '').split(RegExp(r'\r\n|\r|\n'));
    // A positive offset makes the lyrics appear sooner
    final offset = int.tryParse(_offset.firstMatch(text)?[1] ?? '') ?? 0;
    // Null for a time no song has, which may not even fit a number
    int? msOf(Match match) {
      if (match[1]!.length > 5) return null;
      final ms =
          int.parse(match[1]!) * 60000 +
          int.parse(match[2]!) * 1000 +
          int.parse((match[3] ?? '').padRight(3, '0'));
      return ms < offset ? 0 : ms - offset;
    }

    final timed = <(int, int, String, List<(int, int)>)>[];
    for (final row in rows) {
      final trimmed = row.trim();
      var at = 0;
      final times = <int>[];
      for (
        var match = _stamp.matchAsPrefix(trimmed, at);
        match != null;
        match = _stamp.matchAsPrefix(trimmed, at)
      ) {
        if (msOf(match) case final ms?) times.add(ms);
        at = match.end;
      }
      if (times.isEmpty) continue;
      final (line, marks) = _words(trimmed.substring(at), msOf);
      // The words are timed for one of the times the line is sung at
      final sung = marks.isEmpty
          ? 0
          : times.reduce(
              (a, b) => (b - marks.first.$1).abs() < (a - marks.first.$1).abs()
                  ? b
                  : a,
            );
      for (final time in times) {
        timed.add((
          time,
          timed.length,
          line,
          [for (final (ms, at) in marks) (ms + time - sung, at)],
        ));
      }
    }
    if (timed.isNotEmpty) {
      timed.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      // Lines sharing a timestamp are the original and its translation
      final merged = <(int, String, List<(int, int)>)>[];
      for (final (ms, _, line, marks) in timed) {
        if (merged.isNotEmpty && merged.last.$1 == ms) {
          final (_, before, marksBefore) = merged.last;
          if (line.isEmpty) continue;
          merged.last = before.isEmpty
              ? (ms, line, marks)
              : (ms, '$before\n$line', marksBefore);
        } else {
          merged.add((ms, line, marks));
        }
      }
      final lines = [
        for (final (i, (ms, line, marks)) in merged.indexed)
          LyricLine(
            Duration(milliseconds: ms),
            line,
            _marks(line, ms, marks, merged.elementAtOrNull(i + 1)?.$1),
          ),
      ];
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

  /// Takes the times of the words out of [row], and says where in the line each was.
  static (String, List<(int, int)>) _words(
    String row,
    int? Function(Match) msOf,
  ) {
    final text = StringBuffer();
    final marks = <(int, int)>[];
    var from = 0;
    for (final match in _wordStamp.allMatches(row)) {
      text.write(row.substring(from, match.start));
      if (msOf(match) case final ms?) marks.add((ms, text.length));
      from = match.end;
    }
    text.write(row.substring(from));
    final whole = text.toString();
    final line = whole.trim();
    final indent = whole.length - whole.trimLeft().length;
    return (
      line,
      [for (final (ms, at) in marks) (ms, (at - indent).clamp(0, line.length))],
    );
  }

  /// Makes the times of a line's words run from its start to its end without going back.
  static List<LyricMark> _marks(
    String text,
    int start,
    List<(int, int)> words,
    int? next,
  ) {
    if (words.every((word) => word.$2 == 0)) return const [];
    final length = text.split('\n').first.length;
    final marks = <LyricMark>[];
    var last = start;
    void add(int ms, int at) {
      if (ms > last) last = ms;
      marks.add((time: Duration(milliseconds: last), at: at));
    }

    if (words.first.$2 > 0) add(start, 0);
    for (final (ms, at) in words) {
      add(ms, at);
    }
    if (marks.last.at < length) {
      // Nothing says how long the last word lasts.
      // Players move to the next line a little early, so it ends before that.
      final latest = last + 1000;
      final end = next == null || next - 200 > latest ? latest : next - 200;
      add(end, length);
    }
    return marks;
  }
}
