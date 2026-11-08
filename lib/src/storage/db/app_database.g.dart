// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ProfilesTable extends Profiles
    with TableInfo<$ProfilesTable, ProfileEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProfilesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _userOrderMeta = const VerificationMeta(
    'userOrder',
  );
  @override
  late final GeneratedColumn<int> userOrder = GeneratedColumn<int>(
    'user_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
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
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastUpdatedMeta = const VerificationMeta(
    'lastUpdated',
  );
  @override
  late final GeneratedColumn<DateTime> lastUpdated = GeneratedColumn<DateTime>(
    'last_updated',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _outboundsCountMeta = const VerificationMeta(
    'outboundsCount',
  );
  @override
  late final GeneratedColumn<int> outboundsCount = GeneratedColumn<int>(
    'outbounds_count',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _uploadBytesMeta = const VerificationMeta(
    'uploadBytes',
  );
  @override
  late final GeneratedColumn<int> uploadBytes = GeneratedColumn<int>(
    'upload_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _downloadBytesMeta = const VerificationMeta(
    'downloadBytes',
  );
  @override
  late final GeneratedColumn<int> downloadBytes = GeneratedColumn<int>(
    'download_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _totalBytesMeta = const VerificationMeta(
    'totalBytes',
  );
  @override
  late final GeneratedColumn<int> totalBytes = GeneratedColumn<int>(
    'total_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _expireAtMeta = const VerificationMeta(
    'expireAt',
  );
  @override
  late final GeneratedColumn<int> expireAt = GeneratedColumn<int>(
    'expire_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _userAgentMeta = const VerificationMeta(
    'userAgent',
  );
  @override
  late final GeneratedColumn<String> userAgent = GeneratedColumn<String>(
    'user_agent',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _testUrlMeta = const VerificationMeta(
    'testUrl',
  );
  @override
  late final GeneratedColumn<String> testUrl = GeneratedColumn<String>(
    'test_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _allowInsecureMeta = const VerificationMeta(
    'allowInsecure',
  );
  @override
  late final GeneratedColumn<bool> allowInsecure = GeneratedColumn<bool>(
    'allow_insecure',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_insecure" IN (0, 1))',
    ),
  );
  static const VerificationMeta _autoUpdateMeta = const VerificationMeta(
    'autoUpdate',
  );
  @override
  late final GeneratedColumn<bool> autoUpdate = GeneratedColumn<bool>(
    'auto_update',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("auto_update" IN (0, 1))',
    ),
  );
  static const VerificationMeta _autoUpdateIntervalMeta =
      const VerificationMeta('autoUpdateInterval');
  @override
  late final GeneratedColumn<int> autoUpdateInterval = GeneratedColumn<int>(
    'auto_update_interval',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _webPageUrlMeta = const VerificationMeta(
    'webPageUrl',
  );
  @override
  late final GeneratedColumn<String> webPageUrl = GeneratedColumn<String>(
    'web_page_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userOrder,
    name,
    url,
    lastUpdated,
    outboundsCount,
    uploadBytes,
    downloadBytes,
    totalBytes,
    expireAt,
    userAgent,
    testUrl,
    allowInsecure,
    autoUpdate,
    autoUpdateInterval,
    webPageUrl,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'profiles';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProfileEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('user_order')) {
      context.handle(
        _userOrderMeta,
        userOrder.isAcceptableOrUnknown(data['user_order']!, _userOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_userOrderMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('last_updated')) {
      context.handle(
        _lastUpdatedMeta,
        lastUpdated.isAcceptableOrUnknown(
          data['last_updated']!,
          _lastUpdatedMeta,
        ),
      );
    }
    if (data.containsKey('outbounds_count')) {
      context.handle(
        _outboundsCountMeta,
        outboundsCount.isAcceptableOrUnknown(
          data['outbounds_count']!,
          _outboundsCountMeta,
        ),
      );
    }
    if (data.containsKey('upload_bytes')) {
      context.handle(
        _uploadBytesMeta,
        uploadBytes.isAcceptableOrUnknown(
          data['upload_bytes']!,
          _uploadBytesMeta,
        ),
      );
    }
    if (data.containsKey('download_bytes')) {
      context.handle(
        _downloadBytesMeta,
        downloadBytes.isAcceptableOrUnknown(
          data['download_bytes']!,
          _downloadBytesMeta,
        ),
      );
    }
    if (data.containsKey('total_bytes')) {
      context.handle(
        _totalBytesMeta,
        totalBytes.isAcceptableOrUnknown(data['total_bytes']!, _totalBytesMeta),
      );
    }
    if (data.containsKey('expire_at')) {
      context.handle(
        _expireAtMeta,
        expireAt.isAcceptableOrUnknown(data['expire_at']!, _expireAtMeta),
      );
    }
    if (data.containsKey('user_agent')) {
      context.handle(
        _userAgentMeta,
        userAgent.isAcceptableOrUnknown(data['user_agent']!, _userAgentMeta),
      );
    }
    if (data.containsKey('test_url')) {
      context.handle(
        _testUrlMeta,
        testUrl.isAcceptableOrUnknown(data['test_url']!, _testUrlMeta),
      );
    }
    if (data.containsKey('allow_insecure')) {
      context.handle(
        _allowInsecureMeta,
        allowInsecure.isAcceptableOrUnknown(
          data['allow_insecure']!,
          _allowInsecureMeta,
        ),
      );
    }
    if (data.containsKey('auto_update')) {
      context.handle(
        _autoUpdateMeta,
        autoUpdate.isAcceptableOrUnknown(data['auto_update']!, _autoUpdateMeta),
      );
    }
    if (data.containsKey('auto_update_interval')) {
      context.handle(
        _autoUpdateIntervalMeta,
        autoUpdateInterval.isAcceptableOrUnknown(
          data['auto_update_interval']!,
          _autoUpdateIntervalMeta,
        ),
      );
    }
    if (data.containsKey('web_page_url')) {
      context.handle(
        _webPageUrlMeta,
        webPageUrl.isAcceptableOrUnknown(
          data['web_page_url']!,
          _webPageUrlMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ProfileEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProfileEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      userOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}user_order'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      lastUpdated: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_updated'],
      ),
      outboundsCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}outbounds_count'],
      ),
      uploadBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}upload_bytes'],
      ),
      downloadBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}download_bytes'],
      ),
      totalBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_bytes'],
      ),
      expireAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expire_at'],
      ),
      userAgent: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_agent'],
      ),
      testUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}test_url'],
      ),
      allowInsecure: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_insecure'],
      ),
      autoUpdate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_update'],
      ),
      autoUpdateInterval: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}auto_update_interval'],
      ),
      webPageUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}web_page_url'],
      ),
    );
  }

  @override
  $ProfilesTable createAlias(String alias) {
    return $ProfilesTable(attachedDatabase, alias);
  }
}

class ProfileEntry extends DataClass implements Insertable<ProfileEntry> {
  final int id;
  final int userOrder;
  final String name;
  final String url;
  final DateTime? lastUpdated;
  final int? outboundsCount;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final int? expireAt;
  final String? userAgent;
  final String? testUrl;
  final bool? allowInsecure;
  final bool? autoUpdate;
  final int? autoUpdateInterval;
  final String? webPageUrl;
  const ProfileEntry({
    required this.id,
    required this.userOrder,
    required this.name,
    required this.url,
    this.lastUpdated,
    this.outboundsCount,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expireAt,
    this.userAgent,
    this.testUrl,
    this.allowInsecure,
    this.autoUpdate,
    this.autoUpdateInterval,
    this.webPageUrl,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['user_order'] = Variable<int>(userOrder);
    map['name'] = Variable<String>(name);
    map['url'] = Variable<String>(url);
    if (!nullToAbsent || lastUpdated != null) {
      map['last_updated'] = Variable<DateTime>(lastUpdated);
    }
    if (!nullToAbsent || outboundsCount != null) {
      map['outbounds_count'] = Variable<int>(outboundsCount);
    }
    if (!nullToAbsent || uploadBytes != null) {
      map['upload_bytes'] = Variable<int>(uploadBytes);
    }
    if (!nullToAbsent || downloadBytes != null) {
      map['download_bytes'] = Variable<int>(downloadBytes);
    }
    if (!nullToAbsent || totalBytes != null) {
      map['total_bytes'] = Variable<int>(totalBytes);
    }
    if (!nullToAbsent || expireAt != null) {
      map['expire_at'] = Variable<int>(expireAt);
    }
    if (!nullToAbsent || userAgent != null) {
      map['user_agent'] = Variable<String>(userAgent);
    }
    if (!nullToAbsent || testUrl != null) {
      map['test_url'] = Variable<String>(testUrl);
    }
    if (!nullToAbsent || allowInsecure != null) {
      map['allow_insecure'] = Variable<bool>(allowInsecure);
    }
    if (!nullToAbsent || autoUpdate != null) {
      map['auto_update'] = Variable<bool>(autoUpdate);
    }
    if (!nullToAbsent || autoUpdateInterval != null) {
      map['auto_update_interval'] = Variable<int>(autoUpdateInterval);
    }
    if (!nullToAbsent || webPageUrl != null) {
      map['web_page_url'] = Variable<String>(webPageUrl);
    }
    return map;
  }

  ProfilesCompanion toCompanion(bool nullToAbsent) {
    return ProfilesCompanion(
      id: Value(id),
      userOrder: Value(userOrder),
      name: Value(name),
      url: Value(url),
      lastUpdated: lastUpdated == null && nullToAbsent
          ? const Value.absent()
          : Value(lastUpdated),
      outboundsCount: outboundsCount == null && nullToAbsent
          ? const Value.absent()
          : Value(outboundsCount),
      uploadBytes: uploadBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(uploadBytes),
      downloadBytes: downloadBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(downloadBytes),
      totalBytes: totalBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(totalBytes),
      expireAt: expireAt == null && nullToAbsent
          ? const Value.absent()
          : Value(expireAt),
      userAgent: userAgent == null && nullToAbsent
          ? const Value.absent()
          : Value(userAgent),
      testUrl: testUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(testUrl),
      allowInsecure: allowInsecure == null && nullToAbsent
          ? const Value.absent()
          : Value(allowInsecure),
      autoUpdate: autoUpdate == null && nullToAbsent
          ? const Value.absent()
          : Value(autoUpdate),
      autoUpdateInterval: autoUpdateInterval == null && nullToAbsent
          ? const Value.absent()
          : Value(autoUpdateInterval),
      webPageUrl: webPageUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(webPageUrl),
    );
  }

  factory ProfileEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProfileEntry(
      id: serializer.fromJson<int>(json['id']),
      userOrder: serializer.fromJson<int>(json['userOrder']),
      name: serializer.fromJson<String>(json['name']),
      url: serializer.fromJson<String>(json['url']),
      lastUpdated: serializer.fromJson<DateTime?>(json['lastUpdated']),
      outboundsCount: serializer.fromJson<int?>(json['outboundsCount']),
      uploadBytes: serializer.fromJson<int?>(json['uploadBytes']),
      downloadBytes: serializer.fromJson<int?>(json['downloadBytes']),
      totalBytes: serializer.fromJson<int?>(json['totalBytes']),
      expireAt: serializer.fromJson<int?>(json['expireAt']),
      userAgent: serializer.fromJson<String?>(json['userAgent']),
      testUrl: serializer.fromJson<String?>(json['testUrl']),
      allowInsecure: serializer.fromJson<bool?>(json['allowInsecure']),
      autoUpdate: serializer.fromJson<bool?>(json['autoUpdate']),
      autoUpdateInterval: serializer.fromJson<int?>(json['autoUpdateInterval']),
      webPageUrl: serializer.fromJson<String?>(json['webPageUrl']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'userOrder': serializer.toJson<int>(userOrder),
      'name': serializer.toJson<String>(name),
      'url': serializer.toJson<String>(url),
      'lastUpdated': serializer.toJson<DateTime?>(lastUpdated),
      'outboundsCount': serializer.toJson<int?>(outboundsCount),
      'uploadBytes': serializer.toJson<int?>(uploadBytes),
      'downloadBytes': serializer.toJson<int?>(downloadBytes),
      'totalBytes': serializer.toJson<int?>(totalBytes),
      'expireAt': serializer.toJson<int?>(expireAt),
      'userAgent': serializer.toJson<String?>(userAgent),
      'testUrl': serializer.toJson<String?>(testUrl),
      'allowInsecure': serializer.toJson<bool?>(allowInsecure),
      'autoUpdate': serializer.toJson<bool?>(autoUpdate),
      'autoUpdateInterval': serializer.toJson<int?>(autoUpdateInterval),
      'webPageUrl': serializer.toJson<String?>(webPageUrl),
    };
  }

  ProfileEntry copyWith({
    int? id,
    int? userOrder,
    String? name,
    String? url,
    Value<DateTime?> lastUpdated = const Value.absent(),
    Value<int?> outboundsCount = const Value.absent(),
    Value<int?> uploadBytes = const Value.absent(),
    Value<int?> downloadBytes = const Value.absent(),
    Value<int?> totalBytes = const Value.absent(),
    Value<int?> expireAt = const Value.absent(),
    Value<String?> userAgent = const Value.absent(),
    Value<String?> testUrl = const Value.absent(),
    Value<bool?> allowInsecure = const Value.absent(),
    Value<bool?> autoUpdate = const Value.absent(),
    Value<int?> autoUpdateInterval = const Value.absent(),
    Value<String?> webPageUrl = const Value.absent(),
  }) => ProfileEntry(
    id: id ?? this.id,
    userOrder: userOrder ?? this.userOrder,
    name: name ?? this.name,
    url: url ?? this.url,
    lastUpdated: lastUpdated.present ? lastUpdated.value : this.lastUpdated,
    outboundsCount: outboundsCount.present
        ? outboundsCount.value
        : this.outboundsCount,
    uploadBytes: uploadBytes.present ? uploadBytes.value : this.uploadBytes,
    downloadBytes: downloadBytes.present
        ? downloadBytes.value
        : this.downloadBytes,
    totalBytes: totalBytes.present ? totalBytes.value : this.totalBytes,
    expireAt: expireAt.present ? expireAt.value : this.expireAt,
    userAgent: userAgent.present ? userAgent.value : this.userAgent,
    testUrl: testUrl.present ? testUrl.value : this.testUrl,
    allowInsecure: allowInsecure.present
        ? allowInsecure.value
        : this.allowInsecure,
    autoUpdate: autoUpdate.present ? autoUpdate.value : this.autoUpdate,
    autoUpdateInterval: autoUpdateInterval.present
        ? autoUpdateInterval.value
        : this.autoUpdateInterval,
    webPageUrl: webPageUrl.present ? webPageUrl.value : this.webPageUrl,
  );
  ProfileEntry copyWithCompanion(ProfilesCompanion data) {
    return ProfileEntry(
      id: data.id.present ? data.id.value : this.id,
      userOrder: data.userOrder.present ? data.userOrder.value : this.userOrder,
      name: data.name.present ? data.name.value : this.name,
      url: data.url.present ? data.url.value : this.url,
      lastUpdated: data.lastUpdated.present
          ? data.lastUpdated.value
          : this.lastUpdated,
      outboundsCount: data.outboundsCount.present
          ? data.outboundsCount.value
          : this.outboundsCount,
      uploadBytes: data.uploadBytes.present
          ? data.uploadBytes.value
          : this.uploadBytes,
      downloadBytes: data.downloadBytes.present
          ? data.downloadBytes.value
          : this.downloadBytes,
      totalBytes: data.totalBytes.present
          ? data.totalBytes.value
          : this.totalBytes,
      expireAt: data.expireAt.present ? data.expireAt.value : this.expireAt,
      userAgent: data.userAgent.present ? data.userAgent.value : this.userAgent,
      testUrl: data.testUrl.present ? data.testUrl.value : this.testUrl,
      allowInsecure: data.allowInsecure.present
          ? data.allowInsecure.value
          : this.allowInsecure,
      autoUpdate: data.autoUpdate.present
          ? data.autoUpdate.value
          : this.autoUpdate,
      autoUpdateInterval: data.autoUpdateInterval.present
          ? data.autoUpdateInterval.value
          : this.autoUpdateInterval,
      webPageUrl: data.webPageUrl.present
          ? data.webPageUrl.value
          : this.webPageUrl,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProfileEntry(')
          ..write('id: $id, ')
          ..write('userOrder: $userOrder, ')
          ..write('name: $name, ')
          ..write('url: $url, ')
          ..write('lastUpdated: $lastUpdated, ')
          ..write('outboundsCount: $outboundsCount, ')
          ..write('uploadBytes: $uploadBytes, ')
          ..write('downloadBytes: $downloadBytes, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('expireAt: $expireAt, ')
          ..write('userAgent: $userAgent, ')
          ..write('testUrl: $testUrl, ')
          ..write('allowInsecure: $allowInsecure, ')
          ..write('autoUpdate: $autoUpdate, ')
          ..write('autoUpdateInterval: $autoUpdateInterval, ')
          ..write('webPageUrl: $webPageUrl')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userOrder,
    name,
    url,
    lastUpdated,
    outboundsCount,
    uploadBytes,
    downloadBytes,
    totalBytes,
    expireAt,
    userAgent,
    testUrl,
    allowInsecure,
    autoUpdate,
    autoUpdateInterval,
    webPageUrl,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProfileEntry &&
          other.id == this.id &&
          other.userOrder == this.userOrder &&
          other.name == this.name &&
          other.url == this.url &&
          other.lastUpdated == this.lastUpdated &&
          other.outboundsCount == this.outboundsCount &&
          other.uploadBytes == this.uploadBytes &&
          other.downloadBytes == this.downloadBytes &&
          other.totalBytes == this.totalBytes &&
          other.expireAt == this.expireAt &&
          other.userAgent == this.userAgent &&
          other.testUrl == this.testUrl &&
          other.allowInsecure == this.allowInsecure &&
          other.autoUpdate == this.autoUpdate &&
          other.autoUpdateInterval == this.autoUpdateInterval &&
          other.webPageUrl == this.webPageUrl);
}

class ProfilesCompanion extends UpdateCompanion<ProfileEntry> {
  final Value<int> id;
  final Value<int> userOrder;
  final Value<String> name;
  final Value<String> url;
  final Value<DateTime?> lastUpdated;
  final Value<int?> outboundsCount;
  final Value<int?> uploadBytes;
  final Value<int?> downloadBytes;
  final Value<int?> totalBytes;
  final Value<int?> expireAt;
  final Value<String?> userAgent;
  final Value<String?> testUrl;
  final Value<bool?> allowInsecure;
  final Value<bool?> autoUpdate;
  final Value<int?> autoUpdateInterval;
  final Value<String?> webPageUrl;
  const ProfilesCompanion({
    this.id = const Value.absent(),
    this.userOrder = const Value.absent(),
    this.name = const Value.absent(),
    this.url = const Value.absent(),
    this.lastUpdated = const Value.absent(),
    this.outboundsCount = const Value.absent(),
    this.uploadBytes = const Value.absent(),
    this.downloadBytes = const Value.absent(),
    this.totalBytes = const Value.absent(),
    this.expireAt = const Value.absent(),
    this.userAgent = const Value.absent(),
    this.testUrl = const Value.absent(),
    this.allowInsecure = const Value.absent(),
    this.autoUpdate = const Value.absent(),
    this.autoUpdateInterval = const Value.absent(),
    this.webPageUrl = const Value.absent(),
  });
  ProfilesCompanion.insert({
    this.id = const Value.absent(),
    required int userOrder,
    required String name,
    required String url,
    this.lastUpdated = const Value.absent(),
    this.outboundsCount = const Value.absent(),
    this.uploadBytes = const Value.absent(),
    this.downloadBytes = const Value.absent(),
    this.totalBytes = const Value.absent(),
    this.expireAt = const Value.absent(),
    this.userAgent = const Value.absent(),
    this.testUrl = const Value.absent(),
    this.allowInsecure = const Value.absent(),
    this.autoUpdate = const Value.absent(),
    this.autoUpdateInterval = const Value.absent(),
    this.webPageUrl = const Value.absent(),
  }) : userOrder = Value(userOrder),
       name = Value(name),
       url = Value(url);
  static Insertable<ProfileEntry> custom({
    Expression<int>? id,
    Expression<int>? userOrder,
    Expression<String>? name,
    Expression<String>? url,
    Expression<DateTime>? lastUpdated,
    Expression<int>? outboundsCount,
    Expression<int>? uploadBytes,
    Expression<int>? downloadBytes,
    Expression<int>? totalBytes,
    Expression<int>? expireAt,
    Expression<String>? userAgent,
    Expression<String>? testUrl,
    Expression<bool>? allowInsecure,
    Expression<bool>? autoUpdate,
    Expression<int>? autoUpdateInterval,
    Expression<String>? webPageUrl,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userOrder != null) 'user_order': userOrder,
      if (name != null) 'name': name,
      if (url != null) 'url': url,
      if (lastUpdated != null) 'last_updated': lastUpdated,
      if (outboundsCount != null) 'outbounds_count': outboundsCount,
      if (uploadBytes != null) 'upload_bytes': uploadBytes,
      if (downloadBytes != null) 'download_bytes': downloadBytes,
      if (totalBytes != null) 'total_bytes': totalBytes,
      if (expireAt != null) 'expire_at': expireAt,
      if (userAgent != null) 'user_agent': userAgent,
      if (testUrl != null) 'test_url': testUrl,
      if (allowInsecure != null) 'allow_insecure': allowInsecure,
      if (autoUpdate != null) 'auto_update': autoUpdate,
      if (autoUpdateInterval != null)
        'auto_update_interval': autoUpdateInterval,
      if (webPageUrl != null) 'web_page_url': webPageUrl,
    });
  }

  ProfilesCompanion copyWith({
    Value<int>? id,
    Value<int>? userOrder,
    Value<String>? name,
    Value<String>? url,
    Value<DateTime?>? lastUpdated,
    Value<int?>? outboundsCount,
    Value<int?>? uploadBytes,
    Value<int?>? downloadBytes,
    Value<int?>? totalBytes,
    Value<int?>? expireAt,
    Value<String?>? userAgent,
    Value<String?>? testUrl,
    Value<bool?>? allowInsecure,
    Value<bool?>? autoUpdate,
    Value<int?>? autoUpdateInterval,
    Value<String?>? webPageUrl,
  }) {
    return ProfilesCompanion(
      id: id ?? this.id,
      userOrder: userOrder ?? this.userOrder,
      name: name ?? this.name,
      url: url ?? this.url,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      outboundsCount: outboundsCount ?? this.outboundsCount,
      uploadBytes: uploadBytes ?? this.uploadBytes,
      downloadBytes: downloadBytes ?? this.downloadBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      expireAt: expireAt ?? this.expireAt,
      userAgent: userAgent ?? this.userAgent,
      testUrl: testUrl ?? this.testUrl,
      allowInsecure: allowInsecure ?? this.allowInsecure,
      autoUpdate: autoUpdate ?? this.autoUpdate,
      autoUpdateInterval: autoUpdateInterval ?? this.autoUpdateInterval,
      webPageUrl: webPageUrl ?? this.webPageUrl,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (userOrder.present) {
      map['user_order'] = Variable<int>(userOrder.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (lastUpdated.present) {
      map['last_updated'] = Variable<DateTime>(lastUpdated.value);
    }
    if (outboundsCount.present) {
      map['outbounds_count'] = Variable<int>(outboundsCount.value);
    }
    if (uploadBytes.present) {
      map['upload_bytes'] = Variable<int>(uploadBytes.value);
    }
    if (downloadBytes.present) {
      map['download_bytes'] = Variable<int>(downloadBytes.value);
    }
    if (totalBytes.present) {
      map['total_bytes'] = Variable<int>(totalBytes.value);
    }
    if (expireAt.present) {
      map['expire_at'] = Variable<int>(expireAt.value);
    }
    if (userAgent.present) {
      map['user_agent'] = Variable<String>(userAgent.value);
    }
    if (testUrl.present) {
      map['test_url'] = Variable<String>(testUrl.value);
    }
    if (allowInsecure.present) {
      map['allow_insecure'] = Variable<bool>(allowInsecure.value);
    }
    if (autoUpdate.present) {
      map['auto_update'] = Variable<bool>(autoUpdate.value);
    }
    if (autoUpdateInterval.present) {
      map['auto_update_interval'] = Variable<int>(autoUpdateInterval.value);
    }
    if (webPageUrl.present) {
      map['web_page_url'] = Variable<String>(webPageUrl.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProfilesCompanion(')
          ..write('id: $id, ')
          ..write('userOrder: $userOrder, ')
          ..write('name: $name, ')
          ..write('url: $url, ')
          ..write('lastUpdated: $lastUpdated, ')
          ..write('outboundsCount: $outboundsCount, ')
          ..write('uploadBytes: $uploadBytes, ')
          ..write('downloadBytes: $downloadBytes, ')
          ..write('totalBytes: $totalBytes, ')
          ..write('expireAt: $expireAt, ')
          ..write('userAgent: $userAgent, ')
          ..write('testUrl: $testUrl, ')
          ..write('allowInsecure: $allowInsecure, ')
          ..write('autoUpdate: $autoUpdate, ')
          ..write('autoUpdateInterval: $autoUpdateInterval, ')
          ..write('webPageUrl: $webPageUrl')
          ..write(')'))
        .toString();
  }
}

class $AppendRulesTable extends AppendRules
    with TableInfo<$AppendRulesTable, AppendRuleEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppendRulesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _profileIdMeta = const VerificationMeta(
    'profileId',
  );
  @override
  late final GeneratedColumn<int> profileId = GeneratedColumn<int>(
    'profile_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES profiles (id) ON DELETE CASCADE',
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
  static const VerificationMeta _targetMeta = const VerificationMeta('target');
  @override
  late final GeneratedColumn<String> target = GeneratedColumn<String>(
    'target',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ruleTypeMeta = const VerificationMeta(
    'ruleType',
  );
  @override
  late final GeneratedColumn<String> ruleType = GeneratedColumn<String>(
    'rule_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    profileId,
    position,
    target,
    ruleType,
    value,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'append_rules';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppendRuleEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('profile_id')) {
      context.handle(
        _profileIdMeta,
        profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('target')) {
      context.handle(
        _targetMeta,
        target.isAcceptableOrUnknown(data['target']!, _targetMeta),
      );
    } else if (isInserting) {
      context.missing(_targetMeta);
    }
    if (data.containsKey('rule_type')) {
      context.handle(
        _ruleTypeMeta,
        ruleType.isAcceptableOrUnknown(data['rule_type']!, _ruleTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_ruleTypeMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppendRuleEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppendRuleEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      profileId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}profile_id'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      target: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target'],
      )!,
      ruleType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rule_type'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppendRulesTable createAlias(String alias) {
    return $AppendRulesTable(attachedDatabase, alias);
  }
}

class AppendRuleEntry extends DataClass implements Insertable<AppendRuleEntry> {
  final int id;
  final int? profileId;
  final int position;
  final String target;
  final String ruleType;
  final String value;
  const AppendRuleEntry({
    required this.id,
    this.profileId,
    required this.position,
    required this.target,
    required this.ruleType,
    required this.value,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || profileId != null) {
      map['profile_id'] = Variable<int>(profileId);
    }
    map['position'] = Variable<int>(position);
    map['target'] = Variable<String>(target);
    map['rule_type'] = Variable<String>(ruleType);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppendRulesCompanion toCompanion(bool nullToAbsent) {
    return AppendRulesCompanion(
      id: Value(id),
      profileId: profileId == null && nullToAbsent
          ? const Value.absent()
          : Value(profileId),
      position: Value(position),
      target: Value(target),
      ruleType: Value(ruleType),
      value: Value(value),
    );
  }

  factory AppendRuleEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppendRuleEntry(
      id: serializer.fromJson<int>(json['id']),
      profileId: serializer.fromJson<int?>(json['profileId']),
      position: serializer.fromJson<int>(json['position']),
      target: serializer.fromJson<String>(json['target']),
      ruleType: serializer.fromJson<String>(json['ruleType']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'profileId': serializer.toJson<int?>(profileId),
      'position': serializer.toJson<int>(position),
      'target': serializer.toJson<String>(target),
      'ruleType': serializer.toJson<String>(ruleType),
      'value': serializer.toJson<String>(value),
    };
  }

  AppendRuleEntry copyWith({
    int? id,
    Value<int?> profileId = const Value.absent(),
    int? position,
    String? target,
    String? ruleType,
    String? value,
  }) => AppendRuleEntry(
    id: id ?? this.id,
    profileId: profileId.present ? profileId.value : this.profileId,
    position: position ?? this.position,
    target: target ?? this.target,
    ruleType: ruleType ?? this.ruleType,
    value: value ?? this.value,
  );
  AppendRuleEntry copyWithCompanion(AppendRulesCompanion data) {
    return AppendRuleEntry(
      id: data.id.present ? data.id.value : this.id,
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      position: data.position.present ? data.position.value : this.position,
      target: data.target.present ? data.target.value : this.target,
      ruleType: data.ruleType.present ? data.ruleType.value : this.ruleType,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppendRuleEntry(')
          ..write('id: $id, ')
          ..write('profileId: $profileId, ')
          ..write('position: $position, ')
          ..write('target: $target, ')
          ..write('ruleType: $ruleType, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, profileId, position, target, ruleType, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppendRuleEntry &&
          other.id == this.id &&
          other.profileId == this.profileId &&
          other.position == this.position &&
          other.target == this.target &&
          other.ruleType == this.ruleType &&
          other.value == this.value);
}

class AppendRulesCompanion extends UpdateCompanion<AppendRuleEntry> {
  final Value<int> id;
  final Value<int?> profileId;
  final Value<int> position;
  final Value<String> target;
  final Value<String> ruleType;
  final Value<String> value;
  const AppendRulesCompanion({
    this.id = const Value.absent(),
    this.profileId = const Value.absent(),
    this.position = const Value.absent(),
    this.target = const Value.absent(),
    this.ruleType = const Value.absent(),
    this.value = const Value.absent(),
  });
  AppendRulesCompanion.insert({
    this.id = const Value.absent(),
    this.profileId = const Value.absent(),
    required int position,
    required String target,
    required String ruleType,
    required String value,
  }) : position = Value(position),
       target = Value(target),
       ruleType = Value(ruleType),
       value = Value(value);
  static Insertable<AppendRuleEntry> custom({
    Expression<int>? id,
    Expression<int>? profileId,
    Expression<int>? position,
    Expression<String>? target,
    Expression<String>? ruleType,
    Expression<String>? value,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (profileId != null) 'profile_id': profileId,
      if (position != null) 'position': position,
      if (target != null) 'target': target,
      if (ruleType != null) 'rule_type': ruleType,
      if (value != null) 'value': value,
    });
  }

  AppendRulesCompanion copyWith({
    Value<int>? id,
    Value<int?>? profileId,
    Value<int>? position,
    Value<String>? target,
    Value<String>? ruleType,
    Value<String>? value,
  }) {
    return AppendRulesCompanion(
      id: id ?? this.id,
      profileId: profileId ?? this.profileId,
      position: position ?? this.position,
      target: target ?? this.target,
      ruleType: ruleType ?? this.ruleType,
      value: value ?? this.value,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (profileId.present) {
      map['profile_id'] = Variable<int>(profileId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (target.present) {
      map['target'] = Variable<String>(target.value);
    }
    if (ruleType.present) {
      map['rule_type'] = Variable<String>(ruleType.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppendRulesCompanion(')
          ..write('id: $id, ')
          ..write('profileId: $profileId, ')
          ..write('position: $position, ')
          ..write('target: $target, ')
          ..write('ruleType: $ruleType, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }
}

class $AppStateTable extends AppState
    with TableInfo<$AppStateTable, AppStateEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppStateTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _selectedProfileIdMeta = const VerificationMeta(
    'selectedProfileId',
  );
  @override
  late final GeneratedColumn<int> selectedProfileId = GeneratedColumn<int>(
    'selected_profile_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES profiles (id) ON DELETE SET NULL',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [id, selectedProfileId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppStateEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('selected_profile_id')) {
      context.handle(
        _selectedProfileIdMeta,
        selectedProfileId.isAcceptableOrUnknown(
          data['selected_profile_id']!,
          _selectedProfileIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  AppStateEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppStateEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      selectedProfileId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}selected_profile_id'],
      ),
    );
  }

  @override
  $AppStateTable createAlias(String alias) {
    return $AppStateTable(attachedDatabase, alias);
  }
}

class AppStateEntry extends DataClass implements Insertable<AppStateEntry> {
  final int id;
  final int? selectedProfileId;
  const AppStateEntry({required this.id, this.selectedProfileId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || selectedProfileId != null) {
      map['selected_profile_id'] = Variable<int>(selectedProfileId);
    }
    return map;
  }

  AppStateCompanion toCompanion(bool nullToAbsent) {
    return AppStateCompanion(
      id: Value(id),
      selectedProfileId: selectedProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(selectedProfileId),
    );
  }

  factory AppStateEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppStateEntry(
      id: serializer.fromJson<int>(json['id']),
      selectedProfileId: serializer.fromJson<int?>(json['selectedProfileId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'selectedProfileId': serializer.toJson<int?>(selectedProfileId),
    };
  }

  AppStateEntry copyWith({
    int? id,
    Value<int?> selectedProfileId = const Value.absent(),
  }) => AppStateEntry(
    id: id ?? this.id,
    selectedProfileId: selectedProfileId.present
        ? selectedProfileId.value
        : this.selectedProfileId,
  );
  AppStateEntry copyWithCompanion(AppStateCompanion data) {
    return AppStateEntry(
      id: data.id.present ? data.id.value : this.id,
      selectedProfileId: data.selectedProfileId.present
          ? data.selectedProfileId.value
          : this.selectedProfileId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppStateEntry(')
          ..write('id: $id, ')
          ..write('selectedProfileId: $selectedProfileId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, selectedProfileId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppStateEntry &&
          other.id == this.id &&
          other.selectedProfileId == this.selectedProfileId);
}

class AppStateCompanion extends UpdateCompanion<AppStateEntry> {
  final Value<int> id;
  final Value<int?> selectedProfileId;
  final Value<int> rowid;
  const AppStateCompanion({
    this.id = const Value.absent(),
    this.selectedProfileId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppStateCompanion.insert({
    this.id = const Value.absent(),
    this.selectedProfileId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  static Insertable<AppStateEntry> custom({
    Expression<int>? id,
    Expression<int>? selectedProfileId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (selectedProfileId != null) 'selected_profile_id': selectedProfileId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppStateCompanion copyWith({
    Value<int>? id,
    Value<int?>? selectedProfileId,
    Value<int>? rowid,
  }) {
    return AppStateCompanion(
      id: id ?? this.id,
      selectedProfileId: selectedProfileId ?? this.selectedProfileId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (selectedProfileId.present) {
      map['selected_profile_id'] = Variable<int>(selectedProfileId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppStateCompanion(')
          ..write('id: $id, ')
          ..write('selectedProfileId: $selectedProfileId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ProfilesTable profiles = $ProfilesTable(this);
  late final $AppendRulesTable appendRules = $AppendRulesTable(this);
  late final $AppStateTable appState = $AppStateTable(this);
  late final Index appendRulesProfileIdIndex = Index(
    'append_rules_profile_id_index',
    'CREATE INDEX append_rules_profile_id_index ON append_rules (profile_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    profiles,
    appendRules,
    appState,
    appendRulesProfileIdIndex,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'profiles',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('append_rules', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'profiles',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('app_state', kind: UpdateKind.update)],
    ),
  ]);
}

typedef $$ProfilesTableCreateCompanionBuilder = ProfilesCompanion Function({
  Value<int> id,
  required int userOrder,
  required String name,
  required String url,
  Value<DateTime?> lastUpdated,
  Value<int?> outboundsCount,
  Value<int?> uploadBytes,
  Value<int?> downloadBytes,
  Value<int?> totalBytes,
  Value<int?> expireAt,
  Value<String?> userAgent,
  Value<String?> testUrl,
  Value<bool?> allowInsecure,
  Value<bool?> autoUpdate,
  Value<int?> autoUpdateInterval,
  Value<String?> webPageUrl,
});
typedef $$ProfilesTableUpdateCompanionBuilder = ProfilesCompanion Function({
  Value<int> id,
  Value<int> userOrder,
  Value<String> name,
  Value<String> url,
  Value<DateTime?> lastUpdated,
  Value<int?> outboundsCount,
  Value<int?> uploadBytes,
  Value<int?> downloadBytes,
  Value<int?> totalBytes,
  Value<int?> expireAt,
  Value<String?> userAgent,
  Value<String?> testUrl,
  Value<bool?> allowInsecure,
  Value<bool?> autoUpdate,
  Value<int?> autoUpdateInterval,
  Value<String?> webPageUrl,
});

final class $$ProfilesTableReferences
    extends BaseReferences<_$AppDatabase, $ProfilesTable, ProfileEntry> {
  $$ProfilesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AppendRulesTable, List<AppendRuleEntry>>
  _appendRulesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.appendRules,
    aliasName: 'profiles__id__append_rules__profile_id',
  );

  $$AppendRulesTableProcessedTableManager get appendRulesRefs {
    final manager = $$AppendRulesTableTableManager(
      $_db,
      $_db.appendRules,
    ).filter((f) => f.profileId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_appendRulesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AppStateTable, List<AppStateEntry>>
  _appStateRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.appState,
    aliasName: 'profiles__id__app_state__selected_profile_id',
  );

  $$AppStateTableProcessedTableManager get appStateRefs {
    final manager = $$AppStateTableTableManager(
      $_db,
      $_db.appState,
    ).filter((f) => f.selectedProfileId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_appStateRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $ProfilesTable> {
  $$ProfilesTableFilterComposer({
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

  ColumnFilters<int> get userOrder => $composableBuilder(
    column: $table.userOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastUpdated => $composableBuilder(
    column: $table.lastUpdated,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get outboundsCount => $composableBuilder(
    column: $table.outboundsCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get uploadBytes => $composableBuilder(
    column: $table.uploadBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get downloadBytes => $composableBuilder(
    column: $table.downloadBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expireAt => $composableBuilder(
    column: $table.expireAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userAgent => $composableBuilder(
    column: $table.userAgent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get testUrl => $composableBuilder(
    column: $table.testUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowInsecure => $composableBuilder(
    column: $table.allowInsecure,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoUpdate => $composableBuilder(
    column: $table.autoUpdate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get autoUpdateInterval => $composableBuilder(
    column: $table.autoUpdateInterval,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get webPageUrl => $composableBuilder(
    column: $table.webPageUrl,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> appendRulesRefs(
    Expression<bool> Function($$AppendRulesTableFilterComposer f) f,
  ) {
    final $$AppendRulesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.appendRules,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AppendRulesTableFilterComposer(
            $db: $db,
            $table: $db.appendRules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> appStateRefs(
    Expression<bool> Function($$AppStateTableFilterComposer f) f,
  ) {
    final $$AppStateTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.appState,
      getReferencedColumn: (t) => t.selectedProfileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AppStateTableFilterComposer(
            $db: $db,
            $table: $db.appState,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $ProfilesTable> {
  $$ProfilesTableOrderingComposer({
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

  ColumnOrderings<int> get userOrder => $composableBuilder(
    column: $table.userOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastUpdated => $composableBuilder(
    column: $table.lastUpdated,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get outboundsCount => $composableBuilder(
    column: $table.outboundsCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get uploadBytes => $composableBuilder(
    column: $table.uploadBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get downloadBytes => $composableBuilder(
    column: $table.downloadBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expireAt => $composableBuilder(
    column: $table.expireAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userAgent => $composableBuilder(
    column: $table.userAgent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get testUrl => $composableBuilder(
    column: $table.testUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowInsecure => $composableBuilder(
    column: $table.allowInsecure,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoUpdate => $composableBuilder(
    column: $table.autoUpdate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get autoUpdateInterval => $composableBuilder(
    column: $table.autoUpdateInterval,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get webPageUrl => $composableBuilder(
    column: $table.webPageUrl,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProfilesTable> {
  $$ProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get userOrder =>
      $composableBuilder(column: $table.userOrder, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<DateTime> get lastUpdated => $composableBuilder(
    column: $table.lastUpdated,
    builder: (column) => column,
  );

  GeneratedColumn<int> get outboundsCount => $composableBuilder(
    column: $table.outboundsCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get uploadBytes => $composableBuilder(
    column: $table.uploadBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get downloadBytes => $composableBuilder(
    column: $table.downloadBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalBytes => $composableBuilder(
    column: $table.totalBytes,
    builder: (column) => column,
  );

  GeneratedColumn<int> get expireAt =>
      $composableBuilder(column: $table.expireAt, builder: (column) => column);

  GeneratedColumn<String> get userAgent =>
      $composableBuilder(column: $table.userAgent, builder: (column) => column);

  GeneratedColumn<String> get testUrl =>
      $composableBuilder(column: $table.testUrl, builder: (column) => column);

  GeneratedColumn<bool> get allowInsecure => $composableBuilder(
    column: $table.allowInsecure,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get autoUpdate => $composableBuilder(
    column: $table.autoUpdate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get autoUpdateInterval => $composableBuilder(
    column: $table.autoUpdateInterval,
    builder: (column) => column,
  );

  GeneratedColumn<String> get webPageUrl => $composableBuilder(
    column: $table.webPageUrl,
    builder: (column) => column,
  );

  Expression<T> appendRulesRefs<T extends Object>(
    Expression<T> Function($$AppendRulesTableAnnotationComposer a) f,
  ) {
    final $$AppendRulesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.appendRules,
      getReferencedColumn: (t) => t.profileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AppendRulesTableAnnotationComposer(
            $db: $db,
            $table: $db.appendRules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> appStateRefs<T extends Object>(
    Expression<T> Function($$AppStateTableAnnotationComposer a) f,
  ) {
    final $$AppStateTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.appState,
      getReferencedColumn: (t) => t.selectedProfileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AppStateTableAnnotationComposer(
            $db: $db,
            $table: $db.appState,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProfilesTable,
          ProfileEntry,
          $$ProfilesTableFilterComposer,
          $$ProfilesTableOrderingComposer,
          $$ProfilesTableAnnotationComposer,
          $$ProfilesTableCreateCompanionBuilder,
          $$ProfilesTableUpdateCompanionBuilder,
          (ProfileEntry, $$ProfilesTableReferences),
          ProfileEntry,
          PrefetchHooks Function({bool appendRulesRefs, bool appStateRefs})
        > {
  $$ProfilesTableTableManager(_$AppDatabase db, $ProfilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> userOrder = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<DateTime?> lastUpdated = const Value.absent(),
                Value<int?> outboundsCount = const Value.absent(),
                Value<int?> uploadBytes = const Value.absent(),
                Value<int?> downloadBytes = const Value.absent(),
                Value<int?> totalBytes = const Value.absent(),
                Value<int?> expireAt = const Value.absent(),
                Value<String?> userAgent = const Value.absent(),
                Value<String?> testUrl = const Value.absent(),
                Value<bool?> allowInsecure = const Value.absent(),
                Value<bool?> autoUpdate = const Value.absent(),
                Value<int?> autoUpdateInterval = const Value.absent(),
                Value<String?> webPageUrl = const Value.absent(),
              }) => ProfilesCompanion(
                id: id,
                userOrder: userOrder,
                name: name,
                url: url,
                lastUpdated: lastUpdated,
                outboundsCount: outboundsCount,
                uploadBytes: uploadBytes,
                downloadBytes: downloadBytes,
                totalBytes: totalBytes,
                expireAt: expireAt,
                userAgent: userAgent,
                testUrl: testUrl,
                allowInsecure: allowInsecure,
                autoUpdate: autoUpdate,
                autoUpdateInterval: autoUpdateInterval,
                webPageUrl: webPageUrl,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int userOrder,
                required String name,
                required String url,
                Value<DateTime?> lastUpdated = const Value.absent(),
                Value<int?> outboundsCount = const Value.absent(),
                Value<int?> uploadBytes = const Value.absent(),
                Value<int?> downloadBytes = const Value.absent(),
                Value<int?> totalBytes = const Value.absent(),
                Value<int?> expireAt = const Value.absent(),
                Value<String?> userAgent = const Value.absent(),
                Value<String?> testUrl = const Value.absent(),
                Value<bool?> allowInsecure = const Value.absent(),
                Value<bool?> autoUpdate = const Value.absent(),
                Value<int?> autoUpdateInterval = const Value.absent(),
                Value<String?> webPageUrl = const Value.absent(),
              }) => ProfilesCompanion.insert(
                id: id,
                userOrder: userOrder,
                name: name,
                url: url,
                lastUpdated: lastUpdated,
                outboundsCount: outboundsCount,
                uploadBytes: uploadBytes,
                downloadBytes: downloadBytes,
                totalBytes: totalBytes,
                expireAt: expireAt,
                userAgent: userAgent,
                testUrl: testUrl,
                allowInsecure: allowInsecure,
                autoUpdate: autoUpdate,
                autoUpdateInterval: autoUpdateInterval,
                webPageUrl: webPageUrl,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProfilesTable, ProfileEntry>(table),
                  $$ProfilesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({appendRulesRefs = false, appStateRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (appendRulesRefs) db.appendRules,
                    if (appStateRefs) db.appState,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (appendRulesRefs)
                        await $_getPrefetchedDataByColumns<
                          ProfileEntry,
                          $ProfilesTable,
                          AppendRuleEntry,
                          $AppendRulesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProfilesTableReferences
                              ._appendRulesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProfilesTableReferences(
                                db,
                                table,
                                p0,
                              ).appendRulesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'profile_id',
                          typedResults: items,
                        ),
                      if (appStateRefs)
                        await $_getPrefetchedDataByColumns<
                          ProfileEntry,
                          $ProfilesTable,
                          AppStateEntry,
                          $AppStateTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProfilesTableReferences
                              ._appStateRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProfilesTableReferences(
                                db,
                                table,
                                p0,
                              ).appStateRefs,
                          currentColumn: 'id',
                          referencedColumn: 'selected_profile_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProfilesTable,
      ProfileEntry,
      $$ProfilesTableFilterComposer,
      $$ProfilesTableOrderingComposer,
      $$ProfilesTableAnnotationComposer,
      $$ProfilesTableCreateCompanionBuilder,
      $$ProfilesTableUpdateCompanionBuilder,
      (ProfileEntry, $$ProfilesTableReferences),
      ProfileEntry,
      PrefetchHooks Function({bool appendRulesRefs, bool appStateRefs})
    >;
typedef $$AppendRulesTableCreateCompanionBuilder =
    AppendRulesCompanion Function({
      Value<int> id,
      Value<int?> profileId,
      required int position,
      required String target,
      required String ruleType,
      required String value,
    });
typedef $$AppendRulesTableUpdateCompanionBuilder =
    AppendRulesCompanion Function({
      Value<int> id,
      Value<int?> profileId,
      Value<int> position,
      Value<String> target,
      Value<String> ruleType,
      Value<String> value,
    });

final class $$AppendRulesTableReferences
    extends BaseReferences<_$AppDatabase, $AppendRulesTable, AppendRuleEntry> {
  $$AppendRulesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProfilesTable _profileIdTable(_$AppDatabase db) =>
      db.profiles.createAlias('append_rules__profile_id__profiles__id');

  $$ProfilesTableProcessedTableManager? get profileId {
    final $_column = $_itemColumn<int>('profile_id');
    if ($_column == null) return null;
    final manager = $$ProfilesTableTableManager(
      $_db,
      $_db.profiles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_profileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AppendRulesTableFilterComposer
    extends Composer<_$AppDatabase, $AppendRulesTable> {
  $$AppendRulesTableFilterComposer({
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

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get target => $composableBuilder(
    column: $table.target,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ruleType => $composableBuilder(
    column: $table.ruleType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  $$ProfilesTableFilterComposer get profileId {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.profiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProfilesTableFilterComposer(
            $db: $db,
            $table: $db.profiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AppendRulesTableOrderingComposer
    extends Composer<_$AppDatabase, $AppendRulesTable> {
  $$AppendRulesTableOrderingComposer({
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

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get target => $composableBuilder(
    column: $table.target,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ruleType => $composableBuilder(
    column: $table.ruleType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  $$ProfilesTableOrderingComposer get profileId {
    final $$ProfilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.profiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProfilesTableOrderingComposer(
            $db: $db,
            $table: $db.profiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AppendRulesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppendRulesTable> {
  $$AppendRulesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => column);

  GeneratedColumn<String> get ruleType =>
      $composableBuilder(column: $table.ruleType, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  $$ProfilesTableAnnotationComposer get profileId {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.profileId,
      referencedTable: $db.profiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProfilesTableAnnotationComposer(
            $db: $db,
            $table: $db.profiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AppendRulesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppendRulesTable,
          AppendRuleEntry,
          $$AppendRulesTableFilterComposer,
          $$AppendRulesTableOrderingComposer,
          $$AppendRulesTableAnnotationComposer,
          $$AppendRulesTableCreateCompanionBuilder,
          $$AppendRulesTableUpdateCompanionBuilder,
          (AppendRuleEntry, $$AppendRulesTableReferences),
          AppendRuleEntry,
          PrefetchHooks Function({bool profileId})
        > {
  $$AppendRulesTableTableManager(_$AppDatabase db, $AppendRulesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppendRulesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppendRulesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppendRulesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> profileId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> target = const Value.absent(),
                Value<String> ruleType = const Value.absent(),
                Value<String> value = const Value.absent(),
              }) => AppendRulesCompanion(
                id: id,
                profileId: profileId,
                position: position,
                target: target,
                ruleType: ruleType,
                value: value,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> profileId = const Value.absent(),
                required int position,
                required String target,
                required String ruleType,
                required String value,
              }) => AppendRulesCompanion.insert(
                id: id,
                profileId: profileId,
                position: position,
                target: target,
                ruleType: ruleType,
                value: value,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppendRulesTable, AppendRuleEntry>(table),
                  $$AppendRulesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({profileId = false}) {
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
                    if (profileId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.profileId,
                        referencedTable: $$AppendRulesTableReferences
                            ._profileIdTable(db),
                        referencedColumn: $$AppendRulesTableReferences
                            ._profileIdTable(db)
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

typedef $$AppendRulesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppendRulesTable,
      AppendRuleEntry,
      $$AppendRulesTableFilterComposer,
      $$AppendRulesTableOrderingComposer,
      $$AppendRulesTableAnnotationComposer,
      $$AppendRulesTableCreateCompanionBuilder,
      $$AppendRulesTableUpdateCompanionBuilder,
      (AppendRuleEntry, $$AppendRulesTableReferences),
      AppendRuleEntry,
      PrefetchHooks Function({bool profileId})
    >;
typedef $$AppStateTableCreateCompanionBuilder = AppStateCompanion Function({
  Value<int> id,
  Value<int?> selectedProfileId,
  Value<int> rowid,
});
typedef $$AppStateTableUpdateCompanionBuilder = AppStateCompanion Function({
  Value<int> id,
  Value<int?> selectedProfileId,
  Value<int> rowid,
});

final class $$AppStateTableReferences
    extends BaseReferences<_$AppDatabase, $AppStateTable, AppStateEntry> {
  $$AppStateTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProfilesTable _selectedProfileIdTable(_$AppDatabase db) =>
      db.profiles.createAlias('app_state__selected_profile_id__profiles__id');

  $$ProfilesTableProcessedTableManager? get selectedProfileId {
    final $_column = $_itemColumn<int>('selected_profile_id');
    if ($_column == null) return null;
    final manager = $$ProfilesTableTableManager(
      $_db,
      $_db.profiles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_selectedProfileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AppStateTableFilterComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableFilterComposer({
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

  $$ProfilesTableFilterComposer get selectedProfileId {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.selectedProfileId,
      referencedTable: $db.profiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProfilesTableFilterComposer(
            $db: $db,
            $table: $db.profiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AppStateTableOrderingComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableOrderingComposer({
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

  $$ProfilesTableOrderingComposer get selectedProfileId {
    final $$ProfilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.selectedProfileId,
      referencedTable: $db.profiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProfilesTableOrderingComposer(
            $db: $db,
            $table: $db.profiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AppStateTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppStateTable> {
  $$AppStateTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  $$ProfilesTableAnnotationComposer get selectedProfileId {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.selectedProfileId,
      referencedTable: $db.profiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProfilesTableAnnotationComposer(
            $db: $db,
            $table: $db.profiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AppStateTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppStateTable,
          AppStateEntry,
          $$AppStateTableFilterComposer,
          $$AppStateTableOrderingComposer,
          $$AppStateTableAnnotationComposer,
          $$AppStateTableCreateCompanionBuilder,
          $$AppStateTableUpdateCompanionBuilder,
          (AppStateEntry, $$AppStateTableReferences),
          AppStateEntry,
          PrefetchHooks Function({bool selectedProfileId})
        > {
  $$AppStateTableTableManager(_$AppDatabase db, $AppStateTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppStateTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppStateTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppStateTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> selectedProfileId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppStateCompanion(
                id: id,
                selectedProfileId: selectedProfileId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> selectedProfileId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppStateCompanion.insert(
                id: id,
                selectedProfileId: selectedProfileId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppStateTable, AppStateEntry>(table),
                  $$AppStateTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({selectedProfileId = false}) {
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
                    if (selectedProfileId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.selectedProfileId,
                        referencedTable: $$AppStateTableReferences
                            ._selectedProfileIdTable(db),
                        referencedColumn: $$AppStateTableReferences
                            ._selectedProfileIdTable(db)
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

typedef $$AppStateTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppStateTable,
      AppStateEntry,
      $$AppStateTableFilterComposer,
      $$AppStateTableOrderingComposer,
      $$AppStateTableAnnotationComposer,
      $$AppStateTableCreateCompanionBuilder,
      $$AppStateTableUpdateCompanionBuilder,
      (AppStateEntry, $$AppStateTableReferences),
      AppStateEntry,
      PrefetchHooks Function({bool selectedProfileId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ProfilesTableTableManager get profiles =>
      $$ProfilesTableTableManager(_db, _db.profiles);
  $$AppendRulesTableTableManager get appendRules =>
      $$AppendRulesTableTableManager(_db, _db.appendRules);
  $$AppStateTableTableManager get appState =>
      $$AppStateTableTableManager(_db, _db.appState);
}
