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

import 'package:protobuf/protobuf.dart' as $pb;

class FrameType extends $pb.ProtobufEnum {
  static const FrameType FRAME_TYPE_UNSPECIFIED = FrameType._(0, _omitEnumNames ? '' : 'FRAME_TYPE_UNSPECIFIED');
  static const FrameType FRAME_TYPE_REQ = FrameType._(1, _omitEnumNames ? '' : 'FRAME_TYPE_REQ');
  static const FrameType FRAME_TYPE_RES = FrameType._(2, _omitEnumNames ? '' : 'FRAME_TYPE_RES');
  static const FrameType FRAME_TYPE_CANCEL = FrameType._(3, _omitEnumNames ? '' : 'FRAME_TYPE_CANCEL');
  static const FrameType FRAME_TYPE_RREQ = FrameType._(4, _omitEnumNames ? '' : 'FRAME_TYPE_RREQ');
  static const FrameType FRAME_TYPE_RRES = FrameType._(5, _omitEnumNames ? '' : 'FRAME_TYPE_RRES');
  static const FrameType FRAME_TYPE_EVENT = FrameType._(6, _omitEnumNames ? '' : 'FRAME_TYPE_EVENT');

  static const $core.List<FrameType> values = <FrameType>[
    FRAME_TYPE_UNSPECIFIED,
    FRAME_TYPE_REQ,
    FRAME_TYPE_RES,
    FRAME_TYPE_CANCEL,
    FRAME_TYPE_RREQ,
    FRAME_TYPE_RRES,
    FRAME_TYPE_EVENT,
  ];

  static final $core.Map<$core.int, FrameType> _byValue = $pb.ProtobufEnum.initByValue(values);
  static FrameType? valueOf($core.int value) => _byValue[value];

  const FrameType._($core.int v, $core.String n) : super(v, n);
}

const _omitEnumNames = $core.bool.fromEnvironment('protobuf.omit_enum_names');
