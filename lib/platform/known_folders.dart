import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// The folders Windows keeps for each user, which can be moved.
enum KnownFolder {
  music('{4BD8D571-6D19-48D3-BE97-422220080E43}'),
  roamingAppData('{3EB685DB-65F9-4CF6-A03A-E3EF65729F3D}'),
  localAppData('{F1B32785-6FBA-4FCF-9D55-7B8E7F157091}');

  const KnownFolder(this._id);

  final String _id;

  String get path => using((arena) {
    final id = arena<Uint8>(16);
    final out = arena<Pointer<Utf16>>();
    _check(_idFromString(_id.toNativeUtf16(allocator: arena), id));
    try {
      _check(_folderPath(id, _dontVerify, nullptr, out));
      return out.value.toDartString();
    } finally {
      _free(out.value);
    }
  });

  void _check(int result) {
    if (result < 0) {
      throw FileSystemException(
        'Windows has no folder for $name',
        '',
        OSError('', result),
      );
    }
  }
}

/// Gives the path of a folder that is missing too, such as one on a drive that is not plugged in.
const _dontVerify = 0x4000;

final _ole32 = DynamicLibrary.open('ole32.dll');

final _idFromString = _ole32
    .lookupFunction<
      Int32 Function(Pointer<Utf16>, Pointer<Uint8>),
      int Function(Pointer<Utf16>, Pointer<Uint8>)
    >('CLSIDFromString');

final _free = _ole32
    .lookupFunction<
      Void Function(Pointer<Utf16>),
      void Function(Pointer<Utf16>)
    >('CoTaskMemFree');

final _folderPath = DynamicLibrary.open('shell32.dll')
    .lookupFunction<
      Int32 Function(
        Pointer<Uint8>,
        Uint32,
        Pointer<Void>,
        Pointer<Pointer<Utf16>>,
      ),
      int Function(Pointer<Uint8>, int, Pointer<Void>, Pointer<Pointer<Utf16>>)
    >('SHGetKnownFolderPath');
