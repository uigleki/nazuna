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

/// Picks the first preferred language the app has.
/// Chinese is matched by script, which a system that gives only a region leaves out.
Locale resolveLocale(List<Locale>? preferred) {
  for (final locale in preferred ?? const <Locale>[]) {
    switch (locale.languageCode) {
      case 'en' || 'ja':
        return locale;
      case 'zh':
        final script =
            locale.scriptCode ??
            (const {'TW', 'HK', 'MO'}.contains(locale.countryCode)
                ? 'Hant'
                : 'Hans');
        return Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: script == 'Hant' ? 'Hant' : 'Hans',
          countryCode: locale.countryCode,
        );
    }
  }
  return const Locale('en');
}

/// The entry of [languages] that [tag] falls under.
String languageOf(String tag) {
  final locale = resolveLocale([localeFromTag(tag)]);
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
  };

  String searchHint(AppLocalizations l10n) => switch (this) {
    Section.songs => l10n.searchSongs,
    Section.artists => l10n.searchArtists,
    Section.albums => l10n.searchAlbums,
    Section.folders => l10n.searchFolders,
    Section.playlists => l10n.searchPlaylists,
  };
}

extension AlbumSortLabel on AlbumSort {
  String label(AppLocalizations l10n) => switch (this) {
    AlbumSort.title => l10n.sortTitle,
    AlbumSort.artist => l10n.sortArtist,
    AlbumSort.year => l10n.sortYear,
    AlbumSort.added => l10n.sortAdded,
  };
}

extension SongSortLabel on SongSort {
  String label(AppLocalizations l10n) => switch (this) {
    SongSort.title => l10n.sortTitle,
    SongSort.artist => l10n.sortArtist,
    SongSort.added => l10n.sortAdded,
  };
}
