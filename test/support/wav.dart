import 'dart:math' as math;
import 'dart:typed_data';

/// A mono WAV file of silence.
Uint8List silence(Duration length) =>
    _wav(Int16List(8000 * length.inSeconds), rate: 8000);

/// A mono WAV file of a quiet tone.
Uint8List tone(Duration length, {required int rate}) => _wav(
  Int16List.fromList([
    for (var i = 0; i < rate * length.inSeconds; i++)
      (3277 * math.sin(2 * math.pi * 440 * i / rate)).round(),
  ]),
  rate: rate,
);

Uint8List _wav(Int16List samples, {required int rate}) {
  final size = samples.lengthInBytes;
  final out = BytesBuilder();
  void text(String s) => out.add(s.codeUnits);
  void int32(int n) =>
      out.add(Uint8List(4)..buffer.asByteData().setUint32(0, n, Endian.little));
  void int16(int n) =>
      out.add(Uint8List(2)..buffer.asByteData().setUint16(0, n, Endian.little));
  text('RIFF');
  int32(36 + size);
  text('WAVEfmt ');
  int32(16);
  int16(1); // PCM
  int16(1); // channels
  int32(rate);
  int32(rate * 2);
  int16(2);
  int16(16);
  text('data');
  int32(size);
  out.add(Uint8List.sublistView(samples));
  return out.takeBytes();
}
