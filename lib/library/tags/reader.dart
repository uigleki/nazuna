import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

class Reader {
  Reader(this.file) : length = file.lengthSync();

  final RandomAccessFile file;
  final int length;

  Uint8List at(int offset, int count) {
    if (offset < 0 || offset >= length || count <= 0) return Uint8List(0);
    file.setPositionSync(offset);
    return file.readSync(math.min(count, length - offset));
  }
}

int bigEndian(List<int> b, int at, int count) {
  var value = 0;
  for (var i = 0; i < count; i++) {
    value = value << 8 | b[at + i];
  }
  return value;
}

int littleEndian(List<int> b, int at, int count) {
  var value = 0;
  for (var i = count - 1; i >= 0; i--) {
    value = value << 8 | b[at + i];
  }
  return value;
}

String asciiAt(List<int> b, int at, int count) =>
    b.length < at + count ? '' : latin1.decode(b.sublist(at, at + count));
