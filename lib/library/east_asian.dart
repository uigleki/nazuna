import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_convert/big5.dart';
import 'package:enough_convert/gbk.dart';

import 'shift_jis.dart';

/// The encoding of [bytes] if they are older Chinese or Japanese text, which nothing in it says: GBK from the mainland, Big5 from Taiwan and Hong Kong, or Shift JIS.
/// Null if they are more likely another language, and for UTF-8, which is to be tried first.
///
/// The more text the better, as a few characters may pass for several.
Encoding? eastAsianEncodingOf(Uint8List bytes) {
  Encoding? likeliest;
  var most = 0.5;
  for (final (encoding, score) in [
    (
      const GbkCodec(allowInvalid: true),
      _score(bytes, first: 0xB0, last: 0xD7, lowTrails: false, kana: true),
    ),
    (
      const Big5Codec(allowInvalid: true),
      _score(bytes, first: 0xA4, last: 0xC6, lowTrails: true, kana: false),
    ),
    (const ShiftJisCodec(), _scoreShiftJis(bytes)),
  ]) {
    if (score <= most) continue;
    likeliest = encoding;
    most = score;
  }
  return likeliest;
}

/// How much of the text beyond ASCII reads as common characters, from 0 to 1.
/// Both encodings keep those together, with lead bytes from [first] to [last].
/// Only Big5 has [lowTrails] in them, which are ASCII by themselves, and only GBK the [kana] of Japanese songs beside them.
double _score(
  Uint8List bytes, {
  required int first,
  required int last,
  required bool lowTrails,
  required bool kana,
}) {
  var common = 0.0;
  var others = 0;
  var end = -1;
  // A character cut in two at the end, as in the short fields of ID3v1, says nothing.
  for (var i = 0; i + 1 < bytes.length; i++) {
    final lead = bytes[i];
    if (lead < 0x80) continue;
    final trail = bytes[i + 1];
    // Western letters stand between ASCII, and would pass for a lead byte with the next letter.
    final joined = end == i || i + 2 < bytes.length && bytes[i + 2] >= 0x80;
    if (trail < 0x40 || trail >= 0x7F && trail < 0xA1 && lead >= 0xA1) {
      others++;
      continue;
    }
    i++;
    end = i + 1;
    if (lead >= 0xA1 && lead <= 0xA3 && trail >= 0xA1) continue; // Punctuation
    // Two accented letters in a word, as in CANÇÃO
    if (trail >= 0xA1 &&
        !joined &&
        (_isLetter(bytes, i - 2) || _isLetter(bytes, end))) {
      continue;
    }
    if (kana && _isKana(lead, trail)) {
      // Less telling than Chinese, as Big5 has common characters there
      common += 0.5;
      continue;
    }
    if (lead >= first &&
        lead <= last &&
        (trail >= 0xA1 || lowTrails && trail < 0x7F && joined)) {
      common++;
    } else {
      others++;
    }
  }
  return common == 0 ? 0 : common / (common + others);
}

/// The same for Shift JIS, whose lead bytes are mostly below those of the others.
double _scoreShiftJis(Uint8List bytes) {
  var common = 0;
  var others = 0;
  var end = -1;
  for (var i = 0; i + 1 < bytes.length; i++) {
    final lead = bytes[i];
    if (lead < 0x80) continue;
    final trail = bytes[i + 1];
    final joined = end == i || i + 2 < bytes.length && bytes[i + 2] >= 0x80;
    // From 0xA1 to 0xDF, a byte is a katakana of half width, which is rare and would fit any text in GBK
    if (lead == 0x80 ||
        lead == 0xA0 ||
        lead >= 0xA1 && lead <= 0xDF ||
        trail < 0x40 ||
        trail == 0x7F ||
        trail > 0xFC) {
      others++;
      continue;
    }
    i++;
    end = i + 1;
    if (lead == 0x81) continue; // Punctuation
    // Two bytes of a Western word, or a curly quote of Windows before an accented letter
    if (trail >= 0x80 &&
        !joined &&
        (_isLetter(bytes, i - 2) ||
            _isLetter(bytes, end) ||
            lead >= 0x91 && lead <= 0x94 && trail >= 0xC0)) {
      continue;
    }
    final kana = lead == 0x82 || lead == 0x83;
    final kanji = lead >= 0x88 && lead <= 0x97;
    if ((kana || kanji) && (trail >= 0x80 || joined)) {
      common++;
    } else {
      others++;
    }
  }
  return common == 0 ? 0 : common / (common + others);
}

bool _isLetter(Uint8List bytes, int i) =>
    i >= 0 &&
    i < bytes.length &&
    (bytes[i] | 0x20) >= 0x61 &&
    (bytes[i] | 0x20) <= 0x7A;

bool _isKana(int lead, int trail) =>
    lead == 0xA4 && trail >= 0xA1 && trail <= 0xF3 ||
    lead == 0xA5 && trail >= 0xA1 && trail <= 0xF6;
