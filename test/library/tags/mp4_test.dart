import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/tags/read_tags.dart';

import '../../support/data.dart';

List<int> _int32(int value) => [
  for (final shift in const [24, 16, 8, 0]) value >> shift & 255,
];

List<int> _int32s(List<int> values) => [for (final v in values) ..._int32(v)];

List<int> _atom(String type, List<int> body) => [
  ..._int32(body.length + 8), ...type.codeUnits, ...body, //
];

const _rate = 44100;

/// The head of a file with one audio track, which gives no length but that of a sample.
List<int> _head({required int sample}) {
  final times = _int32s([0, 0, 0, _rate, 0, 0]);
  return [
    ..._atom('ftyp', 'isom    '.codeUnits),
    ..._atom('moov', [
      ..._atom('mvhd', times),
      ..._atom('mvex', _atom('trex', _int32s([0, 1, 1, sample, 0, 0]))),
      ..._atom('trak', [
        ..._atom('tkhd', _int32s([0, 0, 0, 1, 0, 0])),
        ..._atom('mdia', [
          ..._atom('mdhd', times),
          ..._atom('hdlr', [
            ..._int32s([0, 0]),
            ...'soun'.codeUnits,
          ]),
        ]),
      ]),
    ]),
  ];
}

/// A fragment with the samples that [run] gives.
List<int> _fragment(List<int> run) => [
  ..._atom(
    'moof',
    _atom('traf', [
      ..._atom('tfhd', _int32s([0, 1])),
      ..._atom('trun', _int32s(run)),
    ]),
  ),
  ..._atom('mdat', List.filled(100, 1)),
];

void main() {
  test('the length of a file in fragments is that of them together', () {
    final path = alteredFixture(
      'aac.m4a',
      (_) => [
        ..._head(sample: _rate ~/ 10),
        // Ten samples as long as all, then two that give their own
        ..._fragment([0, 10]),
        ..._fragment([0x100, 2, _rate, _rate ~/ 2]),
      ],
    );
    expect(
      readTags(path).duration,
      about(const Duration(milliseconds: 1000 + 1500)),
    );
  });
}
