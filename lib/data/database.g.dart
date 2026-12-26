// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $SongsTable extends Songs with TableInfo<$SongsTable, SongRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SongsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _audioIdMeta = const VerificationMeta(
    'audioId',
  );
  @override
  late final GeneratedColumn<String> audioId = GeneratedColumn<String>(
    'audio_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _soundStartMsMeta = const VerificationMeta(
    'soundStartMs',
  );
  @override
  late final GeneratedColumn<int> soundStartMs = GeneratedColumn<int>(
    'sound_start_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _soundEndMsMeta = const VerificationMeta(
    'soundEndMs',
  );
  @override
  late final GeneratedColumn<int> soundEndMs = GeneratedColumn<int>(
    'sound_end_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _favoritedAtMeta = const VerificationMeta(
    'favoritedAt',
  );
  @override
  late final GeneratedColumn<DateTime> favoritedAt = GeneratedColumn<DateTime>(
    'favorited_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    audioId,
    durationMs,
    soundStartMs,
    soundEndMs,
    addedAt,
    favoritedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'songs';
  @override
  VerificationContext validateIntegrity(
    Insertable<SongRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('audio_id')) {
      context.handle(
        _audioIdMeta,
        audioId.isAcceptableOrUnknown(data['audio_id']!, _audioIdMeta),
      );
    } else if (isInserting) {
      context.missing(_audioIdMeta);
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    } else if (isInserting) {
      context.missing(_durationMsMeta);
    }
    if (data.containsKey('sound_start_ms')) {
      context.handle(
        _soundStartMsMeta,
        soundStartMs.isAcceptableOrUnknown(
          data['sound_start_ms']!,
          _soundStartMsMeta,
        ),
      );
    }
    if (data.containsKey('sound_end_ms')) {
      context.handle(
        _soundEndMsMeta,
        soundEndMs.isAcceptableOrUnknown(
          data['sound_end_ms']!,
          _soundEndMsMeta,
        ),
      );
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('favorited_at')) {
      context.handle(
        _favoritedAtMeta,
        favoritedAt.isAcceptableOrUnknown(
          data['favorited_at']!,
          _favoritedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SongRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SongRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      audioId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}audio_id'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      soundStartMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sound_start_ms'],
      ),
      soundEndMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sound_end_ms'],
      ),
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      )!,
      favoritedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}favorited_at'],
      ),
    );
  }

  @override
  $SongsTable createAlias(String alias) {
    return $SongsTable(attachedDatabase, alias);
  }
}

class SongRow extends DataClass implements Insertable<SongRow> {
  final int id;

  /// Finds the song again in a file that was moved or retagged.
  final String audioId;

  /// 0 when unknown.
  final int durationMs;

  /// Where its sound starts, or null until it is analyzed.
  final int? soundStartMs;

  /// Where its sound ends, or null when that is not known or at the end of the file.
  final int? soundEndMs;
  final DateTime addedAt;
  final DateTime? favoritedAt;
  const SongRow({
    required this.id,
    required this.audioId,
    required this.durationMs,
    this.soundStartMs,
    this.soundEndMs,
    required this.addedAt,
    this.favoritedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['audio_id'] = Variable<String>(audioId);
    map['duration_ms'] = Variable<int>(durationMs);
    if (!nullToAbsent || soundStartMs != null) {
      map['sound_start_ms'] = Variable<int>(soundStartMs);
    }
    if (!nullToAbsent || soundEndMs != null) {
      map['sound_end_ms'] = Variable<int>(soundEndMs);
    }
    map['added_at'] = Variable<DateTime>(addedAt);
    if (!nullToAbsent || favoritedAt != null) {
      map['favorited_at'] = Variable<DateTime>(favoritedAt);
    }
    return map;
  }

  SongsCompanion toCompanion(bool nullToAbsent) {
    return SongsCompanion(
      id: Value(id),
      audioId: Value(audioId),
      durationMs: Value(durationMs),
      soundStartMs: soundStartMs == null && nullToAbsent
          ? const Value.absent()
          : Value(soundStartMs),
      soundEndMs: soundEndMs == null && nullToAbsent
          ? const Value.absent()
          : Value(soundEndMs),
      addedAt: Value(addedAt),
      favoritedAt: favoritedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(favoritedAt),
    );
  }

  factory SongRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SongRow(
      id: serializer.fromJson<int>(json['id']),
      audioId: serializer.fromJson<String>(json['audioId']),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      soundStartMs: serializer.fromJson<int?>(json['soundStartMs']),
      soundEndMs: serializer.fromJson<int?>(json['soundEndMs']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      favoritedAt: serializer.fromJson<DateTime?>(json['favoritedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'audioId': serializer.toJson<String>(audioId),
      'durationMs': serializer.toJson<int>(durationMs),
      'soundStartMs': serializer.toJson<int?>(soundStartMs),
      'soundEndMs': serializer.toJson<int?>(soundEndMs),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'favoritedAt': serializer.toJson<DateTime?>(favoritedAt),
    };
  }

  SongRow copyWith({
    int? id,
    String? audioId,
    int? durationMs,
    Value<int?> soundStartMs = const Value.absent(),
    Value<int?> soundEndMs = const Value.absent(),
    DateTime? addedAt,
    Value<DateTime?> favoritedAt = const Value.absent(),
  }) => SongRow(
    id: id ?? this.id,
    audioId: audioId ?? this.audioId,
    durationMs: durationMs ?? this.durationMs,
    soundStartMs: soundStartMs.present ? soundStartMs.value : this.soundStartMs,
    soundEndMs: soundEndMs.present ? soundEndMs.value : this.soundEndMs,
    addedAt: addedAt ?? this.addedAt,
    favoritedAt: favoritedAt.present ? favoritedAt.value : this.favoritedAt,
  );
  SongRow copyWithCompanion(SongsCompanion data) {
    return SongRow(
      id: data.id.present ? data.id.value : this.id,
      audioId: data.audioId.present ? data.audioId.value : this.audioId,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      soundStartMs: data.soundStartMs.present
          ? data.soundStartMs.value
          : this.soundStartMs,
      soundEndMs: data.soundEndMs.present
          ? data.soundEndMs.value
          : this.soundEndMs,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      favoritedAt: data.favoritedAt.present
          ? data.favoritedAt.value
          : this.favoritedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SongRow(')
          ..write('id: $id, ')
          ..write('audioId: $audioId, ')
          ..write('durationMs: $durationMs, ')
          ..write('soundStartMs: $soundStartMs, ')
          ..write('soundEndMs: $soundEndMs, ')
          ..write('addedAt: $addedAt, ')
          ..write('favoritedAt: $favoritedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    audioId,
    durationMs,
    soundStartMs,
    soundEndMs,
    addedAt,
    favoritedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SongRow &&
          other.id == this.id &&
          other.audioId == this.audioId &&
          other.durationMs == this.durationMs &&
          other.soundStartMs == this.soundStartMs &&
          other.soundEndMs == this.soundEndMs &&
          other.addedAt == this.addedAt &&
          other.favoritedAt == this.favoritedAt);
}

class SongsCompanion extends UpdateCompanion<SongRow> {
  final Value<int> id;
  final Value<String> audioId;
  final Value<int> durationMs;
  final Value<int?> soundStartMs;
  final Value<int?> soundEndMs;
  final Value<DateTime> addedAt;
  final Value<DateTime?> favoritedAt;
  const SongsCompanion({
    this.id = const Value.absent(),
    this.audioId = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.soundStartMs = const Value.absent(),
    this.soundEndMs = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.favoritedAt = const Value.absent(),
  });
  SongsCompanion.insert({
    this.id = const Value.absent(),
    required String audioId,
    required int durationMs,
    this.soundStartMs = const Value.absent(),
    this.soundEndMs = const Value.absent(),
    required DateTime addedAt,
    this.favoritedAt = const Value.absent(),
  }) : audioId = Value(audioId),
       durationMs = Value(durationMs),
       addedAt = Value(addedAt);
  static Insertable<SongRow> custom({
    Expression<int>? id,
    Expression<String>? audioId,
    Expression<int>? durationMs,
    Expression<int>? soundStartMs,
    Expression<int>? soundEndMs,
    Expression<DateTime>? addedAt,
    Expression<DateTime>? favoritedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (audioId != null) 'audio_id': audioId,
      if (durationMs != null) 'duration_ms': durationMs,
      if (soundStartMs != null) 'sound_start_ms': soundStartMs,
      if (soundEndMs != null) 'sound_end_ms': soundEndMs,
      if (addedAt != null) 'added_at': addedAt,
      if (favoritedAt != null) 'favorited_at': favoritedAt,
    });
  }

  SongsCompanion copyWith({
    Value<int>? id,
    Value<String>? audioId,
    Value<int>? durationMs,
    Value<int?>? soundStartMs,
    Value<int?>? soundEndMs,
    Value<DateTime>? addedAt,
    Value<DateTime?>? favoritedAt,
  }) {
    return SongsCompanion(
      id: id ?? this.id,
      audioId: audioId ?? this.audioId,
      durationMs: durationMs ?? this.durationMs,
      soundStartMs: soundStartMs ?? this.soundStartMs,
      soundEndMs: soundEndMs ?? this.soundEndMs,
      addedAt: addedAt ?? this.addedAt,
      favoritedAt: favoritedAt ?? this.favoritedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (audioId.present) {
      map['audio_id'] = Variable<String>(audioId.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (soundStartMs.present) {
      map['sound_start_ms'] = Variable<int>(soundStartMs.value);
    }
    if (soundEndMs.present) {
      map['sound_end_ms'] = Variable<int>(soundEndMs.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (favoritedAt.present) {
      map['favorited_at'] = Variable<DateTime>(favoritedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SongsCompanion(')
          ..write('id: $id, ')
          ..write('audioId: $audioId, ')
          ..write('durationMs: $durationMs, ')
          ..write('soundStartMs: $soundStartMs, ')
          ..write('soundEndMs: $soundEndMs, ')
          ..write('addedAt: $addedAt, ')
          ..write('favoritedAt: $favoritedAt')
          ..write(')'))
        .toString();
  }
}

class $FilesTable extends Files with TableInfo<$FilesTable, FileRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<int> songId = GeneratedColumn<int>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  static const VerificationMeta _sizeMeta = const VerificationMeta('size');
  @override
  late final GeneratedColumn<int> size = GeneratedColumn<int>(
    'size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modifiedAtMeta = const VerificationMeta(
    'modifiedAt',
  );
  @override
  late final GeneratedColumn<DateTime> modifiedAt = GeneratedColumn<DateTime>(
    'modified_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _artistMeta = const VerificationMeta('artist');
  @override
  late final GeneratedColumn<String> artist = GeneratedColumn<String>(
    'artist',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> artists =
      GeneratedColumn<String>(
        'artists',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<List<String>>($FilesTable.$converterartists);
  static const VerificationMeta _albumMeta = const VerificationMeta('album');
  @override
  late final GeneratedColumn<String> album = GeneratedColumn<String>(
    'album',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _albumArtistMeta = const VerificationMeta(
    'albumArtist',
  );
  @override
  late final GeneratedColumn<String> albumArtist = GeneratedColumn<String>(
    'album_artist',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> genres =
      GeneratedColumn<String>(
        'genres',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<List<String>>($FilesTable.$convertergenres);
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> languages =
      GeneratedColumn<String>(
        'languages',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<List<String>>($FilesTable.$converterlanguages);
  static const VerificationMeta _trackMeta = const VerificationMeta('track');
  @override
  late final GeneratedColumn<int> track = GeneratedColumn<int>(
    'track',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _discMeta = const VerificationMeta('disc');
  @override
  late final GeneratedColumn<int> disc = GeneratedColumn<int>(
    'disc',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _trackGainMeta = const VerificationMeta(
    'trackGain',
  );
  @override
  late final GeneratedColumn<double> trackGain = GeneratedColumn<double>(
    'track_gain',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _trackPeakMeta = const VerificationMeta(
    'trackPeak',
  );
  @override
  late final GeneratedColumn<double> trackPeak = GeneratedColumn<double>(
    'track_peak',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _albumGainMeta = const VerificationMeta(
    'albumGain',
  );
  @override
  late final GeneratedColumn<double> albumGain = GeneratedColumn<double>(
    'album_gain',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _albumPeakMeta = const VerificationMeta(
    'albumPeak',
  );
  @override
  late final GeneratedColumn<double> albumPeak = GeneratedColumn<double>(
    'album_peak',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  @override
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _searchMeta = const VerificationMeta('search');
  @override
  late final GeneratedColumn<String> search = GeneratedColumn<String>(
    'search',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortKeyMeta = const VerificationMeta(
    'sortKey',
  );
  @override
  late final GeneratedColumn<String> sortKey = GeneratedColumn<String>(
    'sort_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _artistSortMeta = const VerificationMeta(
    'artistSort',
  );
  @override
  late final GeneratedColumn<String> artistSort = GeneratedColumn<String>(
    'artist_sort',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _albumSortMeta = const VerificationMeta(
    'albumSort',
  );
  @override
  late final GeneratedColumn<String> albumSort = GeneratedColumn<String>(
    'album_sort',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    path,
    songId,
    size,
    modifiedAt,
    title,
    artist,
    artists,
    album,
    albumArtist,
    genres,
    languages,
    track,
    disc,
    date,
    trackGain,
    trackPeak,
    albumGain,
    albumPeak,
    cover,
    search,
    sortKey,
    artistSort,
    albumSort,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'files';
  @override
  VerificationContext validateIntegrity(
    Insertable<FileRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    if (data.containsKey('size')) {
      context.handle(
        _sizeMeta,
        size.isAcceptableOrUnknown(data['size']!, _sizeMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeMeta);
    }
    if (data.containsKey('modified_at')) {
      context.handle(
        _modifiedAtMeta,
        modifiedAt.isAcceptableOrUnknown(data['modified_at']!, _modifiedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_modifiedAtMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('artist')) {
      context.handle(
        _artistMeta,
        artist.isAcceptableOrUnknown(data['artist']!, _artistMeta),
      );
    } else if (isInserting) {
      context.missing(_artistMeta);
    }
    if (data.containsKey('album')) {
      context.handle(
        _albumMeta,
        album.isAcceptableOrUnknown(data['album']!, _albumMeta),
      );
    } else if (isInserting) {
      context.missing(_albumMeta);
    }
    if (data.containsKey('album_artist')) {
      context.handle(
        _albumArtistMeta,
        albumArtist.isAcceptableOrUnknown(
          data['album_artist']!,
          _albumArtistMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_albumArtistMeta);
    }
    if (data.containsKey('track')) {
      context.handle(
        _trackMeta,
        track.isAcceptableOrUnknown(data['track']!, _trackMeta),
      );
    } else if (isInserting) {
      context.missing(_trackMeta);
    }
    if (data.containsKey('disc')) {
      context.handle(
        _discMeta,
        disc.isAcceptableOrUnknown(data['disc']!, _discMeta),
      );
    } else if (isInserting) {
      context.missing(_discMeta);
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('track_gain')) {
      context.handle(
        _trackGainMeta,
        trackGain.isAcceptableOrUnknown(data['track_gain']!, _trackGainMeta),
      );
    }
    if (data.containsKey('track_peak')) {
      context.handle(
        _trackPeakMeta,
        trackPeak.isAcceptableOrUnknown(data['track_peak']!, _trackPeakMeta),
      );
    }
    if (data.containsKey('album_gain')) {
      context.handle(
        _albumGainMeta,
        albumGain.isAcceptableOrUnknown(data['album_gain']!, _albumGainMeta),
      );
    }
    if (data.containsKey('album_peak')) {
      context.handle(
        _albumPeakMeta,
        albumPeak.isAcceptableOrUnknown(data['album_peak']!, _albumPeakMeta),
      );
    }
    if (data.containsKey('cover')) {
      context.handle(
        _coverMeta,
        cover.isAcceptableOrUnknown(data['cover']!, _coverMeta),
      );
    }
    if (data.containsKey('search')) {
      context.handle(
        _searchMeta,
        search.isAcceptableOrUnknown(data['search']!, _searchMeta),
      );
    } else if (isInserting) {
      context.missing(_searchMeta);
    }
    if (data.containsKey('sort_key')) {
      context.handle(
        _sortKeyMeta,
        sortKey.isAcceptableOrUnknown(data['sort_key']!, _sortKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_sortKeyMeta);
    }
    if (data.containsKey('artist_sort')) {
      context.handle(
        _artistSortMeta,
        artistSort.isAcceptableOrUnknown(data['artist_sort']!, _artistSortMeta),
      );
    }
    if (data.containsKey('album_sort')) {
      context.handle(
        _albumSortMeta,
        albumSort.isAcceptableOrUnknown(data['album_sort']!, _albumSortMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {path};
  @override
  FileRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FileRow(
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}song_id'],
      )!,
      size: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size'],
      )!,
      modifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}modified_at'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      artist: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}artist'],
      )!,
      artists: $FilesTable.$converterartists.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}artists'],
        )!,
      ),
      album: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album'],
      )!,
      albumArtist: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album_artist'],
      )!,
      genres: $FilesTable.$convertergenres.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}genres'],
        )!,
      ),
      languages: $FilesTable.$converterlanguages.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}languages'],
        )!,
      ),
      track: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}track'],
      )!,
      disc: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}disc'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date'],
      )!,
      trackGain: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}track_gain'],
      ),
      trackPeak: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}track_peak'],
      ),
      albumGain: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}album_gain'],
      ),
      albumPeak: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}album_peak'],
      ),
      cover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover'],
      ),
      search: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}search'],
      )!,
      sortKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sort_key'],
      )!,
      artistSort: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}artist_sort'],
      ),
      albumSort: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album_sort'],
      ),
    );
  }

  @override
  $FilesTable createAlias(String alias) {
    return $FilesTable(attachedDatabase, alias);
  }

  static TypeConverter<List<String>, String> $converterartists =
      const _Strings();
  static TypeConverter<List<String>, String> $convertergenres =
      const _Strings();
  static TypeConverter<List<String>, String> $converterlanguages =
      const _Strings();
}

class FileRow extends DataClass implements Insertable<FileRow> {
  final String path;
  final int songId;
  final int size;
  final DateTime modifiedAt;
  final String title;
  final String artist;
  final List<String> artists;
  final String album;
  final String albumArtist;
  final List<String> genres;
  final List<String> languages;
  final int track;
  final int disc;
  final String date;
  final double? trackGain;
  final double? trackPeak;
  final double? albumGain;
  final double? albumPeak;
  final String? cover;
  final String search;
  final String sortKey;
  final String? artistSort;
  final String? albumSort;
  const FileRow({
    required this.path,
    required this.songId,
    required this.size,
    required this.modifiedAt,
    required this.title,
    required this.artist,
    required this.artists,
    required this.album,
    required this.albumArtist,
    required this.genres,
    required this.languages,
    required this.track,
    required this.disc,
    required this.date,
    this.trackGain,
    this.trackPeak,
    this.albumGain,
    this.albumPeak,
    this.cover,
    required this.search,
    required this.sortKey,
    this.artistSort,
    this.albumSort,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['path'] = Variable<String>(path);
    map['song_id'] = Variable<int>(songId);
    map['size'] = Variable<int>(size);
    map['modified_at'] = Variable<DateTime>(modifiedAt);
    map['title'] = Variable<String>(title);
    map['artist'] = Variable<String>(artist);
    {
      map['artists'] = Variable<String>(
        $FilesTable.$converterartists.toSql(artists),
      );
    }
    map['album'] = Variable<String>(album);
    map['album_artist'] = Variable<String>(albumArtist);
    {
      map['genres'] = Variable<String>(
        $FilesTable.$convertergenres.toSql(genres),
      );
    }
    {
      map['languages'] = Variable<String>(
        $FilesTable.$converterlanguages.toSql(languages),
      );
    }
    map['track'] = Variable<int>(track);
    map['disc'] = Variable<int>(disc);
    map['date'] = Variable<String>(date);
    if (!nullToAbsent || trackGain != null) {
      map['track_gain'] = Variable<double>(trackGain);
    }
    if (!nullToAbsent || trackPeak != null) {
      map['track_peak'] = Variable<double>(trackPeak);
    }
    if (!nullToAbsent || albumGain != null) {
      map['album_gain'] = Variable<double>(albumGain);
    }
    if (!nullToAbsent || albumPeak != null) {
      map['album_peak'] = Variable<double>(albumPeak);
    }
    if (!nullToAbsent || cover != null) {
      map['cover'] = Variable<String>(cover);
    }
    map['search'] = Variable<String>(search);
    map['sort_key'] = Variable<String>(sortKey);
    if (!nullToAbsent || artistSort != null) {
      map['artist_sort'] = Variable<String>(artistSort);
    }
    if (!nullToAbsent || albumSort != null) {
      map['album_sort'] = Variable<String>(albumSort);
    }
    return map;
  }

  FilesCompanion toCompanion(bool nullToAbsent) {
    return FilesCompanion(
      path: Value(path),
      songId: Value(songId),
      size: Value(size),
      modifiedAt: Value(modifiedAt),
      title: Value(title),
      artist: Value(artist),
      artists: Value(artists),
      album: Value(album),
      albumArtist: Value(albumArtist),
      genres: Value(genres),
      languages: Value(languages),
      track: Value(track),
      disc: Value(disc),
      date: Value(date),
      trackGain: trackGain == null && nullToAbsent
          ? const Value.absent()
          : Value(trackGain),
      trackPeak: trackPeak == null && nullToAbsent
          ? const Value.absent()
          : Value(trackPeak),
      albumGain: albumGain == null && nullToAbsent
          ? const Value.absent()
          : Value(albumGain),
      albumPeak: albumPeak == null && nullToAbsent
          ? const Value.absent()
          : Value(albumPeak),
      cover: cover == null && nullToAbsent
          ? const Value.absent()
          : Value(cover),
      search: Value(search),
      sortKey: Value(sortKey),
      artistSort: artistSort == null && nullToAbsent
          ? const Value.absent()
          : Value(artistSort),
      albumSort: albumSort == null && nullToAbsent
          ? const Value.absent()
          : Value(albumSort),
    );
  }

  factory FileRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FileRow(
      path: serializer.fromJson<String>(json['path']),
      songId: serializer.fromJson<int>(json['songId']),
      size: serializer.fromJson<int>(json['size']),
      modifiedAt: serializer.fromJson<DateTime>(json['modifiedAt']),
      title: serializer.fromJson<String>(json['title']),
      artist: serializer.fromJson<String>(json['artist']),
      artists: serializer.fromJson<List<String>>(json['artists']),
      album: serializer.fromJson<String>(json['album']),
      albumArtist: serializer.fromJson<String>(json['albumArtist']),
      genres: serializer.fromJson<List<String>>(json['genres']),
      languages: serializer.fromJson<List<String>>(json['languages']),
      track: serializer.fromJson<int>(json['track']),
      disc: serializer.fromJson<int>(json['disc']),
      date: serializer.fromJson<String>(json['date']),
      trackGain: serializer.fromJson<double?>(json['trackGain']),
      trackPeak: serializer.fromJson<double?>(json['trackPeak']),
      albumGain: serializer.fromJson<double?>(json['albumGain']),
      albumPeak: serializer.fromJson<double?>(json['albumPeak']),
      cover: serializer.fromJson<String?>(json['cover']),
      search: serializer.fromJson<String>(json['search']),
      sortKey: serializer.fromJson<String>(json['sortKey']),
      artistSort: serializer.fromJson<String?>(json['artistSort']),
      albumSort: serializer.fromJson<String?>(json['albumSort']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'path': serializer.toJson<String>(path),
      'songId': serializer.toJson<int>(songId),
      'size': serializer.toJson<int>(size),
      'modifiedAt': serializer.toJson<DateTime>(modifiedAt),
      'title': serializer.toJson<String>(title),
      'artist': serializer.toJson<String>(artist),
      'artists': serializer.toJson<List<String>>(artists),
      'album': serializer.toJson<String>(album),
      'albumArtist': serializer.toJson<String>(albumArtist),
      'genres': serializer.toJson<List<String>>(genres),
      'languages': serializer.toJson<List<String>>(languages),
      'track': serializer.toJson<int>(track),
      'disc': serializer.toJson<int>(disc),
      'date': serializer.toJson<String>(date),
      'trackGain': serializer.toJson<double?>(trackGain),
      'trackPeak': serializer.toJson<double?>(trackPeak),
      'albumGain': serializer.toJson<double?>(albumGain),
      'albumPeak': serializer.toJson<double?>(albumPeak),
      'cover': serializer.toJson<String?>(cover),
      'search': serializer.toJson<String>(search),
      'sortKey': serializer.toJson<String>(sortKey),
      'artistSort': serializer.toJson<String?>(artistSort),
      'albumSort': serializer.toJson<String?>(albumSort),
    };
  }

  FileRow copyWith({
    String? path,
    int? songId,
    int? size,
    DateTime? modifiedAt,
    String? title,
    String? artist,
    List<String>? artists,
    String? album,
    String? albumArtist,
    List<String>? genres,
    List<String>? languages,
    int? track,
    int? disc,
    String? date,
    Value<double?> trackGain = const Value.absent(),
    Value<double?> trackPeak = const Value.absent(),
    Value<double?> albumGain = const Value.absent(),
    Value<double?> albumPeak = const Value.absent(),
    Value<String?> cover = const Value.absent(),
    String? search,
    String? sortKey,
    Value<String?> artistSort = const Value.absent(),
    Value<String?> albumSort = const Value.absent(),
  }) => FileRow(
    path: path ?? this.path,
    songId: songId ?? this.songId,
    size: size ?? this.size,
    modifiedAt: modifiedAt ?? this.modifiedAt,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    artists: artists ?? this.artists,
    album: album ?? this.album,
    albumArtist: albumArtist ?? this.albumArtist,
    genres: genres ?? this.genres,
    languages: languages ?? this.languages,
    track: track ?? this.track,
    disc: disc ?? this.disc,
    date: date ?? this.date,
    trackGain: trackGain.present ? trackGain.value : this.trackGain,
    trackPeak: trackPeak.present ? trackPeak.value : this.trackPeak,
    albumGain: albumGain.present ? albumGain.value : this.albumGain,
    albumPeak: albumPeak.present ? albumPeak.value : this.albumPeak,
    cover: cover.present ? cover.value : this.cover,
    search: search ?? this.search,
    sortKey: sortKey ?? this.sortKey,
    artistSort: artistSort.present ? artistSort.value : this.artistSort,
    albumSort: albumSort.present ? albumSort.value : this.albumSort,
  );
  FileRow copyWithCompanion(FilesCompanion data) {
    return FileRow(
      path: data.path.present ? data.path.value : this.path,
      songId: data.songId.present ? data.songId.value : this.songId,
      size: data.size.present ? data.size.value : this.size,
      modifiedAt: data.modifiedAt.present
          ? data.modifiedAt.value
          : this.modifiedAt,
      title: data.title.present ? data.title.value : this.title,
      artist: data.artist.present ? data.artist.value : this.artist,
      artists: data.artists.present ? data.artists.value : this.artists,
      album: data.album.present ? data.album.value : this.album,
      albumArtist: data.albumArtist.present
          ? data.albumArtist.value
          : this.albumArtist,
      genres: data.genres.present ? data.genres.value : this.genres,
      languages: data.languages.present ? data.languages.value : this.languages,
      track: data.track.present ? data.track.value : this.track,
      disc: data.disc.present ? data.disc.value : this.disc,
      date: data.date.present ? data.date.value : this.date,
      trackGain: data.trackGain.present ? data.trackGain.value : this.trackGain,
      trackPeak: data.trackPeak.present ? data.trackPeak.value : this.trackPeak,
      albumGain: data.albumGain.present ? data.albumGain.value : this.albumGain,
      albumPeak: data.albumPeak.present ? data.albumPeak.value : this.albumPeak,
      cover: data.cover.present ? data.cover.value : this.cover,
      search: data.search.present ? data.search.value : this.search,
      sortKey: data.sortKey.present ? data.sortKey.value : this.sortKey,
      artistSort: data.artistSort.present
          ? data.artistSort.value
          : this.artistSort,
      albumSort: data.albumSort.present ? data.albumSort.value : this.albumSort,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FileRow(')
          ..write('path: $path, ')
          ..write('songId: $songId, ')
          ..write('size: $size, ')
          ..write('modifiedAt: $modifiedAt, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('artists: $artists, ')
          ..write('album: $album, ')
          ..write('albumArtist: $albumArtist, ')
          ..write('genres: $genres, ')
          ..write('languages: $languages, ')
          ..write('track: $track, ')
          ..write('disc: $disc, ')
          ..write('date: $date, ')
          ..write('trackGain: $trackGain, ')
          ..write('trackPeak: $trackPeak, ')
          ..write('albumGain: $albumGain, ')
          ..write('albumPeak: $albumPeak, ')
          ..write('cover: $cover, ')
          ..write('search: $search, ')
          ..write('sortKey: $sortKey, ')
          ..write('artistSort: $artistSort, ')
          ..write('albumSort: $albumSort')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    path,
    songId,
    size,
    modifiedAt,
    title,
    artist,
    artists,
    album,
    albumArtist,
    genres,
    languages,
    track,
    disc,
    date,
    trackGain,
    trackPeak,
    albumGain,
    albumPeak,
    cover,
    search,
    sortKey,
    artistSort,
    albumSort,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FileRow &&
          other.path == this.path &&
          other.songId == this.songId &&
          other.size == this.size &&
          other.modifiedAt == this.modifiedAt &&
          other.title == this.title &&
          other.artist == this.artist &&
          other.artists == this.artists &&
          other.album == this.album &&
          other.albumArtist == this.albumArtist &&
          other.genres == this.genres &&
          other.languages == this.languages &&
          other.track == this.track &&
          other.disc == this.disc &&
          other.date == this.date &&
          other.trackGain == this.trackGain &&
          other.trackPeak == this.trackPeak &&
          other.albumGain == this.albumGain &&
          other.albumPeak == this.albumPeak &&
          other.cover == this.cover &&
          other.search == this.search &&
          other.sortKey == this.sortKey &&
          other.artistSort == this.artistSort &&
          other.albumSort == this.albumSort);
}

class FilesCompanion extends UpdateCompanion<FileRow> {
  final Value<String> path;
  final Value<int> songId;
  final Value<int> size;
  final Value<DateTime> modifiedAt;
  final Value<String> title;
  final Value<String> artist;
  final Value<List<String>> artists;
  final Value<String> album;
  final Value<String> albumArtist;
  final Value<List<String>> genres;
  final Value<List<String>> languages;
  final Value<int> track;
  final Value<int> disc;
  final Value<String> date;
  final Value<double?> trackGain;
  final Value<double?> trackPeak;
  final Value<double?> albumGain;
  final Value<double?> albumPeak;
  final Value<String?> cover;
  final Value<String> search;
  final Value<String> sortKey;
  final Value<String?> artistSort;
  final Value<String?> albumSort;
  final Value<int> rowid;
  const FilesCompanion({
    this.path = const Value.absent(),
    this.songId = const Value.absent(),
    this.size = const Value.absent(),
    this.modifiedAt = const Value.absent(),
    this.title = const Value.absent(),
    this.artist = const Value.absent(),
    this.artists = const Value.absent(),
    this.album = const Value.absent(),
    this.albumArtist = const Value.absent(),
    this.genres = const Value.absent(),
    this.languages = const Value.absent(),
    this.track = const Value.absent(),
    this.disc = const Value.absent(),
    this.date = const Value.absent(),
    this.trackGain = const Value.absent(),
    this.trackPeak = const Value.absent(),
    this.albumGain = const Value.absent(),
    this.albumPeak = const Value.absent(),
    this.cover = const Value.absent(),
    this.search = const Value.absent(),
    this.sortKey = const Value.absent(),
    this.artistSort = const Value.absent(),
    this.albumSort = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FilesCompanion.insert({
    required String path,
    required int songId,
    required int size,
    required DateTime modifiedAt,
    required String title,
    required String artist,
    required List<String> artists,
    required String album,
    required String albumArtist,
    required List<String> genres,
    required List<String> languages,
    required int track,
    required int disc,
    required String date,
    this.trackGain = const Value.absent(),
    this.trackPeak = const Value.absent(),
    this.albumGain = const Value.absent(),
    this.albumPeak = const Value.absent(),
    this.cover = const Value.absent(),
    required String search,
    required String sortKey,
    this.artistSort = const Value.absent(),
    this.albumSort = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : path = Value(path),
       songId = Value(songId),
       size = Value(size),
       modifiedAt = Value(modifiedAt),
       title = Value(title),
       artist = Value(artist),
       artists = Value(artists),
       album = Value(album),
       albumArtist = Value(albumArtist),
       genres = Value(genres),
       languages = Value(languages),
       track = Value(track),
       disc = Value(disc),
       date = Value(date),
       search = Value(search),
       sortKey = Value(sortKey);
  static Insertable<FileRow> custom({
    Expression<String>? path,
    Expression<int>? songId,
    Expression<int>? size,
    Expression<DateTime>? modifiedAt,
    Expression<String>? title,
    Expression<String>? artist,
    Expression<String>? artists,
    Expression<String>? album,
    Expression<String>? albumArtist,
    Expression<String>? genres,
    Expression<String>? languages,
    Expression<int>? track,
    Expression<int>? disc,
    Expression<String>? date,
    Expression<double>? trackGain,
    Expression<double>? trackPeak,
    Expression<double>? albumGain,
    Expression<double>? albumPeak,
    Expression<String>? cover,
    Expression<String>? search,
    Expression<String>? sortKey,
    Expression<String>? artistSort,
    Expression<String>? albumSort,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (path != null) 'path': path,
      if (songId != null) 'song_id': songId,
      if (size != null) 'size': size,
      if (modifiedAt != null) 'modified_at': modifiedAt,
      if (title != null) 'title': title,
      if (artist != null) 'artist': artist,
      if (artists != null) 'artists': artists,
      if (album != null) 'album': album,
      if (albumArtist != null) 'album_artist': albumArtist,
      if (genres != null) 'genres': genres,
      if (languages != null) 'languages': languages,
      if (track != null) 'track': track,
      if (disc != null) 'disc': disc,
      if (date != null) 'date': date,
      if (trackGain != null) 'track_gain': trackGain,
      if (trackPeak != null) 'track_peak': trackPeak,
      if (albumGain != null) 'album_gain': albumGain,
      if (albumPeak != null) 'album_peak': albumPeak,
      if (cover != null) 'cover': cover,
      if (search != null) 'search': search,
      if (sortKey != null) 'sort_key': sortKey,
      if (artistSort != null) 'artist_sort': artistSort,
      if (albumSort != null) 'album_sort': albumSort,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FilesCompanion copyWith({
    Value<String>? path,
    Value<int>? songId,
    Value<int>? size,
    Value<DateTime>? modifiedAt,
    Value<String>? title,
    Value<String>? artist,
    Value<List<String>>? artists,
    Value<String>? album,
    Value<String>? albumArtist,
    Value<List<String>>? genres,
    Value<List<String>>? languages,
    Value<int>? track,
    Value<int>? disc,
    Value<String>? date,
    Value<double?>? trackGain,
    Value<double?>? trackPeak,
    Value<double?>? albumGain,
    Value<double?>? albumPeak,
    Value<String?>? cover,
    Value<String>? search,
    Value<String>? sortKey,
    Value<String?>? artistSort,
    Value<String?>? albumSort,
    Value<int>? rowid,
  }) {
    return FilesCompanion(
      path: path ?? this.path,
      songId: songId ?? this.songId,
      size: size ?? this.size,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      artists: artists ?? this.artists,
      album: album ?? this.album,
      albumArtist: albumArtist ?? this.albumArtist,
      genres: genres ?? this.genres,
      languages: languages ?? this.languages,
      track: track ?? this.track,
      disc: disc ?? this.disc,
      date: date ?? this.date,
      trackGain: trackGain ?? this.trackGain,
      trackPeak: trackPeak ?? this.trackPeak,
      albumGain: albumGain ?? this.albumGain,
      albumPeak: albumPeak ?? this.albumPeak,
      cover: cover ?? this.cover,
      search: search ?? this.search,
      sortKey: sortKey ?? this.sortKey,
      artistSort: artistSort ?? this.artistSort,
      albumSort: albumSort ?? this.albumSort,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (songId.present) {
      map['song_id'] = Variable<int>(songId.value);
    }
    if (size.present) {
      map['size'] = Variable<int>(size.value);
    }
    if (modifiedAt.present) {
      map['modified_at'] = Variable<DateTime>(modifiedAt.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (artist.present) {
      map['artist'] = Variable<String>(artist.value);
    }
    if (artists.present) {
      map['artists'] = Variable<String>(
        $FilesTable.$converterartists.toSql(artists.value),
      );
    }
    if (album.present) {
      map['album'] = Variable<String>(album.value);
    }
    if (albumArtist.present) {
      map['album_artist'] = Variable<String>(albumArtist.value);
    }
    if (genres.present) {
      map['genres'] = Variable<String>(
        $FilesTable.$convertergenres.toSql(genres.value),
      );
    }
    if (languages.present) {
      map['languages'] = Variable<String>(
        $FilesTable.$converterlanguages.toSql(languages.value),
      );
    }
    if (track.present) {
      map['track'] = Variable<int>(track.value);
    }
    if (disc.present) {
      map['disc'] = Variable<int>(disc.value);
    }
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (trackGain.present) {
      map['track_gain'] = Variable<double>(trackGain.value);
    }
    if (trackPeak.present) {
      map['track_peak'] = Variable<double>(trackPeak.value);
    }
    if (albumGain.present) {
      map['album_gain'] = Variable<double>(albumGain.value);
    }
    if (albumPeak.present) {
      map['album_peak'] = Variable<double>(albumPeak.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (search.present) {
      map['search'] = Variable<String>(search.value);
    }
    if (sortKey.present) {
      map['sort_key'] = Variable<String>(sortKey.value);
    }
    if (artistSort.present) {
      map['artist_sort'] = Variable<String>(artistSort.value);
    }
    if (albumSort.present) {
      map['album_sort'] = Variable<String>(albumSort.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FilesCompanion(')
          ..write('path: $path, ')
          ..write('songId: $songId, ')
          ..write('size: $size, ')
          ..write('modifiedAt: $modifiedAt, ')
          ..write('title: $title, ')
          ..write('artist: $artist, ')
          ..write('artists: $artists, ')
          ..write('album: $album, ')
          ..write('albumArtist: $albumArtist, ')
          ..write('genres: $genres, ')
          ..write('languages: $languages, ')
          ..write('track: $track, ')
          ..write('disc: $disc, ')
          ..write('date: $date, ')
          ..write('trackGain: $trackGain, ')
          ..write('trackPeak: $trackPeak, ')
          ..write('albumGain: $albumGain, ')
          ..write('albumPeak: $albumPeak, ')
          ..write('cover: $cover, ')
          ..write('search: $search, ')
          ..write('sortKey: $sortKey, ')
          ..write('artistSort: $artistSort, ')
          ..write('albumSort: $albumSort, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CoverSeedsTable extends CoverSeeds
    with TableInfo<$CoverSeedsTable, CoverRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CoverSeedsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seedMeta = const VerificationMeta('seed');
  @override
  late final GeneratedColumn<int> seed = GeneratedColumn<int>(
    'seed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, seed];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'covers';
  @override
  VerificationContext validateIntegrity(
    Insertable<CoverRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('seed')) {
      context.handle(
        _seedMeta,
        seed.isAcceptableOrUnknown(data['seed']!, _seedMeta),
      );
    } else if (isInserting) {
      context.missing(_seedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CoverRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CoverRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      seed: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seed'],
      )!,
    );
  }

  @override
  $CoverSeedsTable createAlias(String alias) {
    return $CoverSeedsTable(attachedDatabase, alias);
  }
}

class CoverRow extends DataClass implements Insertable<CoverRow> {
  /// The [Files.cover], which follows from the picture, so that another picture is another row.
  final String id;

  /// The color that a theme is made from.
  final int seed;
  const CoverRow({required this.id, required this.seed});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['seed'] = Variable<int>(seed);
    return map;
  }

  CoverSeedsCompanion toCompanion(bool nullToAbsent) {
    return CoverSeedsCompanion(id: Value(id), seed: Value(seed));
  }

  factory CoverRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CoverRow(
      id: serializer.fromJson<String>(json['id']),
      seed: serializer.fromJson<int>(json['seed']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'seed': serializer.toJson<int>(seed),
    };
  }

  CoverRow copyWith({String? id, int? seed}) =>
      CoverRow(id: id ?? this.id, seed: seed ?? this.seed);
  CoverRow copyWithCompanion(CoverSeedsCompanion data) {
    return CoverRow(
      id: data.id.present ? data.id.value : this.id,
      seed: data.seed.present ? data.seed.value : this.seed,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CoverRow(')
          ..write('id: $id, ')
          ..write('seed: $seed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, seed);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CoverRow && other.id == this.id && other.seed == this.seed);
}

class CoverSeedsCompanion extends UpdateCompanion<CoverRow> {
  final Value<String> id;
  final Value<int> seed;
  final Value<int> rowid;
  const CoverSeedsCompanion({
    this.id = const Value.absent(),
    this.seed = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CoverSeedsCompanion.insert({
    required String id,
    required int seed,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       seed = Value(seed);
  static Insertable<CoverRow> custom({
    Expression<String>? id,
    Expression<int>? seed,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (seed != null) 'seed': seed,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CoverSeedsCompanion copyWith({
    Value<String>? id,
    Value<int>? seed,
    Value<int>? rowid,
  }) {
    return CoverSeedsCompanion(
      id: id ?? this.id,
      seed: seed ?? this.seed,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (seed.present) {
      map['seed'] = Variable<int>(seed.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CoverSeedsCompanion(')
          ..write('id: $id, ')
          ..write('seed: $seed, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PlaylistsTable extends Playlists
    with TableInfo<$PlaylistsTable, PlaylistRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlaylistsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, position];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playlists';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlaylistRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlaylistRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaylistRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $PlaylistsTable createAlias(String alias) {
    return $PlaylistsTable(attachedDatabase, alias);
  }
}

class PlaylistRow extends DataClass implements Insertable<PlaylistRow> {
  final int id;
  final String name;
  final int position;
  const PlaylistRow({
    required this.id,
    required this.name,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['position'] = Variable<int>(position);
    return map;
  }

  PlaylistsCompanion toCompanion(bool nullToAbsent) {
    return PlaylistsCompanion(
      id: Value(id),
      name: Value(name),
      position: Value(position),
    );
  }

  factory PlaylistRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaylistRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'position': serializer.toJson<int>(position),
    };
  }

  PlaylistRow copyWith({int? id, String? name, int? position}) => PlaylistRow(
    id: id ?? this.id,
    name: name ?? this.name,
    position: position ?? this.position,
  );
  PlaylistRow copyWithCompanion(PlaylistsCompanion data) {
    return PlaylistRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaylistRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.position == this.position);
}

class PlaylistsCompanion extends UpdateCompanion<PlaylistRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> position;
  const PlaylistsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.position = const Value.absent(),
  });
  PlaylistsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required int position,
  }) : name = Value(name),
       position = Value(position);
  static Insertable<PlaylistRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? position,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (position != null) 'position': position,
    });
  }

  PlaylistsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? position,
  }) {
    return PlaylistsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      position: position ?? this.position,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }
}

class $PlaylistSongsTable extends PlaylistSongs
    with TableInfo<$PlaylistSongsTable, PlaylistSongRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlaylistSongsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _playlistIdMeta = const VerificationMeta(
    'playlistId',
  );
  @override
  late final GeneratedColumn<int> playlistId = GeneratedColumn<int>(
    'playlist_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES playlists (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<int> songId = GeneratedColumn<int>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [playlistId, position, songId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playlist_songs';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlaylistSongRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('playlist_id')) {
      context.handle(
        _playlistIdMeta,
        playlistId.isAcceptableOrUnknown(data['playlist_id']!, _playlistIdMeta),
      );
    } else if (isInserting) {
      context.missing(_playlistIdMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {playlistId, position};
  @override
  PlaylistSongRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaylistSongRow(
      playlistId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}playlist_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}song_id'],
      )!,
    );
  }

  @override
  $PlaylistSongsTable createAlias(String alias) {
    return $PlaylistSongsTable(attachedDatabase, alias);
  }
}

class PlaylistSongRow extends DataClass implements Insertable<PlaylistSongRow> {
  final int playlistId;
  final int position;
  final int songId;
  const PlaylistSongRow({
    required this.playlistId,
    required this.position,
    required this.songId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['playlist_id'] = Variable<int>(playlistId);
    map['position'] = Variable<int>(position);
    map['song_id'] = Variable<int>(songId);
    return map;
  }

  PlaylistSongsCompanion toCompanion(bool nullToAbsent) {
    return PlaylistSongsCompanion(
      playlistId: Value(playlistId),
      position: Value(position),
      songId: Value(songId),
    );
  }

  factory PlaylistSongRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaylistSongRow(
      playlistId: serializer.fromJson<int>(json['playlistId']),
      position: serializer.fromJson<int>(json['position']),
      songId: serializer.fromJson<int>(json['songId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'playlistId': serializer.toJson<int>(playlistId),
      'position': serializer.toJson<int>(position),
      'songId': serializer.toJson<int>(songId),
    };
  }

  PlaylistSongRow copyWith({int? playlistId, int? position, int? songId}) =>
      PlaylistSongRow(
        playlistId: playlistId ?? this.playlistId,
        position: position ?? this.position,
        songId: songId ?? this.songId,
      );
  PlaylistSongRow copyWithCompanion(PlaylistSongsCompanion data) {
    return PlaylistSongRow(
      playlistId: data.playlistId.present
          ? data.playlistId.value
          : this.playlistId,
      position: data.position.present ? data.position.value : this.position,
      songId: data.songId.present ? data.songId.value : this.songId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistSongRow(')
          ..write('playlistId: $playlistId, ')
          ..write('position: $position, ')
          ..write('songId: $songId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(playlistId, position, songId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaylistSongRow &&
          other.playlistId == this.playlistId &&
          other.position == this.position &&
          other.songId == this.songId);
}

class PlaylistSongsCompanion extends UpdateCompanion<PlaylistSongRow> {
  final Value<int> playlistId;
  final Value<int> position;
  final Value<int> songId;
  final Value<int> rowid;
  const PlaylistSongsCompanion({
    this.playlistId = const Value.absent(),
    this.position = const Value.absent(),
    this.songId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlaylistSongsCompanion.insert({
    required int playlistId,
    required int position,
    required int songId,
    this.rowid = const Value.absent(),
  }) : playlistId = Value(playlistId),
       position = Value(position),
       songId = Value(songId);
  static Insertable<PlaylistSongRow> custom({
    Expression<int>? playlistId,
    Expression<int>? position,
    Expression<int>? songId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (playlistId != null) 'playlist_id': playlistId,
      if (position != null) 'position': position,
      if (songId != null) 'song_id': songId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlaylistSongsCompanion copyWith({
    Value<int>? playlistId,
    Value<int>? position,
    Value<int>? songId,
    Value<int>? rowid,
  }) {
    return PlaylistSongsCompanion(
      playlistId: playlistId ?? this.playlistId,
      position: position ?? this.position,
      songId: songId ?? this.songId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (playlistId.present) {
      map['playlist_id'] = Variable<int>(playlistId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (songId.present) {
      map['song_id'] = Variable<int>(songId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaylistSongsCompanion(')
          ..write('playlistId: $playlistId, ')
          ..write('position: $position, ')
          ..write('songId: $songId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PlaysTable extends Plays with TableInfo<$PlaysTable, PlayRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlaysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<int> songId = GeneratedColumn<int>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _listenedMsMeta = const VerificationMeta(
    'listenedMs',
  );
  @override
  late final GeneratedColumn<int> listenedMs = GeneratedColumn<int>(
    'listened_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<PlayEnding, String> ending =
      GeneratedColumn<String>(
        'ending',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<PlayEnding>($PlaysTable.$converterending);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    songId,
    startedAt,
    listenedMs,
    ending,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plays';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlayRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('listened_ms')) {
      context.handle(
        _listenedMsMeta,
        listenedMs.isAcceptableOrUnknown(data['listened_ms']!, _listenedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_listenedMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlayRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlayRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}song_id'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}started_at'],
      )!,
      listenedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}listened_ms'],
      )!,
      ending: $PlaysTable.$converterending.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}ending'],
        )!,
      ),
    );
  }

  @override
  $PlaysTable createAlias(String alias) {
    return $PlaysTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<PlayEnding, String, String> $converterending =
      const EnumNameConverter<PlayEnding>(PlayEnding.values);
}

class PlayRow extends DataClass implements Insertable<PlayRow> {
  final int id;
  final int songId;
  final DateTime startedAt;

  /// Without the pauses.
  final int listenedMs;
  final PlayEnding ending;
  const PlayRow({
    required this.id,
    required this.songId,
    required this.startedAt,
    required this.listenedMs,
    required this.ending,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['song_id'] = Variable<int>(songId);
    map['started_at'] = Variable<DateTime>(startedAt);
    map['listened_ms'] = Variable<int>(listenedMs);
    {
      map['ending'] = Variable<String>(
        $PlaysTable.$converterending.toSql(ending),
      );
    }
    return map;
  }

  PlaysCompanion toCompanion(bool nullToAbsent) {
    return PlaysCompanion(
      id: Value(id),
      songId: Value(songId),
      startedAt: Value(startedAt),
      listenedMs: Value(listenedMs),
      ending: Value(ending),
    );
  }

  factory PlayRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlayRow(
      id: serializer.fromJson<int>(json['id']),
      songId: serializer.fromJson<int>(json['songId']),
      startedAt: serializer.fromJson<DateTime>(json['startedAt']),
      listenedMs: serializer.fromJson<int>(json['listenedMs']),
      ending: $PlaysTable.$converterending.fromJson(
        serializer.fromJson<String>(json['ending']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'songId': serializer.toJson<int>(songId),
      'startedAt': serializer.toJson<DateTime>(startedAt),
      'listenedMs': serializer.toJson<int>(listenedMs),
      'ending': serializer.toJson<String>(
        $PlaysTable.$converterending.toJson(ending),
      ),
    };
  }

  PlayRow copyWith({
    int? id,
    int? songId,
    DateTime? startedAt,
    int? listenedMs,
    PlayEnding? ending,
  }) => PlayRow(
    id: id ?? this.id,
    songId: songId ?? this.songId,
    startedAt: startedAt ?? this.startedAt,
    listenedMs: listenedMs ?? this.listenedMs,
    ending: ending ?? this.ending,
  );
  PlayRow copyWithCompanion(PlaysCompanion data) {
    return PlayRow(
      id: data.id.present ? data.id.value : this.id,
      songId: data.songId.present ? data.songId.value : this.songId,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      listenedMs: data.listenedMs.present
          ? data.listenedMs.value
          : this.listenedMs,
      ending: data.ending.present ? data.ending.value : this.ending,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlayRow(')
          ..write('id: $id, ')
          ..write('songId: $songId, ')
          ..write('startedAt: $startedAt, ')
          ..write('listenedMs: $listenedMs, ')
          ..write('ending: $ending')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, songId, startedAt, listenedMs, ending);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlayRow &&
          other.id == this.id &&
          other.songId == this.songId &&
          other.startedAt == this.startedAt &&
          other.listenedMs == this.listenedMs &&
          other.ending == this.ending);
}

class PlaysCompanion extends UpdateCompanion<PlayRow> {
  final Value<int> id;
  final Value<int> songId;
  final Value<DateTime> startedAt;
  final Value<int> listenedMs;
  final Value<PlayEnding> ending;
  const PlaysCompanion({
    this.id = const Value.absent(),
    this.songId = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.listenedMs = const Value.absent(),
    this.ending = const Value.absent(),
  });
  PlaysCompanion.insert({
    this.id = const Value.absent(),
    required int songId,
    required DateTime startedAt,
    required int listenedMs,
    required PlayEnding ending,
  }) : songId = Value(songId),
       startedAt = Value(startedAt),
       listenedMs = Value(listenedMs),
       ending = Value(ending);
  static Insertable<PlayRow> custom({
    Expression<int>? id,
    Expression<int>? songId,
    Expression<DateTime>? startedAt,
    Expression<int>? listenedMs,
    Expression<String>? ending,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (songId != null) 'song_id': songId,
      if (startedAt != null) 'started_at': startedAt,
      if (listenedMs != null) 'listened_ms': listenedMs,
      if (ending != null) 'ending': ending,
    });
  }

  PlaysCompanion copyWith({
    Value<int>? id,
    Value<int>? songId,
    Value<DateTime>? startedAt,
    Value<int>? listenedMs,
    Value<PlayEnding>? ending,
  }) {
    return PlaysCompanion(
      id: id ?? this.id,
      songId: songId ?? this.songId,
      startedAt: startedAt ?? this.startedAt,
      listenedMs: listenedMs ?? this.listenedMs,
      ending: ending ?? this.ending,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (songId.present) {
      map['song_id'] = Variable<int>(songId.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (listenedMs.present) {
      map['listened_ms'] = Variable<int>(listenedMs.value);
    }
    if (ending.present) {
      map['ending'] = Variable<String>(
        $PlaysTable.$converterending.toSql(ending.value),
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaysCompanion(')
          ..write('id: $id, ')
          ..write('songId: $songId, ')
          ..write('startedAt: $startedAt, ')
          ..write('listenedMs: $listenedMs, ')
          ..write('ending: $ending')
          ..write(')'))
        .toString();
  }
}

class $QueueSongsTable extends QueueSongs
    with TableInfo<$QueueSongsTable, QueueSongRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QueueSongsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _playPositionMeta = const VerificationMeta(
    'playPosition',
  );
  @override
  late final GeneratedColumn<int> playPosition = GeneratedColumn<int>(
    'play_position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _originalPositionMeta = const VerificationMeta(
    'originalPosition',
  );
  @override
  late final GeneratedColumn<int> originalPosition = GeneratedColumn<int>(
    'original_position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _songIdMeta = const VerificationMeta('songId');
  @override
  late final GeneratedColumn<int> songId = GeneratedColumn<int>(
    'song_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES songs (id)',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    playPosition,
    originalPosition,
    songId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'queue_songs';
  @override
  VerificationContext validateIntegrity(
    Insertable<QueueSongRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('play_position')) {
      context.handle(
        _playPositionMeta,
        playPosition.isAcceptableOrUnknown(
          data['play_position']!,
          _playPositionMeta,
        ),
      );
    }
    if (data.containsKey('original_position')) {
      context.handle(
        _originalPositionMeta,
        originalPosition.isAcceptableOrUnknown(
          data['original_position']!,
          _originalPositionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_originalPositionMeta);
    }
    if (data.containsKey('song_id')) {
      context.handle(
        _songIdMeta,
        songId.isAcceptableOrUnknown(data['song_id']!, _songIdMeta),
      );
    } else if (isInserting) {
      context.missing(_songIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {playPosition};
  @override
  QueueSongRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QueueSongRow(
      playPosition: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}play_position'],
      )!,
      originalPosition: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}original_position'],
      )!,
      songId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}song_id'],
      )!,
    );
  }

  @override
  $QueueSongsTable createAlias(String alias) {
    return $QueueSongsTable(attachedDatabase, alias);
  }
}

class QueueSongRow extends DataClass implements Insertable<QueueSongRow> {
  final int playPosition;

  /// Where the song goes back to when shuffle is turned off.
  final int originalPosition;
  final int songId;
  const QueueSongRow({
    required this.playPosition,
    required this.originalPosition,
    required this.songId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['play_position'] = Variable<int>(playPosition);
    map['original_position'] = Variable<int>(originalPosition);
    map['song_id'] = Variable<int>(songId);
    return map;
  }

  QueueSongsCompanion toCompanion(bool nullToAbsent) {
    return QueueSongsCompanion(
      playPosition: Value(playPosition),
      originalPosition: Value(originalPosition),
      songId: Value(songId),
    );
  }

  factory QueueSongRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QueueSongRow(
      playPosition: serializer.fromJson<int>(json['playPosition']),
      originalPosition: serializer.fromJson<int>(json['originalPosition']),
      songId: serializer.fromJson<int>(json['songId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'playPosition': serializer.toJson<int>(playPosition),
      'originalPosition': serializer.toJson<int>(originalPosition),
      'songId': serializer.toJson<int>(songId),
    };
  }

  QueueSongRow copyWith({
    int? playPosition,
    int? originalPosition,
    int? songId,
  }) => QueueSongRow(
    playPosition: playPosition ?? this.playPosition,
    originalPosition: originalPosition ?? this.originalPosition,
    songId: songId ?? this.songId,
  );
  QueueSongRow copyWithCompanion(QueueSongsCompanion data) {
    return QueueSongRow(
      playPosition: data.playPosition.present
          ? data.playPosition.value
          : this.playPosition,
      originalPosition: data.originalPosition.present
          ? data.originalPosition.value
          : this.originalPosition,
      songId: data.songId.present ? data.songId.value : this.songId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QueueSongRow(')
          ..write('playPosition: $playPosition, ')
          ..write('originalPosition: $originalPosition, ')
          ..write('songId: $songId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(playPosition, originalPosition, songId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QueueSongRow &&
          other.playPosition == this.playPosition &&
          other.originalPosition == this.originalPosition &&
          other.songId == this.songId);
}

class QueueSongsCompanion extends UpdateCompanion<QueueSongRow> {
  final Value<int> playPosition;
  final Value<int> originalPosition;
  final Value<int> songId;
  const QueueSongsCompanion({
    this.playPosition = const Value.absent(),
    this.originalPosition = const Value.absent(),
    this.songId = const Value.absent(),
  });
  QueueSongsCompanion.insert({
    this.playPosition = const Value.absent(),
    required int originalPosition,
    required int songId,
  }) : originalPosition = Value(originalPosition),
       songId = Value(songId);
  static Insertable<QueueSongRow> custom({
    Expression<int>? playPosition,
    Expression<int>? originalPosition,
    Expression<int>? songId,
  }) {
    return RawValuesInsertable({
      if (playPosition != null) 'play_position': playPosition,
      if (originalPosition != null) 'original_position': originalPosition,
      if (songId != null) 'song_id': songId,
    });
  }

  QueueSongsCompanion copyWith({
    Value<int>? playPosition,
    Value<int>? originalPosition,
    Value<int>? songId,
  }) {
    return QueueSongsCompanion(
      playPosition: playPosition ?? this.playPosition,
      originalPosition: originalPosition ?? this.originalPosition,
      songId: songId ?? this.songId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (playPosition.present) {
      map['play_position'] = Variable<int>(playPosition.value);
    }
    if (originalPosition.present) {
      map['original_position'] = Variable<int>(originalPosition.value);
    }
    if (songId.present) {
      map['song_id'] = Variable<int>(songId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QueueSongsCompanion(')
          ..write('playPosition: $playPosition, ')
          ..write('originalPosition: $originalPosition, ')
          ..write('songId: $songId')
          ..write(')'))
        .toString();
  }
}

class $PlaybackStatesTable extends PlaybackStates
    with TableInfo<$PlaybackStatesTable, PlaybackStateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlaybackStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _playPositionMeta = const VerificationMeta(
    'playPosition',
  );
  @override
  late final GeneratedColumn<int> playPosition = GeneratedColumn<int>(
    'play_position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _elapsedMsMeta = const VerificationMeta(
    'elapsedMs',
  );
  @override
  late final GeneratedColumn<int> elapsedMs = GeneratedColumn<int>(
    'elapsed_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _shuffleMeta = const VerificationMeta(
    'shuffle',
  );
  @override
  late final GeneratedColumn<bool> shuffle = GeneratedColumn<bool>(
    'shuffle',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("shuffle" IN (0, 1))',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<RepeatMode, String> repeat =
      GeneratedColumn<String>(
        'repeat',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<RepeatMode>($PlaybackStatesTable.$converterrepeat);
  static const VerificationMeta _isLibraryMeta = const VerificationMeta(
    'isLibrary',
  );
  @override
  late final GeneratedColumn<bool> isLibrary = GeneratedColumn<bool>(
    'is_library',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_library" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    playPosition,
    elapsedMs,
    shuffle,
    repeat,
    isLibrary,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'playback_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlaybackStateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('play_position')) {
      context.handle(
        _playPositionMeta,
        playPosition.isAcceptableOrUnknown(
          data['play_position']!,
          _playPositionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_playPositionMeta);
    }
    if (data.containsKey('elapsed_ms')) {
      context.handle(
        _elapsedMsMeta,
        elapsedMs.isAcceptableOrUnknown(data['elapsed_ms']!, _elapsedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_elapsedMsMeta);
    }
    if (data.containsKey('shuffle')) {
      context.handle(
        _shuffleMeta,
        shuffle.isAcceptableOrUnknown(data['shuffle']!, _shuffleMeta),
      );
    } else if (isInserting) {
      context.missing(_shuffleMeta);
    }
    if (data.containsKey('is_library')) {
      context.handle(
        _isLibraryMeta,
        isLibrary.isAcceptableOrUnknown(data['is_library']!, _isLibraryMeta),
      );
    } else if (isInserting) {
      context.missing(_isLibraryMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlaybackStateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlaybackStateRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      playPosition: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}play_position'],
      )!,
      elapsedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}elapsed_ms'],
      )!,
      shuffle: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}shuffle'],
      )!,
      repeat: $PlaybackStatesTable.$converterrepeat.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}repeat'],
        )!,
      ),
      isLibrary: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_library'],
      )!,
    );
  }

  @override
  $PlaybackStatesTable createAlias(String alias) {
    return $PlaybackStatesTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<RepeatMode, String, String> $converterrepeat =
      const EnumNameConverter<RepeatMode>(RepeatMode.values);
}

class PlaybackStateRow extends DataClass
    implements Insertable<PlaybackStateRow> {
  final int id;

  /// The [QueueSongs.playPosition] of the current song, or -1 without one.
  final int playPosition;
  final int elapsedMs;
  final bool shuffle;
  final RepeatMode repeat;

  /// Whether the queue is the whole library.
  final bool isLibrary;
  const PlaybackStateRow({
    required this.id,
    required this.playPosition,
    required this.elapsedMs,
    required this.shuffle,
    required this.repeat,
    required this.isLibrary,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['play_position'] = Variable<int>(playPosition);
    map['elapsed_ms'] = Variable<int>(elapsedMs);
    map['shuffle'] = Variable<bool>(shuffle);
    {
      map['repeat'] = Variable<String>(
        $PlaybackStatesTable.$converterrepeat.toSql(repeat),
      );
    }
    map['is_library'] = Variable<bool>(isLibrary);
    return map;
  }

  PlaybackStatesCompanion toCompanion(bool nullToAbsent) {
    return PlaybackStatesCompanion(
      id: Value(id),
      playPosition: Value(playPosition),
      elapsedMs: Value(elapsedMs),
      shuffle: Value(shuffle),
      repeat: Value(repeat),
      isLibrary: Value(isLibrary),
    );
  }

  factory PlaybackStateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlaybackStateRow(
      id: serializer.fromJson<int>(json['id']),
      playPosition: serializer.fromJson<int>(json['playPosition']),
      elapsedMs: serializer.fromJson<int>(json['elapsedMs']),
      shuffle: serializer.fromJson<bool>(json['shuffle']),
      repeat: $PlaybackStatesTable.$converterrepeat.fromJson(
        serializer.fromJson<String>(json['repeat']),
      ),
      isLibrary: serializer.fromJson<bool>(json['isLibrary']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'playPosition': serializer.toJson<int>(playPosition),
      'elapsedMs': serializer.toJson<int>(elapsedMs),
      'shuffle': serializer.toJson<bool>(shuffle),
      'repeat': serializer.toJson<String>(
        $PlaybackStatesTable.$converterrepeat.toJson(repeat),
      ),
      'isLibrary': serializer.toJson<bool>(isLibrary),
    };
  }

  PlaybackStateRow copyWith({
    int? id,
    int? playPosition,
    int? elapsedMs,
    bool? shuffle,
    RepeatMode? repeat,
    bool? isLibrary,
  }) => PlaybackStateRow(
    id: id ?? this.id,
    playPosition: playPosition ?? this.playPosition,
    elapsedMs: elapsedMs ?? this.elapsedMs,
    shuffle: shuffle ?? this.shuffle,
    repeat: repeat ?? this.repeat,
    isLibrary: isLibrary ?? this.isLibrary,
  );
  PlaybackStateRow copyWithCompanion(PlaybackStatesCompanion data) {
    return PlaybackStateRow(
      id: data.id.present ? data.id.value : this.id,
      playPosition: data.playPosition.present
          ? data.playPosition.value
          : this.playPosition,
      elapsedMs: data.elapsedMs.present ? data.elapsedMs.value : this.elapsedMs,
      shuffle: data.shuffle.present ? data.shuffle.value : this.shuffle,
      repeat: data.repeat.present ? data.repeat.value : this.repeat,
      isLibrary: data.isLibrary.present ? data.isLibrary.value : this.isLibrary,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlaybackStateRow(')
          ..write('id: $id, ')
          ..write('playPosition: $playPosition, ')
          ..write('elapsedMs: $elapsedMs, ')
          ..write('shuffle: $shuffle, ')
          ..write('repeat: $repeat, ')
          ..write('isLibrary: $isLibrary')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, playPosition, elapsedMs, shuffle, repeat, isLibrary);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlaybackStateRow &&
          other.id == this.id &&
          other.playPosition == this.playPosition &&
          other.elapsedMs == this.elapsedMs &&
          other.shuffle == this.shuffle &&
          other.repeat == this.repeat &&
          other.isLibrary == this.isLibrary);
}

class PlaybackStatesCompanion extends UpdateCompanion<PlaybackStateRow> {
  final Value<int> id;
  final Value<int> playPosition;
  final Value<int> elapsedMs;
  final Value<bool> shuffle;
  final Value<RepeatMode> repeat;
  final Value<bool> isLibrary;
  const PlaybackStatesCompanion({
    this.id = const Value.absent(),
    this.playPosition = const Value.absent(),
    this.elapsedMs = const Value.absent(),
    this.shuffle = const Value.absent(),
    this.repeat = const Value.absent(),
    this.isLibrary = const Value.absent(),
  });
  PlaybackStatesCompanion.insert({
    this.id = const Value.absent(),
    required int playPosition,
    required int elapsedMs,
    required bool shuffle,
    required RepeatMode repeat,
    required bool isLibrary,
  }) : playPosition = Value(playPosition),
       elapsedMs = Value(elapsedMs),
       shuffle = Value(shuffle),
       repeat = Value(repeat),
       isLibrary = Value(isLibrary);
  static Insertable<PlaybackStateRow> custom({
    Expression<int>? id,
    Expression<int>? playPosition,
    Expression<int>? elapsedMs,
    Expression<bool>? shuffle,
    Expression<String>? repeat,
    Expression<bool>? isLibrary,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (playPosition != null) 'play_position': playPosition,
      if (elapsedMs != null) 'elapsed_ms': elapsedMs,
      if (shuffle != null) 'shuffle': shuffle,
      if (repeat != null) 'repeat': repeat,
      if (isLibrary != null) 'is_library': isLibrary,
    });
  }

  PlaybackStatesCompanion copyWith({
    Value<int>? id,
    Value<int>? playPosition,
    Value<int>? elapsedMs,
    Value<bool>? shuffle,
    Value<RepeatMode>? repeat,
    Value<bool>? isLibrary,
  }) {
    return PlaybackStatesCompanion(
      id: id ?? this.id,
      playPosition: playPosition ?? this.playPosition,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      shuffle: shuffle ?? this.shuffle,
      repeat: repeat ?? this.repeat,
      isLibrary: isLibrary ?? this.isLibrary,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (playPosition.present) {
      map['play_position'] = Variable<int>(playPosition.value);
    }
    if (elapsedMs.present) {
      map['elapsed_ms'] = Variable<int>(elapsedMs.value);
    }
    if (shuffle.present) {
      map['shuffle'] = Variable<bool>(shuffle.value);
    }
    if (repeat.present) {
      map['repeat'] = Variable<String>(
        $PlaybackStatesTable.$converterrepeat.toSql(repeat.value),
      );
    }
    if (isLibrary.present) {
      map['is_library'] = Variable<bool>(isLibrary.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlaybackStatesCompanion(')
          ..write('id: $id, ')
          ..write('playPosition: $playPosition, ')
          ..write('elapsedMs: $elapsedMs, ')
          ..write('shuffle: $shuffle, ')
          ..write('repeat: $repeat, ')
          ..write('isLibrary: $isLibrary')
          ..write(')'))
        .toString();
  }
}

abstract class _$Database extends GeneratedDatabase {
  _$Database(QueryExecutor e) : super(e);
  $DatabaseManager get managers => $DatabaseManager(this);
  late final $SongsTable songs = $SongsTable(this);
  late final $FilesTable files = $FilesTable(this);
  late final $CoverSeedsTable coverSeeds = $CoverSeedsTable(this);
  late final $PlaylistsTable playlists = $PlaylistsTable(this);
  late final $PlaylistSongsTable playlistSongs = $PlaylistSongsTable(this);
  late final $PlaysTable plays = $PlaysTable(this);
  late final $QueueSongsTable queueSongs = $QueueSongsTable(this);
  late final $PlaybackStatesTable playbackStates = $PlaybackStatesTable(this);
  late final Index filesSong = Index(
    'files_song',
    'CREATE INDEX files_song ON files (song_id)',
  );
  late final Index playlistSongsSong = Index(
    'playlist_songs_song',
    'CREATE INDEX playlist_songs_song ON playlist_songs (song_id)',
  );
  late final Index playsSong = Index(
    'plays_song',
    'CREATE INDEX plays_song ON plays (song_id)',
  );
  late final Index queueSongsSong = Index(
    'queue_songs_song',
    'CREATE INDEX queue_songs_song ON queue_songs (song_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    songs,
    files,
    coverSeeds,
    playlists,
    playlistSongs,
    plays,
    queueSongs,
    playbackStates,
    filesSong,
    playlistSongsSong,
    playsSong,
    queueSongsSong,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'playlists',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('playlist_songs', kind: UpdateKind.delete)],
    ),
  ]);
  @override
  DriftDatabaseOptions get options =>
      const DriftDatabaseOptions(storeDateTimeAsText: true);
}

typedef $$SongsTableCreateCompanionBuilder = SongsCompanion Function({
  Value<int> id,
  required String audioId,
  required int durationMs,
  Value<int?> soundStartMs,
  Value<int?> soundEndMs,
  required DateTime addedAt,
  Value<DateTime?> favoritedAt,
});
typedef $$SongsTableUpdateCompanionBuilder = SongsCompanion Function({
  Value<int> id,
  Value<String> audioId,
  Value<int> durationMs,
  Value<int?> soundStartMs,
  Value<int?> soundEndMs,
  Value<DateTime> addedAt,
  Value<DateTime?> favoritedAt,
});

final class $$SongsTableReferences
    extends BaseReferences<_$Database, $SongsTable, SongRow> {
  $$SongsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$FilesTable, List<FileRow>> _filesRefsTable(
    _$Database db,
  ) => MultiTypedResultKey.fromTable(
    db.files,
    aliasName: 'songs__id__files__song_id',
  );

  $$FilesTableProcessedTableManager get filesRefs {
    final manager = $$FilesTableTableManager(
      $_db,
      $_db.files,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_filesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PlaylistSongsTable, List<PlaylistSongRow>>
  _playlistSongsRefsTable(_$Database db) => MultiTypedResultKey.fromTable(
    db.playlistSongs,
    aliasName: 'songs__id__playlist_songs__song_id',
  );

  $$PlaylistSongsTableProcessedTableManager get playlistSongsRefs {
    final manager = $$PlaylistSongsTableTableManager(
      $_db,
      $_db.playlistSongs,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_playlistSongsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PlaysTable, List<PlayRow>> _playsRefsTable(
    _$Database db,
  ) => MultiTypedResultKey.fromTable(
    db.plays,
    aliasName: 'songs__id__plays__song_id',
  );

  $$PlaysTableProcessedTableManager get playsRefs {
    final manager = $$PlaysTableTableManager(
      $_db,
      $_db.plays,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_playsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$QueueSongsTable, List<QueueSongRow>>
  _queueSongsRefsTable(_$Database db) => MultiTypedResultKey.fromTable(
    db.queueSongs,
    aliasName: 'songs__id__queue_songs__song_id',
  );

  $$QueueSongsTableProcessedTableManager get queueSongsRefs {
    final manager = $$QueueSongsTableTableManager(
      $_db,
      $_db.queueSongs,
    ).filter((f) => f.songId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_queueSongsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SongsTableFilterComposer extends Composer<_$Database, $SongsTable> {
  $$SongsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get audioId => $composableBuilder(
    column: $table.audioId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get soundStartMs => $composableBuilder(
    column: $table.soundStartMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get soundEndMs => $composableBuilder(
    column: $table.soundEndMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get favoritedAt => $composableBuilder(
    column: $table.favoritedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> filesRefs(
    Expression<bool> Function($$FilesTableFilterComposer f) f,
  ) {
    final $$FilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.files,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$FilesTableFilterComposer(
            $db: $db,
            $table: $db.files,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> playlistSongsRefs(
    Expression<bool> Function($$PlaylistSongsTableFilterComposer f) f,
  ) {
    final $$PlaylistSongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistSongs,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistSongsTableFilterComposer(
            $db: $db,
            $table: $db.playlistSongs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> playsRefs(
    Expression<bool> Function($$PlaysTableFilterComposer f) f,
  ) {
    final $$PlaysTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.plays,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaysTableFilterComposer(
            $db: $db,
            $table: $db.plays,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> queueSongsRefs(
    Expression<bool> Function($$QueueSongsTableFilterComposer f) f,
  ) {
    final $$QueueSongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.queueSongs,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QueueSongsTableFilterComposer(
            $db: $db,
            $table: $db.queueSongs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SongsTableOrderingComposer extends Composer<_$Database, $SongsTable> {
  $$SongsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get audioId => $composableBuilder(
    column: $table.audioId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get soundStartMs => $composableBuilder(
    column: $table.soundStartMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get soundEndMs => $composableBuilder(
    column: $table.soundEndMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get favoritedAt => $composableBuilder(
    column: $table.favoritedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SongsTableAnnotationComposer extends Composer<_$Database, $SongsTable> {
  $$SongsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get audioId =>
      $composableBuilder(column: $table.audioId, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get soundStartMs => $composableBuilder(
    column: $table.soundStartMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get soundEndMs => $composableBuilder(
    column: $table.soundEndMs,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get favoritedAt => $composableBuilder(
    column: $table.favoritedAt,
    builder: (column) => column,
  );

  Expression<T> filesRefs<T extends Object>(
    Expression<T> Function($$FilesTableAnnotationComposer a) f,
  ) {
    final $$FilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.files,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$FilesTableAnnotationComposer(
            $db: $db,
            $table: $db.files,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> playlistSongsRefs<T extends Object>(
    Expression<T> Function($$PlaylistSongsTableAnnotationComposer a) f,
  ) {
    final $$PlaylistSongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistSongs,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistSongsTableAnnotationComposer(
            $db: $db,
            $table: $db.playlistSongs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> playsRefs<T extends Object>(
    Expression<T> Function($$PlaysTableAnnotationComposer a) f,
  ) {
    final $$PlaysTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.plays,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaysTableAnnotationComposer(
            $db: $db,
            $table: $db.plays,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> queueSongsRefs<T extends Object>(
    Expression<T> Function($$QueueSongsTableAnnotationComposer a) f,
  ) {
    final $$QueueSongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.queueSongs,
      getReferencedColumn: (t) => t.songId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QueueSongsTableAnnotationComposer(
            $db: $db,
            $table: $db.queueSongs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SongsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $SongsTable,
          SongRow,
          $$SongsTableFilterComposer,
          $$SongsTableOrderingComposer,
          $$SongsTableAnnotationComposer,
          $$SongsTableCreateCompanionBuilder,
          $$SongsTableUpdateCompanionBuilder,
          (SongRow, $$SongsTableReferences),
          SongRow,
          PrefetchHooks Function({
            bool filesRefs,
            bool playlistSongsRefs,
            bool playsRefs,
            bool queueSongsRefs,
          })
        > {
  $$SongsTableTableManager(_$Database db, $SongsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SongsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SongsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SongsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> audioId = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<int?> soundStartMs = const Value.absent(),
                Value<int?> soundEndMs = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<DateTime?> favoritedAt = const Value.absent(),
              }) => SongsCompanion(
                id: id,
                audioId: audioId,
                durationMs: durationMs,
                soundStartMs: soundStartMs,
                soundEndMs: soundEndMs,
                addedAt: addedAt,
                favoritedAt: favoritedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String audioId,
                required int durationMs,
                Value<int?> soundStartMs = const Value.absent(),
                Value<int?> soundEndMs = const Value.absent(),
                required DateTime addedAt,
                Value<DateTime?> favoritedAt = const Value.absent(),
              }) => SongsCompanion.insert(
                id: id,
                audioId: audioId,
                durationMs: durationMs,
                soundStartMs: soundStartMs,
                soundEndMs: soundEndMs,
                addedAt: addedAt,
                favoritedAt: favoritedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SongsTable, SongRow>(table),
                  $$SongsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                filesRefs = false,
                playlistSongsRefs = false,
                playsRefs = false,
                queueSongsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (filesRefs) db.files,
                    if (playlistSongsRefs) db.playlistSongs,
                    if (playsRefs) db.plays,
                    if (queueSongsRefs) db.queueSongs,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (filesRefs)
                        await $_getPrefetchedDataByColumns<
                          SongRow,
                          $SongsTable,
                          FileRow,
                          $FilesTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._filesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(db, table, p0).filesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                      if (playlistSongsRefs)
                        await $_getPrefetchedDataByColumns<
                          SongRow,
                          $SongsTable,
                          PlaylistSongRow,
                          $PlaylistSongsTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._playlistSongsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(
                                db,
                                table,
                                p0,
                              ).playlistSongsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                      if (playsRefs)
                        await $_getPrefetchedDataByColumns<
                          SongRow,
                          $SongsTable,
                          PlayRow,
                          $PlaysTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._playsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(db, table, p0).playsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                      if (queueSongsRefs)
                        await $_getPrefetchedDataByColumns<
                          SongRow,
                          $SongsTable,
                          QueueSongRow,
                          $QueueSongsTable
                        >(
                          currentTable: table,
                          referencedTable: $$SongsTableReferences
                              ._queueSongsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SongsTableReferences(
                                db,
                                table,
                                p0,
                              ).queueSongsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'song_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$SongsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $SongsTable,
      SongRow,
      $$SongsTableFilterComposer,
      $$SongsTableOrderingComposer,
      $$SongsTableAnnotationComposer,
      $$SongsTableCreateCompanionBuilder,
      $$SongsTableUpdateCompanionBuilder,
      (SongRow, $$SongsTableReferences),
      SongRow,
      PrefetchHooks Function({
        bool filesRefs,
        bool playlistSongsRefs,
        bool playsRefs,
        bool queueSongsRefs,
      })
    >;
typedef $$FilesTableCreateCompanionBuilder = FilesCompanion Function({
  required String path,
  required int songId,
  required int size,
  required DateTime modifiedAt,
  required String title,
  required String artist,
  required List<String> artists,
  required String album,
  required String albumArtist,
  required List<String> genres,
  required List<String> languages,
  required int track,
  required int disc,
  required String date,
  Value<double?> trackGain,
  Value<double?> trackPeak,
  Value<double?> albumGain,
  Value<double?> albumPeak,
  Value<String?> cover,
  required String search,
  required String sortKey,
  Value<String?> artistSort,
  Value<String?> albumSort,
  Value<int> rowid,
});
typedef $$FilesTableUpdateCompanionBuilder = FilesCompanion Function({
  Value<String> path,
  Value<int> songId,
  Value<int> size,
  Value<DateTime> modifiedAt,
  Value<String> title,
  Value<String> artist,
  Value<List<String>> artists,
  Value<String> album,
  Value<String> albumArtist,
  Value<List<String>> genres,
  Value<List<String>> languages,
  Value<int> track,
  Value<int> disc,
  Value<String> date,
  Value<double?> trackGain,
  Value<double?> trackPeak,
  Value<double?> albumGain,
  Value<double?> albumPeak,
  Value<String?> cover,
  Value<String> search,
  Value<String> sortKey,
  Value<String?> artistSort,
  Value<String?> albumSort,
  Value<int> rowid,
});

final class $$FilesTableReferences
    extends BaseReferences<_$Database, $FilesTable, FileRow> {
  $$FilesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SongsTable _songIdTable(_$Database db) =>
      db.songs.createAlias('files__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<int>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$FilesTableFilterComposer extends Composer<_$Database, $FilesTable> {
  $$FilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get size => $composableBuilder(
    column: $table.size,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
  get artists => $composableBuilder(
    column: $table.artists,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get albumArtist => $composableBuilder(
    column: $table.albumArtist,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
  get genres => $composableBuilder(
    column: $table.genres,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
  get languages => $composableBuilder(
    column: $table.languages,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<int> get track => $composableBuilder(
    column: $table.track,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get disc => $composableBuilder(
    column: $table.disc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get trackGain => $composableBuilder(
    column: $table.trackGain,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get trackPeak => $composableBuilder(
    column: $table.trackPeak,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get albumGain => $composableBuilder(
    column: $table.albumGain,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get albumPeak => $composableBuilder(
    column: $table.albumPeak,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get search => $composableBuilder(
    column: $table.search,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sortKey => $composableBuilder(
    column: $table.sortKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get artistSort => $composableBuilder(
    column: $table.artistSort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get albumSort => $composableBuilder(
    column: $table.albumSort,
    builder: (column) => ColumnFilters(column),
  );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FilesTableOrderingComposer extends Composer<_$Database, $FilesTable> {
  $$FilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get size => $composableBuilder(
    column: $table.size,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artist => $composableBuilder(
    column: $table.artist,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artists => $composableBuilder(
    column: $table.artists,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get album => $composableBuilder(
    column: $table.album,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get albumArtist => $composableBuilder(
    column: $table.albumArtist,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get genres => $composableBuilder(
    column: $table.genres,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get languages => $composableBuilder(
    column: $table.languages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get track => $composableBuilder(
    column: $table.track,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get disc => $composableBuilder(
    column: $table.disc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get trackGain => $composableBuilder(
    column: $table.trackGain,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get trackPeak => $composableBuilder(
    column: $table.trackPeak,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get albumGain => $composableBuilder(
    column: $table.albumGain,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get albumPeak => $composableBuilder(
    column: $table.albumPeak,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get search => $composableBuilder(
    column: $table.search,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sortKey => $composableBuilder(
    column: $table.sortKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get artistSort => $composableBuilder(
    column: $table.artistSort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get albumSort => $composableBuilder(
    column: $table.albumSort,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FilesTableAnnotationComposer extends Composer<_$Database, $FilesTable> {
  $$FilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<int> get size =>
      $composableBuilder(column: $table.size, builder: (column) => column);

  GeneratedColumn<DateTime> get modifiedAt => $composableBuilder(
    column: $table.modifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get artist =>
      $composableBuilder(column: $table.artist, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get artists =>
      $composableBuilder(column: $table.artists, builder: (column) => column);

  GeneratedColumn<String> get album =>
      $composableBuilder(column: $table.album, builder: (column) => column);

  GeneratedColumn<String> get albumArtist => $composableBuilder(
    column: $table.albumArtist,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<List<String>, String> get genres =>
      $composableBuilder(column: $table.genres, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get languages =>
      $composableBuilder(column: $table.languages, builder: (column) => column);

  GeneratedColumn<int> get track =>
      $composableBuilder(column: $table.track, builder: (column) => column);

  GeneratedColumn<int> get disc =>
      $composableBuilder(column: $table.disc, builder: (column) => column);

  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<double> get trackGain =>
      $composableBuilder(column: $table.trackGain, builder: (column) => column);

  GeneratedColumn<double> get trackPeak =>
      $composableBuilder(column: $table.trackPeak, builder: (column) => column);

  GeneratedColumn<double> get albumGain =>
      $composableBuilder(column: $table.albumGain, builder: (column) => column);

  GeneratedColumn<double> get albumPeak =>
      $composableBuilder(column: $table.albumPeak, builder: (column) => column);

  GeneratedColumn<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<String> get search =>
      $composableBuilder(column: $table.search, builder: (column) => column);

  GeneratedColumn<String> get sortKey =>
      $composableBuilder(column: $table.sortKey, builder: (column) => column);

  GeneratedColumn<String> get artistSort => $composableBuilder(
    column: $table.artistSort,
    builder: (column) => column,
  );

  GeneratedColumn<String> get albumSort =>
      $composableBuilder(column: $table.albumSort, builder: (column) => column);

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$FilesTableTableManager
    extends
        RootTableManager<
          _$Database,
          $FilesTable,
          FileRow,
          $$FilesTableFilterComposer,
          $$FilesTableOrderingComposer,
          $$FilesTableAnnotationComposer,
          $$FilesTableCreateCompanionBuilder,
          $$FilesTableUpdateCompanionBuilder,
          (FileRow, $$FilesTableReferences),
          FileRow,
          PrefetchHooks Function({bool songId})
        > {
  $$FilesTableTableManager(_$Database db, $FilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> path = const Value.absent(),
                Value<int> songId = const Value.absent(),
                Value<int> size = const Value.absent(),
                Value<DateTime> modifiedAt = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> artist = const Value.absent(),
                Value<List<String>> artists = const Value.absent(),
                Value<String> album = const Value.absent(),
                Value<String> albumArtist = const Value.absent(),
                Value<List<String>> genres = const Value.absent(),
                Value<List<String>> languages = const Value.absent(),
                Value<int> track = const Value.absent(),
                Value<int> disc = const Value.absent(),
                Value<String> date = const Value.absent(),
                Value<double?> trackGain = const Value.absent(),
                Value<double?> trackPeak = const Value.absent(),
                Value<double?> albumGain = const Value.absent(),
                Value<double?> albumPeak = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                Value<String> search = const Value.absent(),
                Value<String> sortKey = const Value.absent(),
                Value<String?> artistSort = const Value.absent(),
                Value<String?> albumSort = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FilesCompanion(
                path: path,
                songId: songId,
                size: size,
                modifiedAt: modifiedAt,
                title: title,
                artist: artist,
                artists: artists,
                album: album,
                albumArtist: albumArtist,
                genres: genres,
                languages: languages,
                track: track,
                disc: disc,
                date: date,
                trackGain: trackGain,
                trackPeak: trackPeak,
                albumGain: albumGain,
                albumPeak: albumPeak,
                cover: cover,
                search: search,
                sortKey: sortKey,
                artistSort: artistSort,
                albumSort: albumSort,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String path,
                required int songId,
                required int size,
                required DateTime modifiedAt,
                required String title,
                required String artist,
                required List<String> artists,
                required String album,
                required String albumArtist,
                required List<String> genres,
                required List<String> languages,
                required int track,
                required int disc,
                required String date,
                Value<double?> trackGain = const Value.absent(),
                Value<double?> trackPeak = const Value.absent(),
                Value<double?> albumGain = const Value.absent(),
                Value<double?> albumPeak = const Value.absent(),
                Value<String?> cover = const Value.absent(),
                required String search,
                required String sortKey,
                Value<String?> artistSort = const Value.absent(),
                Value<String?> albumSort = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FilesCompanion.insert(
                path: path,
                songId: songId,
                size: size,
                modifiedAt: modifiedAt,
                title: title,
                artist: artist,
                artists: artists,
                album: album,
                albumArtist: albumArtist,
                genres: genres,
                languages: languages,
                track: track,
                disc: disc,
                date: date,
                trackGain: trackGain,
                trackPeak: trackPeak,
                albumGain: albumGain,
                albumPeak: albumPeak,
                cover: cover,
                search: search,
                sortKey: sortKey,
                artistSort: artistSort,
                albumSort: albumSort,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FilesTable, FileRow>(table),
                  $$FilesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$FilesTableReferences._songIdTable(
                          db,
                        ),
                        referencedColumn: $$FilesTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$FilesTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $FilesTable,
      FileRow,
      $$FilesTableFilterComposer,
      $$FilesTableOrderingComposer,
      $$FilesTableAnnotationComposer,
      $$FilesTableCreateCompanionBuilder,
      $$FilesTableUpdateCompanionBuilder,
      (FileRow, $$FilesTableReferences),
      FileRow,
      PrefetchHooks Function({bool songId})
    >;
typedef $$CoverSeedsTableCreateCompanionBuilder = CoverSeedsCompanion Function({
  required String id,
  required int seed,
  Value<int> rowid,
});
typedef $$CoverSeedsTableUpdateCompanionBuilder = CoverSeedsCompanion Function({
  Value<String> id,
  Value<int> seed,
  Value<int> rowid,
});

class $$CoverSeedsTableFilterComposer
    extends Composer<_$Database, $CoverSeedsTable> {
  $$CoverSeedsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seed => $composableBuilder(
    column: $table.seed,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CoverSeedsTableOrderingComposer
    extends Composer<_$Database, $CoverSeedsTable> {
  $$CoverSeedsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seed => $composableBuilder(
    column: $table.seed,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CoverSeedsTableAnnotationComposer
    extends Composer<_$Database, $CoverSeedsTable> {
  $$CoverSeedsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get seed =>
      $composableBuilder(column: $table.seed, builder: (column) => column);
}

class $$CoverSeedsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $CoverSeedsTable,
          CoverRow,
          $$CoverSeedsTableFilterComposer,
          $$CoverSeedsTableOrderingComposer,
          $$CoverSeedsTableAnnotationComposer,
          $$CoverSeedsTableCreateCompanionBuilder,
          $$CoverSeedsTableUpdateCompanionBuilder,
          (CoverRow, BaseReferences<_$Database, $CoverSeedsTable, CoverRow>),
          CoverRow,
          PrefetchHooks Function()
        > {
  $$CoverSeedsTableTableManager(_$Database db, $CoverSeedsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CoverSeedsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CoverSeedsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CoverSeedsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<int> seed = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => CoverSeedsCompanion(id: id, seed: seed, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            required int seed,
            Value<int> rowid = const Value.absent(),
          }) => CoverSeedsCompanion.insert(id: id, seed: seed, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CoverSeedsTable, CoverRow>(table),
                  BaseReferences<_$Database, $CoverSeedsTable, CoverRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CoverSeedsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $CoverSeedsTable,
      CoverRow,
      $$CoverSeedsTableFilterComposer,
      $$CoverSeedsTableOrderingComposer,
      $$CoverSeedsTableAnnotationComposer,
      $$CoverSeedsTableCreateCompanionBuilder,
      $$CoverSeedsTableUpdateCompanionBuilder,
      (CoverRow, BaseReferences<_$Database, $CoverSeedsTable, CoverRow>),
      CoverRow,
      PrefetchHooks Function()
    >;
typedef $$PlaylistsTableCreateCompanionBuilder = PlaylistsCompanion Function({
  Value<int> id,
  required String name,
  required int position,
});
typedef $$PlaylistsTableUpdateCompanionBuilder = PlaylistsCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<int> position,
});

final class $$PlaylistsTableReferences
    extends BaseReferences<_$Database, $PlaylistsTable, PlaylistRow> {
  $$PlaylistsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$PlaylistSongsTable, List<PlaylistSongRow>>
  _playlistSongsRefsTable(_$Database db) => MultiTypedResultKey.fromTable(
    db.playlistSongs,
    aliasName: 'playlists__id__playlist_songs__playlist_id',
  );

  $$PlaylistSongsTableProcessedTableManager get playlistSongsRefs {
    final manager = $$PlaylistSongsTableTableManager(
      $_db,
      $_db.playlistSongs,
    ).filter((f) => f.playlistId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_playlistSongsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PlaylistsTableFilterComposer
    extends Composer<_$Database, $PlaylistsTable> {
  $$PlaylistsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> playlistSongsRefs(
    Expression<bool> Function($$PlaylistSongsTableFilterComposer f) f,
  ) {
    final $$PlaylistSongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistSongs,
      getReferencedColumn: (t) => t.playlistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistSongsTableFilterComposer(
            $db: $db,
            $table: $db.playlistSongs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PlaylistsTableOrderingComposer
    extends Composer<_$Database, $PlaylistsTable> {
  $$PlaylistsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PlaylistsTableAnnotationComposer
    extends Composer<_$Database, $PlaylistsTable> {
  $$PlaylistsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  Expression<T> playlistSongsRefs<T extends Object>(
    Expression<T> Function($$PlaylistSongsTableAnnotationComposer a) f,
  ) {
    final $$PlaylistSongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.playlistSongs,
      getReferencedColumn: (t) => t.playlistId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistSongsTableAnnotationComposer(
            $db: $db,
            $table: $db.playlistSongs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PlaylistsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $PlaylistsTable,
          PlaylistRow,
          $$PlaylistsTableFilterComposer,
          $$PlaylistsTableOrderingComposer,
          $$PlaylistsTableAnnotationComposer,
          $$PlaylistsTableCreateCompanionBuilder,
          $$PlaylistsTableUpdateCompanionBuilder,
          (PlaylistRow, $$PlaylistsTableReferences),
          PlaylistRow,
          PrefetchHooks Function({bool playlistSongsRefs})
        > {
  $$PlaylistsTableTableManager(_$Database db, $PlaylistsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlaylistsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlaylistsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlaylistsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<int> position = const Value.absent(),
          }) => PlaylistsCompanion(id: id, name: name, position: position),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required int position,
              }) => PlaylistsCompanion.insert(
                id: id,
                name: name,
                position: position,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlaylistsTable, PlaylistRow>(table),
                  $$PlaylistsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({playlistSongsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (playlistSongsRefs) db.playlistSongs,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (playlistSongsRefs)
                    await $_getPrefetchedDataByColumns<
                      PlaylistRow,
                      $PlaylistsTable,
                      PlaylistSongRow,
                      $PlaylistSongsTable
                    >(
                      currentTable: table,
                      referencedTable: $$PlaylistsTableReferences
                          ._playlistSongsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$PlaylistsTableReferences(
                            db,
                            table,
                            p0,
                          ).playlistSongsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'playlist_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$PlaylistsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $PlaylistsTable,
      PlaylistRow,
      $$PlaylistsTableFilterComposer,
      $$PlaylistsTableOrderingComposer,
      $$PlaylistsTableAnnotationComposer,
      $$PlaylistsTableCreateCompanionBuilder,
      $$PlaylistsTableUpdateCompanionBuilder,
      (PlaylistRow, $$PlaylistsTableReferences),
      PlaylistRow,
      PrefetchHooks Function({bool playlistSongsRefs})
    >;
typedef $$PlaylistSongsTableCreateCompanionBuilder =
    PlaylistSongsCompanion Function({
      required int playlistId,
      required int position,
      required int songId,
      Value<int> rowid,
    });
typedef $$PlaylistSongsTableUpdateCompanionBuilder =
    PlaylistSongsCompanion Function({
      Value<int> playlistId,
      Value<int> position,
      Value<int> songId,
      Value<int> rowid,
    });

final class $$PlaylistSongsTableReferences
    extends BaseReferences<_$Database, $PlaylistSongsTable, PlaylistSongRow> {
  $$PlaylistSongsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PlaylistsTable _playlistIdTable(_$Database db) =>
      db.playlists.createAlias('playlist_songs__playlist_id__playlists__id');

  $$PlaylistsTableProcessedTableManager get playlistId {
    final $_column = $_itemColumn<int>('playlist_id')!;

    final manager = $$PlaylistsTableTableManager(
      $_db,
      $_db.playlists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_playlistIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $SongsTable _songIdTable(_$Database db) =>
      db.songs.createAlias('playlist_songs__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<int>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PlaylistSongsTableFilterComposer
    extends Composer<_$Database, $PlaylistSongsTable> {
  $$PlaylistSongsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  $$PlaylistsTableFilterComposer get playlistId {
    final $$PlaylistsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistsTableFilterComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlaylistSongsTableOrderingComposer
    extends Composer<_$Database, $PlaylistSongsTable> {
  $$PlaylistSongsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  $$PlaylistsTableOrderingComposer get playlistId {
    final $$PlaylistsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistsTableOrderingComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlaylistSongsTableAnnotationComposer
    extends Composer<_$Database, $PlaylistSongsTable> {
  $$PlaylistSongsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  $$PlaylistsTableAnnotationComposer get playlistId {
    final $$PlaylistsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.playlistId,
      referencedTable: $db.playlists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlaylistsTableAnnotationComposer(
            $db: $db,
            $table: $db.playlists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlaylistSongsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $PlaylistSongsTable,
          PlaylistSongRow,
          $$PlaylistSongsTableFilterComposer,
          $$PlaylistSongsTableOrderingComposer,
          $$PlaylistSongsTableAnnotationComposer,
          $$PlaylistSongsTableCreateCompanionBuilder,
          $$PlaylistSongsTableUpdateCompanionBuilder,
          (PlaylistSongRow, $$PlaylistSongsTableReferences),
          PlaylistSongRow,
          PrefetchHooks Function({bool playlistId, bool songId})
        > {
  $$PlaylistSongsTableTableManager(_$Database db, $PlaylistSongsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlaylistSongsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlaylistSongsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlaylistSongsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> playlistId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> songId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlaylistSongsCompanion(
                playlistId: playlistId,
                position: position,
                songId: songId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int playlistId,
                required int position,
                required int songId,
                Value<int> rowid = const Value.absent(),
              }) => PlaylistSongsCompanion.insert(
                playlistId: playlistId,
                position: position,
                songId: songId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlaylistSongsTable, PlaylistSongRow>(table),
                  $$PlaylistSongsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({playlistId = false, songId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (playlistId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.playlistId,
                        referencedTable: $$PlaylistSongsTableReferences
                            ._playlistIdTable(db),
                        referencedColumn: $$PlaylistSongsTableReferences
                            ._playlistIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$PlaylistSongsTableReferences
                            ._songIdTable(db),
                        referencedColumn: $$PlaylistSongsTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PlaylistSongsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $PlaylistSongsTable,
      PlaylistSongRow,
      $$PlaylistSongsTableFilterComposer,
      $$PlaylistSongsTableOrderingComposer,
      $$PlaylistSongsTableAnnotationComposer,
      $$PlaylistSongsTableCreateCompanionBuilder,
      $$PlaylistSongsTableUpdateCompanionBuilder,
      (PlaylistSongRow, $$PlaylistSongsTableReferences),
      PlaylistSongRow,
      PrefetchHooks Function({bool playlistId, bool songId})
    >;
typedef $$PlaysTableCreateCompanionBuilder = PlaysCompanion Function({
  Value<int> id,
  required int songId,
  required DateTime startedAt,
  required int listenedMs,
  required PlayEnding ending,
});
typedef $$PlaysTableUpdateCompanionBuilder = PlaysCompanion Function({
  Value<int> id,
  Value<int> songId,
  Value<DateTime> startedAt,
  Value<int> listenedMs,
  Value<PlayEnding> ending,
});

final class $$PlaysTableReferences
    extends BaseReferences<_$Database, $PlaysTable, PlayRow> {
  $$PlaysTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SongsTable _songIdTable(_$Database db) =>
      db.songs.createAlias('plays__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<int>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PlaysTableFilterComposer extends Composer<_$Database, $PlaysTable> {
  $$PlaysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get listenedMs => $composableBuilder(
    column: $table.listenedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<PlayEnding, PlayEnding, String> get ending =>
      $composableBuilder(
        column: $table.ending,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlaysTableOrderingComposer extends Composer<_$Database, $PlaysTable> {
  $$PlaysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get listenedMs => $composableBuilder(
    column: $table.listenedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ending => $composableBuilder(
    column: $table.ending,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlaysTableAnnotationComposer extends Composer<_$Database, $PlaysTable> {
  $$PlaysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<int> get listenedMs => $composableBuilder(
    column: $table.listenedMs,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<PlayEnding, String> get ending =>
      $composableBuilder(column: $table.ending, builder: (column) => column);

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlaysTableTableManager
    extends
        RootTableManager<
          _$Database,
          $PlaysTable,
          PlayRow,
          $$PlaysTableFilterComposer,
          $$PlaysTableOrderingComposer,
          $$PlaysTableAnnotationComposer,
          $$PlaysTableCreateCompanionBuilder,
          $$PlaysTableUpdateCompanionBuilder,
          (PlayRow, $$PlaysTableReferences),
          PlayRow,
          PrefetchHooks Function({bool songId})
        > {
  $$PlaysTableTableManager(_$Database db, $PlaysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlaysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlaysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlaysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> songId = const Value.absent(),
                Value<DateTime> startedAt = const Value.absent(),
                Value<int> listenedMs = const Value.absent(),
                Value<PlayEnding> ending = const Value.absent(),
              }) => PlaysCompanion(
                id: id,
                songId: songId,
                startedAt: startedAt,
                listenedMs: listenedMs,
                ending: ending,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int songId,
                required DateTime startedAt,
                required int listenedMs,
                required PlayEnding ending,
              }) => PlaysCompanion.insert(
                id: id,
                songId: songId,
                startedAt: startedAt,
                listenedMs: listenedMs,
                ending: ending,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlaysTable, PlayRow>(table),
                  $$PlaysTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$PlaysTableReferences._songIdTable(
                          db,
                        ),
                        referencedColumn: $$PlaysTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PlaysTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $PlaysTable,
      PlayRow,
      $$PlaysTableFilterComposer,
      $$PlaysTableOrderingComposer,
      $$PlaysTableAnnotationComposer,
      $$PlaysTableCreateCompanionBuilder,
      $$PlaysTableUpdateCompanionBuilder,
      (PlayRow, $$PlaysTableReferences),
      PlayRow,
      PrefetchHooks Function({bool songId})
    >;
typedef $$QueueSongsTableCreateCompanionBuilder = QueueSongsCompanion Function({
  Value<int> playPosition,
  required int originalPosition,
  required int songId,
});
typedef $$QueueSongsTableUpdateCompanionBuilder = QueueSongsCompanion Function({
  Value<int> playPosition,
  Value<int> originalPosition,
  Value<int> songId,
});

final class $$QueueSongsTableReferences
    extends BaseReferences<_$Database, $QueueSongsTable, QueueSongRow> {
  $$QueueSongsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SongsTable _songIdTable(_$Database db) =>
      db.songs.createAlias('queue_songs__song_id__songs__id');

  $$SongsTableProcessedTableManager get songId {
    final $_column = $_itemColumn<int>('song_id')!;

    final manager = $$SongsTableTableManager(
      $_db,
      $_db.songs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_songIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$QueueSongsTableFilterComposer
    extends Composer<_$Database, $QueueSongsTable> {
  $$QueueSongsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get playPosition => $composableBuilder(
    column: $table.playPosition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get originalPosition => $composableBuilder(
    column: $table.originalPosition,
    builder: (column) => ColumnFilters(column),
  );

  $$SongsTableFilterComposer get songId {
    final $$SongsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableFilterComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QueueSongsTableOrderingComposer
    extends Composer<_$Database, $QueueSongsTable> {
  $$QueueSongsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get playPosition => $composableBuilder(
    column: $table.playPosition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get originalPosition => $composableBuilder(
    column: $table.originalPosition,
    builder: (column) => ColumnOrderings(column),
  );

  $$SongsTableOrderingComposer get songId {
    final $$SongsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableOrderingComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QueueSongsTableAnnotationComposer
    extends Composer<_$Database, $QueueSongsTable> {
  $$QueueSongsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get playPosition => $composableBuilder(
    column: $table.playPosition,
    builder: (column) => column,
  );

  GeneratedColumn<int> get originalPosition => $composableBuilder(
    column: $table.originalPosition,
    builder: (column) => column,
  );

  $$SongsTableAnnotationComposer get songId {
    final $$SongsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.songId,
      referencedTable: $db.songs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SongsTableAnnotationComposer(
            $db: $db,
            $table: $db.songs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QueueSongsTableTableManager
    extends
        RootTableManager<
          _$Database,
          $QueueSongsTable,
          QueueSongRow,
          $$QueueSongsTableFilterComposer,
          $$QueueSongsTableOrderingComposer,
          $$QueueSongsTableAnnotationComposer,
          $$QueueSongsTableCreateCompanionBuilder,
          $$QueueSongsTableUpdateCompanionBuilder,
          (QueueSongRow, $$QueueSongsTableReferences),
          QueueSongRow,
          PrefetchHooks Function({bool songId})
        > {
  $$QueueSongsTableTableManager(_$Database db, $QueueSongsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QueueSongsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QueueSongsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QueueSongsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> playPosition = const Value.absent(),
                Value<int> originalPosition = const Value.absent(),
                Value<int> songId = const Value.absent(),
              }) => QueueSongsCompanion(
                playPosition: playPosition,
                originalPosition: originalPosition,
                songId: songId,
              ),
          createCompanionCallback:
              ({
                Value<int> playPosition = const Value.absent(),
                required int originalPosition,
                required int songId,
              }) => QueueSongsCompanion.insert(
                playPosition: playPosition,
                originalPosition: originalPosition,
                songId: songId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QueueSongsTable, QueueSongRow>(table),
                  $$QueueSongsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({songId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (songId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.songId,
                        referencedTable: $$QueueSongsTableReferences
                            ._songIdTable(db),
                        referencedColumn: $$QueueSongsTableReferences
                            ._songIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$QueueSongsTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $QueueSongsTable,
      QueueSongRow,
      $$QueueSongsTableFilterComposer,
      $$QueueSongsTableOrderingComposer,
      $$QueueSongsTableAnnotationComposer,
      $$QueueSongsTableCreateCompanionBuilder,
      $$QueueSongsTableUpdateCompanionBuilder,
      (QueueSongRow, $$QueueSongsTableReferences),
      QueueSongRow,
      PrefetchHooks Function({bool songId})
    >;
typedef $$PlaybackStatesTableCreateCompanionBuilder =
    PlaybackStatesCompanion Function({
      Value<int> id,
      required int playPosition,
      required int elapsedMs,
      required bool shuffle,
      required RepeatMode repeat,
      required bool isLibrary,
    });
typedef $$PlaybackStatesTableUpdateCompanionBuilder =
    PlaybackStatesCompanion Function({
      Value<int> id,
      Value<int> playPosition,
      Value<int> elapsedMs,
      Value<bool> shuffle,
      Value<RepeatMode> repeat,
      Value<bool> isLibrary,
    });

class $$PlaybackStatesTableFilterComposer
    extends Composer<_$Database, $PlaybackStatesTable> {
  $$PlaybackStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get playPosition => $composableBuilder(
    column: $table.playPosition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get elapsedMs => $composableBuilder(
    column: $table.elapsedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get shuffle => $composableBuilder(
    column: $table.shuffle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<RepeatMode, RepeatMode, String> get repeat =>
      $composableBuilder(
        column: $table.repeat,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<bool> get isLibrary => $composableBuilder(
    column: $table.isLibrary,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PlaybackStatesTableOrderingComposer
    extends Composer<_$Database, $PlaybackStatesTable> {
  $$PlaybackStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get playPosition => $composableBuilder(
    column: $table.playPosition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get elapsedMs => $composableBuilder(
    column: $table.elapsedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get shuffle => $composableBuilder(
    column: $table.shuffle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get repeat => $composableBuilder(
    column: $table.repeat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isLibrary => $composableBuilder(
    column: $table.isLibrary,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PlaybackStatesTableAnnotationComposer
    extends Composer<_$Database, $PlaybackStatesTable> {
  $$PlaybackStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get playPosition => $composableBuilder(
    column: $table.playPosition,
    builder: (column) => column,
  );

  GeneratedColumn<int> get elapsedMs =>
      $composableBuilder(column: $table.elapsedMs, builder: (column) => column);

  GeneratedColumn<bool> get shuffle =>
      $composableBuilder(column: $table.shuffle, builder: (column) => column);

  GeneratedColumnWithTypeConverter<RepeatMode, String> get repeat =>
      $composableBuilder(column: $table.repeat, builder: (column) => column);

  GeneratedColumn<bool> get isLibrary =>
      $composableBuilder(column: $table.isLibrary, builder: (column) => column);
}

class $$PlaybackStatesTableTableManager
    extends
        RootTableManager<
          _$Database,
          $PlaybackStatesTable,
          PlaybackStateRow,
          $$PlaybackStatesTableFilterComposer,
          $$PlaybackStatesTableOrderingComposer,
          $$PlaybackStatesTableAnnotationComposer,
          $$PlaybackStatesTableCreateCompanionBuilder,
          $$PlaybackStatesTableUpdateCompanionBuilder,
          (
            PlaybackStateRow,
            BaseReferences<_$Database, $PlaybackStatesTable, PlaybackStateRow>,
          ),
          PlaybackStateRow,
          PrefetchHooks Function()
        > {
  $$PlaybackStatesTableTableManager(_$Database db, $PlaybackStatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlaybackStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlaybackStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlaybackStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> playPosition = const Value.absent(),
                Value<int> elapsedMs = const Value.absent(),
                Value<bool> shuffle = const Value.absent(),
                Value<RepeatMode> repeat = const Value.absent(),
                Value<bool> isLibrary = const Value.absent(),
              }) => PlaybackStatesCompanion(
                id: id,
                playPosition: playPosition,
                elapsedMs: elapsedMs,
                shuffle: shuffle,
                repeat: repeat,
                isLibrary: isLibrary,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int playPosition,
                required int elapsedMs,
                required bool shuffle,
                required RepeatMode repeat,
                required bool isLibrary,
              }) => PlaybackStatesCompanion.insert(
                id: id,
                playPosition: playPosition,
                elapsedMs: elapsedMs,
                shuffle: shuffle,
                repeat: repeat,
                isLibrary: isLibrary,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PlaybackStatesTable, PlaybackStateRow>(table),
                  BaseReferences<
                    _$Database,
                    $PlaybackStatesTable,
                    PlaybackStateRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PlaybackStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$Database,
      $PlaybackStatesTable,
      PlaybackStateRow,
      $$PlaybackStatesTableFilterComposer,
      $$PlaybackStatesTableOrderingComposer,
      $$PlaybackStatesTableAnnotationComposer,
      $$PlaybackStatesTableCreateCompanionBuilder,
      $$PlaybackStatesTableUpdateCompanionBuilder,
      (
        PlaybackStateRow,
        BaseReferences<_$Database, $PlaybackStatesTable, PlaybackStateRow>,
      ),
      PlaybackStateRow,
      PrefetchHooks Function()
    >;

class $DatabaseManager {
  final _$Database _db;
  $DatabaseManager(this._db);
  $$SongsTableTableManager get songs =>
      $$SongsTableTableManager(_db, _db.songs);
  $$FilesTableTableManager get files =>
      $$FilesTableTableManager(_db, _db.files);
  $$CoverSeedsTableTableManager get coverSeeds =>
      $$CoverSeedsTableTableManager(_db, _db.coverSeeds);
  $$PlaylistsTableTableManager get playlists =>
      $$PlaylistsTableTableManager(_db, _db.playlists);
  $$PlaylistSongsTableTableManager get playlistSongs =>
      $$PlaylistSongsTableTableManager(_db, _db.playlistSongs);
  $$PlaysTableTableManager get plays =>
      $$PlaysTableTableManager(_db, _db.plays);
  $$QueueSongsTableTableManager get queueSongs =>
      $$QueueSongsTableTableManager(_db, _db.queueSongs);
  $$PlaybackStatesTableTableManager get playbackStates =>
      $$PlaybackStatesTableTableManager(_db, _db.playbackStates);
}
