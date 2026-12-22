import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/l10n.dart';

Map<String, String> _messages(File file) => {
  for (final MapEntry(:key, :value)
      in (jsonDecode(file.readAsStringSync()) as Map<String, Object?>).entries)
    if (!key.startsWith('@')) key: value as String,
};

/// The names a message fills in, such as `count` in `{count, plural, …}`.
Set<String> _placeholders(String message) => {
  for (final match in RegExp(r'\{(\w+)[,}]').allMatches(message)) match[1]!,
};

void main() {
  final dir = Directory('lib/l10n');
  final template = _messages(File('${dir.path}/app_en.arb'));
  final translations = [
    for (final file in dir.listSync().whereType<File>())
      if (file.path.endsWith('.arb') && !file.path.endsWith('app_en.arb')) file,
  ];

  test('there are translations', () {
    expect(translations, hasLength(3));
  });

  for (final file in translations) {
    test('${file.uri.pathSegments.last} matches the template', () {
      final messages = _messages(file);
      expect(
        template.keys.where((key) => !messages.containsKey(key)),
        isEmpty,
        reason: 'missing keys',
      );
      expect(
        messages.keys.where((key) => !template.containsKey(key)),
        isEmpty,
        reason: 'unknown keys',
      );
      for (final MapEntry(:key, :value) in template.entries) {
        expect(
          _placeholders(messages[key]!),
          _placeholders(value),
          reason: 'placeholders of $key',
        );
      }
    });
  }

  Locale resolveLocale(List<Locale>? preferred) =>
      basicLocaleListResolution(preferred, supportedLocales);

  test('Chinese follows the script, or the region without one', () {
    Locale resolve(String tag) => resolveLocale([localeFromTag(tag)]);
    for (final tag in ['zh_TW', 'zh_HK', 'zh_MO', 'zh-Hant', 'zh-Hant-CN']) {
      expect(resolve(tag).scriptCode, 'Hant', reason: tag);
      expect(lookupAppLocalizations(resolve(tag)).songs, '歌曲', reason: tag);
    }
    for (final tag in ['zh_CN', 'zh_SG', 'zh', 'zh-Hans-HK']) {
      expect(resolve(tag).scriptCode, 'Hans', reason: tag);
    }
    expect(lookupAppLocalizations(resolve('zh_TW')).settings, '設定');
    expect(lookupAppLocalizations(resolve('zh_CN')).settings, '设置');
  });

  test('the first language the app has wins, then English', () {
    expect(
      resolveLocale([const Locale('fr', 'FR'), const Locale('ja', 'JP')]),
      const Locale('ja', 'JP'),
    );
    for (final (tags, wanted) in [
      ('ko-KR en-GB zh-Hans-CN', 'en-GB'),
      ('ko-KR en-IN zh-Hans-CN', 'en-IN'),
      ('ko-KR zh-CN en-US', 'zh-Hans-CN'),
    ]) {
      final preferred = [for (final t in tags.split(' ')) localeFromTag(t)];
      expect(resolveLocale(preferred).toLanguageTag(), wanted, reason: tags);
    }
    expect(resolveLocale([const Locale('fr', 'FR')]), const Locale('en'));
    expect(resolveLocale(null), const Locale('en'));
  });

  test('every language tag falls under its own choice', () {
    for (final tag in languages.keys) {
      expect(languageOf(tag), tag);
    }
    expect(languageOf('zh-Hant-TW'), 'zh-Hant');
    expect(languageOf('ja-JP'), 'ja');
  });
}
