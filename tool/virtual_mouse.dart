import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A mouse for `tool/headless`, driven by lines on stdin and answering each
/// with a line once it is done:
///
///     WIDTH HEIGHT click X Y left|right
///     WIDTH HEIGHT drag X1 Y1 X2 Y2 MILLISECONDS
///     WIDTH HEIGHT scroll X Y STEPS
///
/// Sway's own `seat - cursor` commands send clicks without the frame event
/// that applications wait for. This speaks the Wayland wire format itself, as
/// bindings would need a C compiler.
Future<void> main() async {
  final mouse = await _Mouse.plugIn();
  final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (final line in lines) {
    final [width, height, action, ...rest] = line.split(' ');
    mouse.size = (int.parse(width), int.parse(height));
    final numbers = [for (final r in rest) ?int.tryParse(r)];
    switch ((action, numbers)) {
      case ('click', [final x, final y]):
        mouse.move(x, y);
        await mouse.hold(rest.last == 'right' ? 0x111 : 0x110, () => _wait(50));
      case ('drag', [final x1, final y1, final x2, final y2, final time]):
        mouse.move(x1, y1);
        await mouse.hold(0x110, () async {
          final clock = Stopwatch()..start();
          while (clock.elapsedMilliseconds < time) {
            final t = clock.elapsedMilliseconds / time;
            mouse.move(
              (x1 + (x2 - x1) * t).round(),
              (y1 + (y2 - y1) * t).round(),
            );
            await _wait(8);
          }
          mouse.move(x2, y2);
        });
      case ('scroll', [final x, final y, final steps]):
        mouse.move(x, y);
        for (var i = 0; i < steps.abs(); i++) {
          mouse.scroll(steps.sign);
          await _wait(30);
        }
      default:
        stderr.writeln('Not understood: $line');
    }
    stdout.writeln('done');
  }
}

Future<void> _wait(int milliseconds) =>
    Future.delayed(Duration(milliseconds: milliseconds));

class _Mouse {
  _Mouse._(this._socket);

  static const _display = 1, _registry = 2, _manager = 3, _pointer = 4;
  static const _interface = 'zwlr_virtual_pointer_manager_v1';

  final Socket _socket;
  final _clock = Stopwatch()..start();
  (int, int) size = (1, 1);

  static Future<_Mouse> plugIn() async {
    final env = Platform.environment;
    final socket = await Socket.connect(
      InternetAddress(
        '${env['XDG_RUNTIME_DIR']}/${env['WAYLAND_DISPLAY']}',
        type: InternetAddressType.unix,
      ),
      0,
    );
    final mouse = _Mouse._(socket);
    final ready = Completer<void>();
    var pending = Uint8List(0);
    socket.listen((chunk) {
      pending = Uint8List.fromList([...pending, ...chunk]);
      while (pending.length >= 8) {
        final data = ByteData.sublistView(pending);
        final length = data.getUint32(4, Endian.host) >> 16;
        if (pending.length < length) return;
        final event = pending.sublist(0, length);
        pending = pending.sublist(length);
        switch (data.getUint32(0, Endian.host)) {
          case _display:
            stderr.writeln('The compositor refused the mouse.');
            exit(1);
          case _registry when mouse._bind(event):
            ready.complete();
        }
      }
    }, onDone: () => exit(0));
    mouse._send(_display, 1, [_registry]);
    await ready.future;
    return mouse;
  }

  bool _bind(Uint8List global) {
    final data = ByteData.sublistView(global);
    final length = data.getUint32(12, Endian.host);
    if (ascii.decode(global.sublist(16, 15 + length)) != _interface) {
      return false;
    }
    final name = Uint8List((length + 3) & ~3)
      ..setAll(0, ascii.encode(_interface));
    _send(_registry, 0, [
      data.getUint32(8, Endian.host),
      length,
      ...name.buffer.asUint32List(),
      1,
      _manager,
    ]);
    _send(_manager, 0, [0, _pointer]);
    return true;
  }

  void _send(int object, int opcode, List<int> words) => _socket.add(
    Uint32List.fromList([
      object,
      (8 + words.length * 4) << 16 | opcode,
      ...words,
    ]).buffer.asUint8List(),
  );

  void _act(int opcode, List<int> words) {
    _send(_pointer, opcode, [_clock.elapsedMilliseconds, ...words]);
    _send(_pointer, 4, []);
  }

  void move(int x, int y) => _act(1, [x, y, size.$1, size.$2]);

  Future<void> hold(int button, Future<void> Function() action) async {
    _act(2, [button, 1]);
    await action();
    _act(2, [button, 0]);
  }

  /// One notch of the wheel, down if [step] is 1.
  void scroll(int step) {
    _send(_pointer, 5, [0]);
    _act(7, [0, step * 15 * 256, step]);
  }
}
