//
//  Generated code. Do not modify.
//  source: schema_mihon.proto
//
// @dart = 2.12

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_final_fields
// ignore_for_file: unnecessary_import, unnecessary_this, unused_import

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'schema_mihon.pbenum.dart';

export 'schema_mihon.pbenum.dart';

class PreferenceValue extends $pb.GeneratedMessage {
  factory PreferenceValue({
    $core.String? type,
    $core.List<$core.int>? truevalue,
  }) {
    final $result = create();
    if (type != null) {
      $result.type = type;
    }
    if (truevalue != null) {
      $result.truevalue = truevalue;
    }
    return $result;
  }
  PreferenceValue._() : super();
  factory PreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory PreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'PreferenceValue', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'type')
        ..a<$core.List<$core.int>>(2, _omitFieldNames ? '' : 'truevalue', $pb.PbFieldType.QY);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  PreferenceValue clone() => PreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  PreferenceValue copyWith(void Function(PreferenceValue) updates) =>
      super.copyWith((message) => updates(message as PreferenceValue)) as PreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreferenceValue create() => PreferenceValue._();
  PreferenceValue createEmptyInstance() => create();
  static $pb.PbList<PreferenceValue> createRepeated() => $pb.PbList<PreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static PreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PreferenceValue>(create);
  static PreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get type => $_getSZ(0);
  @$pb.TagNumber(1)
  set type($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasType() => $_has(0);
  @$pb.TagNumber(1)
  void clearType() => clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.int> get truevalue => $_getN(1);
  @$pb.TagNumber(2)
  set truevalue($core.List<$core.int> v) {
    $_setBytes(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasTruevalue() => $_has(1);
  @$pb.TagNumber(2)
  void clearTruevalue() => clearField(2);
}

/// Backup.kt
class Backup extends $pb.GeneratedMessage {
  factory Backup({
    $core.Iterable<BackupManga>? backupManga,
    $core.Iterable<BackupCategory>? backupCategories,
    $core.Iterable<BackupSource>? backupSources,
    $core.Iterable<BackupPreference>? backupPreferences,
    $core.Iterable<BackupSourcePreferences>? backupSourcePreferences,
    $core.Iterable<BackupExtensionStore>? backupExtensionStores,
  }) {
    final $result = create();
    if (backupManga != null) {
      $result.backupManga.addAll(backupManga);
    }
    if (backupCategories != null) {
      $result.backupCategories.addAll(backupCategories);
    }
    if (backupSources != null) {
      $result.backupSources.addAll(backupSources);
    }
    if (backupPreferences != null) {
      $result.backupPreferences.addAll(backupPreferences);
    }
    if (backupSourcePreferences != null) {
      $result.backupSourcePreferences.addAll(backupSourcePreferences);
    }
    if (backupExtensionStores != null) {
      $result.backupExtensionStores.addAll(backupExtensionStores);
    }
    return $result;
  }
  Backup._() : super();
  factory Backup.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory Backup.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'Backup', createEmptyInstance: create)
    ..pc<BackupManga>(1, _omitFieldNames ? '' : 'backupManga', $pb.PbFieldType.PM,
        protoName: 'backupManga', subBuilder: BackupManga.create)
    ..pc<BackupCategory>(2, _omitFieldNames ? '' : 'backupCategories', $pb.PbFieldType.PM,
        protoName: 'backupCategories', subBuilder: BackupCategory.create)
    ..pc<BackupSource>(101, _omitFieldNames ? '' : 'backupSources', $pb.PbFieldType.PM,
        protoName: 'backupSources', subBuilder: BackupSource.create)
    ..pc<BackupPreference>(104, _omitFieldNames ? '' : 'backupPreferences', $pb.PbFieldType.PM,
        protoName: 'backupPreferences', subBuilder: BackupPreference.create)
    ..pc<BackupSourcePreferences>(105, _omitFieldNames ? '' : 'backupSourcePreferences', $pb.PbFieldType.PM,
        protoName: 'backupSourcePreferences', subBuilder: BackupSourcePreferences.create)
    ..pc<BackupExtensionStore>(106, _omitFieldNames ? '' : 'backupExtensionStores', $pb.PbFieldType.PM,
        protoName: 'backupExtensionStores', subBuilder: BackupExtensionStore.create);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  Backup clone() => Backup()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  Backup copyWith(void Function(Backup) updates) => super.copyWith((message) => updates(message as Backup)) as Backup;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Backup create() => Backup._();
  Backup createEmptyInstance() => create();
  static $pb.PbList<Backup> createRepeated() => $pb.PbList<Backup>();
  @$core.pragma('dart2js:noInline')
  static Backup getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Backup>(create);
  static Backup? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<BackupManga> get backupManga => $_getList(0);

  @$pb.TagNumber(2)
  $core.List<BackupCategory> get backupCategories => $_getList(1);

  @$pb.TagNumber(101)
  $core.List<BackupSource> get backupSources => $_getList(2);

  @$pb.TagNumber(104)
  $core.List<BackupPreference> get backupPreferences => $_getList(3);

  @$pb.TagNumber(105)
  $core.List<BackupSourcePreferences> get backupSourcePreferences => $_getList(4);

  @$pb.TagNumber(106)
  $core.List<BackupExtensionStore> get backupExtensionStores => $_getList(5);
}

/// BackupCategory.kt
class BackupCategory extends $pb.GeneratedMessage {
  factory BackupCategory({
    $core.String? name,
    $fixnum.Int64? order,
    $fixnum.Int64? id,
    $fixnum.Int64? flags,
  }) {
    final $result = create();
    if (name != null) {
      $result.name = name;
    }
    if (order != null) {
      $result.order = order;
    }
    if (id != null) {
      $result.id = id;
    }
    if (flags != null) {
      $result.flags = flags;
    }
    return $result;
  }
  BackupCategory._() : super();
  factory BackupCategory.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupCategory.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupCategory', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'name')
        ..aInt64(2, _omitFieldNames ? '' : 'order')
        ..aInt64(3, _omitFieldNames ? '' : 'id')
        ..aInt64(100, _omitFieldNames ? '' : 'flags');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupCategory clone() => BackupCategory()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupCategory copyWith(void Function(BackupCategory) updates) =>
      super.copyWith((message) => updates(message as BackupCategory)) as BackupCategory;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupCategory create() => BackupCategory._();
  BackupCategory createEmptyInstance() => create();
  static $pb.PbList<BackupCategory> createRepeated() => $pb.PbList<BackupCategory>();
  @$core.pragma('dart2js:noInline')
  static BackupCategory getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupCategory>(create);
  static BackupCategory? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get order => $_getI64(1);
  @$pb.TagNumber(2)
  set order($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasOrder() => $_has(1);
  @$pb.TagNumber(2)
  void clearOrder() => clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get id => $_getI64(2);
  @$pb.TagNumber(3)
  set id($fixnum.Int64 v) {
    $_setInt64(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasId() => $_has(2);
  @$pb.TagNumber(3)
  void clearId() => clearField(3);

  @$pb.TagNumber(100)
  $fixnum.Int64 get flags => $_getI64(3);
  @$pb.TagNumber(100)
  set flags($fixnum.Int64 v) {
    $_setInt64(3, v);
  }

  @$pb.TagNumber(100)
  $core.bool hasFlags() => $_has(3);
  @$pb.TagNumber(100)
  void clearFlags() => clearField(100);
}

/// BackupChapter.kt
class BackupChapter extends $pb.GeneratedMessage {
  factory BackupChapter({
    $core.String? url,
    $core.String? name,
    $core.String? scanlator,
    $core.bool? read,
    $core.bool? bookmark,
    $fixnum.Int64? lastPageRead,
    $fixnum.Int64? dateFetch,
    $fixnum.Int64? dateUpload,
    $core.double? chapterNumber,
    $fixnum.Int64? sourceOrder,
    $core.List<$core.int>? memo,
    $core.String? volume,
    $core.String? number,
    $core.Iterable<$core.String>? scanlators,
    $core.String? language,
    $core.int? contentAccess,
    $core.String? note,
    $fixnum.Int64? unlockAt,
    $core.String? thumbnailUrl,
    $core.double? thumbnailAspectRatio,
    $fixnum.Int64? views,
    $fixnum.Int64? likes,
    $core.bool? hasMusic,
  }) {
    final $result = create();
    if (url != null) {
      $result.url = url;
    }
    if (name != null) {
      $result.name = name;
    }
    if (scanlator != null) {
      $result.scanlator = scanlator;
    }
    if (read != null) {
      $result.read = read;
    }
    if (bookmark != null) {
      $result.bookmark = bookmark;
    }
    if (lastPageRead != null) {
      $result.lastPageRead = lastPageRead;
    }
    if (dateFetch != null) {
      $result.dateFetch = dateFetch;
    }
    if (dateUpload != null) {
      $result.dateUpload = dateUpload;
    }
    if (chapterNumber != null) {
      $result.chapterNumber = chapterNumber;
    }
    if (sourceOrder != null) {
      $result.sourceOrder = sourceOrder;
    }
    if (memo != null) {
      $result.memo = memo;
    }
    if (volume != null) {
      $result.volume = volume;
    }
    if (number != null) {
      $result.number = number;
    }
    if (scanlators != null) {
      $result.scanlators.addAll(scanlators);
    }
    if (language != null) {
      $result.language = language;
    }
    if (contentAccess != null) {
      $result.contentAccess = contentAccess;
    }
    if (note != null) {
      $result.note = note;
    }
    if (unlockAt != null) {
      $result.unlockAt = unlockAt;
    }
    if (thumbnailUrl != null) {
      $result.thumbnailUrl = thumbnailUrl;
    }
    if (thumbnailAspectRatio != null) {
      $result.thumbnailAspectRatio = thumbnailAspectRatio;
    }
    if (views != null) {
      $result.views = views;
    }
    if (likes != null) {
      $result.likes = likes;
    }
    if (hasMusic != null) {
      $result.hasMusic = hasMusic;
    }
    return $result;
  }
  BackupChapter._() : super();
  factory BackupChapter.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupChapter.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupChapter', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'url')
        ..aQS(2, _omitFieldNames ? '' : 'name')
        ..aOS(3, _omitFieldNames ? '' : 'scanlator')
        ..aOB(4, _omitFieldNames ? '' : 'read')
        ..aOB(5, _omitFieldNames ? '' : 'bookmark')
        ..aInt64(6, _omitFieldNames ? '' : 'lastPageRead', protoName: 'lastPageRead')
        ..aInt64(7, _omitFieldNames ? '' : 'dateFetch', protoName: 'dateFetch')
        ..aInt64(8, _omitFieldNames ? '' : 'dateUpload', protoName: 'dateUpload')
        ..a<$core.double>(9, _omitFieldNames ? '' : 'chapterNumber', $pb.PbFieldType.OF, protoName: 'chapterNumber')
        ..aInt64(10, _omitFieldNames ? '' : 'sourceOrder', protoName: 'sourceOrder')
        ..a<$core.List<$core.int>>(13, _omitFieldNames ? '' : 'memo', $pb.PbFieldType.OY)
        ..aOS(14, _omitFieldNames ? '' : 'volume')
        ..aOS(15, _omitFieldNames ? '' : 'number')
        ..pPS(16, _omitFieldNames ? '' : 'scanlators')
        ..aOS(17, _omitFieldNames ? '' : 'language')
        ..a<$core.int>(18, _omitFieldNames ? '' : 'contentAccess', $pb.PbFieldType.O3, protoName: 'contentAccess')
        ..aOS(19, _omitFieldNames ? '' : 'note')
        ..aInt64(20, _omitFieldNames ? '' : 'unlockAt', protoName: 'unlockAt')
        ..aOS(21, _omitFieldNames ? '' : 'thumbnailUrl', protoName: 'thumbnailUrl')
        ..a<$core.double>(22, _omitFieldNames ? '' : 'thumbnailAspectRatio', $pb.PbFieldType.OD,
            protoName: 'thumbnailAspectRatio')
        ..aInt64(23, _omitFieldNames ? '' : 'views')
        ..aInt64(24, _omitFieldNames ? '' : 'likes')
        ..aOB(25, _omitFieldNames ? '' : 'hasMusic', protoName: 'hasMusic');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupChapter clone() => BackupChapter()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupChapter copyWith(void Function(BackupChapter) updates) =>
      super.copyWith((message) => updates(message as BackupChapter)) as BackupChapter;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupChapter create() => BackupChapter._();
  BackupChapter createEmptyInstance() => create();
  static $pb.PbList<BackupChapter> createRepeated() => $pb.PbList<BackupChapter>();
  @$core.pragma('dart2js:noInline')
  static BackupChapter getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupChapter>(create);
  static BackupChapter? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get scanlator => $_getSZ(2);
  @$pb.TagNumber(3)
  set scanlator($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasScanlator() => $_has(2);
  @$pb.TagNumber(3)
  void clearScanlator() => clearField(3);

  @$pb.TagNumber(4)
  $core.bool get read => $_getBF(3);
  @$pb.TagNumber(4)
  set read($core.bool v) {
    $_setBool(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasRead() => $_has(3);
  @$pb.TagNumber(4)
  void clearRead() => clearField(4);

  @$pb.TagNumber(5)
  $core.bool get bookmark => $_getBF(4);
  @$pb.TagNumber(5)
  set bookmark($core.bool v) {
    $_setBool(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasBookmark() => $_has(4);
  @$pb.TagNumber(5)
  void clearBookmark() => clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get lastPageRead => $_getI64(5);
  @$pb.TagNumber(6)
  set lastPageRead($fixnum.Int64 v) {
    $_setInt64(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasLastPageRead() => $_has(5);
  @$pb.TagNumber(6)
  void clearLastPageRead() => clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get dateFetch => $_getI64(6);
  @$pb.TagNumber(7)
  set dateFetch($fixnum.Int64 v) {
    $_setInt64(6, v);
  }

  @$pb.TagNumber(7)
  $core.bool hasDateFetch() => $_has(6);
  @$pb.TagNumber(7)
  void clearDateFetch() => clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get dateUpload => $_getI64(7);
  @$pb.TagNumber(8)
  set dateUpload($fixnum.Int64 v) {
    $_setInt64(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasDateUpload() => $_has(7);
  @$pb.TagNumber(8)
  void clearDateUpload() => clearField(8);

  @$pb.TagNumber(9)
  $core.double get chapterNumber => $_getN(8);
  @$pb.TagNumber(9)
  set chapterNumber($core.double v) {
    $_setFloat(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasChapterNumber() => $_has(8);
  @$pb.TagNumber(9)
  void clearChapterNumber() => clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get sourceOrder => $_getI64(9);
  @$pb.TagNumber(10)
  set sourceOrder($fixnum.Int64 v) {
    $_setInt64(9, v);
  }

  @$pb.TagNumber(10)
  $core.bool hasSourceOrder() => $_has(9);
  @$pb.TagNumber(10)
  void clearSourceOrder() => clearField(10);

  @$pb.TagNumber(13)
  $core.List<$core.int> get memo => $_getN(10);
  @$pb.TagNumber(13)
  set memo($core.List<$core.int> v) {
    $_setBytes(10, v);
  }

  @$pb.TagNumber(13)
  $core.bool hasMemo() => $_has(10);
  @$pb.TagNumber(13)
  void clearMemo() => clearField(13);

  @$pb.TagNumber(14)
  $core.String get volume => $_getSZ(11);
  @$pb.TagNumber(14)
  set volume($core.String v) {
    $_setString(11, v);
  }

  @$pb.TagNumber(14)
  $core.bool hasVolume() => $_has(11);
  @$pb.TagNumber(14)
  void clearVolume() => clearField(14);

  @$pb.TagNumber(15)
  $core.String get number => $_getSZ(12);
  @$pb.TagNumber(15)
  set number($core.String v) {
    $_setString(12, v);
  }

  @$pb.TagNumber(15)
  $core.bool hasNumber() => $_has(12);
  @$pb.TagNumber(15)
  void clearNumber() => clearField(15);

  @$pb.TagNumber(16)
  $core.List<$core.String> get scanlators => $_getList(13);

  @$pb.TagNumber(17)
  $core.String get language => $_getSZ(14);
  @$pb.TagNumber(17)
  set language($core.String v) {
    $_setString(14, v);
  }

  @$pb.TagNumber(17)
  $core.bool hasLanguage() => $_has(14);
  @$pb.TagNumber(17)
  void clearLanguage() => clearField(17);

  @$pb.TagNumber(18)
  $core.int get contentAccess => $_getIZ(15);
  @$pb.TagNumber(18)
  set contentAccess($core.int v) {
    $_setSignedInt32(15, v);
  }

  @$pb.TagNumber(18)
  $core.bool hasContentAccess() => $_has(15);
  @$pb.TagNumber(18)
  void clearContentAccess() => clearField(18);

  @$pb.TagNumber(19)
  $core.String get note => $_getSZ(16);
  @$pb.TagNumber(19)
  set note($core.String v) {
    $_setString(16, v);
  }

  @$pb.TagNumber(19)
  $core.bool hasNote() => $_has(16);
  @$pb.TagNumber(19)
  void clearNote() => clearField(19);

  @$pb.TagNumber(20)
  $fixnum.Int64 get unlockAt => $_getI64(17);
  @$pb.TagNumber(20)
  set unlockAt($fixnum.Int64 v) {
    $_setInt64(17, v);
  }

  @$pb.TagNumber(20)
  $core.bool hasUnlockAt() => $_has(17);
  @$pb.TagNumber(20)
  void clearUnlockAt() => clearField(20);

  @$pb.TagNumber(21)
  $core.String get thumbnailUrl => $_getSZ(18);
  @$pb.TagNumber(21)
  set thumbnailUrl($core.String v) {
    $_setString(18, v);
  }

  @$pb.TagNumber(21)
  $core.bool hasThumbnailUrl() => $_has(18);
  @$pb.TagNumber(21)
  void clearThumbnailUrl() => clearField(21);

  @$pb.TagNumber(22)
  $core.double get thumbnailAspectRatio => $_getN(19);
  @$pb.TagNumber(22)
  set thumbnailAspectRatio($core.double v) {
    $_setDouble(19, v);
  }

  @$pb.TagNumber(22)
  $core.bool hasThumbnailAspectRatio() => $_has(19);
  @$pb.TagNumber(22)
  void clearThumbnailAspectRatio() => clearField(22);

  @$pb.TagNumber(23)
  $fixnum.Int64 get views => $_getI64(20);
  @$pb.TagNumber(23)
  set views($fixnum.Int64 v) {
    $_setInt64(20, v);
  }

  @$pb.TagNumber(23)
  $core.bool hasViews() => $_has(20);
  @$pb.TagNumber(23)
  void clearViews() => clearField(23);

  @$pb.TagNumber(24)
  $fixnum.Int64 get likes => $_getI64(21);
  @$pb.TagNumber(24)
  set likes($fixnum.Int64 v) {
    $_setInt64(21, v);
  }

  @$pb.TagNumber(24)
  $core.bool hasLikes() => $_has(21);
  @$pb.TagNumber(24)
  void clearLikes() => clearField(24);

  @$pb.TagNumber(25)
  $core.bool get hasMusic => $_getBF(22);
  @$pb.TagNumber(25)
  set hasMusic($core.bool v) {
    $_setBool(22, v);
  }

  @$pb.TagNumber(25)
  $core.bool hasHasMusic() => $_has(22);
  @$pb.TagNumber(25)
  void clearHasMusic() => clearField(25);
}

/// BackupExtensionStore.kt
class BackupExtensionStore extends $pb.GeneratedMessage {
  factory BackupExtensionStore({
    $core.String? indexUrl,
    $core.String? name,
    $core.String? badgeLabel,
    $core.String? contactWebsite,
    $core.String? signingKey,
    $core.String? contactDiscord,
    $core.bool? isLegacy,
    $core.String? extensionListUrl,
    $core.String? iconUrl,
  }) {
    final $result = create();
    if (indexUrl != null) {
      $result.indexUrl = indexUrl;
    }
    if (name != null) {
      $result.name = name;
    }
    if (badgeLabel != null) {
      $result.badgeLabel = badgeLabel;
    }
    if (contactWebsite != null) {
      $result.contactWebsite = contactWebsite;
    }
    if (signingKey != null) {
      $result.signingKey = signingKey;
    }
    if (contactDiscord != null) {
      $result.contactDiscord = contactDiscord;
    }
    if (isLegacy != null) {
      $result.isLegacy = isLegacy;
    }
    if (extensionListUrl != null) {
      $result.extensionListUrl = extensionListUrl;
    }
    if (iconUrl != null) {
      $result.iconUrl = iconUrl;
    }
    return $result;
  }
  BackupExtensionStore._() : super();
  factory BackupExtensionStore.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupExtensionStore.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupExtensionStore', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'indexUrl', protoName: 'indexUrl')
        ..aQS(2, _omitFieldNames ? '' : 'name')
        ..aOS(3, _omitFieldNames ? '' : 'badgeLabel', protoName: 'badgeLabel')
        ..aQS(4, _omitFieldNames ? '' : 'contactWebsite', protoName: 'contactWebsite')
        ..aQS(5, _omitFieldNames ? '' : 'signingKey', protoName: 'signingKey')
        ..aOS(6, _omitFieldNames ? '' : 'contactDiscord', protoName: 'contactDiscord')
        ..aOB(7, _omitFieldNames ? '' : 'isLegacy', protoName: 'isLegacy')
        ..aOS(8, _omitFieldNames ? '' : 'extensionListUrl', protoName: 'extensionListUrl')
        ..aOS(9, _omitFieldNames ? '' : 'iconUrl', protoName: 'iconUrl');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupExtensionStore clone() => BackupExtensionStore()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupExtensionStore copyWith(void Function(BackupExtensionStore) updates) =>
      super.copyWith((message) => updates(message as BackupExtensionStore)) as BackupExtensionStore;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupExtensionStore create() => BackupExtensionStore._();
  BackupExtensionStore createEmptyInstance() => create();
  static $pb.PbList<BackupExtensionStore> createRepeated() => $pb.PbList<BackupExtensionStore>();
  @$core.pragma('dart2js:noInline')
  static BackupExtensionStore getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupExtensionStore>(create);
  static BackupExtensionStore? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get indexUrl => $_getSZ(0);
  @$pb.TagNumber(1)
  set indexUrl($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasIndexUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearIndexUrl() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get badgeLabel => $_getSZ(2);
  @$pb.TagNumber(3)
  set badgeLabel($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasBadgeLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearBadgeLabel() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get contactWebsite => $_getSZ(3);
  @$pb.TagNumber(4)
  set contactWebsite($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasContactWebsite() => $_has(3);
  @$pb.TagNumber(4)
  void clearContactWebsite() => clearField(4);

  @$pb.TagNumber(5)
  $core.String get signingKey => $_getSZ(4);
  @$pb.TagNumber(5)
  set signingKey($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasSigningKey() => $_has(4);
  @$pb.TagNumber(5)
  void clearSigningKey() => clearField(5);

  @$pb.TagNumber(6)
  $core.String get contactDiscord => $_getSZ(5);
  @$pb.TagNumber(6)
  set contactDiscord($core.String v) {
    $_setString(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasContactDiscord() => $_has(5);
  @$pb.TagNumber(6)
  void clearContactDiscord() => clearField(6);

  @$pb.TagNumber(7)
  $core.bool get isLegacy => $_getBF(6);
  @$pb.TagNumber(7)
  set isLegacy($core.bool v) {
    $_setBool(6, v);
  }

  @$pb.TagNumber(7)
  $core.bool hasIsLegacy() => $_has(6);
  @$pb.TagNumber(7)
  void clearIsLegacy() => clearField(7);

  @$pb.TagNumber(8)
  $core.String get extensionListUrl => $_getSZ(7);
  @$pb.TagNumber(8)
  set extensionListUrl($core.String v) {
    $_setString(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasExtensionListUrl() => $_has(7);
  @$pb.TagNumber(8)
  void clearExtensionListUrl() => clearField(8);

  @$pb.TagNumber(9)
  $core.String get iconUrl => $_getSZ(8);
  @$pb.TagNumber(9)
  set iconUrl($core.String v) {
    $_setString(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasIconUrl() => $_has(8);
  @$pb.TagNumber(9)
  void clearIconUrl() => clearField(9);
}

/// BackupExternalLink.kt
class BackupExternalLink extends $pb.GeneratedMessage {
  factory BackupExternalLink({
    $core.String? label,
    $core.String? url,
    $core.String? language,
  }) {
    final $result = create();
    if (label != null) {
      $result.label = label;
    }
    if (url != null) {
      $result.url = url;
    }
    if (language != null) {
      $result.language = language;
    }
    return $result;
  }
  BackupExternalLink._() : super();
  factory BackupExternalLink.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupExternalLink.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupExternalLink', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'label')
        ..aQS(2, _omitFieldNames ? '' : 'url')
        ..aOS(3, _omitFieldNames ? '' : 'language');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupExternalLink clone() => BackupExternalLink()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupExternalLink copyWith(void Function(BackupExternalLink) updates) =>
      super.copyWith((message) => updates(message as BackupExternalLink)) as BackupExternalLink;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupExternalLink create() => BackupExternalLink._();
  BackupExternalLink createEmptyInstance() => create();
  static $pb.PbList<BackupExternalLink> createRepeated() => $pb.PbList<BackupExternalLink>();
  @$core.pragma('dart2js:noInline')
  static BackupExternalLink getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupExternalLink>(create);
  static BackupExternalLink? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get label => $_getSZ(0);
  @$pb.TagNumber(1)
  set label($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasLabel() => $_has(0);
  @$pb.TagNumber(1)
  void clearLabel() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get language => $_getSZ(2);
  @$pb.TagNumber(3)
  set language($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasLanguage() => $_has(2);
  @$pb.TagNumber(3)
  void clearLanguage() => clearField(3);
}

/// BackupExtraInfo.kt
class BackupExtraInfo extends $pb.GeneratedMessage {
  factory BackupExtraInfo({
    $core.String? label,
    $core.String? value,
  }) {
    final $result = create();
    if (label != null) {
      $result.label = label;
    }
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  BackupExtraInfo._() : super();
  factory BackupExtraInfo.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupExtraInfo.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupExtraInfo', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'label')
        ..aQS(2, _omitFieldNames ? '' : 'value');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupExtraInfo clone() => BackupExtraInfo()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupExtraInfo copyWith(void Function(BackupExtraInfo) updates) =>
      super.copyWith((message) => updates(message as BackupExtraInfo)) as BackupExtraInfo;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupExtraInfo create() => BackupExtraInfo._();
  BackupExtraInfo createEmptyInstance() => create();
  static $pb.PbList<BackupExtraInfo> createRepeated() => $pb.PbList<BackupExtraInfo>();
  @$core.pragma('dart2js:noInline')
  static BackupExtraInfo getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupExtraInfo>(create);
  static BackupExtraInfo? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get label => $_getSZ(0);
  @$pb.TagNumber(1)
  set label($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasLabel() => $_has(0);
  @$pb.TagNumber(1)
  void clearLabel() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get value => $_getSZ(1);
  @$pb.TagNumber(2)
  set value($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => clearField(2);
}

/// BackupHistory.kt
class BackupHistory extends $pb.GeneratedMessage {
  factory BackupHistory({
    $core.String? url,
    $fixnum.Int64? lastRead,
    $fixnum.Int64? readDuration,
  }) {
    final $result = create();
    if (url != null) {
      $result.url = url;
    }
    if (lastRead != null) {
      $result.lastRead = lastRead;
    }
    if (readDuration != null) {
      $result.readDuration = readDuration;
    }
    return $result;
  }
  BackupHistory._() : super();
  factory BackupHistory.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupHistory.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupHistory', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'url')
        ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'lastRead', $pb.PbFieldType.Q6,
            protoName: 'lastRead', defaultOrMaker: $fixnum.Int64.ZERO)
        ..aInt64(3, _omitFieldNames ? '' : 'readDuration', protoName: 'readDuration');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupHistory clone() => BackupHistory()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupHistory copyWith(void Function(BackupHistory) updates) =>
      super.copyWith((message) => updates(message as BackupHistory)) as BackupHistory;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupHistory create() => BackupHistory._();
  BackupHistory createEmptyInstance() => create();
  static $pb.PbList<BackupHistory> createRepeated() => $pb.PbList<BackupHistory>();
  @$core.pragma('dart2js:noInline')
  static BackupHistory getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupHistory>(create);
  static BackupHistory? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get lastRead => $_getI64(1);
  @$pb.TagNumber(2)
  set lastRead($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasLastRead() => $_has(1);
  @$pb.TagNumber(2)
  void clearLastRead() => clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get readDuration => $_getI64(2);
  @$pb.TagNumber(3)
  set readDuration($fixnum.Int64 v) {
    $_setInt64(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasReadDuration() => $_has(2);
  @$pb.TagNumber(3)
  void clearReadDuration() => clearField(3);
}

/// BackupManga.kt
class BackupManga extends $pb.GeneratedMessage {
  factory BackupManga({
    $fixnum.Int64? source,
    $core.String? url,
    $core.String? title,
    $core.String? artist,
    $core.String? author,
    $core.String? description,
    $core.Iterable<$core.String>? genre,
    $core.int? status,
    $core.String? thumbnailUrl,
    $fixnum.Int64? dateAdded,
    $core.int? viewer,
    $core.Iterable<BackupChapter>? chapters,
    $core.Iterable<$fixnum.Int64>? categories,
    $core.Iterable<BackupTracking>? tracking,
    $core.bool? favorite,
    $core.int? chapterFlags,
    $core.int? viewerFlags,
    $core.Iterable<BackupHistory>? history,
    UpdateStrategy? updateStrategy,
    $fixnum.Int64? favoriteModifiedAt,
    $core.Iterable<$core.String>? excludedScanlators,
    $core.String? notes,
    $core.bool? initialized,
    $core.List<$core.int>? memo,
    $fixnum.Int64? nextUpdate,
    $core.Iterable<$core.String>? altTitles,
    $core.String? banner,
    $core.String? language,
    $core.int? contentRating,
    $core.int? score,
    $core.int? readingMode,
    $core.int? votes,
    $core.String? originalLanguage,
    $core.Iterable<BackupExternalLink>? externalLinks,
    $core.Map<$core.String, $core.String>? trackers,
    $fixnum.Int64? views,
    $fixnum.Int64? likes,
    $fixnum.Int64? followers,
    $core.Iterable<BackupExtraInfo>? extraInfo,
  }) {
    final $result = create();
    if (source != null) {
      $result.source = source;
    }
    if (url != null) {
      $result.url = url;
    }
    if (title != null) {
      $result.title = title;
    }
    if (artist != null) {
      $result.artist = artist;
    }
    if (author != null) {
      $result.author = author;
    }
    if (description != null) {
      $result.description = description;
    }
    if (genre != null) {
      $result.genre.addAll(genre);
    }
    if (status != null) {
      $result.status = status;
    }
    if (thumbnailUrl != null) {
      $result.thumbnailUrl = thumbnailUrl;
    }
    if (dateAdded != null) {
      $result.dateAdded = dateAdded;
    }
    if (viewer != null) {
      $result.viewer = viewer;
    }
    if (chapters != null) {
      $result.chapters.addAll(chapters);
    }
    if (categories != null) {
      $result.categories.addAll(categories);
    }
    if (tracking != null) {
      $result.tracking.addAll(tracking);
    }
    if (favorite != null) {
      $result.favorite = favorite;
    }
    if (chapterFlags != null) {
      $result.chapterFlags = chapterFlags;
    }
    if (viewerFlags != null) {
      $result.viewerFlags = viewerFlags;
    }
    if (history != null) {
      $result.history.addAll(history);
    }
    if (updateStrategy != null) {
      $result.updateStrategy = updateStrategy;
    }
    if (favoriteModifiedAt != null) {
      $result.favoriteModifiedAt = favoriteModifiedAt;
    }
    if (excludedScanlators != null) {
      $result.excludedScanlators.addAll(excludedScanlators);
    }
    if (notes != null) {
      $result.notes = notes;
    }
    if (initialized != null) {
      $result.initialized = initialized;
    }
    if (memo != null) {
      $result.memo = memo;
    }
    if (nextUpdate != null) {
      $result.nextUpdate = nextUpdate;
    }
    if (altTitles != null) {
      $result.altTitles.addAll(altTitles);
    }
    if (banner != null) {
      $result.banner = banner;
    }
    if (language != null) {
      $result.language = language;
    }
    if (contentRating != null) {
      $result.contentRating = contentRating;
    }
    if (score != null) {
      $result.score = score;
    }
    if (readingMode != null) {
      $result.readingMode = readingMode;
    }
    if (votes != null) {
      $result.votes = votes;
    }
    if (originalLanguage != null) {
      $result.originalLanguage = originalLanguage;
    }
    if (externalLinks != null) {
      $result.externalLinks.addAll(externalLinks);
    }
    if (trackers != null) {
      $result.trackers.addAll(trackers);
    }
    if (views != null) {
      $result.views = views;
    }
    if (likes != null) {
      $result.likes = likes;
    }
    if (followers != null) {
      $result.followers = followers;
    }
    if (extraInfo != null) {
      $result.extraInfo.addAll(extraInfo);
    }
    return $result;
  }
  BackupManga._() : super();
  factory BackupManga.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupManga.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupManga', createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6, defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'url')
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aOS(4, _omitFieldNames ? '' : 'artist')
    ..aOS(5, _omitFieldNames ? '' : 'author')
    ..aOS(6, _omitFieldNames ? '' : 'description')
    ..pPS(7, _omitFieldNames ? '' : 'genre')
    ..a<$core.int>(8, _omitFieldNames ? '' : 'status', $pb.PbFieldType.O3)
    ..aOS(9, _omitFieldNames ? '' : 'thumbnailUrl', protoName: 'thumbnailUrl')
    ..aInt64(13, _omitFieldNames ? '' : 'dateAdded', protoName: 'dateAdded')
    ..a<$core.int>(14, _omitFieldNames ? '' : 'viewer', $pb.PbFieldType.O3)
    ..pc<BackupChapter>(16, _omitFieldNames ? '' : 'chapters', $pb.PbFieldType.PM, subBuilder: BackupChapter.create)
    ..p<$fixnum.Int64>(17, _omitFieldNames ? '' : 'categories', $pb.PbFieldType.P6)
    ..pc<BackupTracking>(18, _omitFieldNames ? '' : 'tracking', $pb.PbFieldType.PM, subBuilder: BackupTracking.create)
    ..aOB(100, _omitFieldNames ? '' : 'favorite')
    ..a<$core.int>(101, _omitFieldNames ? '' : 'chapterFlags', $pb.PbFieldType.O3, protoName: 'chapterFlags')
    ..a<$core.int>(103, _omitFieldNames ? '' : 'viewerFlags', $pb.PbFieldType.O3)
    ..pc<BackupHistory>(104, _omitFieldNames ? '' : 'history', $pb.PbFieldType.PM, subBuilder: BackupHistory.create)
    ..e<UpdateStrategy>(105, _omitFieldNames ? '' : 'updateStrategy', $pb.PbFieldType.OE,
        protoName: 'updateStrategy',
        defaultOrMaker: UpdateStrategy.ALWAYS_UPDATE,
        valueOf: UpdateStrategy.valueOf,
        enumValues: UpdateStrategy.values)
    ..aInt64(107, _omitFieldNames ? '' : 'favoriteModifiedAt', protoName: 'favoriteModifiedAt')
    ..pPS(108, _omitFieldNames ? '' : 'excludedScanlators', protoName: 'excludedScanlators')
    ..aOS(110, _omitFieldNames ? '' : 'notes')
    ..aOB(111, _omitFieldNames ? '' : 'initialized')
    ..a<$core.List<$core.int>>(112, _omitFieldNames ? '' : 'memo', $pb.PbFieldType.OY)
    ..aInt64(113, _omitFieldNames ? '' : 'nextUpdate', protoName: 'nextUpdate')
    ..pPS(114, _omitFieldNames ? '' : 'altTitles', protoName: 'altTitles')
    ..aOS(115, _omitFieldNames ? '' : 'banner')
    ..aOS(116, _omitFieldNames ? '' : 'language')
    ..a<$core.int>(117, _omitFieldNames ? '' : 'contentRating', $pb.PbFieldType.O3, protoName: 'contentRating')
    ..a<$core.int>(118, _omitFieldNames ? '' : 'score', $pb.PbFieldType.O3)
    ..a<$core.int>(119, _omitFieldNames ? '' : 'readingMode', $pb.PbFieldType.O3, protoName: 'readingMode')
    ..a<$core.int>(120, _omitFieldNames ? '' : 'votes', $pb.PbFieldType.O3)
    ..aOS(121, _omitFieldNames ? '' : 'originalLanguage', protoName: 'originalLanguage')
    ..pc<BackupExternalLink>(122, _omitFieldNames ? '' : 'externalLinks', $pb.PbFieldType.PM,
        protoName: 'externalLinks', subBuilder: BackupExternalLink.create)
    ..m<$core.String, $core.String>(123, _omitFieldNames ? '' : 'trackers',
        entryClassName: 'BackupManga.TrackersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS)
    ..aInt64(124, _omitFieldNames ? '' : 'views')
    ..aInt64(125, _omitFieldNames ? '' : 'likes')
    ..aInt64(126, _omitFieldNames ? '' : 'followers')
    ..pc<BackupExtraInfo>(127, _omitFieldNames ? '' : 'extraInfo', $pb.PbFieldType.PM,
        protoName: 'extraInfo', subBuilder: BackupExtraInfo.create);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupManga clone() => BackupManga()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupManga copyWith(void Function(BackupManga) updates) =>
      super.copyWith((message) => updates(message as BackupManga)) as BackupManga;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupManga create() => BackupManga._();
  BackupManga createEmptyInstance() => create();
  static $pb.PbList<BackupManga> createRepeated() => $pb.PbList<BackupManga>();
  @$core.pragma('dart2js:noInline')
  static BackupManga getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupManga>(create);
  static BackupManga? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get source => $_getI64(0);
  @$pb.TagNumber(1)
  set source($fixnum.Int64 v) {
    $_setInt64(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get artist => $_getSZ(3);
  @$pb.TagNumber(4)
  set artist($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasArtist() => $_has(3);
  @$pb.TagNumber(4)
  void clearArtist() => clearField(4);

  @$pb.TagNumber(5)
  $core.String get author => $_getSZ(4);
  @$pb.TagNumber(5)
  set author($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasAuthor() => $_has(4);
  @$pb.TagNumber(5)
  void clearAuthor() => clearField(5);

  @$pb.TagNumber(6)
  $core.String get description => $_getSZ(5);
  @$pb.TagNumber(6)
  set description($core.String v) {
    $_setString(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasDescription() => $_has(5);
  @$pb.TagNumber(6)
  void clearDescription() => clearField(6);

  @$pb.TagNumber(7)
  $core.List<$core.String> get genre => $_getList(6);

  @$pb.TagNumber(8)
  $core.int get status => $_getIZ(7);
  @$pb.TagNumber(8)
  set status($core.int v) {
    $_setSignedInt32(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasStatus() => $_has(7);
  @$pb.TagNumber(8)
  void clearStatus() => clearField(8);

  @$pb.TagNumber(9)
  $core.String get thumbnailUrl => $_getSZ(8);
  @$pb.TagNumber(9)
  set thumbnailUrl($core.String v) {
    $_setString(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasThumbnailUrl() => $_has(8);
  @$pb.TagNumber(9)
  void clearThumbnailUrl() => clearField(9);

  @$pb.TagNumber(13)
  $fixnum.Int64 get dateAdded => $_getI64(9);
  @$pb.TagNumber(13)
  set dateAdded($fixnum.Int64 v) {
    $_setInt64(9, v);
  }

  @$pb.TagNumber(13)
  $core.bool hasDateAdded() => $_has(9);
  @$pb.TagNumber(13)
  void clearDateAdded() => clearField(13);

  @$pb.TagNumber(14)
  $core.int get viewer => $_getIZ(10);
  @$pb.TagNumber(14)
  set viewer($core.int v) {
    $_setSignedInt32(10, v);
  }

  @$pb.TagNumber(14)
  $core.bool hasViewer() => $_has(10);
  @$pb.TagNumber(14)
  void clearViewer() => clearField(14);

  @$pb.TagNumber(16)
  $core.List<BackupChapter> get chapters => $_getList(11);

  @$pb.TagNumber(17)
  $core.List<$fixnum.Int64> get categories => $_getList(12);

  @$pb.TagNumber(18)
  $core.List<BackupTracking> get tracking => $_getList(13);

  @$pb.TagNumber(100)
  $core.bool get favorite => $_getBF(14);
  @$pb.TagNumber(100)
  set favorite($core.bool v) {
    $_setBool(14, v);
  }

  @$pb.TagNumber(100)
  $core.bool hasFavorite() => $_has(14);
  @$pb.TagNumber(100)
  void clearFavorite() => clearField(100);

  @$pb.TagNumber(101)
  $core.int get chapterFlags => $_getIZ(15);
  @$pb.TagNumber(101)
  set chapterFlags($core.int v) {
    $_setSignedInt32(15, v);
  }

  @$pb.TagNumber(101)
  $core.bool hasChapterFlags() => $_has(15);
  @$pb.TagNumber(101)
  void clearChapterFlags() => clearField(101);

  @$pb.TagNumber(103)
  $core.int get viewerFlags => $_getIZ(16);
  @$pb.TagNumber(103)
  set viewerFlags($core.int v) {
    $_setSignedInt32(16, v);
  }

  @$pb.TagNumber(103)
  $core.bool hasViewerFlags() => $_has(16);
  @$pb.TagNumber(103)
  void clearViewerFlags() => clearField(103);

  @$pb.TagNumber(104)
  $core.List<BackupHistory> get history => $_getList(17);

  @$pb.TagNumber(105)
  UpdateStrategy get updateStrategy => $_getN(18);
  @$pb.TagNumber(105)
  set updateStrategy(UpdateStrategy v) {
    setField(105, v);
  }

  @$pb.TagNumber(105)
  $core.bool hasUpdateStrategy() => $_has(18);
  @$pb.TagNumber(105)
  void clearUpdateStrategy() => clearField(105);

  @$pb.TagNumber(107)
  $fixnum.Int64 get favoriteModifiedAt => $_getI64(19);
  @$pb.TagNumber(107)
  set favoriteModifiedAt($fixnum.Int64 v) {
    $_setInt64(19, v);
  }

  @$pb.TagNumber(107)
  $core.bool hasFavoriteModifiedAt() => $_has(19);
  @$pb.TagNumber(107)
  void clearFavoriteModifiedAt() => clearField(107);

  @$pb.TagNumber(108)
  $core.List<$core.String> get excludedScanlators => $_getList(20);

  @$pb.TagNumber(110)
  $core.String get notes => $_getSZ(21);
  @$pb.TagNumber(110)
  set notes($core.String v) {
    $_setString(21, v);
  }

  @$pb.TagNumber(110)
  $core.bool hasNotes() => $_has(21);
  @$pb.TagNumber(110)
  void clearNotes() => clearField(110);

  @$pb.TagNumber(111)
  $core.bool get initialized => $_getBF(22);
  @$pb.TagNumber(111)
  set initialized($core.bool v) {
    $_setBool(22, v);
  }

  @$pb.TagNumber(111)
  $core.bool hasInitialized() => $_has(22);
  @$pb.TagNumber(111)
  void clearInitialized() => clearField(111);

  @$pb.TagNumber(112)
  $core.List<$core.int> get memo => $_getN(23);
  @$pb.TagNumber(112)
  set memo($core.List<$core.int> v) {
    $_setBytes(23, v);
  }

  @$pb.TagNumber(112)
  $core.bool hasMemo() => $_has(23);
  @$pb.TagNumber(112)
  void clearMemo() => clearField(112);

  @$pb.TagNumber(113)
  $fixnum.Int64 get nextUpdate => $_getI64(24);
  @$pb.TagNumber(113)
  set nextUpdate($fixnum.Int64 v) {
    $_setInt64(24, v);
  }

  @$pb.TagNumber(113)
  $core.bool hasNextUpdate() => $_has(24);
  @$pb.TagNumber(113)
  void clearNextUpdate() => clearField(113);

  @$pb.TagNumber(114)
  $core.List<$core.String> get altTitles => $_getList(25);

  @$pb.TagNumber(115)
  $core.String get banner => $_getSZ(26);
  @$pb.TagNumber(115)
  set banner($core.String v) {
    $_setString(26, v);
  }

  @$pb.TagNumber(115)
  $core.bool hasBanner() => $_has(26);
  @$pb.TagNumber(115)
  void clearBanner() => clearField(115);

  @$pb.TagNumber(116)
  $core.String get language => $_getSZ(27);
  @$pb.TagNumber(116)
  set language($core.String v) {
    $_setString(27, v);
  }

  @$pb.TagNumber(116)
  $core.bool hasLanguage() => $_has(27);
  @$pb.TagNumber(116)
  void clearLanguage() => clearField(116);

  @$pb.TagNumber(117)
  $core.int get contentRating => $_getIZ(28);
  @$pb.TagNumber(117)
  set contentRating($core.int v) {
    $_setSignedInt32(28, v);
  }

  @$pb.TagNumber(117)
  $core.bool hasContentRating() => $_has(28);
  @$pb.TagNumber(117)
  void clearContentRating() => clearField(117);

  @$pb.TagNumber(118)
  $core.int get score => $_getIZ(29);
  @$pb.TagNumber(118)
  set score($core.int v) {
    $_setSignedInt32(29, v);
  }

  @$pb.TagNumber(118)
  $core.bool hasScore() => $_has(29);
  @$pb.TagNumber(118)
  void clearScore() => clearField(118);

  @$pb.TagNumber(119)
  $core.int get readingMode => $_getIZ(30);
  @$pb.TagNumber(119)
  set readingMode($core.int v) {
    $_setSignedInt32(30, v);
  }

  @$pb.TagNumber(119)
  $core.bool hasReadingMode() => $_has(30);
  @$pb.TagNumber(119)
  void clearReadingMode() => clearField(119);

  @$pb.TagNumber(120)
  $core.int get votes => $_getIZ(31);
  @$pb.TagNumber(120)
  set votes($core.int v) {
    $_setSignedInt32(31, v);
  }

  @$pb.TagNumber(120)
  $core.bool hasVotes() => $_has(31);
  @$pb.TagNumber(120)
  void clearVotes() => clearField(120);

  @$pb.TagNumber(121)
  $core.String get originalLanguage => $_getSZ(32);
  @$pb.TagNumber(121)
  set originalLanguage($core.String v) {
    $_setString(32, v);
  }

  @$pb.TagNumber(121)
  $core.bool hasOriginalLanguage() => $_has(32);
  @$pb.TagNumber(121)
  void clearOriginalLanguage() => clearField(121);

  @$pb.TagNumber(122)
  $core.List<BackupExternalLink> get externalLinks => $_getList(33);

  @$pb.TagNumber(123)
  $core.Map<$core.String, $core.String> get trackers => $_getMap(34);

  @$pb.TagNumber(124)
  $fixnum.Int64 get views => $_getI64(35);
  @$pb.TagNumber(124)
  set views($fixnum.Int64 v) {
    $_setInt64(35, v);
  }

  @$pb.TagNumber(124)
  $core.bool hasViews() => $_has(35);
  @$pb.TagNumber(124)
  void clearViews() => clearField(124);

  @$pb.TagNumber(125)
  $fixnum.Int64 get likes => $_getI64(36);
  @$pb.TagNumber(125)
  set likes($fixnum.Int64 v) {
    $_setInt64(36, v);
  }

  @$pb.TagNumber(125)
  $core.bool hasLikes() => $_has(36);
  @$pb.TagNumber(125)
  void clearLikes() => clearField(125);

  @$pb.TagNumber(126)
  $fixnum.Int64 get followers => $_getI64(37);
  @$pb.TagNumber(126)
  set followers($fixnum.Int64 v) {
    $_setInt64(37, v);
  }

  @$pb.TagNumber(126)
  $core.bool hasFollowers() => $_has(37);
  @$pb.TagNumber(126)
  void clearFollowers() => clearField(126);

  @$pb.TagNumber(127)
  $core.List<BackupExtraInfo> get extraInfo => $_getList(38);
}

/// BackupPreference.kt
class BackupPreference extends $pb.GeneratedMessage {
  factory BackupPreference({
    $core.String? key,
    PreferenceValue? value,
  }) {
    final $result = create();
    if (key != null) {
      $result.key = key;
    }
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  BackupPreference._() : super();
  factory BackupPreference.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupPreference.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupPreference', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'key')
        ..aQM<PreferenceValue>(2, _omitFieldNames ? '' : 'value', subBuilder: PreferenceValue.create);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupPreference clone() => BackupPreference()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupPreference copyWith(void Function(BackupPreference) updates) =>
      super.copyWith((message) => updates(message as BackupPreference)) as BackupPreference;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupPreference create() => BackupPreference._();
  BackupPreference createEmptyInstance() => create();
  static $pb.PbList<BackupPreference> createRepeated() => $pb.PbList<BackupPreference>();
  @$core.pragma('dart2js:noInline')
  static BackupPreference getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupPreference>(create);
  static BackupPreference? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get key => $_getSZ(0);
  @$pb.TagNumber(1)
  set key($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => clearField(1);

  @$pb.TagNumber(2)
  PreferenceValue get value => $_getN(1);
  @$pb.TagNumber(2)
  set value(PreferenceValue v) {
    setField(2, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => clearField(2);
  @$pb.TagNumber(2)
  PreferenceValue ensureValue() => $_ensure(1);
}

class BackupSourcePreferences extends $pb.GeneratedMessage {
  factory BackupSourcePreferences({
    $core.String? sourceKey,
    $core.Iterable<BackupPreference>? prefs,
  }) {
    final $result = create();
    if (sourceKey != null) {
      $result.sourceKey = sourceKey;
    }
    if (prefs != null) {
      $result.prefs.addAll(prefs);
    }
    return $result;
  }
  BackupSourcePreferences._() : super();
  factory BackupSourcePreferences.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupSourcePreferences.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupSourcePreferences',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'sourceKey', protoName: 'sourceKey')
    ..pc<BackupPreference>(2, _omitFieldNames ? '' : 'prefs', $pb.PbFieldType.PM, subBuilder: BackupPreference.create);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupSourcePreferences clone() => BackupSourcePreferences()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupSourcePreferences copyWith(void Function(BackupSourcePreferences) updates) =>
      super.copyWith((message) => updates(message as BackupSourcePreferences)) as BackupSourcePreferences;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupSourcePreferences create() => BackupSourcePreferences._();
  BackupSourcePreferences createEmptyInstance() => create();
  static $pb.PbList<BackupSourcePreferences> createRepeated() => $pb.PbList<BackupSourcePreferences>();
  @$core.pragma('dart2js:noInline')
  static BackupSourcePreferences getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupSourcePreferences>(create);
  static BackupSourcePreferences? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sourceKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceKey($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSourceKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceKey() => clearField(1);

  @$pb.TagNumber(2)
  $core.List<BackupPreference> get prefs => $_getList(1);
}

class IntPreferenceValue extends $pb.GeneratedMessage {
  factory IntPreferenceValue({
    $core.int? value,
  }) {
    final $result = create();
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  IntPreferenceValue._() : super();
  factory IntPreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory IntPreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'IntPreferenceValue', createEmptyInstance: create)
        ..a<$core.int>(1, _omitFieldNames ? '' : 'value', $pb.PbFieldType.Q3);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  IntPreferenceValue clone() => IntPreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  IntPreferenceValue copyWith(void Function(IntPreferenceValue) updates) =>
      super.copyWith((message) => updates(message as IntPreferenceValue)) as IntPreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static IntPreferenceValue create() => IntPreferenceValue._();
  IntPreferenceValue createEmptyInstance() => create();
  static $pb.PbList<IntPreferenceValue> createRepeated() => $pb.PbList<IntPreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static IntPreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<IntPreferenceValue>(create);
  static IntPreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get value => $_getIZ(0);
  @$pb.TagNumber(1)
  set value($core.int v) {
    $_setSignedInt32(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasValue() => $_has(0);
  @$pb.TagNumber(1)
  void clearValue() => clearField(1);
}

class LongPreferenceValue extends $pb.GeneratedMessage {
  factory LongPreferenceValue({
    $fixnum.Int64? value,
  }) {
    final $result = create();
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  LongPreferenceValue._() : super();
  factory LongPreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory LongPreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'LongPreferenceValue', createEmptyInstance: create)
        ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'value', $pb.PbFieldType.Q6, defaultOrMaker: $fixnum.Int64.ZERO);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  LongPreferenceValue clone() => LongPreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  LongPreferenceValue copyWith(void Function(LongPreferenceValue) updates) =>
      super.copyWith((message) => updates(message as LongPreferenceValue)) as LongPreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LongPreferenceValue create() => LongPreferenceValue._();
  LongPreferenceValue createEmptyInstance() => create();
  static $pb.PbList<LongPreferenceValue> createRepeated() => $pb.PbList<LongPreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static LongPreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LongPreferenceValue>(create);
  static LongPreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get value => $_getI64(0);
  @$pb.TagNumber(1)
  set value($fixnum.Int64 v) {
    $_setInt64(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasValue() => $_has(0);
  @$pb.TagNumber(1)
  void clearValue() => clearField(1);
}

class FloatPreferenceValue extends $pb.GeneratedMessage {
  factory FloatPreferenceValue({
    $core.double? value,
  }) {
    final $result = create();
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  FloatPreferenceValue._() : super();
  factory FloatPreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory FloatPreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'FloatPreferenceValue', createEmptyInstance: create)
        ..a<$core.double>(1, _omitFieldNames ? '' : 'value', $pb.PbFieldType.QF);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  FloatPreferenceValue clone() => FloatPreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  FloatPreferenceValue copyWith(void Function(FloatPreferenceValue) updates) =>
      super.copyWith((message) => updates(message as FloatPreferenceValue)) as FloatPreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static FloatPreferenceValue create() => FloatPreferenceValue._();
  FloatPreferenceValue createEmptyInstance() => create();
  static $pb.PbList<FloatPreferenceValue> createRepeated() => $pb.PbList<FloatPreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static FloatPreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<FloatPreferenceValue>(create);
  static FloatPreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.double get value => $_getN(0);
  @$pb.TagNumber(1)
  set value($core.double v) {
    $_setFloat(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasValue() => $_has(0);
  @$pb.TagNumber(1)
  void clearValue() => clearField(1);
}

class StringPreferenceValue extends $pb.GeneratedMessage {
  factory StringPreferenceValue({
    $core.String? value,
  }) {
    final $result = create();
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  StringPreferenceValue._() : super();
  factory StringPreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory StringPreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'StringPreferenceValue', createEmptyInstance: create)
        ..aQS(1, _omitFieldNames ? '' : 'value');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  StringPreferenceValue clone() => StringPreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  StringPreferenceValue copyWith(void Function(StringPreferenceValue) updates) =>
      super.copyWith((message) => updates(message as StringPreferenceValue)) as StringPreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StringPreferenceValue create() => StringPreferenceValue._();
  StringPreferenceValue createEmptyInstance() => create();
  static $pb.PbList<StringPreferenceValue> createRepeated() => $pb.PbList<StringPreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static StringPreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StringPreferenceValue>(create);
  static StringPreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get value => $_getSZ(0);
  @$pb.TagNumber(1)
  set value($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasValue() => $_has(0);
  @$pb.TagNumber(1)
  void clearValue() => clearField(1);
}

class BooleanPreferenceValue extends $pb.GeneratedMessage {
  factory BooleanPreferenceValue({
    $core.bool? value,
  }) {
    final $result = create();
    if (value != null) {
      $result.value = value;
    }
    return $result;
  }
  BooleanPreferenceValue._() : super();
  factory BooleanPreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BooleanPreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BooleanPreferenceValue', createEmptyInstance: create)
        ..a<$core.bool>(1, _omitFieldNames ? '' : 'value', $pb.PbFieldType.QB);

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BooleanPreferenceValue clone() => BooleanPreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BooleanPreferenceValue copyWith(void Function(BooleanPreferenceValue) updates) =>
      super.copyWith((message) => updates(message as BooleanPreferenceValue)) as BooleanPreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BooleanPreferenceValue create() => BooleanPreferenceValue._();
  BooleanPreferenceValue createEmptyInstance() => create();
  static $pb.PbList<BooleanPreferenceValue> createRepeated() => $pb.PbList<BooleanPreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static BooleanPreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BooleanPreferenceValue>(create);
  static BooleanPreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get value => $_getBF(0);
  @$pb.TagNumber(1)
  set value($core.bool v) {
    $_setBool(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasValue() => $_has(0);
  @$pb.TagNumber(1)
  void clearValue() => clearField(1);
}

class StringSetPreferenceValue extends $pb.GeneratedMessage {
  factory StringSetPreferenceValue({
    $core.Iterable<$core.String>? value,
  }) {
    final $result = create();
    if (value != null) {
      $result.value.addAll(value);
    }
    return $result;
  }
  StringSetPreferenceValue._() : super();
  factory StringSetPreferenceValue.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory StringSetPreferenceValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'StringSetPreferenceValue', createEmptyInstance: create)
        ..pPS(1, _omitFieldNames ? '' : 'value')
        ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  StringSetPreferenceValue clone() => StringSetPreferenceValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  StringSetPreferenceValue copyWith(void Function(StringSetPreferenceValue) updates) =>
      super.copyWith((message) => updates(message as StringSetPreferenceValue)) as StringSetPreferenceValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StringSetPreferenceValue create() => StringSetPreferenceValue._();
  StringSetPreferenceValue createEmptyInstance() => create();
  static $pb.PbList<StringSetPreferenceValue> createRepeated() => $pb.PbList<StringSetPreferenceValue>();
  @$core.pragma('dart2js:noInline')
  static StringSetPreferenceValue getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StringSetPreferenceValue>(create);
  static StringSetPreferenceValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.String> get value => $_getList(0);
}

/// BackupSource.kt
class BackupSource extends $pb.GeneratedMessage {
  factory BackupSource({
    $core.String? name,
    $fixnum.Int64? sourceId,
    $core.String? language,
  }) {
    final $result = create();
    if (name != null) {
      $result.name = name;
    }
    if (sourceId != null) {
      $result.sourceId = sourceId;
    }
    if (language != null) {
      $result.language = language;
    }
    return $result;
  }
  BackupSource._() : super();
  factory BackupSource.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupSource.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupSource', createEmptyInstance: create)
        ..aOS(1, _omitFieldNames ? '' : 'name')
        ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'sourceId', $pb.PbFieldType.Q6,
            protoName: 'sourceId', defaultOrMaker: $fixnum.Int64.ZERO)
        ..aOS(3, _omitFieldNames ? '' : 'language');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupSource clone() => BackupSource()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupSource copyWith(void Function(BackupSource) updates) =>
      super.copyWith((message) => updates(message as BackupSource)) as BackupSource;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupSource create() => BackupSource._();
  BackupSource createEmptyInstance() => create();
  static $pb.PbList<BackupSource> createRepeated() => $pb.PbList<BackupSource>();
  @$core.pragma('dart2js:noInline')
  static BackupSource getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupSource>(create);
  static BackupSource? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get sourceId => $_getI64(1);
  @$pb.TagNumber(2)
  set sourceId($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasSourceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSourceId() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get language => $_getSZ(2);
  @$pb.TagNumber(3)
  set language($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasLanguage() => $_has(2);
  @$pb.TagNumber(3)
  void clearLanguage() => clearField(3);
}

/// BackupTracking.kt
class BackupTracking extends $pb.GeneratedMessage {
  factory BackupTracking({
    $core.int? syncId,
    $fixnum.Int64? libraryId,
    $core.int? mediaIdInt,
    $core.String? trackingUrl,
    $core.String? title,
    $core.double? lastChapterRead,
    $core.int? totalChapters,
    $core.double? score,
    $core.int? status,
    $fixnum.Int64? startedReadingDate,
    $fixnum.Int64? finishedReadingDate,
    $core.bool? private,
    $fixnum.Int64? mediaId,
  }) {
    final $result = create();
    if (syncId != null) {
      $result.syncId = syncId;
    }
    if (libraryId != null) {
      $result.libraryId = libraryId;
    }
    if (mediaIdInt != null) {
      $result.mediaIdInt = mediaIdInt;
    }
    if (trackingUrl != null) {
      $result.trackingUrl = trackingUrl;
    }
    if (title != null) {
      $result.title = title;
    }
    if (lastChapterRead != null) {
      $result.lastChapterRead = lastChapterRead;
    }
    if (totalChapters != null) {
      $result.totalChapters = totalChapters;
    }
    if (score != null) {
      $result.score = score;
    }
    if (status != null) {
      $result.status = status;
    }
    if (startedReadingDate != null) {
      $result.startedReadingDate = startedReadingDate;
    }
    if (finishedReadingDate != null) {
      $result.finishedReadingDate = finishedReadingDate;
    }
    if (private != null) {
      $result.private = private;
    }
    if (mediaId != null) {
      $result.mediaId = mediaId;
    }
    return $result;
  }
  BackupTracking._() : super();
  factory BackupTracking.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BackupTracking.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i =
      $pb.BuilderInfo(_omitMessageNames ? '' : 'BackupTracking', createEmptyInstance: create)
        ..a<$core.int>(1, _omitFieldNames ? '' : 'syncId', $pb.PbFieldType.Q3, protoName: 'syncId')
        ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'libraryId', $pb.PbFieldType.Q6,
            protoName: 'libraryId', defaultOrMaker: $fixnum.Int64.ZERO)
        ..a<$core.int>(3, _omitFieldNames ? '' : 'mediaIdInt', $pb.PbFieldType.O3, protoName: 'mediaIdInt')
        ..aOS(4, _omitFieldNames ? '' : 'trackingUrl', protoName: 'trackingUrl')
        ..aOS(5, _omitFieldNames ? '' : 'title')
        ..a<$core.double>(6, _omitFieldNames ? '' : 'lastChapterRead', $pb.PbFieldType.OF, protoName: 'lastChapterRead')
        ..a<$core.int>(7, _omitFieldNames ? '' : 'totalChapters', $pb.PbFieldType.O3, protoName: 'totalChapters')
        ..a<$core.double>(8, _omitFieldNames ? '' : 'score', $pb.PbFieldType.OF)
        ..a<$core.int>(9, _omitFieldNames ? '' : 'status', $pb.PbFieldType.O3)
        ..aInt64(10, _omitFieldNames ? '' : 'startedReadingDate', protoName: 'startedReadingDate')
        ..aInt64(11, _omitFieldNames ? '' : 'finishedReadingDate', protoName: 'finishedReadingDate')
        ..aOB(12, _omitFieldNames ? '' : 'private')
        ..aInt64(100, _omitFieldNames ? '' : 'mediaId', protoName: 'mediaId');

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BackupTracking clone() => BackupTracking()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BackupTracking copyWith(void Function(BackupTracking) updates) =>
      super.copyWith((message) => updates(message as BackupTracking)) as BackupTracking;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BackupTracking create() => BackupTracking._();
  BackupTracking createEmptyInstance() => create();
  static $pb.PbList<BackupTracking> createRepeated() => $pb.PbList<BackupTracking>();
  @$core.pragma('dart2js:noInline')
  static BackupTracking getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BackupTracking>(create);
  static BackupTracking? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get syncId => $_getIZ(0);
  @$pb.TagNumber(1)
  set syncId($core.int v) {
    $_setSignedInt32(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSyncId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSyncId() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get libraryId => $_getI64(1);
  @$pb.TagNumber(2)
  set libraryId($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasLibraryId() => $_has(1);
  @$pb.TagNumber(2)
  void clearLibraryId() => clearField(2);

  @$pb.TagNumber(3)
  $core.int get mediaIdInt => $_getIZ(2);
  @$pb.TagNumber(3)
  set mediaIdInt($core.int v) {
    $_setSignedInt32(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasMediaIdInt() => $_has(2);
  @$pb.TagNumber(3)
  void clearMediaIdInt() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get trackingUrl => $_getSZ(3);
  @$pb.TagNumber(4)
  set trackingUrl($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasTrackingUrl() => $_has(3);
  @$pb.TagNumber(4)
  void clearTrackingUrl() => clearField(4);

  @$pb.TagNumber(5)
  $core.String get title => $_getSZ(4);
  @$pb.TagNumber(5)
  set title($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasTitle() => $_has(4);
  @$pb.TagNumber(5)
  void clearTitle() => clearField(5);

  @$pb.TagNumber(6)
  $core.double get lastChapterRead => $_getN(5);
  @$pb.TagNumber(6)
  set lastChapterRead($core.double v) {
    $_setFloat(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasLastChapterRead() => $_has(5);
  @$pb.TagNumber(6)
  void clearLastChapterRead() => clearField(6);

  @$pb.TagNumber(7)
  $core.int get totalChapters => $_getIZ(6);
  @$pb.TagNumber(7)
  set totalChapters($core.int v) {
    $_setSignedInt32(6, v);
  }

  @$pb.TagNumber(7)
  $core.bool hasTotalChapters() => $_has(6);
  @$pb.TagNumber(7)
  void clearTotalChapters() => clearField(7);

  @$pb.TagNumber(8)
  $core.double get score => $_getN(7);
  @$pb.TagNumber(8)
  set score($core.double v) {
    $_setFloat(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasScore() => $_has(7);
  @$pb.TagNumber(8)
  void clearScore() => clearField(8);

  @$pb.TagNumber(9)
  $core.int get status => $_getIZ(8);
  @$pb.TagNumber(9)
  set status($core.int v) {
    $_setSignedInt32(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasStatus() => $_has(8);
  @$pb.TagNumber(9)
  void clearStatus() => clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get startedReadingDate => $_getI64(9);
  @$pb.TagNumber(10)
  set startedReadingDate($fixnum.Int64 v) {
    $_setInt64(9, v);
  }

  @$pb.TagNumber(10)
  $core.bool hasStartedReadingDate() => $_has(9);
  @$pb.TagNumber(10)
  void clearStartedReadingDate() => clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get finishedReadingDate => $_getI64(10);
  @$pb.TagNumber(11)
  set finishedReadingDate($fixnum.Int64 v) {
    $_setInt64(10, v);
  }

  @$pb.TagNumber(11)
  $core.bool hasFinishedReadingDate() => $_has(10);
  @$pb.TagNumber(11)
  void clearFinishedReadingDate() => clearField(11);

  @$pb.TagNumber(12)
  $core.bool get private => $_getBF(11);
  @$pb.TagNumber(12)
  set private($core.bool v) {
    $_setBool(11, v);
  }

  @$pb.TagNumber(12)
  $core.bool hasPrivate() => $_has(11);
  @$pb.TagNumber(12)
  void clearPrivate() => clearField(12);

  @$pb.TagNumber(100)
  $fixnum.Int64 get mediaId => $_getI64(12);
  @$pb.TagNumber(100)
  set mediaId($fixnum.Int64 v) {
    $_setInt64(12, v);
  }

  @$pb.TagNumber(100)
  $core.bool hasMediaId() => $_has(12);
  @$pb.TagNumber(100)
  void clearMediaId() => clearField(100);
}

const _omitFieldNames = $core.bool.fromEnvironment('protobuf.omit_field_names');
const _omitMessageNames = $core.bool.fromEnvironment('protobuf.omit_message_names');
