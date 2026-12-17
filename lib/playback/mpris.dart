import 'dart:async';

import 'package:dbus/dbus.dart';

import 'player.dart';
import 'queue.dart';

const _root = 'org.mpris.MediaPlayer2';
const _playerInterface = 'org.mpris.MediaPlayer2.Player';

/// Puts the player on the session bus for desktop media controls.
class Mpris extends DBusObject {
  Mpris(
    this._player, {
    required this.raise,
    required this.quit,
    required this.coverFile,
  }) : super(DBusObjectPath('/org/mpris/MediaPlayer2'));

  final PlayerController _player;
  final Future<void> Function() raise;
  final Future<void> Function() quit;

  /// Returns the current cover as a file other programs can open.
  final Future<String?> Function() coverFile;

  final _client = DBusClient.session();
  Map<String, DBusValue> _last = {};
  String? _coverFor;
  String? _cover;
  StreamSubscription<Duration>? _jumps;

  Future<void> start() async {
    await _client.registerObject(this);
    final name = '$_root.nazuna';
    await _client.requestName(name);
    _last = _properties();
    _player.addListener(_update);
    _jumps = _player.jumps.listen((to) {
      emitSignal(_playerInterface, 'Seeked', [DBusInt64(to.inMicroseconds)]);
    });
    _update();
  }

  Future<void> close() async {
    _player.removeListener(_update);
    await _jumps?.cancel();
    await _client.close();
  }

  void _update() {
    final song = _player.song;
    if (song?.id != _coverFor) {
      _coverFor = song?.id;
      _cover = null;
      coverFile().then((path) {
        if (_player.song?.id != song?.id) return;
        _cover = path;
        _emitChanges();
      });
    }
    _emitChanges();
  }

  void _emitChanges() {
    final now = _properties();
    final changed = {
      for (final MapEntry(:key, :value) in now.entries)
        if (_last[key] != value) key: value,
    };
    if (changed.isEmpty) return;
    _last = now;
    emitPropertiesChanged(_playerInterface, changedProperties: changed);
  }

  DBusObjectPath get _trackId => DBusObjectPath(
    _player.song == null
        ? '/org/mpris/MediaPlayer2/TrackList/NoTrack'
        : '/io/github/uigleki/nazuna/track/${_player.song!.id}',
  );

  /// Everything but the position, which must not be announced as it runs.
  Map<String, DBusValue> _properties() {
    final song = _player.song;
    final queue = _player.queue;
    return {
      'PlaybackStatus': DBusString(
        _player.playing
            ? 'Playing'
            : song == null
            ? 'Stopped'
            : 'Paused',
      ),
      'LoopStatus': DBusString(switch (queue.repeat) {
        RepeatMode.off => 'None',
        RepeatMode.all => 'Playlist',
        RepeatMode.one => 'Track',
      }),
      'Rate': const DBusDouble(1),
      'MinimumRate': const DBusDouble(1),
      'MaximumRate': const DBusDouble(1),
      'Shuffle': DBusBoolean(queue.shuffle),
      'Volume': DBusDouble(_player.volume),
      'Metadata': DBusDict.stringVariant({
        'mpris:trackid': _trackId,
        if (song != null) ...{
          'mpris:length': DBusInt64(song.duration.inMicroseconds),
          'xesam:title': DBusString(song.title),
          'xesam:artist': DBusArray.string([song.artist]),
          'xesam:album': DBusString(song.album),
          'xesam:genre': DBusArray.string(song.genres),
          'xesam:url': DBusString(Uri.file(song.path).toString()),
          if (_cover != null)
            'mpris:artUrl': DBusString(Uri.file(_cover!).toString()),
        },
      }),
      'CanGoNext': DBusBoolean(queue.following != null),
      'CanGoPrevious': DBusBoolean(song != null),
      'CanPlay': DBusBoolean(song != null || _player.library.songs.isNotEmpty),
      'CanPause': DBusBoolean(song != null),
      'CanSeek': DBusBoolean(song != null),
      'CanControl': const DBusBoolean(true),
    };
  }

  static const _rootProperties = {
    'CanQuit': DBusBoolean(true),
    'CanRaise': DBusBoolean(true),
    'HasTrackList': DBusBoolean(false),
    'Identity': DBusString('Nazuna'),
    'DesktopEntry': DBusString('io.github.uigleki.nazuna'),
  };

  Map<String, DBusValue> _all(String interface) => switch (interface) {
    _root => {
      ..._rootProperties,
      'SupportedUriSchemes': DBusArray.string([]),
      'SupportedMimeTypes': DBusArray.string([]),
    },
    _playerInterface => {
      ..._properties(),
      'Position': DBusInt64(_player.position.inMicroseconds),
    },
    _ => const {},
  };

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = _all(interface)[name];
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(_all(interface));

  @override
  Future<DBusMethodResponse> setProperty(
    String interface,
    String name,
    DBusValue value,
  ) async {
    if (interface != _playerInterface) {
      return DBusMethodErrorResponse.unknownProperty();
    }
    switch ((name, value)) {
      case ('Volume', DBusDouble(:final value)):
        _player.setVolume(value);
      case ('Shuffle', DBusBoolean(:final value)):
        _player.shuffle = value;
      case ('LoopStatus', DBusString(:final value)):
        _player.repeat = switch (value) {
          'Track' => RepeatMode.one,
          'Playlist' => RepeatMode.all,
          _ => RepeatMode.off,
        };
      case ('Rate', DBusDouble(:final value)):
        // The specification treats a rate of zero as a pause.
        if (value == 0) await _player.pause();
      case ('Volume' || 'Shuffle' || 'LoopStatus' || 'Rate', _):
        return DBusMethodErrorResponse.invalidArgs();
      default:
        return DBusMethodErrorResponse.propertyReadOnly();
    }
    return DBusMethodSuccessResponse();
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    switch ((methodCall.interface, methodCall.name, methodCall.values)) {
      case (_root, 'Raise', _):
        await raise();
      case (_root, 'Quit', _):
        // Answer first, or the caller sees the connection drop.
        Timer(const Duration(milliseconds: 50), quit);
      case (_playerInterface, 'Next', _):
        await _player.next();
      case (_playerInterface, 'Previous', _):
        await _player.previous();
      case (_playerInterface, 'Pause', _):
        await _player.pause();
      case (_playerInterface, 'PlayPause', _):
        await _player.toggle();
      case (_playerInterface, 'Play', _):
        await _player.play();
      case (_playerInterface, 'Stop', _):
        await _player.pause();
        await _player.seek(Duration.zero);
      case (_playerInterface, 'Seek', [DBusInt64(:final value)]):
        final to = _player.position + Duration(microseconds: value);
        // The specification skips to the next track past the end.
        to > _player.duration ? await _player.next() : await _player.seek(to);
      case (
            _playerInterface,
            'SetPosition',
            [DBusObjectPath(value: final id), DBusInt64(:final value)],
          )
          when id == _trackId.value &&
              value >= 0 &&
              value <= _player.duration.inMicroseconds:
        await _player.seek(Duration(microseconds: value));
      case (_playerInterface, 'SetPosition' || 'OpenUri', _):
        break;
      case (_root || _playerInterface, _, _):
        return DBusMethodErrorResponse.unknownMethod();
      default:
        return DBusMethodErrorResponse.unknownInterface();
    }
    return DBusMethodSuccessResponse();
  }

  @override
  List<DBusIntrospectInterface> introspect() {
    DBusIntrospectProperty property(String name, DBusValue value) =>
        DBusIntrospectProperty(
          name,
          value.signature,
          access:
              const {'Volume', 'Shuffle', 'LoopStatus', 'Rate'}.contains(name)
              ? DBusPropertyAccess.readwrite
              : DBusPropertyAccess.read,
        );
    DBusIntrospectArgument input(String name, String type) =>
        DBusIntrospectArgument(
          DBusSignature(type),
          DBusArgumentDirection.in_,
          name: name,
        );
    return [
      DBusIntrospectInterface(
        _root,
        methods: [DBusIntrospectMethod('Raise'), DBusIntrospectMethod('Quit')],
        properties: [
          for (final e in _all(_root).entries) property(e.key, e.value),
        ],
      ),
      DBusIntrospectInterface(
        _playerInterface,
        methods: [
          for (final name in const [
            'Next',
            'Previous',
            'Pause',
            'PlayPause',
            'Stop',
            'Play',
          ])
            DBusIntrospectMethod(name),
          DBusIntrospectMethod('Seek', args: [input('Offset', 'x')]),
          DBusIntrospectMethod(
            'SetPosition',
            args: [input('TrackId', 'o'), input('Position', 'x')],
          ),
          DBusIntrospectMethod('OpenUri', args: [input('Uri', 's')]),
        ],
        signals: [
          DBusIntrospectSignal(
            'Seeked',
            args: [
              DBusIntrospectArgument(
                DBusSignature('x'),
                DBusArgumentDirection.out,
                name: 'Position',
              ),
            ],
          ),
        ],
        properties: [
          for (final e in _all(_playerInterface).entries)
            property(e.key, e.value),
        ],
      ),
    ];
  }
}
