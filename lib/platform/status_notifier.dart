import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform.dart';

const _watcher = 'org.kde.StatusNotifierWatcher';
const _itemInterface = 'org.kde.StatusNotifierItem';
const _menuInterface = 'com.canonical.dbusmenu';
final _menuPath = DBusObjectPath('/MenuBar');

/// The tray icon of Linux desktops, a StatusNotifierItem.
/// Without a tray nobody asks for it, and one that starts later finds it.
class StatusNotifier {
  StatusNotifier(this._onCommand, {required this._onLost});

  final void Function(TrayCommand command, {String? activationToken})
  _onCommand;

  final void Function() _onLost;
  Timer? _losing;

  _Menu? _menu;
  DBusClient? _client;
  StreamSubscription<DBusNameOwnerChangedEvent>? _watchers;
  StreamSubscription<DBusSignal>? _hosts;
  Future<void> _last = Future.value();

  /// Whether a tray shows the icon.
  bool get taken => _taken;
  bool _taken = false;
  void _setTaken(bool value) {
    if (value == _taken) return;
    _taken = value;
    _losing?.cancel();
    _losing = value ? null : Timer(const Duration(seconds: 5), _onLost);
  }

  /// No items take the icon away.
  Future<void> show(List<TrayItem> items) {
    final next = _last.then((_) => items.isEmpty ? _remove() : _put(items));
    _last = next.catchError((_) {});
    return next;
  }

  Future<void> _remove() async {
    final client = _client;
    _client = null;
    _menu = null;
    _taken = false;
    _losing?.cancel();
    await _watchers?.cancel();
    await _hosts?.cancel();
    _watchers = _hosts = null;
    await client?.close();
  }

  Future<void> _put(List<TrayItem> items) async {
    if (_menu case final menu?) {
      menu.items = items;
      return;
    }
    final menu = _menu = _Menu(_onCommand)..items = items;
    final client = _client = DBusClient.session();
    try {
      await client.registerObject(menu);
      await client.registerObject(_Item(_onCommand, await _icons()));
      final name = '$_itemInterface-$pid-1';
      await client.requestName(name);
      _watchers = client.nameOwnerChanged.listen((event) {
        if (event.name != _watcher) return;
        _setTaken(false);
        if (event.newOwner != null) _register(client, name);
      });
      _hosts = DBusSignalStream(client, sender: _watcher, interface: _watcher)
          .listen((signal) {
            if (signal.name.startsWith('StatusNotifierHost')) _findHost(client);
          });
      if (await client.nameHasOwner(_watcher)) await _register(client, name);
    } on SocketException {
      // No session bus, so no tray either
    }
  }

  Future<void> _register(DBusClient client, String name) async {
    try {
      await client.callMethod(
        destination: _watcher,
        path: DBusObjectPath('/StatusNotifierWatcher'),
        interface: _watcher,
        name: 'RegisterStatusNotifierItem',
        values: [DBusString(name)],
        replySignature: DBusSignature(''),
      );
      await _findHost(client);
    } on DBusMethodResponseException catch (e) {
      debugPrint('The tray did not take the icon: $e');
    }
  }

  /// A watcher takes icons even while no panel shows them.
  Future<void> _findHost(DBusClient client) async {
    bool host;
    try {
      final value = await DBusRemoteObject(
        client,
        name: _watcher,
        path: DBusObjectPath('/StatusNotifierWatcher'),
      ).getProperty(_watcher, 'IsStatusNotifierHostRegistered');
      host = value.asBoolean();
    } on DBusMethodResponseException {
      // Without the property, the watcher is taken to be the panel itself.
      host = await client.nameHasOwner(_watcher);
    }
    if (identical(client, _client)) _setTaken(host);
  }

  /// The icon in the sizes trays use, since a theme only has it where the app is installed.
  static Future<DBusValue> _icons() async {
    final bytes = await rootBundle.load('assets/tray.png');
    final icons = <DBusValue>[];
    for (final size in const [22, 24, 32, 48, 64]) {
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(),
        targetWidth: size,
        targetHeight: size,
      );
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      image.dispose();
      codec.dispose();
      final rgba = data!.buffer.asUint8List();
      icons.add(
        DBusStruct([
          DBusInt32(size),
          DBusInt32(size),
          DBusArray.byte([
            for (var i = 0; i < rgba.length; i += 4) ...[
              rgba[i + 3],
              rgba[i],
              rgba[i + 1],
              rgba[i + 2],
            ],
          ]),
        ]),
      );
    }
    return DBusArray(DBusSignature('(iiay)'), icons);
  }
}

class _Item extends DBusObject {
  _Item(this._onCommand, this._icons)
    : super(DBusObjectPath('/StatusNotifierItem'));

  final void Function(TrayCommand command, {String? activationToken})
  _onCommand;
  final DBusValue _icons;

  /// What lets the window come to the front on Wayland, sent just before a click.
  String? _token;

  late final _properties = <String, DBusValue>{
    'Category': const DBusString('ApplicationStatus'),
    'Id': const DBusString('io.github.uigleki.nazuna'),
    'Title': const DBusString('Nazuna'),
    'Status': const DBusString('Active'),
    'IconName': const DBusString(''),
    'IconPixmap': _icons,
    'ToolTip': DBusStruct([
      const DBusString(''),
      DBusArray(DBusSignature('(iiay)')),
      const DBusString('Nazuna'),
      const DBusString(''),
    ]),
    'ItemIsMenu': const DBusBoolean(false),
    'Menu': _menuPath,
  };

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = interface == _itemInterface ? _properties[name] : null;
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(
        interface == _itemInterface ? _properties : const {},
      );

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    if (methodCall.interface != _itemInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    switch ((methodCall.name, methodCall.values)) {
      case ('ProvideXdgActivationToken', [DBusString(:final value)]):
        _token = value;
      case ('Activate', _):
        _onCommand(TrayCommand.show, activationToken: _token);
        _token = null;
      case ('SecondaryActivate' || 'ContextMenu' || 'Scroll', _):
        break;
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }

  @override
  List<DBusIntrospectInterface> introspect() => [
    DBusIntrospectInterface(
      _itemInterface,
      methods: [
        for (final name in const [
          'Activate',
          'SecondaryActivate',
          'ContextMenu',
        ])
          DBusIntrospectMethod(
            name,
            args: [_input('x', 'i'), _input('y', 'i')],
          ),
        DBusIntrospectMethod(
          'Scroll',
          args: [_input('delta', 'i'), _input('orientation', 's')],
        ),
        DBusIntrospectMethod(
          'ProvideXdgActivationToken',
          args: [_input('token', 's')],
        ),
      ],
      properties: _readable(_properties),
    ),
  ];
}

/// The menu, whose entries have the place of their command, from 1, as their id.
class _Menu extends DBusObject {
  _Menu(this._onCommand) : super(_menuPath);

  final void Function(TrayCommand command) _onCommand;
  List<TrayItem> _items = const [];
  int _revision = 0;

  set items(List<TrayItem> value) {
    _items = value;
    _revision++;
    emitSignal(_menuInterface, 'LayoutUpdated', [
      DBusUint32(_revision),
      const DBusInt32(0),
    ]);
  }

  static const _properties = <String, DBusValue>{
    'Version': DBusUint32(3),
    'TextDirection': DBusString('ltr'),
    'Status': DBusString('normal'),
  };

  TrayItem? _itemOf(int id) =>
      _items.where((item) => item.command.index + 1 == id).firstOrNull;

  Map<String, DBusValue> _propertiesOf(int id) {
    if (id == 0) return const {'children-display': DBusString('submenu')};
    final item = _itemOf(id);
    return {
      if (item != null) ...{
        // An underscore would mark the letter after it as the access key
        'label': DBusString(item.label.replaceAll('_', '__')),
        'enabled': DBusBoolean(item.enabled),
      },
    };
  }

  DBusStruct _layout(int id, {required bool children}) => DBusStruct([
    DBusInt32(id),
    DBusDict.stringVariant(_propertiesOf(id)),
    DBusArray.variant([
      if (id == 0 && children)
        for (final item in _items)
          _layout(item.command.index + 1, children: false),
    ]),
  ]);

  void _event(DBusValue id, DBusValue type) {
    if (type != const DBusString('clicked')) return;
    final item = _itemOf(id.asInt32());
    if (item != null && item.enabled) _onCommand(item.command);
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = interface == _menuInterface ? _properties[name] : null;
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(
        interface == _menuInterface ? _properties : const {},
      );

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    if (methodCall.interface != _menuInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    switch ((methodCall.name, methodCall.values)) {
      case (
        'GetLayout',
        [DBusInt32(:final value), DBusInt32(value: final depth), _],
      ):
        return DBusMethodSuccessResponse([
          DBusUint32(_revision),
          _layout(value, children: depth != 0),
        ]);
      case ('GetGroupProperties', [DBusArray(:final children), _]):
        final ids = children.isEmpty
            ? [0, for (final item in _items) item.command.index + 1]
            : [for (final id in children) id.asInt32()];
        return DBusMethodSuccessResponse([
          DBusArray(DBusSignature('(ia{sv})'), [
            for (final id in ids)
              DBusStruct([
                DBusInt32(id),
                DBusDict.stringVariant(_propertiesOf(id)),
              ]),
          ]),
        ]);
      case (
        'GetProperty',
        [DBusInt32(:final value), DBusString(value: final name)],
      ):
        final property = _propertiesOf(value)[name];
        return property == null
            ? DBusMethodErrorResponse.invalidArgs()
            : DBusMethodSuccessResponse([DBusVariant(property)]);
      case ('Event', [final id, final type, _, _]):
        _event(id, type);
        return DBusMethodSuccessResponse();
      case ('EventGroup', [DBusArray(:final children)]):
        for (final event in children) {
          final [id, type, _, _] = event.asStruct();
          _event(id, type);
        }
        return DBusMethodSuccessResponse([DBusArray.int32([])]);
      case ('AboutToShow', _):
        return DBusMethodSuccessResponse([const DBusBoolean(false)]);
      case ('AboutToShowGroup', _):
        return DBusMethodSuccessResponse([
          DBusArray.int32([]),
          DBusArray.int32([]),
        ]);
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
  }

  @override
  List<DBusIntrospectInterface> introspect() => [
    DBusIntrospectInterface(
      _menuInterface,
      methods: [
        DBusIntrospectMethod(
          'GetLayout',
          args: [
            _input('parentId', 'i'),
            _input('recursionDepth', 'i'),
            _input('propertyNames', 'as'),
            _output('revision', 'u'),
            _output('layout', '(ia{sv}av)'),
          ],
        ),
        DBusIntrospectMethod(
          'GetGroupProperties',
          args: [
            _input('ids', 'ai'),
            _input('propertyNames', 'as'),
            _output('properties', 'a(ia{sv})'),
          ],
        ),
        DBusIntrospectMethod(
          'GetProperty',
          args: [_input('id', 'i'), _input('name', 's'), _output('value', 'v')],
        ),
        DBusIntrospectMethod(
          'Event',
          args: [
            _input('id', 'i'),
            _input('eventId', 's'),
            _input('data', 'v'),
            _input('timestamp', 'u'),
          ],
        ),
        DBusIntrospectMethod(
          'EventGroup',
          args: [_input('events', 'a(isvu)'), _output('idErrors', 'ai')],
        ),
        DBusIntrospectMethod(
          'AboutToShow',
          args: [_input('id', 'i'), _output('needUpdate', 'b')],
        ),
        DBusIntrospectMethod(
          'AboutToShowGroup',
          args: [
            _input('ids', 'ai'),
            _output('updatesNeeded', 'ai'),
            _output('idErrors', 'ai'),
          ],
        ),
      ],
      signals: [
        DBusIntrospectSignal(
          'LayoutUpdated',
          args: [_output('revision', 'u'), _output('parent', 'i')],
        ),
      ],
      properties: _readable(_properties),
    ),
  ];
}

DBusIntrospectArgument _input(String name, String type) =>
    DBusIntrospectArgument(
      DBusSignature(type),
      DBusArgumentDirection.in_,
      name: name,
    );

DBusIntrospectArgument _output(String name, String type) =>
    DBusIntrospectArgument(
      DBusSignature(type),
      DBusArgumentDirection.out,
      name: name,
    );

List<DBusIntrospectProperty> _readable(Map<String, DBusValue> properties) => [
  for (final MapEntry(:key, :value) in properties.entries)
    DBusIntrospectProperty(
      key,
      value.signature,
      access: DBusPropertyAccess.read,
    ),
];
