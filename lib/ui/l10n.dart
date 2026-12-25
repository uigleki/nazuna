import 'package:flutter/widgets.dart';

import '../data/settings.dart';
import '../l10n/app_localizations.dart';

export '../l10n/app_localizations.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// The languages to choose from, by tag, each in its own name.
const languages = {
  'en': 'English',
  'zh-Hans': '简体中文',
  'zh-Hant': '繁體中文',
  'ja': '日本語',
};

Locale localeFromTag(String tag) {
  final parts = tag.split(RegExp('[-_]'));
  String? script;
  String? country;
  for (final part in parts.skip(1)) {
    if (part.length == 4) {
      script ??= part;
    } else if (part.length == 2 || part.length == 3) {
      country ??= part;
    }
  }
  return Locale.fromSubtags(
    languageCode: parts.first,
    scriptCode: script,
    countryCode: country,
  );
}

/// The locales to match the preferred ones with, by region as well.
/// Flutter passes over a match by language alone for a closer one further down the user's list.
const supportedLocales = [
  Locale('en'),
  Locale('en', 'AU'),
  Locale('en', 'CA'),
  Locale('en', 'GB'),
  Locale('en', 'IE'),
  Locale('en', 'IN'),
  Locale('en', 'NZ'),
  Locale('en', 'SG'),
  Locale('en', 'US'),
  Locale('en', 'ZA'),
  Locale('ja'),
  Locale('ja', 'JP'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans', countryCode: 'CN'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans', countryCode: 'SG'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'HK'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'MO'),
];

/// The entry of [languages] that [tag] falls under.
String languageOf(String tag) {
  final locale = basicLocaleListResolution([
    localeFromTag(tag),
  ], supportedLocales);
  return switch (locale) {
    Locale(languageCode: 'zh', scriptCode: final script) => 'zh-$script',
    Locale(:final languageCode) => languageCode,
  };
}

extension SectionLabel on Section {
  String label(AppLocalizations l10n) => switch (this) {
    Section.songs => l10n.songs,
    Section.artists => l10n.artists,
    Section.albums => l10n.albums,
    Section.folders => l10n.folders,
    Section.playlists => l10n.playlists,
    Section.genres => l10n.genres,
  };

  String searchHint(AppLocalizations l10n) => switch (this) {
    Section.songs => l10n.searchSongs,
    Section.artists => l10n.searchArtists,
    Section.albums => l10n.searchAlbums,
    Section.folders => l10n.searchFolders,
    Section.playlists => l10n.searchPlaylists,
    Section.genres => l10n.searchGenres,
  };
}

extension AlbumSortLabel on AlbumSort {
  String label(AppLocalizations l10n) => switch (this) {
    AlbumSort.title => l10n.sortTitle,
    AlbumSort.artist => l10n.artist,
    AlbumSort.year => l10n.sortYear,
    AlbumSort.added => l10n.sortAdded,
  };
}

extension GroupSortLabel on GroupSort {
  String label(AppLocalizations l10n) => switch (this) {
    GroupSort.name => l10n.sortName,
    GroupSort.songs => l10n.sortSongs,
  };
}

extension SongSortLabel on SongSort {
  String label(AppLocalizations l10n) => switch (this) {
    SongSort.title => l10n.sortTitle,
    SongSort.artist => l10n.artist,
    SongSort.added => l10n.sortAdded,
  };
}
