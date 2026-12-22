import 'dart:typed_data';

/// Decodes UTF-16 text in the byte order its mark gives, or else in [endian].
/// Null when neither tells the order.
String? decodeUtf16(Uint8List bytes, [Endian? endian]) {
  final marked = switch (bytes) {
    [0xFF, 0xFE, ...] => Endian.little,
    [0xFE, 0xFF, ...] => Endian.big,
    _ => null,
  };
  final order = marked ?? endian;
  if (order == null) return null;
  final data = ByteData.sublistView(bytes);
  return String.fromCharCodes([
    for (var i = marked == null ? 0 : 2; i + 1 < bytes.length; i += 2)
      data.getUint16(i, order),
  ]);
}
