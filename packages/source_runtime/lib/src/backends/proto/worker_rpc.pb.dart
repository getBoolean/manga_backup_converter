//
//  Generated code. Do not modify.
//  source: worker_rpc.proto
//
// @dart = 2.12

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_final_fields
// ignore_for_file: unnecessary_import, unnecessary_this, unused_import

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'worker_rpc.pbenum.dart';

export 'worker_rpc.pbenum.dart';

class RpcError extends $pb.GeneratedMessage {
  factory RpcError({
    $core.String? code,
    $core.String? message,
    $core.String? operation,
    $core.String? trust,
  }) {
    final $result = create();
    if (code != null) {
      $result.code = code;
    }
    if (message != null) {
      $result.message = message;
    }
    if (operation != null) {
      $result.operation = operation;
    }
    if (trust != null) {
      $result.trust = trust;
    }
    return $result;
  }
  RpcError._() : super();
  factory RpcError.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory RpcError.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'RpcError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'code')
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'operation')
    ..aOS(4, _omitFieldNames ? '' : 'trust')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  RpcError clone() => RpcError()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  RpcError copyWith(void Function(RpcError) updates) =>
      super.copyWith((message) => updates(message as RpcError)) as RpcError;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RpcError create() => RpcError._();
  RpcError createEmptyInstance() => create();
  static $pb.PbList<RpcError> createRepeated() => $pb.PbList<RpcError>();
  @$core.pragma('dart2js:noInline')
  static RpcError getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RpcError>(create);
  static RpcError? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get code => $_getSZ(0);
  @$pb.TagNumber(1)
  set code($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearCode() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get operation => $_getSZ(2);
  @$pb.TagNumber(3)
  set operation($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasOperation() => $_has(2);
  @$pb.TagNumber(3)
  void clearOperation() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get trust => $_getSZ(3);
  @$pb.TagNumber(4)
  set trust($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasTrust() => $_has(3);
  @$pb.TagNumber(4)
  void clearTrust() => clearField(4);
}

class RpcFrame extends $pb.GeneratedMessage {
  factory RpcFrame({
    $core.int? version,
    FrameType? type,
    $core.String? id,
    $fixnum.Int64? gen,
    $core.String? op,
    $core.String? pkg,
    $core.String? of,
    $core.List<$core.int>? payload,
    $core.List<$core.int>? ok,
    RpcError? err,
  }) {
    final $result = create();
    if (version != null) {
      $result.version = version;
    }
    if (type != null) {
      $result.type = type;
    }
    if (id != null) {
      $result.id = id;
    }
    if (gen != null) {
      $result.gen = gen;
    }
    if (op != null) {
      $result.op = op;
    }
    if (pkg != null) {
      $result.pkg = pkg;
    }
    if (of != null) {
      $result.of = of;
    }
    if (payload != null) {
      $result.payload = payload;
    }
    if (ok != null) {
      $result.ok = ok;
    }
    if (err != null) {
      $result.err = err;
    }
    return $result;
  }
  RpcFrame._() : super();
  factory RpcFrame.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory RpcFrame.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'RpcFrame',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..a<$core.int>(1, _omitFieldNames ? '' : 'version', $pb.PbFieldType.O3)
    ..e<FrameType>(2, _omitFieldNames ? '' : 'type', $pb.PbFieldType.OE,
        defaultOrMaker: FrameType.FRAME_TYPE_UNSPECIFIED, valueOf: FrameType.valueOf, enumValues: FrameType.values)
    ..aOS(3, _omitFieldNames ? '' : 'id')
    ..aInt64(4, _omitFieldNames ? '' : 'gen')
    ..aOS(5, _omitFieldNames ? '' : 'op')
    ..aOS(6, _omitFieldNames ? '' : 'pkg')
    ..aOS(7, _omitFieldNames ? '' : 'of')
    ..a<$core.List<$core.int>>(8, _omitFieldNames ? '' : 'payload', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(9, _omitFieldNames ? '' : 'ok', $pb.PbFieldType.OY)
    ..aOM<RpcError>(10, _omitFieldNames ? '' : 'err', subBuilder: RpcError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  RpcFrame clone() => RpcFrame()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  RpcFrame copyWith(void Function(RpcFrame) updates) =>
      super.copyWith((message) => updates(message as RpcFrame)) as RpcFrame;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RpcFrame create() => RpcFrame._();
  RpcFrame createEmptyInstance() => create();
  static $pb.PbList<RpcFrame> createRepeated() => $pb.PbList<RpcFrame>();
  @$core.pragma('dart2js:noInline')
  static RpcFrame getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RpcFrame>(create);
  static RpcFrame? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get version => $_getIZ(0);
  @$pb.TagNumber(1)
  set version($core.int v) {
    $_setSignedInt32(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearVersion() => clearField(1);

  @$pb.TagNumber(2)
  FrameType get type => $_getN(1);
  @$pb.TagNumber(2)
  set type(FrameType v) {
    setField(2, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasType() => $_has(1);
  @$pb.TagNumber(2)
  void clearType() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get id => $_getSZ(2);
  @$pb.TagNumber(3)
  set id($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasId() => $_has(2);
  @$pb.TagNumber(3)
  void clearId() => clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get gen => $_getI64(3);
  @$pb.TagNumber(4)
  set gen($fixnum.Int64 v) {
    $_setInt64(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasGen() => $_has(3);
  @$pb.TagNumber(4)
  void clearGen() => clearField(4);

  @$pb.TagNumber(5)
  $core.String get op => $_getSZ(4);
  @$pb.TagNumber(5)
  set op($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasOp() => $_has(4);
  @$pb.TagNumber(5)
  void clearOp() => clearField(5);

  @$pb.TagNumber(6)
  $core.String get pkg => $_getSZ(5);
  @$pb.TagNumber(6)
  set pkg($core.String v) {
    $_setString(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasPkg() => $_has(5);
  @$pb.TagNumber(6)
  void clearPkg() => clearField(6);

  @$pb.TagNumber(7)
  $core.String get of => $_getSZ(6);
  @$pb.TagNumber(7)
  set of($core.String v) {
    $_setString(6, v);
  }

  @$pb.TagNumber(7)
  $core.bool hasOf() => $_has(6);
  @$pb.TagNumber(7)
  void clearOf() => clearField(7);

  @$pb.TagNumber(8)
  $core.List<$core.int> get payload => $_getN(7);
  @$pb.TagNumber(8)
  set payload($core.List<$core.int> v) {
    $_setBytes(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasPayload() => $_has(7);
  @$pb.TagNumber(8)
  void clearPayload() => clearField(8);

  @$pb.TagNumber(9)
  $core.List<$core.int> get ok => $_getN(8);
  @$pb.TagNumber(9)
  set ok($core.List<$core.int> v) {
    $_setBytes(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasOk() => $_has(8);
  @$pb.TagNumber(9)
  void clearOk() => clearField(9);

  @$pb.TagNumber(10)
  RpcError get err => $_getN(9);
  @$pb.TagNumber(10)
  set err(RpcError v) {
    setField(10, v);
  }

  @$pb.TagNumber(10)
  $core.bool hasErr() => $_has(9);
  @$pb.TagNumber(10)
  void clearErr() => clearField(10);
  @$pb.TagNumber(10)
  RpcError ensureErr() => $_ensure(9);
}

class ArtifactBinding extends $pb.GeneratedMessage {
  factory ArtifactBinding({
    $core.String? sha256,
    $core.String? kind,
    $core.String? version,
  }) {
    final $result = create();
    if (sha256 != null) {
      $result.sha256 = sha256;
    }
    if (kind != null) {
      $result.kind = kind;
    }
    if (version != null) {
      $result.version = version;
    }
    return $result;
  }
  ArtifactBinding._() : super();
  factory ArtifactBinding.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory ArtifactBinding.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'ArtifactBinding',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sha256')
    ..aOS(2, _omitFieldNames ? '' : 'kind')
    ..aOS(3, _omitFieldNames ? '' : 'version')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  ArtifactBinding clone() => ArtifactBinding()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  ArtifactBinding copyWith(void Function(ArtifactBinding) updates) =>
      super.copyWith((message) => updates(message as ArtifactBinding)) as ArtifactBinding;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ArtifactBinding create() => ArtifactBinding._();
  ArtifactBinding createEmptyInstance() => create();
  static $pb.PbList<ArtifactBinding> createRepeated() => $pb.PbList<ArtifactBinding>();
  @$core.pragma('dart2js:noInline')
  static ArtifactBinding getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ArtifactBinding>(create);
  static ArtifactBinding? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sha256 => $_getSZ(0);
  @$pb.TagNumber(1)
  set sha256($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSha256() => $_has(0);
  @$pb.TagNumber(1)
  void clearSha256() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get kind => $_getSZ(1);
  @$pb.TagNumber(2)
  set kind($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get version => $_getSZ(2);
  @$pb.TagNumber(3)
  set version($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearVersion() => clearField(3);
}

class SourceIdentity extends $pb.GeneratedMessage {
  factory SourceIdentity({
    $core.String? ecosystem,
    $core.String? packageId,
    $core.String? sourceId,
    ArtifactBinding? artifact,
  }) {
    final $result = create();
    if (ecosystem != null) {
      $result.ecosystem = ecosystem;
    }
    if (packageId != null) {
      $result.packageId = packageId;
    }
    if (sourceId != null) {
      $result.sourceId = sourceId;
    }
    if (artifact != null) {
      $result.artifact = artifact;
    }
    return $result;
  }
  SourceIdentity._() : super();
  factory SourceIdentity.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SourceIdentity.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SourceIdentity',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'ecosystem')
    ..aOS(2, _omitFieldNames ? '' : 'packageId')
    ..aOS(3, _omitFieldNames ? '' : 'sourceId')
    ..aOM<ArtifactBinding>(4, _omitFieldNames ? '' : 'artifact', subBuilder: ArtifactBinding.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SourceIdentity clone() => SourceIdentity()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SourceIdentity copyWith(void Function(SourceIdentity) updates) =>
      super.copyWith((message) => updates(message as SourceIdentity)) as SourceIdentity;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SourceIdentity create() => SourceIdentity._();
  SourceIdentity createEmptyInstance() => create();
  static $pb.PbList<SourceIdentity> createRepeated() => $pb.PbList<SourceIdentity>();
  @$core.pragma('dart2js:noInline')
  static SourceIdentity getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SourceIdentity>(create);
  static SourceIdentity? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get ecosystem => $_getSZ(0);
  @$pb.TagNumber(1)
  set ecosystem($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasEcosystem() => $_has(0);
  @$pb.TagNumber(1)
  void clearEcosystem() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get packageId => $_getSZ(1);
  @$pb.TagNumber(2)
  set packageId($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasPackageId() => $_has(1);
  @$pb.TagNumber(2)
  void clearPackageId() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get sourceId => $_getSZ(2);
  @$pb.TagNumber(3)
  set sourceId($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasSourceId() => $_has(2);
  @$pb.TagNumber(3)
  void clearSourceId() => clearField(3);

  @$pb.TagNumber(4)
  ArtifactBinding get artifact => $_getN(3);
  @$pb.TagNumber(4)
  set artifact(ArtifactBinding v) {
    setField(4, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasArtifact() => $_has(3);
  @$pb.TagNumber(4)
  void clearArtifact() => clearField(4);
  @$pb.TagNumber(4)
  ArtifactBinding ensureArtifact() => $_ensure(3);
}

class NativeMangaRef extends $pb.GeneratedMessage {
  factory NativeMangaRef({
    SourceIdentity? source,
    $core.String? mangaId,
    $core.String? settingsRevision,
    $core.String? contextJson,
  }) {
    final $result = create();
    if (source != null) {
      $result.source = source;
    }
    if (mangaId != null) {
      $result.mangaId = mangaId;
    }
    if (settingsRevision != null) {
      $result.settingsRevision = settingsRevision;
    }
    if (contextJson != null) {
      $result.contextJson = contextJson;
    }
    return $result;
  }
  NativeMangaRef._() : super();
  factory NativeMangaRef.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory NativeMangaRef.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'NativeMangaRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<SourceIdentity>(1, _omitFieldNames ? '' : 'source', subBuilder: SourceIdentity.create)
    ..aOS(2, _omitFieldNames ? '' : 'mangaId')
    ..aOS(3, _omitFieldNames ? '' : 'settingsRevision')
    ..aOS(4, _omitFieldNames ? '' : 'contextJson')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  NativeMangaRef clone() => NativeMangaRef()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  NativeMangaRef copyWith(void Function(NativeMangaRef) updates) =>
      super.copyWith((message) => updates(message as NativeMangaRef)) as NativeMangaRef;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static NativeMangaRef create() => NativeMangaRef._();
  NativeMangaRef createEmptyInstance() => create();
  static $pb.PbList<NativeMangaRef> createRepeated() => $pb.PbList<NativeMangaRef>();
  @$core.pragma('dart2js:noInline')
  static NativeMangaRef getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<NativeMangaRef>(create);
  static NativeMangaRef? _defaultInstance;

  @$pb.TagNumber(1)
  SourceIdentity get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(SourceIdentity v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => clearField(1);
  @$pb.TagNumber(1)
  SourceIdentity ensureSource() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get mangaId => $_getSZ(1);
  @$pb.TagNumber(2)
  set mangaId($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasMangaId() => $_has(1);
  @$pb.TagNumber(2)
  void clearMangaId() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get settingsRevision => $_getSZ(2);
  @$pb.TagNumber(3)
  set settingsRevision($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasSettingsRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearSettingsRevision() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get contextJson => $_getSZ(3);
  @$pb.TagNumber(4)
  set contextJson($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasContextJson() => $_has(3);
  @$pb.TagNumber(4)
  void clearContextJson() => clearField(4);
}

class StringList extends $pb.GeneratedMessage {
  factory StringList({
    $core.Iterable<$core.String>? values,
  }) {
    final $result = create();
    if (values != null) {
      $result.values.addAll(values);
    }
    return $result;
  }
  StringList._() : super();
  factory StringList.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory StringList.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'StringList',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'values')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  StringList clone() => StringList()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  StringList copyWith(void Function(StringList) updates) =>
      super.copyWith((message) => updates(message as StringList)) as StringList;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static StringList create() => StringList._();
  StringList createEmptyInstance() => create();
  static $pb.PbList<StringList> createRepeated() => $pb.PbList<StringList>();
  @$core.pragma('dart2js:noInline')
  static StringList getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StringList>(create);
  static StringList? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.String> get values => $_getList(0);
}

class SettingValue extends $pb.GeneratedMessage {
  factory SettingValue({
    $core.String? stringVal,
    $core.bool? boolVal,
    $fixnum.Int64? intVal,
    StringList? stringList,
  }) {
    final $result = create();
    if (stringVal != null) {
      $result.stringVal = stringVal;
    }
    if (boolVal != null) {
      $result.boolVal = boolVal;
    }
    if (intVal != null) {
      $result.intVal = intVal;
    }
    if (stringList != null) {
      $result.stringList = stringList;
    }
    return $result;
  }
  SettingValue._() : super();
  factory SettingValue.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SettingValue.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SettingValue',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'stringVal')
    ..aOB(2, _omitFieldNames ? '' : 'boolVal')
    ..aInt64(3, _omitFieldNames ? '' : 'intVal')
    ..aOM<StringList>(4, _omitFieldNames ? '' : 'stringList', subBuilder: StringList.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SettingValue clone() => SettingValue()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SettingValue copyWith(void Function(SettingValue) updates) =>
      super.copyWith((message) => updates(message as SettingValue)) as SettingValue;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SettingValue create() => SettingValue._();
  SettingValue createEmptyInstance() => create();
  static $pb.PbList<SettingValue> createRepeated() => $pb.PbList<SettingValue>();
  @$core.pragma('dart2js:noInline')
  static SettingValue getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SettingValue>(create);
  static SettingValue? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get stringVal => $_getSZ(0);
  @$pb.TagNumber(1)
  set stringVal($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasStringVal() => $_has(0);
  @$pb.TagNumber(1)
  void clearStringVal() => clearField(1);

  @$pb.TagNumber(2)
  $core.bool get boolVal => $_getBF(1);
  @$pb.TagNumber(2)
  set boolVal($core.bool v) {
    $_setBool(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasBoolVal() => $_has(1);
  @$pb.TagNumber(2)
  void clearBoolVal() => clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get intVal => $_getI64(2);
  @$pb.TagNumber(3)
  set intVal($fixnum.Int64 v) {
    $_setInt64(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasIntVal() => $_has(2);
  @$pb.TagNumber(3)
  void clearIntVal() => clearField(3);

  @$pb.TagNumber(4)
  StringList get stringList => $_getN(3);
  @$pb.TagNumber(4)
  set stringList(StringList v) {
    setField(4, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasStringList() => $_has(3);
  @$pb.TagNumber(4)
  void clearStringList() => clearField(4);
  @$pb.TagNumber(4)
  StringList ensureStringList() => $_ensure(3);
}

class SourceSettingsScope extends $pb.GeneratedMessage {
  factory SourceSettingsScope({
    $core.Map<$core.String, SettingValue>? values,
    $core.Map<$core.String, $core.String>? secrets,
  }) {
    final $result = create();
    if (values != null) {
      $result.values.addAll(values);
    }
    if (secrets != null) {
      $result.secrets.addAll(secrets);
    }
    return $result;
  }
  SourceSettingsScope._() : super();
  factory SourceSettingsScope.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SourceSettingsScope.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SourceSettingsScope',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..m<$core.String, SettingValue>(1, _omitFieldNames ? '' : 'values',
        entryClassName: 'SourceSettingsScope.ValuesEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OM,
        valueCreator: SettingValue.create,
        valueDefaultOrMaker: SettingValue.getDefault,
        packageName: const $pb.PackageName('mangabackup.rpc.v1'))
    ..m<$core.String, $core.String>(2, _omitFieldNames ? '' : 'secrets',
        entryClassName: 'SourceSettingsScope.SecretsEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('mangabackup.rpc.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SourceSettingsScope clone() => SourceSettingsScope()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SourceSettingsScope copyWith(void Function(SourceSettingsScope) updates) =>
      super.copyWith((message) => updates(message as SourceSettingsScope)) as SourceSettingsScope;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SourceSettingsScope create() => SourceSettingsScope._();
  SourceSettingsScope createEmptyInstance() => create();
  static $pb.PbList<SourceSettingsScope> createRepeated() => $pb.PbList<SourceSettingsScope>();
  @$core.pragma('dart2js:noInline')
  static SourceSettingsScope getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SourceSettingsScope>(create);
  static SourceSettingsScope? _defaultInstance;

  @$pb.TagNumber(1)
  $core.Map<$core.String, SettingValue> get values => $_getMap(0);

  @$pb.TagNumber(2)
  $core.Map<$core.String, $core.String> get secrets => $_getMap(1);
}

class SettingsPayload extends $pb.GeneratedMessage {
  factory SettingsPayload({
    $core.Map<$core.String, SettingValue>? values,
    $core.Map<$core.String, $core.String>? secrets,
    $core.String? revision,
    $core.Map<$core.String, SourceSettingsScope>? sources,
  }) {
    final $result = create();
    if (values != null) {
      $result.values.addAll(values);
    }
    if (secrets != null) {
      $result.secrets.addAll(secrets);
    }
    if (revision != null) {
      $result.revision = revision;
    }
    if (sources != null) {
      $result.sources.addAll(sources);
    }
    return $result;
  }
  SettingsPayload._() : super();
  factory SettingsPayload.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SettingsPayload.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SettingsPayload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..m<$core.String, SettingValue>(1, _omitFieldNames ? '' : 'values',
        entryClassName: 'SettingsPayload.ValuesEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OM,
        valueCreator: SettingValue.create,
        valueDefaultOrMaker: SettingValue.getDefault,
        packageName: const $pb.PackageName('mangabackup.rpc.v1'))
    ..m<$core.String, $core.String>(2, _omitFieldNames ? '' : 'secrets',
        entryClassName: 'SettingsPayload.SecretsEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('mangabackup.rpc.v1'))
    ..aOS(3, _omitFieldNames ? '' : 'revision')
    ..m<$core.String, SourceSettingsScope>(4, _omitFieldNames ? '' : 'sources',
        entryClassName: 'SettingsPayload.SourcesEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OM,
        valueCreator: SourceSettingsScope.create,
        valueDefaultOrMaker: SourceSettingsScope.getDefault,
        packageName: const $pb.PackageName('mangabackup.rpc.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SettingsPayload clone() => SettingsPayload()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SettingsPayload copyWith(void Function(SettingsPayload) updates) =>
      super.copyWith((message) => updates(message as SettingsPayload)) as SettingsPayload;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SettingsPayload create() => SettingsPayload._();
  SettingsPayload createEmptyInstance() => create();
  static $pb.PbList<SettingsPayload> createRepeated() => $pb.PbList<SettingsPayload>();
  @$core.pragma('dart2js:noInline')
  static SettingsPayload getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SettingsPayload>(create);
  static SettingsPayload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.Map<$core.String, SettingValue> get values => $_getMap(0);

  @$pb.TagNumber(2)
  $core.Map<$core.String, $core.String> get secrets => $_getMap(1);

  @$pb.TagNumber(3)
  $core.String get revision => $_getSZ(2);
  @$pb.TagNumber(3)
  set revision($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasRevision() => $_has(2);
  @$pb.TagNumber(3)
  void clearRevision() => clearField(3);

  @$pb.TagNumber(4)
  $core.Map<$core.String, SourceSettingsScope> get sources => $_getMap(3);
}

class SourceCapabilities extends $pb.GeneratedMessage {
  factory SourceCapabilities({
    $core.Iterable<$core.String>? operations,
    $core.Iterable<$core.String>? apiFamilies,
    $core.bool? requiresBrowser,
  }) {
    final $result = create();
    if (operations != null) {
      $result.operations.addAll(operations);
    }
    if (apiFamilies != null) {
      $result.apiFamilies.addAll(apiFamilies);
    }
    if (requiresBrowser != null) {
      $result.requiresBrowser = requiresBrowser;
    }
    return $result;
  }
  SourceCapabilities._() : super();
  factory SourceCapabilities.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SourceCapabilities.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SourceCapabilities',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'operations')
    ..pPS(2, _omitFieldNames ? '' : 'apiFamilies')
    ..aOB(3, _omitFieldNames ? '' : 'requiresBrowser')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SourceCapabilities clone() => SourceCapabilities()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SourceCapabilities copyWith(void Function(SourceCapabilities) updates) =>
      super.copyWith((message) => updates(message as SourceCapabilities)) as SourceCapabilities;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SourceCapabilities create() => SourceCapabilities._();
  SourceCapabilities createEmptyInstance() => create();
  static $pb.PbList<SourceCapabilities> createRepeated() => $pb.PbList<SourceCapabilities>();
  @$core.pragma('dart2js:noInline')
  static SourceCapabilities getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SourceCapabilities>(create);
  static SourceCapabilities? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.String> get operations => $_getList(0);

  @$pb.TagNumber(2)
  $core.List<$core.String> get apiFamilies => $_getList(1);

  @$pb.TagNumber(3)
  $core.bool get requiresBrowser => $_getBF(2);
  @$pb.TagNumber(3)
  set requiresBrowser($core.bool v) {
    $_setBool(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasRequiresBrowser() => $_has(2);
  @$pb.TagNumber(3)
  void clearRequiresBrowser() => clearField(3);
}

class HandshakeRequest extends $pb.GeneratedMessage {
  factory HandshakeRequest({
    $core.Iterable<$core.int>? protocolVersions,
    $fixnum.Int64? maxFrameBytes,
  }) {
    final $result = create();
    if (protocolVersions != null) {
      $result.protocolVersions.addAll(protocolVersions);
    }
    if (maxFrameBytes != null) {
      $result.maxFrameBytes = maxFrameBytes;
    }
    return $result;
  }
  HandshakeRequest._() : super();
  factory HandshakeRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HandshakeRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HandshakeRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..p<$core.int>(1, _omitFieldNames ? '' : 'protocolVersions', $pb.PbFieldType.P3)
    ..aInt64(2, _omitFieldNames ? '' : 'maxFrameBytes')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HandshakeRequest clone() => HandshakeRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HandshakeRequest copyWith(void Function(HandshakeRequest) updates) =>
      super.copyWith((message) => updates(message as HandshakeRequest)) as HandshakeRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HandshakeRequest create() => HandshakeRequest._();
  HandshakeRequest createEmptyInstance() => create();
  static $pb.PbList<HandshakeRequest> createRepeated() => $pb.PbList<HandshakeRequest>();
  @$core.pragma('dart2js:noInline')
  static HandshakeRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HandshakeRequest>(create);
  static HandshakeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get protocolVersions => $_getList(0);

  @$pb.TagNumber(2)
  $fixnum.Int64 get maxFrameBytes => $_getI64(1);
  @$pb.TagNumber(2)
  set maxFrameBytes($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasMaxFrameBytes() => $_has(1);
  @$pb.TagNumber(2)
  void clearMaxFrameBytes() => clearField(2);
}

class WorkerCapabilities extends $pb.GeneratedMessage {
  factory WorkerCapabilities({
    $core.Iterable<$core.String>? apiFamilies,
    $core.bool? browser,
  }) {
    final $result = create();
    if (apiFamilies != null) {
      $result.apiFamilies.addAll(apiFamilies);
    }
    if (browser != null) {
      $result.browser = browser;
    }
    return $result;
  }
  WorkerCapabilities._() : super();
  factory WorkerCapabilities.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory WorkerCapabilities.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'WorkerCapabilities',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'apiFamilies')
    ..aOB(2, _omitFieldNames ? '' : 'browser')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  WorkerCapabilities clone() => WorkerCapabilities()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  WorkerCapabilities copyWith(void Function(WorkerCapabilities) updates) =>
      super.copyWith((message) => updates(message as WorkerCapabilities)) as WorkerCapabilities;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WorkerCapabilities create() => WorkerCapabilities._();
  WorkerCapabilities createEmptyInstance() => create();
  static $pb.PbList<WorkerCapabilities> createRepeated() => $pb.PbList<WorkerCapabilities>();
  @$core.pragma('dart2js:noInline')
  static WorkerCapabilities getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<WorkerCapabilities>(create);
  static WorkerCapabilities? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.String> get apiFamilies => $_getList(0);

  @$pb.TagNumber(2)
  $core.bool get browser => $_getBF(1);
  @$pb.TagNumber(2)
  set browser($core.bool v) {
    $_setBool(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasBrowser() => $_has(1);
  @$pb.TagNumber(2)
  void clearBrowser() => clearField(2);
}

class WorkerReportedLimits extends $pb.GeneratedMessage {
  factory WorkerReportedLimits({
    $core.int? poolSize,
    $fixnum.Int64? operationDeadlineMs,
    $fixnum.Int64? cancelGraceMs,
    $fixnum.Int64? interactionTimeoutMs,
    $fixnum.Int64? shutdownGraceMs,
  }) {
    final $result = create();
    if (poolSize != null) {
      $result.poolSize = poolSize;
    }
    if (operationDeadlineMs != null) {
      $result.operationDeadlineMs = operationDeadlineMs;
    }
    if (cancelGraceMs != null) {
      $result.cancelGraceMs = cancelGraceMs;
    }
    if (interactionTimeoutMs != null) {
      $result.interactionTimeoutMs = interactionTimeoutMs;
    }
    if (shutdownGraceMs != null) {
      $result.shutdownGraceMs = shutdownGraceMs;
    }
    return $result;
  }
  WorkerReportedLimits._() : super();
  factory WorkerReportedLimits.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory WorkerReportedLimits.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'WorkerReportedLimits',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..a<$core.int>(1, _omitFieldNames ? '' : 'poolSize', $pb.PbFieldType.O3)
    ..aInt64(2, _omitFieldNames ? '' : 'operationDeadlineMs')
    ..aInt64(3, _omitFieldNames ? '' : 'cancelGraceMs')
    ..aInt64(4, _omitFieldNames ? '' : 'interactionTimeoutMs')
    ..aInt64(5, _omitFieldNames ? '' : 'shutdownGraceMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  WorkerReportedLimits clone() => WorkerReportedLimits()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  WorkerReportedLimits copyWith(void Function(WorkerReportedLimits) updates) =>
      super.copyWith((message) => updates(message as WorkerReportedLimits)) as WorkerReportedLimits;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static WorkerReportedLimits create() => WorkerReportedLimits._();
  WorkerReportedLimits createEmptyInstance() => create();
  static $pb.PbList<WorkerReportedLimits> createRepeated() => $pb.PbList<WorkerReportedLimits>();
  @$core.pragma('dart2js:noInline')
  static WorkerReportedLimits getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<WorkerReportedLimits>(create);
  static WorkerReportedLimits? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get poolSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set poolSize($core.int v) {
    $_setSignedInt32(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasPoolSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPoolSize() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get operationDeadlineMs => $_getI64(1);
  @$pb.TagNumber(2)
  set operationDeadlineMs($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasOperationDeadlineMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearOperationDeadlineMs() => clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get cancelGraceMs => $_getI64(2);
  @$pb.TagNumber(3)
  set cancelGraceMs($fixnum.Int64 v) {
    $_setInt64(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasCancelGraceMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearCancelGraceMs() => clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get interactionTimeoutMs => $_getI64(3);
  @$pb.TagNumber(4)
  set interactionTimeoutMs($fixnum.Int64 v) {
    $_setInt64(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasInteractionTimeoutMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearInteractionTimeoutMs() => clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get shutdownGraceMs => $_getI64(4);
  @$pb.TagNumber(5)
  set shutdownGraceMs($fixnum.Int64 v) {
    $_setInt64(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasShutdownGraceMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearShutdownGraceMs() => clearField(5);
}

class HandshakeResponse extends $pb.GeneratedMessage {
  factory HandshakeResponse({
    $core.int? protocolVersion,
    $core.String? worker,
    $core.String? workerVersion,
    $fixnum.Int64? pid,
    WorkerCapabilities? capabilities,
    WorkerReportedLimits? limits,
    $core.String? hostCompatibility,
    $core.String? platform,
    $core.String? networkMode,
  }) {
    final $result = create();
    if (protocolVersion != null) {
      $result.protocolVersion = protocolVersion;
    }
    if (worker != null) {
      $result.worker = worker;
    }
    if (workerVersion != null) {
      $result.workerVersion = workerVersion;
    }
    if (pid != null) {
      $result.pid = pid;
    }
    if (capabilities != null) {
      $result.capabilities = capabilities;
    }
    if (limits != null) {
      $result.limits = limits;
    }
    if (hostCompatibility != null) {
      $result.hostCompatibility = hostCompatibility;
    }
    if (platform != null) {
      $result.platform = platform;
    }
    if (networkMode != null) {
      $result.networkMode = networkMode;
    }
    return $result;
  }
  HandshakeResponse._() : super();
  factory HandshakeResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HandshakeResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HandshakeResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..a<$core.int>(1, _omitFieldNames ? '' : 'protocolVersion', $pb.PbFieldType.O3)
    ..aOS(2, _omitFieldNames ? '' : 'worker')
    ..aOS(3, _omitFieldNames ? '' : 'workerVersion')
    ..aInt64(4, _omitFieldNames ? '' : 'pid')
    ..aOM<WorkerCapabilities>(5, _omitFieldNames ? '' : 'capabilities', subBuilder: WorkerCapabilities.create)
    ..aOM<WorkerReportedLimits>(6, _omitFieldNames ? '' : 'limits', subBuilder: WorkerReportedLimits.create)
    ..aOS(7, _omitFieldNames ? '' : 'hostCompatibility')
    ..aOS(8, _omitFieldNames ? '' : 'platform')
    ..aOS(9, _omitFieldNames ? '' : 'networkMode')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HandshakeResponse clone() => HandshakeResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HandshakeResponse copyWith(void Function(HandshakeResponse) updates) =>
      super.copyWith((message) => updates(message as HandshakeResponse)) as HandshakeResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HandshakeResponse create() => HandshakeResponse._();
  HandshakeResponse createEmptyInstance() => create();
  static $pb.PbList<HandshakeResponse> createRepeated() => $pb.PbList<HandshakeResponse>();
  @$core.pragma('dart2js:noInline')
  static HandshakeResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HandshakeResponse>(create);
  static HandshakeResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get protocolVersion => $_getIZ(0);
  @$pb.TagNumber(1)
  set protocolVersion($core.int v) {
    $_setSignedInt32(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasProtocolVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearProtocolVersion() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get worker => $_getSZ(1);
  @$pb.TagNumber(2)
  set worker($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasWorker() => $_has(1);
  @$pb.TagNumber(2)
  void clearWorker() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get workerVersion => $_getSZ(2);
  @$pb.TagNumber(3)
  set workerVersion($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasWorkerVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearWorkerVersion() => clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get pid => $_getI64(3);
  @$pb.TagNumber(4)
  set pid($fixnum.Int64 v) {
    $_setInt64(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasPid() => $_has(3);
  @$pb.TagNumber(4)
  void clearPid() => clearField(4);

  @$pb.TagNumber(5)
  WorkerCapabilities get capabilities => $_getN(4);
  @$pb.TagNumber(5)
  set capabilities(WorkerCapabilities v) {
    setField(5, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasCapabilities() => $_has(4);
  @$pb.TagNumber(5)
  void clearCapabilities() => clearField(5);
  @$pb.TagNumber(5)
  WorkerCapabilities ensureCapabilities() => $_ensure(4);

  @$pb.TagNumber(6)
  WorkerReportedLimits get limits => $_getN(5);
  @$pb.TagNumber(6)
  set limits(WorkerReportedLimits v) {
    setField(6, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasLimits() => $_has(5);
  @$pb.TagNumber(6)
  void clearLimits() => clearField(6);
  @$pb.TagNumber(6)
  WorkerReportedLimits ensureLimits() => $_ensure(5);

  @$pb.TagNumber(7)
  $core.String get hostCompatibility => $_getSZ(6);
  @$pb.TagNumber(7)
  set hostCompatibility($core.String v) {
    $_setString(6, v);
  }

  @$pb.TagNumber(7)
  $core.bool hasHostCompatibility() => $_has(6);
  @$pb.TagNumber(7)
  void clearHostCompatibility() => clearField(7);

  @$pb.TagNumber(8)
  $core.String get platform => $_getSZ(7);
  @$pb.TagNumber(8)
  set platform($core.String v) {
    $_setString(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasPlatform() => $_has(7);
  @$pb.TagNumber(8)
  void clearPlatform() => clearField(8);

  @$pb.TagNumber(9)
  $core.String get networkMode => $_getSZ(8);
  @$pb.TagNumber(9)
  set networkMode($core.String v) {
    $_setString(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasNetworkMode() => $_has(8);
  @$pb.TagNumber(9)
  void clearNetworkMode() => clearField(9);
}

class ArtifactPrepareRequest extends $pb.GeneratedMessage {
  factory ArtifactPrepareRequest({
    ArtifactBinding? artifact,
    $core.String? inputPath,
    $core.String? outputPath,
    $core.Iterable<$core.String>? trustedSigners,
  }) {
    final $result = create();
    if (artifact != null) {
      $result.artifact = artifact;
    }
    if (inputPath != null) {
      $result.inputPath = inputPath;
    }
    if (outputPath != null) {
      $result.outputPath = outputPath;
    }
    if (trustedSigners != null) {
      $result.trustedSigners.addAll(trustedSigners);
    }
    return $result;
  }
  ArtifactPrepareRequest._() : super();
  factory ArtifactPrepareRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory ArtifactPrepareRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'ArtifactPrepareRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<ArtifactBinding>(1, _omitFieldNames ? '' : 'artifact', subBuilder: ArtifactBinding.create)
    ..aOS(2, _omitFieldNames ? '' : 'inputPath')
    ..aOS(3, _omitFieldNames ? '' : 'outputPath')
    ..pPS(4, _omitFieldNames ? '' : 'trustedSigners')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  ArtifactPrepareRequest clone() => ArtifactPrepareRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  ArtifactPrepareRequest copyWith(void Function(ArtifactPrepareRequest) updates) =>
      super.copyWith((message) => updates(message as ArtifactPrepareRequest)) as ArtifactPrepareRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ArtifactPrepareRequest create() => ArtifactPrepareRequest._();
  ArtifactPrepareRequest createEmptyInstance() => create();
  static $pb.PbList<ArtifactPrepareRequest> createRepeated() => $pb.PbList<ArtifactPrepareRequest>();
  @$core.pragma('dart2js:noInline')
  static ArtifactPrepareRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ArtifactPrepareRequest>(create);
  static ArtifactPrepareRequest? _defaultInstance;

  @$pb.TagNumber(1)
  ArtifactBinding get artifact => $_getN(0);
  @$pb.TagNumber(1)
  set artifact(ArtifactBinding v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasArtifact() => $_has(0);
  @$pb.TagNumber(1)
  void clearArtifact() => clearField(1);
  @$pb.TagNumber(1)
  ArtifactBinding ensureArtifact() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get inputPath => $_getSZ(1);
  @$pb.TagNumber(2)
  set inputPath($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasInputPath() => $_has(1);
  @$pb.TagNumber(2)
  void clearInputPath() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get outputPath => $_getSZ(2);
  @$pb.TagNumber(3)
  set outputPath($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasOutputPath() => $_has(2);
  @$pb.TagNumber(3)
  void clearOutputPath() => clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.String> get trustedSigners => $_getList(3);
}

class ArtifactPrepareResponse extends $pb.GeneratedMessage {
  factory ArtifactPrepareResponse({
    ArtifactBinding? artifact,
    $core.String? producer,
    $core.String? converterVersion,
  }) {
    final $result = create();
    if (artifact != null) {
      $result.artifact = artifact;
    }
    if (producer != null) {
      $result.producer = producer;
    }
    if (converterVersion != null) {
      $result.converterVersion = converterVersion;
    }
    return $result;
  }
  ArtifactPrepareResponse._() : super();
  factory ArtifactPrepareResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory ArtifactPrepareResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'ArtifactPrepareResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<ArtifactBinding>(1, _omitFieldNames ? '' : 'artifact', subBuilder: ArtifactBinding.create)
    ..aOS(2, _omitFieldNames ? '' : 'producer')
    ..aOS(3, _omitFieldNames ? '' : 'converterVersion')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  ArtifactPrepareResponse clone() => ArtifactPrepareResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  ArtifactPrepareResponse copyWith(void Function(ArtifactPrepareResponse) updates) =>
      super.copyWith((message) => updates(message as ArtifactPrepareResponse)) as ArtifactPrepareResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ArtifactPrepareResponse create() => ArtifactPrepareResponse._();
  ArtifactPrepareResponse createEmptyInstance() => create();
  static $pb.PbList<ArtifactPrepareResponse> createRepeated() => $pb.PbList<ArtifactPrepareResponse>();
  @$core.pragma('dart2js:noInline')
  static ArtifactPrepareResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ArtifactPrepareResponse>(create);
  static ArtifactPrepareResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ArtifactBinding get artifact => $_getN(0);
  @$pb.TagNumber(1)
  set artifact(ArtifactBinding v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasArtifact() => $_has(0);
  @$pb.TagNumber(1)
  void clearArtifact() => clearField(1);
  @$pb.TagNumber(1)
  ArtifactBinding ensureArtifact() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get producer => $_getSZ(1);
  @$pb.TagNumber(2)
  set producer($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasProducer() => $_has(1);
  @$pb.TagNumber(2)
  void clearProducer() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get converterVersion => $_getSZ(2);
  @$pb.TagNumber(3)
  set converterVersion($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasConverterVersion() => $_has(2);
  @$pb.TagNumber(3)
  void clearConverterVersion() => clearField(3);
}

class PackageLoadRequest extends $pb.GeneratedMessage {
  factory PackageLoadRequest({
    ArtifactBinding? artifact,
    $core.String? path,
    SettingsPayload? settings,
  }) {
    final $result = create();
    if (artifact != null) {
      $result.artifact = artifact;
    }
    if (path != null) {
      $result.path = path;
    }
    if (settings != null) {
      $result.settings = settings;
    }
    return $result;
  }
  PackageLoadRequest._() : super();
  factory PackageLoadRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory PackageLoadRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'PackageLoadRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<ArtifactBinding>(1, _omitFieldNames ? '' : 'artifact', subBuilder: ArtifactBinding.create)
    ..aOS(2, _omitFieldNames ? '' : 'path')
    ..aOM<SettingsPayload>(3, _omitFieldNames ? '' : 'settings', subBuilder: SettingsPayload.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  PackageLoadRequest clone() => PackageLoadRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  PackageLoadRequest copyWith(void Function(PackageLoadRequest) updates) =>
      super.copyWith((message) => updates(message as PackageLoadRequest)) as PackageLoadRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PackageLoadRequest create() => PackageLoadRequest._();
  PackageLoadRequest createEmptyInstance() => create();
  static $pb.PbList<PackageLoadRequest> createRepeated() => $pb.PbList<PackageLoadRequest>();
  @$core.pragma('dart2js:noInline')
  static PackageLoadRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PackageLoadRequest>(create);
  static PackageLoadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  ArtifactBinding get artifact => $_getN(0);
  @$pb.TagNumber(1)
  set artifact(ArtifactBinding v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasArtifact() => $_has(0);
  @$pb.TagNumber(1)
  void clearArtifact() => clearField(1);
  @$pb.TagNumber(1)
  ArtifactBinding ensureArtifact() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get path => $_getSZ(1);
  @$pb.TagNumber(2)
  set path($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasPath() => $_has(1);
  @$pb.TagNumber(2)
  void clearPath() => clearField(2);

  @$pb.TagNumber(3)
  SettingsPayload get settings => $_getN(2);
  @$pb.TagNumber(3)
  set settings(SettingsPayload v) {
    setField(3, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasSettings() => $_has(2);
  @$pb.TagNumber(3)
  void clearSettings() => clearField(3);
  @$pb.TagNumber(3)
  SettingsPayload ensureSettings() => $_ensure(2);
}

class LoadedSource extends $pb.GeneratedMessage {
  factory LoadedSource({
    $core.String? sourceId,
    $core.String? name,
    $core.String? language,
    SourceCapabilities? capabilities,
  }) {
    final $result = create();
    if (sourceId != null) {
      $result.sourceId = sourceId;
    }
    if (name != null) {
      $result.name = name;
    }
    if (language != null) {
      $result.language = language;
    }
    if (capabilities != null) {
      $result.capabilities = capabilities;
    }
    return $result;
  }
  LoadedSource._() : super();
  factory LoadedSource.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory LoadedSource.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'LoadedSource',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sourceId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'language')
    ..aOM<SourceCapabilities>(4, _omitFieldNames ? '' : 'capabilities', subBuilder: SourceCapabilities.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  LoadedSource clone() => LoadedSource()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  LoadedSource copyWith(void Function(LoadedSource) updates) =>
      super.copyWith((message) => updates(message as LoadedSource)) as LoadedSource;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static LoadedSource create() => LoadedSource._();
  LoadedSource createEmptyInstance() => create();
  static $pb.PbList<LoadedSource> createRepeated() => $pb.PbList<LoadedSource>();
  @$core.pragma('dart2js:noInline')
  static LoadedSource getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LoadedSource>(create);
  static LoadedSource? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sourceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceId($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSourceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceId() => clearField(1);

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
  $core.String get language => $_getSZ(2);
  @$pb.TagNumber(3)
  set language($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasLanguage() => $_has(2);
  @$pb.TagNumber(3)
  void clearLanguage() => clearField(3);

  @$pb.TagNumber(4)
  SourceCapabilities get capabilities => $_getN(3);
  @$pb.TagNumber(4)
  set capabilities(SourceCapabilities v) {
    setField(4, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasCapabilities() => $_has(3);
  @$pb.TagNumber(4)
  void clearCapabilities() => clearField(4);
  @$pb.TagNumber(4)
  SourceCapabilities ensureCapabilities() => $_ensure(3);
}

class PackageLoadResponse extends $pb.GeneratedMessage {
  factory PackageLoadResponse({
    $core.Iterable<LoadedSource>? sources,
  }) {
    final $result = create();
    if (sources != null) {
      $result.sources.addAll(sources);
    }
    return $result;
  }
  PackageLoadResponse._() : super();
  factory PackageLoadResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory PackageLoadResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'PackageLoadResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..pc<LoadedSource>(1, _omitFieldNames ? '' : 'sources', $pb.PbFieldType.PM, subBuilder: LoadedSource.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  PackageLoadResponse clone() => PackageLoadResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  PackageLoadResponse copyWith(void Function(PackageLoadResponse) updates) =>
      super.copyWith((message) => updates(message as PackageLoadResponse)) as PackageLoadResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PackageLoadResponse create() => PackageLoadResponse._();
  PackageLoadResponse createEmptyInstance() => create();
  static $pb.PbList<PackageLoadResponse> createRepeated() => $pb.PbList<PackageLoadResponse>();
  @$core.pragma('dart2js:noInline')
  static PackageLoadResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PackageLoadResponse>(create);
  static PackageLoadResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<LoadedSource> get sources => $_getList(0);
}

class SettingsUpdateRequest extends $pb.GeneratedMessage {
  factory SettingsUpdateRequest({
    SettingsPayload? settings,
  }) {
    final $result = create();
    if (settings != null) {
      $result.settings = settings;
    }
    return $result;
  }
  SettingsUpdateRequest._() : super();
  factory SettingsUpdateRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SettingsUpdateRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SettingsUpdateRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<SettingsPayload>(1, _omitFieldNames ? '' : 'settings', subBuilder: SettingsPayload.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SettingsUpdateRequest clone() => SettingsUpdateRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SettingsUpdateRequest copyWith(void Function(SettingsUpdateRequest) updates) =>
      super.copyWith((message) => updates(message as SettingsUpdateRequest)) as SettingsUpdateRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SettingsUpdateRequest create() => SettingsUpdateRequest._();
  SettingsUpdateRequest createEmptyInstance() => create();
  static $pb.PbList<SettingsUpdateRequest> createRepeated() => $pb.PbList<SettingsUpdateRequest>();
  @$core.pragma('dart2js:noInline')
  static SettingsUpdateRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SettingsUpdateRequest>(create);
  static SettingsUpdateRequest? _defaultInstance;

  @$pb.TagNumber(1)
  SettingsPayload get settings => $_getN(0);
  @$pb.TagNumber(1)
  set settings(SettingsPayload v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSettings() => $_has(0);
  @$pb.TagNumber(1)
  void clearSettings() => clearField(1);
  @$pb.TagNumber(1)
  SettingsPayload ensureSettings() => $_ensure(0);
}

class SearchRequest extends $pb.GeneratedMessage {
  factory SearchRequest({
    SourceIdentity? source,
    $core.String? settingsRevision,
    $core.String? query,
    $core.String? cursor,
  }) {
    final $result = create();
    if (source != null) {
      $result.source = source;
    }
    if (settingsRevision != null) {
      $result.settingsRevision = settingsRevision;
    }
    if (query != null) {
      $result.query = query;
    }
    if (cursor != null) {
      $result.cursor = cursor;
    }
    return $result;
  }
  SearchRequest._() : super();
  factory SearchRequest.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SearchRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SearchRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<SourceIdentity>(1, _omitFieldNames ? '' : 'source', subBuilder: SourceIdentity.create)
    ..aOS(2, _omitFieldNames ? '' : 'settingsRevision')
    ..aOS(3, _omitFieldNames ? '' : 'query')
    ..aOS(4, _omitFieldNames ? '' : 'cursor')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SearchRequest clone() => SearchRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SearchRequest copyWith(void Function(SearchRequest) updates) =>
      super.copyWith((message) => updates(message as SearchRequest)) as SearchRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SearchRequest create() => SearchRequest._();
  SearchRequest createEmptyInstance() => create();
  static $pb.PbList<SearchRequest> createRepeated() => $pb.PbList<SearchRequest>();
  @$core.pragma('dart2js:noInline')
  static SearchRequest getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SearchRequest>(create);
  static SearchRequest? _defaultInstance;

  @$pb.TagNumber(1)
  SourceIdentity get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(SourceIdentity v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => clearField(1);
  @$pb.TagNumber(1)
  SourceIdentity ensureSource() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get settingsRevision => $_getSZ(1);
  @$pb.TagNumber(2)
  set settingsRevision($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasSettingsRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearSettingsRevision() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get query => $_getSZ(2);
  @$pb.TagNumber(3)
  set query($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasQuery() => $_has(2);
  @$pb.TagNumber(3)
  void clearQuery() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get cursor => $_getSZ(3);
  @$pb.TagNumber(4)
  set cursor($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasCursor() => $_has(3);
  @$pb.TagNumber(4)
  void clearCursor() => clearField(4);
}

class SearchHit extends $pb.GeneratedMessage {
  factory SearchHit({
    NativeMangaRef? ref,
    $core.String? title,
    $core.String? coverUrl,
    $core.Iterable<$core.String>? authors,
    $core.String? handle,
  }) {
    final $result = create();
    if (ref != null) {
      $result.ref = ref;
    }
    if (title != null) {
      $result.title = title;
    }
    if (coverUrl != null) {
      $result.coverUrl = coverUrl;
    }
    if (authors != null) {
      $result.authors.addAll(authors);
    }
    if (handle != null) {
      $result.handle = handle;
    }
    return $result;
  }
  SearchHit._() : super();
  factory SearchHit.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SearchHit.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SearchHit',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<NativeMangaRef>(1, _omitFieldNames ? '' : 'ref', subBuilder: NativeMangaRef.create)
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOS(3, _omitFieldNames ? '' : 'coverUrl')
    ..pPS(4, _omitFieldNames ? '' : 'authors')
    ..aOS(5, _omitFieldNames ? '' : 'handle')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SearchHit clone() => SearchHit()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SearchHit copyWith(void Function(SearchHit) updates) =>
      super.copyWith((message) => updates(message as SearchHit)) as SearchHit;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SearchHit create() => SearchHit._();
  SearchHit createEmptyInstance() => create();
  static $pb.PbList<SearchHit> createRepeated() => $pb.PbList<SearchHit>();
  @$core.pragma('dart2js:noInline')
  static SearchHit getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SearchHit>(create);
  static SearchHit? _defaultInstance;

  @$pb.TagNumber(1)
  NativeMangaRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(NativeMangaRef v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => clearField(1);
  @$pb.TagNumber(1)
  NativeMangaRef ensureRef() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get coverUrl => $_getSZ(2);
  @$pb.TagNumber(3)
  set coverUrl($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasCoverUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearCoverUrl() => clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.String> get authors => $_getList(3);

  @$pb.TagNumber(5)
  $core.String get handle => $_getSZ(4);
  @$pb.TagNumber(5)
  set handle($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasHandle() => $_has(4);
  @$pb.TagNumber(5)
  void clearHandle() => clearField(5);
}

class SearchResponse extends $pb.GeneratedMessage {
  factory SearchResponse({
    $core.Iterable<SearchHit>? hits,
    $core.String? nextCursor,
    $core.Iterable<$core.String>? warnings,
  }) {
    final $result = create();
    if (hits != null) {
      $result.hits.addAll(hits);
    }
    if (nextCursor != null) {
      $result.nextCursor = nextCursor;
    }
    if (warnings != null) {
      $result.warnings.addAll(warnings);
    }
    return $result;
  }
  SearchResponse._() : super();
  factory SearchResponse.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory SearchResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'SearchResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..pc<SearchHit>(1, _omitFieldNames ? '' : 'hits', $pb.PbFieldType.PM, subBuilder: SearchHit.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextCursor')
    ..pPS(3, _omitFieldNames ? '' : 'warnings')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  SearchResponse clone() => SearchResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  SearchResponse copyWith(void Function(SearchResponse) updates) =>
      super.copyWith((message) => updates(message as SearchResponse)) as SearchResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SearchResponse create() => SearchResponse._();
  SearchResponse createEmptyInstance() => create();
  static $pb.PbList<SearchResponse> createRepeated() => $pb.PbList<SearchResponse>();
  @$core.pragma('dart2js:noInline')
  static SearchResponse getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SearchResponse>(create);
  static SearchResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<SearchHit> get hits => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get nextCursor => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextCursor($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasNextCursor() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextCursor() => clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.String> get warnings => $_getList(2);
}

class DetailsRequest extends $pb.GeneratedMessage {
  factory DetailsRequest({
    SourceIdentity? source,
    $core.String? settingsRevision,
    NativeMangaRef? ref,
    $core.String? handle,
  }) {
    final $result = create();
    if (source != null) {
      $result.source = source;
    }
    if (settingsRevision != null) {
      $result.settingsRevision = settingsRevision;
    }
    if (ref != null) {
      $result.ref = ref;
    }
    if (handle != null) {
      $result.handle = handle;
    }
    return $result;
  }
  DetailsRequest._() : super();
  factory DetailsRequest.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory DetailsRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'DetailsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<SourceIdentity>(1, _omitFieldNames ? '' : 'source', subBuilder: SourceIdentity.create)
    ..aOS(2, _omitFieldNames ? '' : 'settingsRevision')
    ..aOM<NativeMangaRef>(3, _omitFieldNames ? '' : 'ref', subBuilder: NativeMangaRef.create)
    ..aOS(4, _omitFieldNames ? '' : 'handle')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  DetailsRequest clone() => DetailsRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  DetailsRequest copyWith(void Function(DetailsRequest) updates) =>
      super.copyWith((message) => updates(message as DetailsRequest)) as DetailsRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DetailsRequest create() => DetailsRequest._();
  DetailsRequest createEmptyInstance() => create();
  static $pb.PbList<DetailsRequest> createRepeated() => $pb.PbList<DetailsRequest>();
  @$core.pragma('dart2js:noInline')
  static DetailsRequest getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DetailsRequest>(create);
  static DetailsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  SourceIdentity get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(SourceIdentity v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => clearField(1);
  @$pb.TagNumber(1)
  SourceIdentity ensureSource() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get settingsRevision => $_getSZ(1);
  @$pb.TagNumber(2)
  set settingsRevision($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasSettingsRevision() => $_has(1);
  @$pb.TagNumber(2)
  void clearSettingsRevision() => clearField(2);

  @$pb.TagNumber(3)
  NativeMangaRef get ref => $_getN(2);
  @$pb.TagNumber(3)
  set ref(NativeMangaRef v) {
    setField(3, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasRef() => $_has(2);
  @$pb.TagNumber(3)
  void clearRef() => clearField(3);
  @$pb.TagNumber(3)
  NativeMangaRef ensureRef() => $_ensure(2);

  @$pb.TagNumber(4)
  $core.String get handle => $_getSZ(3);
  @$pb.TagNumber(4)
  set handle($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasHandle() => $_has(3);
  @$pb.TagNumber(4)
  void clearHandle() => clearField(4);
}

class MangaTag extends $pb.GeneratedMessage {
  factory MangaTag({
    $core.String? id,
    $core.String? title,
  }) {
    final $result = create();
    if (id != null) {
      $result.id = id;
    }
    if (title != null) {
      $result.title = title;
    }
    return $result;
  }
  MangaTag._() : super();
  factory MangaTag.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory MangaTag.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'MangaTag',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  MangaTag clone() => MangaTag()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  MangaTag copyWith(void Function(MangaTag) updates) =>
      super.copyWith((message) => updates(message as MangaTag)) as MangaTag;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MangaTag create() => MangaTag._();
  MangaTag createEmptyInstance() => create();
  static $pb.PbList<MangaTag> createRepeated() => $pb.PbList<MangaTag>();
  @$core.pragma('dart2js:noInline')
  static MangaTag getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MangaTag>(create);
  static MangaTag? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => clearField(2);
}

class MangaTagGroup extends $pb.GeneratedMessage {
  factory MangaTagGroup({
    $core.String? id,
    $core.String? title,
    $core.Iterable<MangaTag>? tags,
  }) {
    final $result = create();
    if (id != null) {
      $result.id = id;
    }
    if (title != null) {
      $result.title = title;
    }
    if (tags != null) {
      $result.tags.addAll(tags);
    }
    return $result;
  }
  MangaTagGroup._() : super();
  factory MangaTagGroup.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory MangaTagGroup.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'MangaTagGroup',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..pc<MangaTag>(3, _omitFieldNames ? '' : 'tags', $pb.PbFieldType.PM, subBuilder: MangaTag.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  MangaTagGroup clone() => MangaTagGroup()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  MangaTagGroup copyWith(void Function(MangaTagGroup) updates) =>
      super.copyWith((message) => updates(message as MangaTagGroup)) as MangaTagGroup;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MangaTagGroup create() => MangaTagGroup._();
  MangaTagGroup createEmptyInstance() => create();
  static $pb.PbList<MangaTagGroup> createRepeated() => $pb.PbList<MangaTagGroup>();
  @$core.pragma('dart2js:noInline')
  static MangaTagGroup getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MangaTagGroup>(create);
  static MangaTagGroup? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => clearField(2);

  @$pb.TagNumber(3)
  $core.List<MangaTag> get tags => $_getList(2);
}

class MangaMetadata extends $pb.GeneratedMessage {
  factory MangaMetadata({
    $core.String? title,
    $core.Iterable<$core.String>? altTitles,
    $core.Iterable<$core.String>? authors,
    $core.Iterable<$core.String>? artists,
    $core.String? description,
    $core.Iterable<$core.String>? tags,
    $core.Iterable<MangaTagGroup>? tagGroups,
    $core.String? status,
    $core.String? contentRating,
    $core.String? url,
    $core.String? coverUrl,
  }) {
    final $result = create();
    if (title != null) {
      $result.title = title;
    }
    if (altTitles != null) {
      $result.altTitles.addAll(altTitles);
    }
    if (authors != null) {
      $result.authors.addAll(authors);
    }
    if (artists != null) {
      $result.artists.addAll(artists);
    }
    if (description != null) {
      $result.description = description;
    }
    if (tags != null) {
      $result.tags.addAll(tags);
    }
    if (tagGroups != null) {
      $result.tagGroups.addAll(tagGroups);
    }
    if (status != null) {
      $result.status = status;
    }
    if (contentRating != null) {
      $result.contentRating = contentRating;
    }
    if (url != null) {
      $result.url = url;
    }
    if (coverUrl != null) {
      $result.coverUrl = coverUrl;
    }
    return $result;
  }
  MangaMetadata._() : super();
  factory MangaMetadata.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory MangaMetadata.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'MangaMetadata',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'title')
    ..pPS(2, _omitFieldNames ? '' : 'altTitles')
    ..pPS(3, _omitFieldNames ? '' : 'authors')
    ..pPS(4, _omitFieldNames ? '' : 'artists')
    ..aOS(5, _omitFieldNames ? '' : 'description')
    ..pPS(6, _omitFieldNames ? '' : 'tags')
    ..pc<MangaTagGroup>(7, _omitFieldNames ? '' : 'tagGroups', $pb.PbFieldType.PM, subBuilder: MangaTagGroup.create)
    ..aOS(8, _omitFieldNames ? '' : 'status')
    ..aOS(9, _omitFieldNames ? '' : 'contentRating')
    ..aOS(10, _omitFieldNames ? '' : 'url')
    ..aOS(11, _omitFieldNames ? '' : 'coverUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  MangaMetadata clone() => MangaMetadata()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  MangaMetadata copyWith(void Function(MangaMetadata) updates) =>
      super.copyWith((message) => updates(message as MangaMetadata)) as MangaMetadata;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static MangaMetadata create() => MangaMetadata._();
  MangaMetadata createEmptyInstance() => create();
  static $pb.PbList<MangaMetadata> createRepeated() => $pb.PbList<MangaMetadata>();
  @$core.pragma('dart2js:noInline')
  static MangaMetadata getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MangaMetadata>(create);
  static MangaMetadata? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get title => $_getSZ(0);
  @$pb.TagNumber(1)
  set title($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasTitle() => $_has(0);
  @$pb.TagNumber(1)
  void clearTitle() => clearField(1);

  @$pb.TagNumber(2)
  $core.List<$core.String> get altTitles => $_getList(1);

  @$pb.TagNumber(3)
  $core.List<$core.String> get authors => $_getList(2);

  @$pb.TagNumber(4)
  $core.List<$core.String> get artists => $_getList(3);

  @$pb.TagNumber(5)
  $core.String get description => $_getSZ(4);
  @$pb.TagNumber(5)
  set description($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasDescription() => $_has(4);
  @$pb.TagNumber(5)
  void clearDescription() => clearField(5);

  @$pb.TagNumber(6)
  $core.List<$core.String> get tags => $_getList(5);

  @$pb.TagNumber(7)
  $core.List<MangaTagGroup> get tagGroups => $_getList(6);

  @$pb.TagNumber(8)
  $core.String get status => $_getSZ(7);
  @$pb.TagNumber(8)
  set status($core.String v) {
    $_setString(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasStatus() => $_has(7);
  @$pb.TagNumber(8)
  void clearStatus() => clearField(8);

  @$pb.TagNumber(9)
  $core.String get contentRating => $_getSZ(8);
  @$pb.TagNumber(9)
  set contentRating($core.String v) {
    $_setString(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasContentRating() => $_has(8);
  @$pb.TagNumber(9)
  void clearContentRating() => clearField(9);

  @$pb.TagNumber(10)
  $core.String get url => $_getSZ(9);
  @$pb.TagNumber(10)
  set url($core.String v) {
    $_setString(9, v);
  }

  @$pb.TagNumber(10)
  $core.bool hasUrl() => $_has(9);
  @$pb.TagNumber(10)
  void clearUrl() => clearField(10);

  @$pb.TagNumber(11)
  $core.String get coverUrl => $_getSZ(10);
  @$pb.TagNumber(11)
  set coverUrl($core.String v) {
    $_setString(10, v);
  }

  @$pb.TagNumber(11)
  $core.bool hasCoverUrl() => $_has(10);
  @$pb.TagNumber(11)
  void clearCoverUrl() => clearField(11);
}

class NativeChapter extends $pb.GeneratedMessage {
  factory NativeChapter({
    $core.String? chapterId,
    $core.int? sourceOrder,
    $core.String? contextJson,
    $core.String? title,
    $core.double? chapterNumber,
    $core.double? volumeNumber,
    $core.Iterable<$core.String>? scanlators,
    $core.String? language,
    $core.String? dateUploaded,
    $core.String? url,
  }) {
    final $result = create();
    if (chapterId != null) {
      $result.chapterId = chapterId;
    }
    if (sourceOrder != null) {
      $result.sourceOrder = sourceOrder;
    }
    if (contextJson != null) {
      $result.contextJson = contextJson;
    }
    if (title != null) {
      $result.title = title;
    }
    if (chapterNumber != null) {
      $result.chapterNumber = chapterNumber;
    }
    if (volumeNumber != null) {
      $result.volumeNumber = volumeNumber;
    }
    if (scanlators != null) {
      $result.scanlators.addAll(scanlators);
    }
    if (language != null) {
      $result.language = language;
    }
    if (dateUploaded != null) {
      $result.dateUploaded = dateUploaded;
    }
    if (url != null) {
      $result.url = url;
    }
    return $result;
  }
  NativeChapter._() : super();
  factory NativeChapter.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory NativeChapter.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'NativeChapter',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'chapterId')
    ..a<$core.int>(2, _omitFieldNames ? '' : 'sourceOrder', $pb.PbFieldType.O3)
    ..aOS(3, _omitFieldNames ? '' : 'contextJson')
    ..aOS(4, _omitFieldNames ? '' : 'title')
    ..a<$core.double>(5, _omitFieldNames ? '' : 'chapterNumber', $pb.PbFieldType.OD)
    ..a<$core.double>(6, _omitFieldNames ? '' : 'volumeNumber', $pb.PbFieldType.OD)
    ..pPS(7, _omitFieldNames ? '' : 'scanlators')
    ..aOS(8, _omitFieldNames ? '' : 'language')
    ..aOS(9, _omitFieldNames ? '' : 'dateUploaded')
    ..aOS(10, _omitFieldNames ? '' : 'url')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  NativeChapter clone() => NativeChapter()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  NativeChapter copyWith(void Function(NativeChapter) updates) =>
      super.copyWith((message) => updates(message as NativeChapter)) as NativeChapter;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static NativeChapter create() => NativeChapter._();
  NativeChapter createEmptyInstance() => create();
  static $pb.PbList<NativeChapter> createRepeated() => $pb.PbList<NativeChapter>();
  @$core.pragma('dart2js:noInline')
  static NativeChapter getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<NativeChapter>(create);
  static NativeChapter? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get chapterId => $_getSZ(0);
  @$pb.TagNumber(1)
  set chapterId($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasChapterId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChapterId() => clearField(1);

  @$pb.TagNumber(2)
  $core.int get sourceOrder => $_getIZ(1);
  @$pb.TagNumber(2)
  set sourceOrder($core.int v) {
    $_setSignedInt32(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasSourceOrder() => $_has(1);
  @$pb.TagNumber(2)
  void clearSourceOrder() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get contextJson => $_getSZ(2);
  @$pb.TagNumber(3)
  set contextJson($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasContextJson() => $_has(2);
  @$pb.TagNumber(3)
  void clearContextJson() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get title => $_getSZ(3);
  @$pb.TagNumber(4)
  set title($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasTitle() => $_has(3);
  @$pb.TagNumber(4)
  void clearTitle() => clearField(4);

  @$pb.TagNumber(5)
  $core.double get chapterNumber => $_getN(4);
  @$pb.TagNumber(5)
  set chapterNumber($core.double v) {
    $_setDouble(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasChapterNumber() => $_has(4);
  @$pb.TagNumber(5)
  void clearChapterNumber() => clearField(5);

  @$pb.TagNumber(6)
  $core.double get volumeNumber => $_getN(5);
  @$pb.TagNumber(6)
  set volumeNumber($core.double v) {
    $_setDouble(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasVolumeNumber() => $_has(5);
  @$pb.TagNumber(6)
  void clearVolumeNumber() => clearField(6);

  @$pb.TagNumber(7)
  $core.List<$core.String> get scanlators => $_getList(6);

  @$pb.TagNumber(8)
  $core.String get language => $_getSZ(7);
  @$pb.TagNumber(8)
  set language($core.String v) {
    $_setString(7, v);
  }

  @$pb.TagNumber(8)
  $core.bool hasLanguage() => $_has(7);
  @$pb.TagNumber(8)
  void clearLanguage() => clearField(8);

  @$pb.TagNumber(9)
  $core.String get dateUploaded => $_getSZ(8);
  @$pb.TagNumber(9)
  set dateUploaded($core.String v) {
    $_setString(8, v);
  }

  @$pb.TagNumber(9)
  $core.bool hasDateUploaded() => $_has(8);
  @$pb.TagNumber(9)
  void clearDateUploaded() => clearField(9);

  @$pb.TagNumber(10)
  $core.String get url => $_getSZ(9);
  @$pb.TagNumber(10)
  set url($core.String v) {
    $_setString(9, v);
  }

  @$pb.TagNumber(10)
  $core.bool hasUrl() => $_has(9);
  @$pb.TagNumber(10)
  void clearUrl() => clearField(10);
}

class DetailsResponse extends $pb.GeneratedMessage {
  factory DetailsResponse({
    MangaMetadata? metadata,
    $core.Iterable<NativeChapter>? chapters,
  }) {
    final $result = create();
    if (metadata != null) {
      $result.metadata = metadata;
    }
    if (chapters != null) {
      $result.chapters.addAll(chapters);
    }
    return $result;
  }
  DetailsResponse._() : super();
  factory DetailsResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory DetailsResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'DetailsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<MangaMetadata>(1, _omitFieldNames ? '' : 'metadata', subBuilder: MangaMetadata.create)
    ..pc<NativeChapter>(2, _omitFieldNames ? '' : 'chapters', $pb.PbFieldType.PM, subBuilder: NativeChapter.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  DetailsResponse clone() => DetailsResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  DetailsResponse copyWith(void Function(DetailsResponse) updates) =>
      super.copyWith((message) => updates(message as DetailsResponse)) as DetailsResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DetailsResponse create() => DetailsResponse._();
  DetailsResponse createEmptyInstance() => create();
  static $pb.PbList<DetailsResponse> createRepeated() => $pb.PbList<DetailsResponse>();
  @$core.pragma('dart2js:noInline')
  static DetailsResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DetailsResponse>(create);
  static DetailsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  MangaMetadata get metadata => $_getN(0);
  @$pb.TagNumber(1)
  set metadata(MangaMetadata v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasMetadata() => $_has(0);
  @$pb.TagNumber(1)
  void clearMetadata() => clearField(1);
  @$pb.TagNumber(1)
  MangaMetadata ensureMetadata() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.List<NativeChapter> get chapters => $_getList(1);
}

class DisposeRequest extends $pb.GeneratedMessage {
  factory DisposeRequest({
    SourceIdentity? source,
    $core.Iterable<$core.String>? handles,
    $core.bool? hasHandles,
  }) {
    final $result = create();
    if (source != null) {
      $result.source = source;
    }
    if (handles != null) {
      $result.handles.addAll(handles);
    }
    if (hasHandles != null) {
      $result.hasHandles = hasHandles;
    }
    return $result;
  }
  DisposeRequest._() : super();
  factory DisposeRequest.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory DisposeRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'DisposeRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOM<SourceIdentity>(1, _omitFieldNames ? '' : 'source', subBuilder: SourceIdentity.create)
    ..pPS(2, _omitFieldNames ? '' : 'handles')
    ..aOB(3, _omitFieldNames ? '' : 'hasHandles')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  DisposeRequest clone() => DisposeRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  DisposeRequest copyWith(void Function(DisposeRequest) updates) =>
      super.copyWith((message) => updates(message as DisposeRequest)) as DisposeRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DisposeRequest create() => DisposeRequest._();
  DisposeRequest createEmptyInstance() => create();
  static $pb.PbList<DisposeRequest> createRepeated() => $pb.PbList<DisposeRequest>();
  @$core.pragma('dart2js:noInline')
  static DisposeRequest getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DisposeRequest>(create);
  static DisposeRequest? _defaultInstance;

  @$pb.TagNumber(1)
  SourceIdentity get source => $_getN(0);
  @$pb.TagNumber(1)
  set source(SourceIdentity v) {
    setField(1, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => clearField(1);
  @$pb.TagNumber(1)
  SourceIdentity ensureSource() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.List<$core.String> get handles => $_getList(1);

  @$pb.TagNumber(3)
  $core.bool get hasHandles => $_getBF(2);
  @$pb.TagNumber(3)
  set hasHandles($core.bool v) {
    $_setBool(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasHasHandles() => $_has(2);
  @$pb.TagNumber(3)
  void clearHasHandles() => clearField(3);
}

class BrowserCookie extends $pb.GeneratedMessage {
  factory BrowserCookie({
    $core.String? name,
    $core.String? value,
    $core.String? domain,
    $core.String? path,
    $core.String? expires,
    $core.bool? secure,
    $core.bool? httpOnly,
  }) {
    final $result = create();
    if (name != null) {
      $result.name = name;
    }
    if (value != null) {
      $result.value = value;
    }
    if (domain != null) {
      $result.domain = domain;
    }
    if (path != null) {
      $result.path = path;
    }
    if (expires != null) {
      $result.expires = expires;
    }
    if (secure != null) {
      $result.secure = secure;
    }
    if (httpOnly != null) {
      $result.httpOnly = httpOnly;
    }
    return $result;
  }
  BrowserCookie._() : super();
  factory BrowserCookie.fromBuffer($core.List<$core.int> i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory BrowserCookie.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'BrowserCookie',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOS(2, _omitFieldNames ? '' : 'value')
    ..aOS(3, _omitFieldNames ? '' : 'domain')
    ..aOS(4, _omitFieldNames ? '' : 'path')
    ..aOS(5, _omitFieldNames ? '' : 'expires')
    ..aOB(6, _omitFieldNames ? '' : 'secure')
    ..aOB(7, _omitFieldNames ? '' : 'httpOnly')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  BrowserCookie clone() => BrowserCookie()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  BrowserCookie copyWith(void Function(BrowserCookie) updates) =>
      super.copyWith((message) => updates(message as BrowserCookie)) as BrowserCookie;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static BrowserCookie create() => BrowserCookie._();
  BrowserCookie createEmptyInstance() => create();
  static $pb.PbList<BrowserCookie> createRepeated() => $pb.PbList<BrowserCookie>();
  @$core.pragma('dart2js:noInline')
  static BrowserCookie getDefault() => _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BrowserCookie>(create);
  static BrowserCookie? _defaultInstance;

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
  $core.String get value => $_getSZ(1);
  @$pb.TagNumber(2)
  set value($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get domain => $_getSZ(2);
  @$pb.TagNumber(3)
  set domain($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasDomain() => $_has(2);
  @$pb.TagNumber(3)
  void clearDomain() => clearField(3);

  @$pb.TagNumber(4)
  $core.String get path => $_getSZ(3);
  @$pb.TagNumber(4)
  set path($core.String v) {
    $_setString(3, v);
  }

  @$pb.TagNumber(4)
  $core.bool hasPath() => $_has(3);
  @$pb.TagNumber(4)
  void clearPath() => clearField(4);

  @$pb.TagNumber(5)
  $core.String get expires => $_getSZ(4);
  @$pb.TagNumber(5)
  set expires($core.String v) {
    $_setString(4, v);
  }

  @$pb.TagNumber(5)
  $core.bool hasExpires() => $_has(4);
  @$pb.TagNumber(5)
  void clearExpires() => clearField(5);

  @$pb.TagNumber(6)
  $core.bool get secure => $_getBF(5);
  @$pb.TagNumber(6)
  set secure($core.bool v) {
    $_setBool(5, v);
  }

  @$pb.TagNumber(6)
  $core.bool hasSecure() => $_has(5);
  @$pb.TagNumber(6)
  void clearSecure() => clearField(6);

  @$pb.TagNumber(7)
  $core.bool get httpOnly => $_getBF(6);
  @$pb.TagNumber(7)
  set httpOnly($core.bool v) {
    $_setBool(6, v);
  }

  @$pb.TagNumber(7)
  $core.bool hasHttpOnly() => $_has(6);
  @$pb.TagNumber(7)
  void clearHttpOnly() => clearField(7);
}

class HostBrowserOpenRequest extends $pb.GeneratedMessage {
  factory HostBrowserOpenRequest({
    $core.String? sourceId,
    $core.String? userAgent,
  }) {
    final $result = create();
    if (sourceId != null) {
      $result.sourceId = sourceId;
    }
    if (userAgent != null) {
      $result.userAgent = userAgent;
    }
    return $result;
  }
  HostBrowserOpenRequest._() : super();
  factory HostBrowserOpenRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserOpenRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserOpenRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sourceId')
    ..aOS(2, _omitFieldNames ? '' : 'userAgent')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserOpenRequest clone() => HostBrowserOpenRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserOpenRequest copyWith(void Function(HostBrowserOpenRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserOpenRequest)) as HostBrowserOpenRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserOpenRequest create() => HostBrowserOpenRequest._();
  HostBrowserOpenRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserOpenRequest> createRepeated() => $pb.PbList<HostBrowserOpenRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserOpenRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserOpenRequest>(create);
  static HostBrowserOpenRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sourceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceId($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSourceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceId() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get userAgent => $_getSZ(1);
  @$pb.TagNumber(2)
  set userAgent($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasUserAgent() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserAgent() => clearField(2);
}

class HostBrowserOpenResponse extends $pb.GeneratedMessage {
  factory HostBrowserOpenResponse({
    $core.String? session,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    return $result;
  }
  HostBrowserOpenResponse._() : super();
  factory HostBrowserOpenResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserOpenResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserOpenResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserOpenResponse clone() => HostBrowserOpenResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserOpenResponse copyWith(void Function(HostBrowserOpenResponse) updates) =>
      super.copyWith((message) => updates(message as HostBrowserOpenResponse)) as HostBrowserOpenResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserOpenResponse create() => HostBrowserOpenResponse._();
  HostBrowserOpenResponse createEmptyInstance() => create();
  static $pb.PbList<HostBrowserOpenResponse> createRepeated() => $pb.PbList<HostBrowserOpenResponse>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserOpenResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserOpenResponse>(create);
  static HostBrowserOpenResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);
}

class HostBrowserLoadRequest extends $pb.GeneratedMessage {
  factory HostBrowserLoadRequest({
    $core.String? session,
    $core.String? url,
    $core.Map<$core.String, $core.String>? headers,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (url != null) {
      $result.url = url;
    }
    if (headers != null) {
      $result.headers.addAll(headers);
    }
    return $result;
  }
  HostBrowserLoadRequest._() : super();
  factory HostBrowserLoadRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserLoadRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserLoadRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'url')
    ..m<$core.String, $core.String>(3, _omitFieldNames ? '' : 'headers',
        entryClassName: 'HostBrowserLoadRequest.HeadersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('mangabackup.rpc.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserLoadRequest clone() => HostBrowserLoadRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserLoadRequest copyWith(void Function(HostBrowserLoadRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserLoadRequest)) as HostBrowserLoadRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserLoadRequest create() => HostBrowserLoadRequest._();
  HostBrowserLoadRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserLoadRequest> createRepeated() => $pb.PbList<HostBrowserLoadRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserLoadRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserLoadRequest>(create);
  static HostBrowserLoadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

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
  $core.Map<$core.String, $core.String> get headers => $_getMap(2);
}

class HostBrowserLoadDataRequest extends $pb.GeneratedMessage {
  factory HostBrowserLoadDataRequest({
    $core.String? session,
    $core.String? html,
    $core.String? baseUrl,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (html != null) {
      $result.html = html;
    }
    if (baseUrl != null) {
      $result.baseUrl = baseUrl;
    }
    return $result;
  }
  HostBrowserLoadDataRequest._() : super();
  factory HostBrowserLoadDataRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserLoadDataRequest.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserLoadDataRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'html')
    ..aOS(3, _omitFieldNames ? '' : 'baseUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserLoadDataRequest clone() => HostBrowserLoadDataRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserLoadDataRequest copyWith(void Function(HostBrowserLoadDataRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserLoadDataRequest)) as HostBrowserLoadDataRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserLoadDataRequest create() => HostBrowserLoadDataRequest._();
  HostBrowserLoadDataRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserLoadDataRequest> createRepeated() => $pb.PbList<HostBrowserLoadDataRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserLoadDataRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserLoadDataRequest>(create);
  static HostBrowserLoadDataRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get html => $_getSZ(1);
  @$pb.TagNumber(2)
  set html($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasHtml() => $_has(1);
  @$pb.TagNumber(2)
  void clearHtml() => clearField(2);

  @$pb.TagNumber(3)
  $core.String get baseUrl => $_getSZ(2);
  @$pb.TagNumber(3)
  set baseUrl($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasBaseUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearBaseUrl() => clearField(3);
}

class HostBrowserPageResponse extends $pb.GeneratedMessage {
  factory HostBrowserPageResponse({
    $core.String? finalUrl,
    $core.int? status,
  }) {
    final $result = create();
    if (finalUrl != null) {
      $result.finalUrl = finalUrl;
    }
    if (status != null) {
      $result.status = status;
    }
    return $result;
  }
  HostBrowserPageResponse._() : super();
  factory HostBrowserPageResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserPageResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserPageResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'finalUrl')
    ..a<$core.int>(2, _omitFieldNames ? '' : 'status', $pb.PbFieldType.O3)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserPageResponse clone() => HostBrowserPageResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserPageResponse copyWith(void Function(HostBrowserPageResponse) updates) =>
      super.copyWith((message) => updates(message as HostBrowserPageResponse)) as HostBrowserPageResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserPageResponse create() => HostBrowserPageResponse._();
  HostBrowserPageResponse createEmptyInstance() => create();
  static $pb.PbList<HostBrowserPageResponse> createRepeated() => $pb.PbList<HostBrowserPageResponse>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserPageResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserPageResponse>(create);
  static HostBrowserPageResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get finalUrl => $_getSZ(0);
  @$pb.TagNumber(1)
  set finalUrl($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasFinalUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearFinalUrl() => clearField(1);

  @$pb.TagNumber(2)
  $core.int get status => $_getIZ(1);
  @$pb.TagNumber(2)
  set status($core.int v) {
    $_setSignedInt32(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => clearField(2);
}

class HostBrowserEvaluateRequest extends $pb.GeneratedMessage {
  factory HostBrowserEvaluateRequest({
    $core.String? session,
    $core.String? script,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (script != null) {
      $result.script = script;
    }
    return $result;
  }
  HostBrowserEvaluateRequest._() : super();
  factory HostBrowserEvaluateRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserEvaluateRequest.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserEvaluateRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'script')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserEvaluateRequest clone() => HostBrowserEvaluateRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserEvaluateRequest copyWith(void Function(HostBrowserEvaluateRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserEvaluateRequest)) as HostBrowserEvaluateRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserEvaluateRequest create() => HostBrowserEvaluateRequest._();
  HostBrowserEvaluateRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserEvaluateRequest> createRepeated() => $pb.PbList<HostBrowserEvaluateRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserEvaluateRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserEvaluateRequest>(create);
  static HostBrowserEvaluateRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get script => $_getSZ(1);
  @$pb.TagNumber(2)
  set script($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasScript() => $_has(1);
  @$pb.TagNumber(2)
  void clearScript() => clearField(2);
}

class HostBrowserEvaluateResponse extends $pb.GeneratedMessage {
  factory HostBrowserEvaluateResponse({
    $core.String? result,
    $core.String? scriptError,
  }) {
    final $result = create();
    if (result != null) {
      $result.result = result;
    }
    if (scriptError != null) {
      $result.scriptError = scriptError;
    }
    return $result;
  }
  HostBrowserEvaluateResponse._() : super();
  factory HostBrowserEvaluateResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserEvaluateResponse.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserEvaluateResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'result')
    ..aOS(2, _omitFieldNames ? '' : 'scriptError')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserEvaluateResponse clone() => HostBrowserEvaluateResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserEvaluateResponse copyWith(void Function(HostBrowserEvaluateResponse) updates) =>
      super.copyWith((message) => updates(message as HostBrowserEvaluateResponse)) as HostBrowserEvaluateResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserEvaluateResponse create() => HostBrowserEvaluateResponse._();
  HostBrowserEvaluateResponse createEmptyInstance() => create();
  static $pb.PbList<HostBrowserEvaluateResponse> createRepeated() => $pb.PbList<HostBrowserEvaluateResponse>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserEvaluateResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserEvaluateResponse>(create);
  static HostBrowserEvaluateResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get result => $_getSZ(0);
  @$pb.TagNumber(1)
  set result($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasResult() => $_has(0);
  @$pb.TagNumber(1)
  void clearResult() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get scriptError => $_getSZ(1);
  @$pb.TagNumber(2)
  set scriptError($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasScriptError() => $_has(1);
  @$pb.TagNumber(2)
  void clearScriptError() => clearField(2);
}

class HostBrowserSetMessageHandlerRequest extends $pb.GeneratedMessage {
  factory HostBrowserSetMessageHandlerRequest({
    $core.String? session,
    $core.String? name,
    $core.bool? enabled,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (name != null) {
      $result.name = name;
    }
    if (enabled != null) {
      $result.enabled = enabled;
    }
    return $result;
  }
  HostBrowserSetMessageHandlerRequest._() : super();
  factory HostBrowserSetMessageHandlerRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserSetMessageHandlerRequest.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserSetMessageHandlerRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOB(3, _omitFieldNames ? '' : 'enabled')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserSetMessageHandlerRequest clone() => HostBrowserSetMessageHandlerRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserSetMessageHandlerRequest copyWith(void Function(HostBrowserSetMessageHandlerRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserSetMessageHandlerRequest))
          as HostBrowserSetMessageHandlerRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserSetMessageHandlerRequest create() => HostBrowserSetMessageHandlerRequest._();
  HostBrowserSetMessageHandlerRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserSetMessageHandlerRequest> createRepeated() =>
      $pb.PbList<HostBrowserSetMessageHandlerRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserSetMessageHandlerRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserSetMessageHandlerRequest>(create);
  static HostBrowserSetMessageHandlerRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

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
  $core.bool get enabled => $_getBF(2);
  @$pb.TagNumber(3)
  set enabled($core.bool v) {
    $_setBool(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasEnabled() => $_has(2);
  @$pb.TagNumber(3)
  void clearEnabled() => clearField(3);
}

class HostBrowserGetCookiesRequest extends $pb.GeneratedMessage {
  factory HostBrowserGetCookiesRequest({
    $core.String? session,
    $core.String? url,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (url != null) {
      $result.url = url;
    }
    return $result;
  }
  HostBrowserGetCookiesRequest._() : super();
  factory HostBrowserGetCookiesRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserGetCookiesRequest.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserGetCookiesRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'url')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserGetCookiesRequest clone() => HostBrowserGetCookiesRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserGetCookiesRequest copyWith(void Function(HostBrowserGetCookiesRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserGetCookiesRequest)) as HostBrowserGetCookiesRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserGetCookiesRequest create() => HostBrowserGetCookiesRequest._();
  HostBrowserGetCookiesRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserGetCookiesRequest> createRepeated() => $pb.PbList<HostBrowserGetCookiesRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserGetCookiesRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserGetCookiesRequest>(create);
  static HostBrowserGetCookiesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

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
}

class HostBrowserCookiesResponse extends $pb.GeneratedMessage {
  factory HostBrowserCookiesResponse({
    $core.Iterable<BrowserCookie>? cookies,
  }) {
    final $result = create();
    if (cookies != null) {
      $result.cookies.addAll(cookies);
    }
    return $result;
  }
  HostBrowserCookiesResponse._() : super();
  factory HostBrowserCookiesResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserCookiesResponse.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserCookiesResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..pc<BrowserCookie>(1, _omitFieldNames ? '' : 'cookies', $pb.PbFieldType.PM, subBuilder: BrowserCookie.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserCookiesResponse clone() => HostBrowserCookiesResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserCookiesResponse copyWith(void Function(HostBrowserCookiesResponse) updates) =>
      super.copyWith((message) => updates(message as HostBrowserCookiesResponse)) as HostBrowserCookiesResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserCookiesResponse create() => HostBrowserCookiesResponse._();
  HostBrowserCookiesResponse createEmptyInstance() => create();
  static $pb.PbList<HostBrowserCookiesResponse> createRepeated() => $pb.PbList<HostBrowserCookiesResponse>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserCookiesResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserCookiesResponse>(create);
  static HostBrowserCookiesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<BrowserCookie> get cookies => $_getList(0);
}

class HostBrowserSetCookieRequest extends $pb.GeneratedMessage {
  factory HostBrowserSetCookieRequest({
    $core.String? session,
    $core.String? url,
    BrowserCookie? cookie,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (url != null) {
      $result.url = url;
    }
    if (cookie != null) {
      $result.cookie = cookie;
    }
    return $result;
  }
  HostBrowserSetCookieRequest._() : super();
  factory HostBrowserSetCookieRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserSetCookieRequest.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserSetCookieRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'url')
    ..aOM<BrowserCookie>(3, _omitFieldNames ? '' : 'cookie', subBuilder: BrowserCookie.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserSetCookieRequest clone() => HostBrowserSetCookieRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserSetCookieRequest copyWith(void Function(HostBrowserSetCookieRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserSetCookieRequest)) as HostBrowserSetCookieRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserSetCookieRequest create() => HostBrowserSetCookieRequest._();
  HostBrowserSetCookieRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserSetCookieRequest> createRepeated() => $pb.PbList<HostBrowserSetCookieRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserSetCookieRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserSetCookieRequest>(create);
  static HostBrowserSetCookieRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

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
  BrowserCookie get cookie => $_getN(2);
  @$pb.TagNumber(3)
  set cookie(BrowserCookie v) {
    setField(3, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasCookie() => $_has(2);
  @$pb.TagNumber(3)
  void clearCookie() => clearField(3);
  @$pb.TagNumber(3)
  BrowserCookie ensureCookie() => $_ensure(2);
}

class HostBrowserSetUserAgentRequest extends $pb.GeneratedMessage {
  factory HostBrowserSetUserAgentRequest({
    $core.String? session,
    $core.String? userAgent,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (userAgent != null) {
      $result.userAgent = userAgent;
    }
    return $result;
  }
  HostBrowserSetUserAgentRequest._() : super();
  factory HostBrowserSetUserAgentRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserSetUserAgentRequest.fromJson($core.String i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserSetUserAgentRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'userAgent')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserSetUserAgentRequest clone() => HostBrowserSetUserAgentRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserSetUserAgentRequest copyWith(void Function(HostBrowserSetUserAgentRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserSetUserAgentRequest)) as HostBrowserSetUserAgentRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserSetUserAgentRequest create() => HostBrowserSetUserAgentRequest._();
  HostBrowserSetUserAgentRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserSetUserAgentRequest> createRepeated() => $pb.PbList<HostBrowserSetUserAgentRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserSetUserAgentRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserSetUserAgentRequest>(create);
  static HostBrowserSetUserAgentRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

  @$pb.TagNumber(2)
  $core.String get userAgent => $_getSZ(1);
  @$pb.TagNumber(2)
  set userAgent($core.String v) {
    $_setString(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasUserAgent() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserAgent() => clearField(2);
}

class HostBrowserSessionRequest extends $pb.GeneratedMessage {
  factory HostBrowserSessionRequest({
    $core.String? session,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    return $result;
  }
  HostBrowserSessionRequest._() : super();
  factory HostBrowserSessionRequest.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserSessionRequest.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserSessionRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserSessionRequest clone() => HostBrowserSessionRequest()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserSessionRequest copyWith(void Function(HostBrowserSessionRequest) updates) =>
      super.copyWith((message) => updates(message as HostBrowserSessionRequest)) as HostBrowserSessionRequest;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserSessionRequest create() => HostBrowserSessionRequest._();
  HostBrowserSessionRequest createEmptyInstance() => create();
  static $pb.PbList<HostBrowserSessionRequest> createRepeated() => $pb.PbList<HostBrowserSessionRequest>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserSessionRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserSessionRequest>(create);
  static HostBrowserSessionRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);
}

class HostBrowserShowResponse extends $pb.GeneratedMessage {
  factory HostBrowserShowResponse({
    $core.String? outcome,
  }) {
    final $result = create();
    if (outcome != null) {
      $result.outcome = outcome;
    }
    return $result;
  }
  HostBrowserShowResponse._() : super();
  factory HostBrowserShowResponse.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserShowResponse.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserShowResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'outcome')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserShowResponse clone() => HostBrowserShowResponse()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserShowResponse copyWith(void Function(HostBrowserShowResponse) updates) =>
      super.copyWith((message) => updates(message as HostBrowserShowResponse)) as HostBrowserShowResponse;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserShowResponse create() => HostBrowserShowResponse._();
  HostBrowserShowResponse createEmptyInstance() => create();
  static $pb.PbList<HostBrowserShowResponse> createRepeated() => $pb.PbList<HostBrowserShowResponse>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserShowResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserShowResponse>(create);
  static HostBrowserShowResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get outcome => $_getSZ(0);
  @$pb.TagNumber(1)
  set outcome($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasOutcome() => $_has(0);
  @$pb.TagNumber(1)
  void clearOutcome() => clearField(1);
}

class HostBrowserMessageEvent extends $pb.GeneratedMessage {
  factory HostBrowserMessageEvent({
    $core.String? session,
    $core.String? name,
    $core.String? message,
  }) {
    final $result = create();
    if (session != null) {
      $result.session = session;
    }
    if (name != null) {
      $result.name = name;
    }
    if (message != null) {
      $result.message = message;
    }
    return $result;
  }
  HostBrowserMessageEvent._() : super();
  factory HostBrowserMessageEvent.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory HostBrowserMessageEvent.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'HostBrowserMessageEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'session')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'message')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  HostBrowserMessageEvent clone() => HostBrowserMessageEvent()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  HostBrowserMessageEvent copyWith(void Function(HostBrowserMessageEvent) updates) =>
      super.copyWith((message) => updates(message as HostBrowserMessageEvent)) as HostBrowserMessageEvent;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static HostBrowserMessageEvent create() => HostBrowserMessageEvent._();
  HostBrowserMessageEvent createEmptyInstance() => create();
  static $pb.PbList<HostBrowserMessageEvent> createRepeated() => $pb.PbList<HostBrowserMessageEvent>();
  @$core.pragma('dart2js:noInline')
  static HostBrowserMessageEvent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HostBrowserMessageEvent>(create);
  static HostBrowserMessageEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get session => $_getSZ(0);
  @$pb.TagNumber(1)
  set session($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasSession() => $_has(0);
  @$pb.TagNumber(1)
  void clearSession() => clearField(1);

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
  $core.String get message => $_getSZ(2);
  @$pb.TagNumber(3)
  set message($core.String v) {
    $_setString(2, v);
  }

  @$pb.TagNumber(3)
  $core.bool hasMessage() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessage() => clearField(3);
}

class InteractionStartedEvent extends $pb.GeneratedMessage {
  factory InteractionStartedEvent({
    $core.String? of,
    $fixnum.Int64? timeoutMs,
  }) {
    final $result = create();
    if (of != null) {
      $result.of = of;
    }
    if (timeoutMs != null) {
      $result.timeoutMs = timeoutMs;
    }
    return $result;
  }
  InteractionStartedEvent._() : super();
  factory InteractionStartedEvent.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory InteractionStartedEvent.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'InteractionStartedEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'of')
    ..aInt64(2, _omitFieldNames ? '' : 'timeoutMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  InteractionStartedEvent clone() => InteractionStartedEvent()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  InteractionStartedEvent copyWith(void Function(InteractionStartedEvent) updates) =>
      super.copyWith((message) => updates(message as InteractionStartedEvent)) as InteractionStartedEvent;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static InteractionStartedEvent create() => InteractionStartedEvent._();
  InteractionStartedEvent createEmptyInstance() => create();
  static $pb.PbList<InteractionStartedEvent> createRepeated() => $pb.PbList<InteractionStartedEvent>();
  @$core.pragma('dart2js:noInline')
  static InteractionStartedEvent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<InteractionStartedEvent>(create);
  static InteractionStartedEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get of => $_getSZ(0);
  @$pb.TagNumber(1)
  set of($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasOf() => $_has(0);
  @$pb.TagNumber(1)
  void clearOf() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get timeoutMs => $_getI64(1);
  @$pb.TagNumber(2)
  set timeoutMs($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasTimeoutMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearTimeoutMs() => clearField(2);
}

class InteractionEndedEvent extends $pb.GeneratedMessage {
  factory InteractionEndedEvent({
    $core.String? of,
    $fixnum.Int64? pausedMs,
  }) {
    final $result = create();
    if (of != null) {
      $result.of = of;
    }
    if (pausedMs != null) {
      $result.pausedMs = pausedMs;
    }
    return $result;
  }
  InteractionEndedEvent._() : super();
  factory InteractionEndedEvent.fromBuffer($core.List<$core.int> i,
          [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(i, r);
  factory InteractionEndedEvent.fromJson($core.String i, [$pb.ExtensionRegistry r = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(i, r);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(_omitMessageNames ? '' : 'InteractionEndedEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mangabackup.rpc.v1'), createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'of')
    ..aInt64(2, _omitFieldNames ? '' : 'pausedMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.deepCopy] instead. '
      'Will be removed in next major version')
  InteractionEndedEvent clone() => InteractionEndedEvent()..mergeFromMessage(this);
  @$core.Deprecated('Using this can add significant overhead to your binary. '
      'Use [GeneratedMessageGenericExtensions.rebuild] instead. '
      'Will be removed in next major version')
  InteractionEndedEvent copyWith(void Function(InteractionEndedEvent) updates) =>
      super.copyWith((message) => updates(message as InteractionEndedEvent)) as InteractionEndedEvent;

  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static InteractionEndedEvent create() => InteractionEndedEvent._();
  InteractionEndedEvent createEmptyInstance() => create();
  static $pb.PbList<InteractionEndedEvent> createRepeated() => $pb.PbList<InteractionEndedEvent>();
  @$core.pragma('dart2js:noInline')
  static InteractionEndedEvent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<InteractionEndedEvent>(create);
  static InteractionEndedEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get of => $_getSZ(0);
  @$pb.TagNumber(1)
  set of($core.String v) {
    $_setString(0, v);
  }

  @$pb.TagNumber(1)
  $core.bool hasOf() => $_has(0);
  @$pb.TagNumber(1)
  void clearOf() => clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get pausedMs => $_getI64(1);
  @$pb.TagNumber(2)
  set pausedMs($fixnum.Int64 v) {
    $_setInt64(1, v);
  }

  @$pb.TagNumber(2)
  $core.bool hasPausedMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearPausedMs() => clearField(2);
}

const _omitFieldNames = $core.bool.fromEnvironment('protobuf.omit_field_names');
const _omitMessageNames = $core.bool.fromEnvironment('protobuf.omit_message_names');
