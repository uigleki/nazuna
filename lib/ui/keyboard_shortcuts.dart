import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../data/settings.dart';
import '../platform/platform.dart';
import '../playback/player.dart';

/// The text field that has the focus.
EditableText? get focusedField => FocusManager.instance.primaryFocus?.context
    ?.findAncestorWidgetOfExactType<EditableText>();

/// Controls the player and the library from the keyboard.
/// Letters go to a text field instead while one has the focus.
class KeyboardShortcuts extends StatelessWidget {
  const KeyboardShortcuts({
    super.key,
    required this.onSection,
    required this.onSearch,
    required this.onEscape,
    required this.onPlayer,
    required this.onPage,
    required this.child,
  });

  final ValueChanged<Section> onSection;
  final VoidCallback onSearch;
  final VoidCallback onEscape;
  final VoidCallback onPlayer;
  final ValueChanged<PlayerPage> onPage;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusScope(
    autofocus: true,
    onKeyEvent: (_, event) => _onKey(context, event),
    child: child,
  );

  KeyEventResult _onKey(BuildContext context, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final player = context.read<PlayerController>();
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final typing = focusedField != null;

    if (key == LogicalKeyboardKey.escape) {
      // Held down, it would leave one page after another
      if (event is KeyDownEvent) onEscape();
      return KeyEventResult.handled;
    }
    if (keyboard.isAltPressed || keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }

    VoidCallback? action;
    if (keyboard.isControlPressed) {
      final sections = context.read<Settings>().visibleSections;
      final digit = const [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.digit6,
      ].indexOf(key);
      if (digit >= 0 && digit < sections.length) {
        action = () => onSection(sections[digit]);
      } else if (key == LogicalKeyboardKey.keyF) {
        action = onSearch;
      } else if (context.read<AppPlatform>() case final DesktopPlatform platform
          when key == LogicalKeyboardKey.keyQ) {
        action = platform.quit;
      } else if (!typing) {
        action = switch (key) {
          LogicalKeyboardKey.arrowRight => player.next,
          LogicalKeyboardKey.arrowLeft => player.previous,
          LogicalKeyboardKey.arrowUp => () => player.setVolume(
            player.volume + 0.05,
          ),
          LogicalKeyboardKey.arrowDown => () => player.setVolume(
            player.volume - 0.05,
          ),
          _ => null,
        };
      }
    } else if (!typing) {
      void seek(int seconds) => player.seekBy(Duration(seconds: seconds));
      final song = player.song;
      action = switch (key) {
        LogicalKeyboardKey.space => player.toggle,
        LogicalKeyboardKey.arrowRight => () => seek(5),
        LogicalKeyboardKey.arrowLeft => () => seek(-5),
        LogicalKeyboardKey.slash => onSearch,
        LogicalKeyboardKey.keyM => player.toggleMute,
        LogicalKeyboardKey.keyS => () => player.shuffle = !player.queue.shuffle,
        LogicalKeyboardKey.keyR => player.cycleRepeat,
        LogicalKeyboardKey.keyF when song != null =>
          () => context.read<Collections>().toggleFavorite(song),
        LogicalKeyboardKey.keyP when song != null => onPlayer,
        LogicalKeyboardKey.keyL when song != null => () => onPage(
          PlayerPage.lyrics,
        ),
        LogicalKeyboardKey.keyQ when song != null => () => onPage(
          PlayerPage.queue,
        ),
        _ => null,
      };
    }
    if (action == null) return KeyEventResult.ignored;
    final repeats =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (event is KeyDownEvent || repeats) action();
    return KeyEventResult.handled;
  }
}
