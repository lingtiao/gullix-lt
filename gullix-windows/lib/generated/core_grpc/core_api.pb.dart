// This is a generated file - do not edit.
//
// Generated from core_grpc/core_api.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

class InfoDTO extends $pb.GeneratedMessage {
  factory InfoDTO({
    $core.String? name,
    $core.String? status,
    $core.String? masterName,
    $core.String? addr,
    $core.String? tunAddr,
    $core.String? connectTime,
    $core.String? activeTime,
    $core.int? forwardNum,
    $core.String? publicKey,
    $core.String? delay,
    $core.String? relayPublicKey,
  }) {
    final result = InfoDTO._();
    if (name != null) result.name = name;
    if (status != null) result.status = status;
    if (masterName != null) result.masterName = masterName;
    if (addr != null) result.addr = addr;
    if (tunAddr != null) result.tunAddr = tunAddr;
    if (connectTime != null) result.connectTime = connectTime;
    if (activeTime != null) result.activeTime = activeTime;
    if (forwardNum != null) result.forwardNum = forwardNum;
    if (publicKey != null) result.publicKey = publicKey;
    if (delay != null) result.delay = delay;
    if (relayPublicKey != null) result.relayPublicKey = relayPublicKey;
    return result;
  }

  InfoDTO._();

  factory InfoDTO.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InfoDTO()..mergeFromBuffer(data, registry);
  factory InfoDTO.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InfoDTO()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'InfoDTO',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: InfoDTO.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..aOS(2, _omitFieldNames ? '' : 'Status', protoName: 'Status')
    ..aOS(3, _omitFieldNames ? '' : 'MasterName', protoName: 'MasterName')
    ..aOS(4, _omitFieldNames ? '' : 'Addr', protoName: 'Addr')
    ..aOS(5, _omitFieldNames ? '' : 'TunAddr', protoName: 'TunAddr')
    ..aOS(6, _omitFieldNames ? '' : 'ConnectTime', protoName: 'ConnectTime')
    ..aOS(7, _omitFieldNames ? '' : 'ActiveTime', protoName: 'ActiveTime')
    ..aI(8, _omitFieldNames ? '' : 'ForwardNum', protoName: 'ForwardNum')
    ..aOS(9, _omitFieldNames ? '' : 'PublicKey', protoName: 'PublicKey')
    ..aOS(10, _omitFieldNames ? '' : 'Delay', protoName: 'Delay')
    ..aOS(11, _omitFieldNames ? '' : 'RelayPublicKey',
        protoName: 'RelayPublicKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InfoDTO clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InfoDTO copyWith(void Function(InfoDTO) updates) =>
      super.copyWith((message) => updates(message as InfoDTO)) as InfoDTO;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use InfoDTO() / InfoDTO.new instead')
  static InfoDTO create() => InfoDTO._();
  static $pb.GeneratedMessage $_createMessage() => InfoDTO._();
  @$core.override
  InfoDTO createEmptyInstance() => InfoDTO._();
  @$core.pragma('dart2js:noInline')
  static InfoDTO getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<InfoDTO>(InfoDTO.$_createMessage);
  static InfoDTO? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get status => $_getSZ(1);
  @$pb.TagNumber(2)
  set status($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStatus() => $_has(1);
  @$pb.TagNumber(2)
  void clearStatus() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get masterName => $_getSZ(2);
  @$pb.TagNumber(3)
  set masterName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMasterName() => $_has(2);
  @$pb.TagNumber(3)
  void clearMasterName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get addr => $_getSZ(3);
  @$pb.TagNumber(4)
  set addr($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAddr() => $_has(3);
  @$pb.TagNumber(4)
  void clearAddr() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get tunAddr => $_getSZ(4);
  @$pb.TagNumber(5)
  set tunAddr($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTunAddr() => $_has(4);
  @$pb.TagNumber(5)
  void clearTunAddr() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get connectTime => $_getSZ(5);
  @$pb.TagNumber(6)
  set connectTime($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasConnectTime() => $_has(5);
  @$pb.TagNumber(6)
  void clearConnectTime() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get activeTime => $_getSZ(6);
  @$pb.TagNumber(7)
  set activeTime($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasActiveTime() => $_has(6);
  @$pb.TagNumber(7)
  void clearActiveTime() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get forwardNum => $_getIZ(7);
  @$pb.TagNumber(8)
  set forwardNum($core.int value) => $_setSignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasForwardNum() => $_has(7);
  @$pb.TagNumber(8)
  void clearForwardNum() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get publicKey => $_getSZ(8);
  @$pb.TagNumber(9)
  set publicKey($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasPublicKey() => $_has(8);
  @$pb.TagNumber(9)
  void clearPublicKey() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.String get delay => $_getSZ(9);
  @$pb.TagNumber(10)
  set delay($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasDelay() => $_has(9);
  @$pb.TagNumber(10)
  void clearDelay() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get relayPublicKey => $_getSZ(10);
  @$pb.TagNumber(11)
  set relayPublicKey($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasRelayPublicKey() => $_has(10);
  @$pb.TagNumber(11)
  void clearRelayPublicKey() => $_clearField(11);
}

class ForwardDTO extends $pb.GeneratedMessage {
  factory ForwardDTO({
    $core.String? name,
    $core.String? notice,
    $core.bool? master,
    $core.String? targetName,
    $core.String? lAddr,
    $core.String? rAddr,
    $core.String? proto,
    $core.String? targetPublicKey,
  }) {
    final result = ForwardDTO._();
    if (name != null) result.name = name;
    if (notice != null) result.notice = notice;
    if (master != null) result.master = master;
    if (targetName != null) result.targetName = targetName;
    if (lAddr != null) result.lAddr = lAddr;
    if (rAddr != null) result.rAddr = rAddr;
    if (proto != null) result.proto = proto;
    if (targetPublicKey != null) result.targetPublicKey = targetPublicKey;
    return result;
  }

  ForwardDTO._();

  factory ForwardDTO.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ForwardDTO()..mergeFromBuffer(data, registry);
  factory ForwardDTO.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ForwardDTO()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ForwardDTO',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: ForwardDTO.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..aOS(2, _omitFieldNames ? '' : 'Notice', protoName: 'Notice')
    ..aOB(3, _omitFieldNames ? '' : 'Master', protoName: 'Master')
    ..aOS(4, _omitFieldNames ? '' : 'TargetName', protoName: 'TargetName')
    ..aOS(5, _omitFieldNames ? '' : 'LAddr', protoName: 'LAddr')
    ..aOS(6, _omitFieldNames ? '' : 'RAddr', protoName: 'RAddr')
    ..aOS(7, _omitFieldNames ? '' : 'Proto', protoName: 'Proto')
    ..aOS(8, _omitFieldNames ? '' : 'TargetPublicKey',
        protoName: 'TargetPublicKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ForwardDTO clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ForwardDTO copyWith(void Function(ForwardDTO) updates) =>
      super.copyWith((message) => updates(message as ForwardDTO)) as ForwardDTO;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ForwardDTO() / ForwardDTO.new instead')
  static ForwardDTO create() => ForwardDTO._();
  static $pb.GeneratedMessage $_createMessage() => ForwardDTO._();
  @$core.override
  ForwardDTO createEmptyInstance() => ForwardDTO._();
  @$core.pragma('dart2js:noInline')
  static ForwardDTO getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ForwardDTO>(ForwardDTO.$_createMessage);
  static ForwardDTO? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get notice => $_getSZ(1);
  @$pb.TagNumber(2)
  set notice($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNotice() => $_has(1);
  @$pb.TagNumber(2)
  void clearNotice() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get master => $_getBF(2);
  @$pb.TagNumber(3)
  set master($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMaster() => $_has(2);
  @$pb.TagNumber(3)
  void clearMaster() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get targetName => $_getSZ(3);
  @$pb.TagNumber(4)
  set targetName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTargetName() => $_has(3);
  @$pb.TagNumber(4)
  void clearTargetName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get lAddr => $_getSZ(4);
  @$pb.TagNumber(5)
  set lAddr($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLAddr() => $_has(4);
  @$pb.TagNumber(5)
  void clearLAddr() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get rAddr => $_getSZ(5);
  @$pb.TagNumber(6)
  set rAddr($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRAddr() => $_has(5);
  @$pb.TagNumber(6)
  void clearRAddr() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get proto => $_getSZ(6);
  @$pb.TagNumber(7)
  set proto($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasProto() => $_has(6);
  @$pb.TagNumber(7)
  void clearProto() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get targetPublicKey => $_getSZ(7);
  @$pb.TagNumber(8)
  set targetPublicKey($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTargetPublicKey() => $_has(7);
  @$pb.TagNumber(8)
  void clearTargetPublicKey() => $_clearField(8);
}

class AppConfigDTO extends $pb.GeneratedMessage {
  factory AppConfigDTO({
    $core.String? publicKey,
    $core.String? passKey,
    $core.String? daemonAddr,
    $core.String? listenPort,
    $core.String? name,
    $core.bool? forwardOn,
    $core.String? forwardPath,
    $core.bool? tunOn,
    $core.bool? autoForward,
    $core.String? iPPool,
    $core.String? gateway,
    $core.bool? copyNetWork,
    $core.bool? firstTime,
    $core.bool? whiteListMode,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? whitelist,
  }) {
    final result = AppConfigDTO._();
    if (publicKey != null) result.publicKey = publicKey;
    if (passKey != null) result.passKey = passKey;
    if (daemonAddr != null) result.daemonAddr = daemonAddr;
    if (listenPort != null) result.listenPort = listenPort;
    if (name != null) result.name = name;
    if (forwardOn != null) result.forwardOn = forwardOn;
    if (forwardPath != null) result.forwardPath = forwardPath;
    if (tunOn != null) result.tunOn = tunOn;
    if (autoForward != null) result.autoForward = autoForward;
    if (iPPool != null) result.iPPool = iPPool;
    if (gateway != null) result.gateway = gateway;
    if (copyNetWork != null) result.copyNetWork = copyNetWork;
    if (firstTime != null) result.firstTime = firstTime;
    if (whiteListMode != null) result.whiteListMode = whiteListMode;
    if (whitelist != null) result.whitelist.addEntries(whitelist);
    return result;
  }

  AppConfigDTO._();

  factory AppConfigDTO.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AppConfigDTO()..mergeFromBuffer(data, registry);
  factory AppConfigDTO.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AppConfigDTO()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AppConfigDTO',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: AppConfigDTO.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PublicKey', protoName: 'PublicKey')
    ..aOS(2, _omitFieldNames ? '' : 'PassKey', protoName: 'PassKey')
    ..aOS(3, _omitFieldNames ? '' : 'DaemonAddr', protoName: 'DaemonAddr')
    ..aOS(4, _omitFieldNames ? '' : 'ListenPort', protoName: 'ListenPort')
    ..aOS(5, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..aOB(6, _omitFieldNames ? '' : 'ForwardOn', protoName: 'ForwardOn')
    ..aOS(7, _omitFieldNames ? '' : 'ForwardPath', protoName: 'ForwardPath')
    ..aOB(8, _omitFieldNames ? '' : 'TunOn', protoName: 'TunOn')
    ..aOB(9, _omitFieldNames ? '' : 'AutoForward', protoName: 'AutoForward')
    ..aOS(10, _omitFieldNames ? '' : 'IPPool', protoName: 'IPPool')
    ..aOS(11, _omitFieldNames ? '' : 'Gateway', protoName: 'Gateway')
    ..aOB(12, _omitFieldNames ? '' : 'CopyNetWork', protoName: 'CopyNetWork')
    ..aOB(13, _omitFieldNames ? '' : 'FirstTime', protoName: 'FirstTime')
    ..aOB(14, _omitFieldNames ? '' : 'WhiteListMode',
        protoName: 'WhiteListMode')
    ..m<$core.String, $core.String>(15, _omitFieldNames ? '' : 'Whitelist',
        protoName: 'Whitelist',
        entryClassName: 'AppConfigDTO.WhitelistEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('JettyNat'))
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AppConfigDTO clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AppConfigDTO copyWith(void Function(AppConfigDTO) updates) =>
      super.copyWith((message) => updates(message as AppConfigDTO))
          as AppConfigDTO;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AppConfigDTO() / AppConfigDTO.new instead')
  static AppConfigDTO create() => AppConfigDTO._();
  static $pb.GeneratedMessage $_createMessage() => AppConfigDTO._();
  @$core.override
  AppConfigDTO createEmptyInstance() => AppConfigDTO._();
  @$core.pragma('dart2js:noInline')
  static AppConfigDTO getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AppConfigDTO>(
          AppConfigDTO.$_createMessage);
  static AppConfigDTO? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get passKey => $_getSZ(1);
  @$pb.TagNumber(2)
  set passKey($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPassKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearPassKey() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get daemonAddr => $_getSZ(2);
  @$pb.TagNumber(3)
  set daemonAddr($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDaemonAddr() => $_has(2);
  @$pb.TagNumber(3)
  void clearDaemonAddr() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get listenPort => $_getSZ(3);
  @$pb.TagNumber(4)
  set listenPort($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasListenPort() => $_has(3);
  @$pb.TagNumber(4)
  void clearListenPort() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get name => $_getSZ(4);
  @$pb.TagNumber(5)
  set name($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasName() => $_has(4);
  @$pb.TagNumber(5)
  void clearName() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get forwardOn => $_getBF(5);
  @$pb.TagNumber(6)
  set forwardOn($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasForwardOn() => $_has(5);
  @$pb.TagNumber(6)
  void clearForwardOn() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get forwardPath => $_getSZ(6);
  @$pb.TagNumber(7)
  set forwardPath($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasForwardPath() => $_has(6);
  @$pb.TagNumber(7)
  void clearForwardPath() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get tunOn => $_getBF(7);
  @$pb.TagNumber(8)
  set tunOn($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTunOn() => $_has(7);
  @$pb.TagNumber(8)
  void clearTunOn() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.bool get autoForward => $_getBF(8);
  @$pb.TagNumber(9)
  set autoForward($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasAutoForward() => $_has(8);
  @$pb.TagNumber(9)
  void clearAutoForward() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.String get iPPool => $_getSZ(9);
  @$pb.TagNumber(10)
  set iPPool($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasIPPool() => $_has(9);
  @$pb.TagNumber(10)
  void clearIPPool() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get gateway => $_getSZ(10);
  @$pb.TagNumber(11)
  set gateway($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasGateway() => $_has(10);
  @$pb.TagNumber(11)
  void clearGateway() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.bool get copyNetWork => $_getBF(11);
  @$pb.TagNumber(12)
  set copyNetWork($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(12)
  $core.bool hasCopyNetWork() => $_has(11);
  @$pb.TagNumber(12)
  void clearCopyNetWork() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.bool get firstTime => $_getBF(12);
  @$pb.TagNumber(13)
  set firstTime($core.bool value) => $_setBool(12, value);
  @$pb.TagNumber(13)
  $core.bool hasFirstTime() => $_has(12);
  @$pb.TagNumber(13)
  void clearFirstTime() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.bool get whiteListMode => $_getBF(13);
  @$pb.TagNumber(14)
  set whiteListMode($core.bool value) => $_setBool(13, value);
  @$pb.TagNumber(14)
  $core.bool hasWhiteListMode() => $_has(13);
  @$pb.TagNumber(14)
  void clearWhiteListMode() => $_clearField(14);

  @$pb.TagNumber(15)
  $pb.PbMap<$core.String, $core.String> get whitelist => $_getMap(14);
}

class ForwardServerDTO extends $pb.GeneratedMessage {
  factory ForwardServerDTO({
    $core.String? name,
    $core.String? lAddr,
    $core.String? proto,
    $core.String? notice,
  }) {
    final result = ForwardServerDTO._();
    if (name != null) result.name = name;
    if (lAddr != null) result.lAddr = lAddr;
    if (proto != null) result.proto = proto;
    if (notice != null) result.notice = notice;
    return result;
  }

  ForwardServerDTO._();

  factory ForwardServerDTO.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ForwardServerDTO()..mergeFromBuffer(data, registry);
  factory ForwardServerDTO.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ForwardServerDTO()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ForwardServerDTO',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: ForwardServerDTO.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..aOS(2, _omitFieldNames ? '' : 'LAddr', protoName: 'LAddr')
    ..aOS(3, _omitFieldNames ? '' : 'Proto', protoName: 'Proto')
    ..aOS(4, _omitFieldNames ? '' : 'Notice', protoName: 'Notice')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ForwardServerDTO clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ForwardServerDTO copyWith(void Function(ForwardServerDTO) updates) =>
      super.copyWith((message) => updates(message as ForwardServerDTO))
          as ForwardServerDTO;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ForwardServerDTO() / ForwardServerDTO.new instead')
  static ForwardServerDTO create() => ForwardServerDTO._();
  static $pb.GeneratedMessage $_createMessage() => ForwardServerDTO._();
  @$core.override
  ForwardServerDTO createEmptyInstance() => ForwardServerDTO._();
  @$core.pragma('dart2js:noInline')
  static ForwardServerDTO getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ForwardServerDTO>(
          ForwardServerDTO.$_createMessage);
  static ForwardServerDTO? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get lAddr => $_getSZ(1);
  @$pb.TagNumber(2)
  set lAddr($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLAddr() => $_has(1);
  @$pb.TagNumber(2)
  void clearLAddr() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get proto => $_getSZ(2);
  @$pb.TagNumber(3)
  set proto($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasProto() => $_has(2);
  @$pb.TagNumber(3)
  void clearProto() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get notice => $_getSZ(3);
  @$pb.TagNumber(4)
  set notice($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNotice() => $_has(3);
  @$pb.TagNumber(4)
  void clearNotice() => $_clearField(4);
}

class BaseResponse extends $pb.GeneratedMessage {
  factory BaseResponse({
    $core.bool? success,
    $core.String? message,
  }) {
    final result = BaseResponse._();
    if (success != null) result.success = success;
    if (message != null) result.message = message;
    return result;
  }

  BaseResponse._();

  factory BaseResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BaseResponse()..mergeFromBuffer(data, registry);
  factory BaseResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BaseResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BaseResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: BaseResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..aOS(2, _omitFieldNames ? '' : 'Message', protoName: 'Message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BaseResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BaseResponse copyWith(void Function(BaseResponse) updates) =>
      super.copyWith((message) => updates(message as BaseResponse))
          as BaseResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BaseResponse() / BaseResponse.new instead')
  static BaseResponse create() => BaseResponse._();
  static $pb.GeneratedMessage $_createMessage() => BaseResponse._();
  @$core.override
  BaseResponse createEmptyInstance() => BaseResponse._();
  @$core.pragma('dart2js:noInline')
  static BaseResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BaseResponse>(
          BaseResponse.$_createMessage);
  static BaseResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);
}

class CoreMsg extends $pb.GeneratedMessage {
  factory CoreMsg({
    $core.int? level,
    $core.String? message,
  }) {
    final result = CoreMsg._();
    if (level != null) result.level = level;
    if (message != null) result.message = message;
    return result;
  }

  CoreMsg._();

  factory CoreMsg.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CoreMsg()..mergeFromBuffer(data, registry);
  factory CoreMsg.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CoreMsg()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CoreMsg',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: CoreMsg.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'Level', protoName: 'Level')
    ..aOS(2, _omitFieldNames ? '' : 'Message', protoName: 'Message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CoreMsg clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CoreMsg copyWith(void Function(CoreMsg) updates) =>
      super.copyWith((message) => updates(message as CoreMsg)) as CoreMsg;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CoreMsg() / CoreMsg.new instead')
  static CoreMsg create() => CoreMsg._();
  static $pb.GeneratedMessage $_createMessage() => CoreMsg._();
  @$core.override
  CoreMsg createEmptyInstance() => CoreMsg._();
  @$core.pragma('dart2js:noInline')
  static CoreMsg getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CoreMsg>(CoreMsg.$_createMessage);
  static CoreMsg? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get level => $_getIZ(0);
  @$pb.TagNumber(1)
  set level($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLevel() => $_has(0);
  @$pb.TagNumber(1)
  void clearLevel() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);
}

class NullRequest extends $pb.GeneratedMessage {
  factory NullRequest() => NullRequest._();

  NullRequest._();

  factory NullRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NullRequest()..mergeFromBuffer(data, registry);
  factory NullRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NullRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'NullRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: NullRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NullRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NullRequest copyWith(void Function(NullRequest) updates) =>
      super.copyWith((message) => updates(message as NullRequest))
          as NullRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use NullRequest() / NullRequest.new instead')
  static NullRequest create() => NullRequest._();
  static $pb.GeneratedMessage $_createMessage() => NullRequest._();
  @$core.override
  NullRequest createEmptyInstance() => NullRequest._();
  @$core.pragma('dart2js:noInline')
  static NullRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<NullRequest>(
          NullRequest.$_createMessage);
  static NullRequest? _defaultInstance;
}

class GetAllConnectionsRequest extends $pb.GeneratedMessage {
  factory GetAllConnectionsRequest({
    $core.bool? includeDiscoveryPresence,
  }) {
    final result = GetAllConnectionsRequest._();
    if (includeDiscoveryPresence != null)
      result.includeDiscoveryPresence = includeDiscoveryPresence;
    return result;
  }

  GetAllConnectionsRequest._();

  factory GetAllConnectionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAllConnectionsRequest()..mergeFromBuffer(data, registry);
  factory GetAllConnectionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAllConnectionsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetAllConnectionsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetAllConnectionsRequest.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'includeDiscoveryPresence')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAllConnectionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAllConnectionsRequest copyWith(
          void Function(GetAllConnectionsRequest) updates) =>
      super.copyWith((message) => updates(message as GetAllConnectionsRequest))
          as GetAllConnectionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetAllConnectionsRequest() / GetAllConnectionsRequest.new instead')
  static GetAllConnectionsRequest create() => GetAllConnectionsRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetAllConnectionsRequest._();
  @$core.override
  GetAllConnectionsRequest createEmptyInstance() =>
      GetAllConnectionsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetAllConnectionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetAllConnectionsRequest>(
          GetAllConnectionsRequest.$_createMessage);
  static GetAllConnectionsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get includeDiscoveryPresence => $_getBF(0);
  @$pb.TagNumber(1)
  set includeDiscoveryPresence($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIncludeDiscoveryPresence() => $_has(0);
  @$pb.TagNumber(1)
  void clearIncludeDiscoveryPresence() => $_clearField(1);
}

class DiscoveryRegistration extends $pb.GeneratedMessage {
  factory DiscoveryRegistration({
    $core.String? publicKey,
    $core.Iterable<$core.String>? endpoints,
  }) {
    final result = DiscoveryRegistration._();
    if (publicKey != null) result.publicKey = publicKey;
    if (endpoints != null) result.endpoints.addAll(endpoints);
    return result;
  }

  DiscoveryRegistration._();

  factory DiscoveryRegistration.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DiscoveryRegistration()..mergeFromBuffer(data, registry);
  factory DiscoveryRegistration.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DiscoveryRegistration()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DiscoveryRegistration',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: DiscoveryRegistration.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'publicKey')
    ..pPS(2, _omitFieldNames ? '' : 'endpoints')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiscoveryRegistration clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiscoveryRegistration copyWith(
          void Function(DiscoveryRegistration) updates) =>
      super.copyWith((message) => updates(message as DiscoveryRegistration))
          as DiscoveryRegistration;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DiscoveryRegistration() / DiscoveryRegistration.new instead')
  static DiscoveryRegistration create() => DiscoveryRegistration._();
  static $pb.GeneratedMessage $_createMessage() => DiscoveryRegistration._();
  @$core.override
  DiscoveryRegistration createEmptyInstance() => DiscoveryRegistration._();
  @$core.pragma('dart2js:noInline')
  static DiscoveryRegistration getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DiscoveryRegistration>(
          DiscoveryRegistration.$_createMessage);
  static DiscoveryRegistration? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get endpoints => $_getList(1);
}

class DiscoverySite extends $pb.GeneratedMessage {
  factory DiscoverySite({
    $core.String? publicKey,
    $core.bool? healthy,
    $core.Iterable<DiscoveryRegistration>? registrations,
    $core.bool? truncated,
  }) {
    final result = DiscoverySite._();
    if (publicKey != null) result.publicKey = publicKey;
    if (healthy != null) result.healthy = healthy;
    if (registrations != null) result.registrations.addAll(registrations);
    if (truncated != null) result.truncated = truncated;
    return result;
  }

  DiscoverySite._();

  factory DiscoverySite.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DiscoverySite()..mergeFromBuffer(data, registry);
  factory DiscoverySite.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DiscoverySite()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DiscoverySite',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: DiscoverySite.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'publicKey')
    ..aOB(2, _omitFieldNames ? '' : 'healthy')
    ..pPM<DiscoveryRegistration>(3, _omitFieldNames ? '' : 'registrations',
        subBuilder: DiscoveryRegistration.$_createMessage)
    ..aOB(4, _omitFieldNames ? '' : 'truncated')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiscoverySite clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiscoverySite copyWith(void Function(DiscoverySite) updates) =>
      super.copyWith((message) => updates(message as DiscoverySite))
          as DiscoverySite;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DiscoverySite() / DiscoverySite.new instead')
  static DiscoverySite create() => DiscoverySite._();
  static $pb.GeneratedMessage $_createMessage() => DiscoverySite._();
  @$core.override
  DiscoverySite createEmptyInstance() => DiscoverySite._();
  @$core.pragma('dart2js:noInline')
  static DiscoverySite getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DiscoverySite>(
          DiscoverySite.$_createMessage);
  static DiscoverySite? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get healthy => $_getBF(1);
  @$pb.TagNumber(2)
  set healthy($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHealthy() => $_has(1);
  @$pb.TagNumber(2)
  void clearHealthy() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<DiscoveryRegistration> get registrations => $_getList(2);

  @$pb.TagNumber(4)
  $core.bool get truncated => $_getBF(3);
  @$pb.TagNumber(4)
  set truncated($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTruncated() => $_has(3);
  @$pb.TagNumber(4)
  void clearTruncated() => $_clearField(4);
}

class GetAllConnectionsResponse extends $pb.GeneratedMessage {
  factory GetAllConnectionsResponse({
    $core.Iterable<InfoDTO>? list,
    $core.int? total,
    $core.Iterable<DiscoverySite>? discoverySites,
  }) {
    final result = GetAllConnectionsResponse._();
    if (list != null) result.list.addAll(list);
    if (total != null) result.total = total;
    if (discoverySites != null) result.discoverySites.addAll(discoverySites);
    return result;
  }

  GetAllConnectionsResponse._();

  factory GetAllConnectionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAllConnectionsResponse()..mergeFromBuffer(data, registry);
  factory GetAllConnectionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetAllConnectionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetAllConnectionsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetAllConnectionsResponse.$_createMessage)
    ..pPM<InfoDTO>(1, _omitFieldNames ? '' : 'list',
        subBuilder: InfoDTO.$_createMessage)
    ..aI(2, _omitFieldNames ? '' : 'total')
    ..pPM<DiscoverySite>(3, _omitFieldNames ? '' : 'discoverySites',
        subBuilder: DiscoverySite.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAllConnectionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetAllConnectionsResponse copyWith(
          void Function(GetAllConnectionsResponse) updates) =>
      super.copyWith((message) => updates(message as GetAllConnectionsResponse))
          as GetAllConnectionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetAllConnectionsResponse() / GetAllConnectionsResponse.new instead')
  static GetAllConnectionsResponse create() => GetAllConnectionsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetAllConnectionsResponse._();
  @$core.override
  GetAllConnectionsResponse createEmptyInstance() =>
      GetAllConnectionsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetAllConnectionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetAllConnectionsResponse>(
          GetAllConnectionsResponse.$_createMessage);
  static GetAllConnectionsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<InfoDTO> get list => $_getList(0);

  @$pb.TagNumber(2)
  $core.int get total => $_getIZ(1);
  @$pb.TagNumber(2)
  set total($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTotal() => $_has(1);
  @$pb.TagNumber(2)
  void clearTotal() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<DiscoverySite> get discoverySites => $_getList(2);
}

class GetOnForwardServersRequest extends $pb.GeneratedMessage {
  factory GetOnForwardServersRequest() => GetOnForwardServersRequest._();

  GetOnForwardServersRequest._();

  factory GetOnForwardServersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOnForwardServersRequest()..mergeFromBuffer(data, registry);
  factory GetOnForwardServersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOnForwardServersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetOnForwardServersRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetOnForwardServersRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOnForwardServersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOnForwardServersRequest copyWith(
          void Function(GetOnForwardServersRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetOnForwardServersRequest))
          as GetOnForwardServersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetOnForwardServersRequest() / GetOnForwardServersRequest.new instead')
  static GetOnForwardServersRequest create() => GetOnForwardServersRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetOnForwardServersRequest._();
  @$core.override
  GetOnForwardServersRequest createEmptyInstance() =>
      GetOnForwardServersRequest._();
  @$core.pragma('dart2js:noInline')
  static GetOnForwardServersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetOnForwardServersRequest>(
          GetOnForwardServersRequest.$_createMessage);
  static GetOnForwardServersRequest? _defaultInstance;
}

class GetOnForwardServersResponse extends $pb.GeneratedMessage {
  factory GetOnForwardServersResponse({
    $core.Iterable<ForwardDTO>? list,
    $core.int? total,
  }) {
    final result = GetOnForwardServersResponse._();
    if (list != null) result.list.addAll(list);
    if (total != null) result.total = total;
    return result;
  }

  GetOnForwardServersResponse._();

  factory GetOnForwardServersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOnForwardServersResponse()..mergeFromBuffer(data, registry);
  factory GetOnForwardServersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetOnForwardServersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetOnForwardServersResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetOnForwardServersResponse.$_createMessage)
    ..pPM<ForwardDTO>(1, _omitFieldNames ? '' : 'list',
        subBuilder: ForwardDTO.$_createMessage)
    ..aI(2, _omitFieldNames ? '' : 'total')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOnForwardServersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetOnForwardServersResponse copyWith(
          void Function(GetOnForwardServersResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetOnForwardServersResponse))
          as GetOnForwardServersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetOnForwardServersResponse() / GetOnForwardServersResponse.new instead')
  static GetOnForwardServersResponse create() =>
      GetOnForwardServersResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetOnForwardServersResponse._();
  @$core.override
  GetOnForwardServersResponse createEmptyInstance() =>
      GetOnForwardServersResponse._();
  @$core.pragma('dart2js:noInline')
  static GetOnForwardServersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetOnForwardServersResponse>(
          GetOnForwardServersResponse.$_createMessage);
  static GetOnForwardServersResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<ForwardDTO> get list => $_getList(0);

  @$pb.TagNumber(2)
  $core.int get total => $_getIZ(1);
  @$pb.TagNumber(2)
  set total($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTotal() => $_has(1);
  @$pb.TagNumber(2)
  void clearTotal() => $_clearField(2);
}

class GetCoreConfigRequest extends $pb.GeneratedMessage {
  factory GetCoreConfigRequest() => GetCoreConfigRequest._();

  GetCoreConfigRequest._();

  factory GetCoreConfigRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCoreConfigRequest()..mergeFromBuffer(data, registry);
  factory GetCoreConfigRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCoreConfigRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCoreConfigRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetCoreConfigRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCoreConfigRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCoreConfigRequest copyWith(void Function(GetCoreConfigRequest) updates) =>
      super.copyWith((message) => updates(message as GetCoreConfigRequest))
          as GetCoreConfigRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetCoreConfigRequest() / GetCoreConfigRequest.new instead')
  static GetCoreConfigRequest create() => GetCoreConfigRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetCoreConfigRequest._();
  @$core.override
  GetCoreConfigRequest createEmptyInstance() => GetCoreConfigRequest._();
  @$core.pragma('dart2js:noInline')
  static GetCoreConfigRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetCoreConfigRequest>(
          GetCoreConfigRequest.$_createMessage);
  static GetCoreConfigRequest? _defaultInstance;
}

class GetCoreConfigResponse extends $pb.GeneratedMessage {
  factory GetCoreConfigResponse({
    $core.bool? success,
    AppConfigDTO? data,
  }) {
    final result = GetCoreConfigResponse._();
    if (success != null) result.success = success;
    if (data != null) result.data = data;
    return result;
  }

  GetCoreConfigResponse._();

  factory GetCoreConfigResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCoreConfigResponse()..mergeFromBuffer(data, registry);
  factory GetCoreConfigResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetCoreConfigResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetCoreConfigResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetCoreConfigResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..aOM<AppConfigDTO>(2, _omitFieldNames ? '' : 'data',
        subBuilder: AppConfigDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCoreConfigResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetCoreConfigResponse copyWith(
          void Function(GetCoreConfigResponse) updates) =>
      super.copyWith((message) => updates(message as GetCoreConfigResponse))
          as GetCoreConfigResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetCoreConfigResponse() / GetCoreConfigResponse.new instead')
  static GetCoreConfigResponse create() => GetCoreConfigResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetCoreConfigResponse._();
  @$core.override
  GetCoreConfigResponse createEmptyInstance() => GetCoreConfigResponse._();
  @$core.pragma('dart2js:noInline')
  static GetCoreConfigResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetCoreConfigResponse>(
          GetCoreConfigResponse.$_createMessage);
  static GetCoreConfigResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  AppConfigDTO get data => $_getN(1);
  @$pb.TagNumber(2)
  set data(AppConfigDTO value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasData() => $_has(1);
  @$pb.TagNumber(2)
  void clearData() => $_clearField(2);
  @$pb.TagNumber(2)
  AppConfigDTO ensureData() => $_ensure(1);
}

class UpdateConfigRequest extends $pb.GeneratedMessage {
  factory UpdateConfigRequest({
    AppConfigDTO? data,
  }) {
    final result = UpdateConfigRequest._();
    if (data != null) result.data = data;
    return result;
  }

  UpdateConfigRequest._();

  factory UpdateConfigRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateConfigRequest()..mergeFromBuffer(data, registry);
  factory UpdateConfigRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateConfigRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateConfigRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: UpdateConfigRequest.$_createMessage)
    ..aOM<AppConfigDTO>(1, _omitFieldNames ? '' : 'data',
        subBuilder: AppConfigDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateConfigRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateConfigRequest copyWith(void Function(UpdateConfigRequest) updates) =>
      super.copyWith((message) => updates(message as UpdateConfigRequest))
          as UpdateConfigRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use UpdateConfigRequest() / UpdateConfigRequest.new instead')
  static UpdateConfigRequest create() => UpdateConfigRequest._();
  static $pb.GeneratedMessage $_createMessage() => UpdateConfigRequest._();
  @$core.override
  UpdateConfigRequest createEmptyInstance() => UpdateConfigRequest._();
  @$core.pragma('dart2js:noInline')
  static UpdateConfigRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateConfigRequest>(
          UpdateConfigRequest.$_createMessage);
  static UpdateConfigRequest? _defaultInstance;

  @$pb.TagNumber(1)
  AppConfigDTO get data => $_getN(0);
  @$pb.TagNumber(1)
  set data(AppConfigDTO value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasData() => $_has(0);
  @$pb.TagNumber(1)
  void clearData() => $_clearField(1);
  @$pb.TagNumber(1)
  AppConfigDTO ensureData() => $_ensure(0);
}

class GetInfoByNameRequest extends $pb.GeneratedMessage {
  factory GetInfoByNameRequest({
    $core.String? name,
  }) {
    final result = GetInfoByNameRequest._();
    if (name != null) result.name = name;
    return result;
  }

  GetInfoByNameRequest._();

  factory GetInfoByNameRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoByNameRequest()..mergeFromBuffer(data, registry);
  factory GetInfoByNameRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoByNameRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetInfoByNameRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetInfoByNameRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoByNameRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoByNameRequest copyWith(void Function(GetInfoByNameRequest) updates) =>
      super.copyWith((message) => updates(message as GetInfoByNameRequest))
          as GetInfoByNameRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetInfoByNameRequest() / GetInfoByNameRequest.new instead')
  static GetInfoByNameRequest create() => GetInfoByNameRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetInfoByNameRequest._();
  @$core.override
  GetInfoByNameRequest createEmptyInstance() => GetInfoByNameRequest._();
  @$core.pragma('dart2js:noInline')
  static GetInfoByNameRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetInfoByNameRequest>(
          GetInfoByNameRequest.$_createMessage);
  static GetInfoByNameRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);
}

class GetInfoByNameResponse extends $pb.GeneratedMessage {
  factory GetInfoByNameResponse({
    $core.bool? success,
    InfoDTO? data,
  }) {
    final result = GetInfoByNameResponse._();
    if (success != null) result.success = success;
    if (data != null) result.data = data;
    return result;
  }

  GetInfoByNameResponse._();

  factory GetInfoByNameResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoByNameResponse()..mergeFromBuffer(data, registry);
  factory GetInfoByNameResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoByNameResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetInfoByNameResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetInfoByNameResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..aOM<InfoDTO>(2, _omitFieldNames ? '' : 'data',
        subBuilder: InfoDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoByNameResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoByNameResponse copyWith(
          void Function(GetInfoByNameResponse) updates) =>
      super.copyWith((message) => updates(message as GetInfoByNameResponse))
          as GetInfoByNameResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetInfoByNameResponse() / GetInfoByNameResponse.new instead')
  static GetInfoByNameResponse create() => GetInfoByNameResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetInfoByNameResponse._();
  @$core.override
  GetInfoByNameResponse createEmptyInstance() => GetInfoByNameResponse._();
  @$core.pragma('dart2js:noInline')
  static GetInfoByNameResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetInfoByNameResponse>(
          GetInfoByNameResponse.$_createMessage);
  static GetInfoByNameResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  InfoDTO get data => $_getN(1);
  @$pb.TagNumber(2)
  set data(InfoDTO value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasData() => $_has(1);
  @$pb.TagNumber(2)
  void clearData() => $_clearField(2);
  @$pb.TagNumber(2)
  InfoDTO ensureData() => $_ensure(1);
}

class GetInfoConnectionsResponse extends $pb.GeneratedMessage {
  factory GetInfoConnectionsResponse({
    $core.bool? success,
    $core.Iterable<$core.String>? list,
  }) {
    final result = GetInfoConnectionsResponse._();
    if (success != null) result.success = success;
    if (list != null) result.list.addAll(list);
    return result;
  }

  GetInfoConnectionsResponse._();

  factory GetInfoConnectionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoConnectionsResponse()..mergeFromBuffer(data, registry);
  factory GetInfoConnectionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoConnectionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetInfoConnectionsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetInfoConnectionsResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..pPS(2, _omitFieldNames ? '' : 'list')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoConnectionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoConnectionsResponse copyWith(
          void Function(GetInfoConnectionsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetInfoConnectionsResponse))
          as GetInfoConnectionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetInfoConnectionsResponse() / GetInfoConnectionsResponse.new instead')
  static GetInfoConnectionsResponse create() => GetInfoConnectionsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetInfoConnectionsResponse._();
  @$core.override
  GetInfoConnectionsResponse createEmptyInstance() =>
      GetInfoConnectionsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetInfoConnectionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetInfoConnectionsResponse>(
          GetInfoConnectionsResponse.$_createMessage);
  static GetInfoConnectionsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get list => $_getList(1);
}

class GetInfoForwardsResponse extends $pb.GeneratedMessage {
  factory GetInfoForwardsResponse({
    $core.bool? success,
    $core.Iterable<ForwardServerDTO>? list,
  }) {
    final result = GetInfoForwardsResponse._();
    if (success != null) result.success = success;
    if (list != null) result.list.addAll(list);
    return result;
  }

  GetInfoForwardsResponse._();

  factory GetInfoForwardsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoForwardsResponse()..mergeFromBuffer(data, registry);
  factory GetInfoForwardsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoForwardsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetInfoForwardsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetInfoForwardsResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..pPM<ForwardServerDTO>(2, _omitFieldNames ? '' : 'list',
        subBuilder: ForwardServerDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoForwardsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoForwardsResponse copyWith(
          void Function(GetInfoForwardsResponse) updates) =>
      super.copyWith((message) => updates(message as GetInfoForwardsResponse))
          as GetInfoForwardsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetInfoForwardsResponse() / GetInfoForwardsResponse.new instead')
  static GetInfoForwardsResponse create() => GetInfoForwardsResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetInfoForwardsResponse._();
  @$core.override
  GetInfoForwardsResponse createEmptyInstance() => GetInfoForwardsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetInfoForwardsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetInfoForwardsResponse>(
          GetInfoForwardsResponse.$_createMessage);
  static GetInfoForwardsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<ForwardServerDTO> get list => $_getList(1);
}

class GetInfoOnForwardsResponse extends $pb.GeneratedMessage {
  factory GetInfoOnForwardsResponse({
    $core.bool? success,
    $core.Iterable<ForwardDTO>? list,
  }) {
    final result = GetInfoOnForwardsResponse._();
    if (success != null) result.success = success;
    if (list != null) result.list.addAll(list);
    return result;
  }

  GetInfoOnForwardsResponse._();

  factory GetInfoOnForwardsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoOnForwardsResponse()..mergeFromBuffer(data, registry);
  factory GetInfoOnForwardsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetInfoOnForwardsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetInfoOnForwardsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetInfoOnForwardsResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..pPM<ForwardDTO>(2, _omitFieldNames ? '' : 'list',
        subBuilder: ForwardDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoOnForwardsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetInfoOnForwardsResponse copyWith(
          void Function(GetInfoOnForwardsResponse) updates) =>
      super.copyWith((message) => updates(message as GetInfoOnForwardsResponse))
          as GetInfoOnForwardsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetInfoOnForwardsResponse() / GetInfoOnForwardsResponse.new instead')
  static GetInfoOnForwardsResponse create() => GetInfoOnForwardsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetInfoOnForwardsResponse._();
  @$core.override
  GetInfoOnForwardsResponse createEmptyInstance() =>
      GetInfoOnForwardsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetInfoOnForwardsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetInfoOnForwardsResponse>(
          GetInfoOnForwardsResponse.$_createMessage);
  static GetInfoOnForwardsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<ForwardDTO> get list => $_getList(1);
}

class SetNewForwardRequest extends $pb.GeneratedMessage {
  factory SetNewForwardRequest({
    $core.String? iP,
    $core.String? proto,
    $core.Iterable<$core.String>? ports,
    $core.String? notice,
  }) {
    final result = SetNewForwardRequest._();
    if (iP != null) result.iP = iP;
    if (proto != null) result.proto = proto;
    if (ports != null) result.ports.addAll(ports);
    if (notice != null) result.notice = notice;
    return result;
  }

  SetNewForwardRequest._();

  factory SetNewForwardRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetNewForwardRequest()..mergeFromBuffer(data, registry);
  factory SetNewForwardRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetNewForwardRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetNewForwardRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: SetNewForwardRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'IP', protoName: 'IP')
    ..aOS(2, _omitFieldNames ? '' : 'Proto', protoName: 'Proto')
    ..pPS(3, _omitFieldNames ? '' : 'Ports', protoName: 'Ports')
    ..aOS(4, _omitFieldNames ? '' : 'Notice', protoName: 'Notice')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetNewForwardRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetNewForwardRequest copyWith(void Function(SetNewForwardRequest) updates) =>
      super.copyWith((message) => updates(message as SetNewForwardRequest))
          as SetNewForwardRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetNewForwardRequest() / SetNewForwardRequest.new instead')
  static SetNewForwardRequest create() => SetNewForwardRequest._();
  static $pb.GeneratedMessage $_createMessage() => SetNewForwardRequest._();
  @$core.override
  SetNewForwardRequest createEmptyInstance() => SetNewForwardRequest._();
  @$core.pragma('dart2js:noInline')
  static SetNewForwardRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetNewForwardRequest>(
          SetNewForwardRequest.$_createMessage);
  static SetNewForwardRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get iP => $_getSZ(0);
  @$pb.TagNumber(1)
  set iP($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIP() => $_has(0);
  @$pb.TagNumber(1)
  void clearIP() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get proto => $_getSZ(1);
  @$pb.TagNumber(2)
  set proto($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasProto() => $_has(1);
  @$pb.TagNumber(2)
  void clearProto() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get ports => $_getList(2);

  @$pb.TagNumber(4)
  $core.String get notice => $_getSZ(3);
  @$pb.TagNumber(4)
  set notice($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNotice() => $_has(3);
  @$pb.TagNumber(4)
  void clearNotice() => $_clearField(4);
}

class StopOnForwardServerRequest extends $pb.GeneratedMessage {
  factory StopOnForwardServerRequest({
    $core.String? infoName,
    $core.String? forwardName,
  }) {
    final result = StopOnForwardServerRequest._();
    if (infoName != null) result.infoName = infoName;
    if (forwardName != null) result.forwardName = forwardName;
    return result;
  }

  StopOnForwardServerRequest._();

  factory StopOnForwardServerRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StopOnForwardServerRequest()..mergeFromBuffer(data, registry);
  factory StopOnForwardServerRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StopOnForwardServerRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StopOnForwardServerRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: StopOnForwardServerRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'InfoName', protoName: 'InfoName')
    ..aOS(2, _omitFieldNames ? '' : 'ForwardName', protoName: 'ForwardName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StopOnForwardServerRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StopOnForwardServerRequest copyWith(
          void Function(StopOnForwardServerRequest) updates) =>
      super.copyWith(
              (message) => updates(message as StopOnForwardServerRequest))
          as StopOnForwardServerRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use StopOnForwardServerRequest() / StopOnForwardServerRequest.new instead')
  static StopOnForwardServerRequest create() => StopOnForwardServerRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      StopOnForwardServerRequest._();
  @$core.override
  StopOnForwardServerRequest createEmptyInstance() =>
      StopOnForwardServerRequest._();
  @$core.pragma('dart2js:noInline')
  static StopOnForwardServerRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<StopOnForwardServerRequest>(
          StopOnForwardServerRequest.$_createMessage);
  static StopOnForwardServerRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get infoName => $_getSZ(0);
  @$pb.TagNumber(1)
  set infoName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasInfoName() => $_has(0);
  @$pb.TagNumber(1)
  void clearInfoName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get forwardName => $_getSZ(1);
  @$pb.TagNumber(2)
  set forwardName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasForwardName() => $_has(1);
  @$pb.TagNumber(2)
  void clearForwardName() => $_clearField(2);
}

class DeleteForwardServerRequest extends $pb.GeneratedMessage {
  factory DeleteForwardServerRequest({
    $core.Iterable<$core.String>? forwardName,
  }) {
    final result = DeleteForwardServerRequest._();
    if (forwardName != null) result.forwardName.addAll(forwardName);
    return result;
  }

  DeleteForwardServerRequest._();

  factory DeleteForwardServerRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteForwardServerRequest()..mergeFromBuffer(data, registry);
  factory DeleteForwardServerRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteForwardServerRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteForwardServerRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: DeleteForwardServerRequest.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'ForwardName', protoName: 'ForwardName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteForwardServerRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteForwardServerRequest copyWith(
          void Function(DeleteForwardServerRequest) updates) =>
      super.copyWith(
              (message) => updates(message as DeleteForwardServerRequest))
          as DeleteForwardServerRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteForwardServerRequest() / DeleteForwardServerRequest.new instead')
  static DeleteForwardServerRequest create() => DeleteForwardServerRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      DeleteForwardServerRequest._();
  @$core.override
  DeleteForwardServerRequest createEmptyInstance() =>
      DeleteForwardServerRequest._();
  @$core.pragma('dart2js:noInline')
  static DeleteForwardServerRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteForwardServerRequest>(
          DeleteForwardServerRequest.$_createMessage);
  static DeleteForwardServerRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get forwardName => $_getList(0);
}

class DirectConnectRequest extends $pb.GeneratedMessage {
  factory DirectConnectRequest({
    $core.String? addr,
  }) {
    final result = DirectConnectRequest._();
    if (addr != null) result.addr = addr;
    return result;
  }

  DirectConnectRequest._();

  factory DirectConnectRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DirectConnectRequest()..mergeFromBuffer(data, registry);
  factory DirectConnectRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DirectConnectRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DirectConnectRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: DirectConnectRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Addr', protoName: 'Addr')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DirectConnectRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DirectConnectRequest copyWith(void Function(DirectConnectRequest) updates) =>
      super.copyWith((message) => updates(message as DirectConnectRequest))
          as DirectConnectRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DirectConnectRequest() / DirectConnectRequest.new instead')
  static DirectConnectRequest create() => DirectConnectRequest._();
  static $pb.GeneratedMessage $_createMessage() => DirectConnectRequest._();
  @$core.override
  DirectConnectRequest createEmptyInstance() => DirectConnectRequest._();
  @$core.pragma('dart2js:noInline')
  static DirectConnectRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DirectConnectRequest>(
          DirectConnectRequest.$_createMessage);
  static DirectConnectRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get addr => $_getSZ(0);
  @$pb.TagNumber(1)
  set addr($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAddr() => $_has(0);
  @$pb.TagNumber(1)
  void clearAddr() => $_clearField(1);
}

class JettyConnectRequest extends $pb.GeneratedMessage {
  factory JettyConnectRequest({
    $core.String? from,
    $core.String? target,
  }) {
    final result = JettyConnectRequest._();
    if (from != null) result.from = from;
    if (target != null) result.target = target;
    return result;
  }

  JettyConnectRequest._();

  factory JettyConnectRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      JettyConnectRequest()..mergeFromBuffer(data, registry);
  factory JettyConnectRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      JettyConnectRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'JettyConnectRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: JettyConnectRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'From', protoName: 'From')
    ..aOS(2, _omitFieldNames ? '' : 'Target', protoName: 'Target')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JettyConnectRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JettyConnectRequest copyWith(void Function(JettyConnectRequest) updates) =>
      super.copyWith((message) => updates(message as JettyConnectRequest))
          as JettyConnectRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use JettyConnectRequest() / JettyConnectRequest.new instead')
  static JettyConnectRequest create() => JettyConnectRequest._();
  static $pb.GeneratedMessage $_createMessage() => JettyConnectRequest._();
  @$core.override
  JettyConnectRequest createEmptyInstance() => JettyConnectRequest._();
  @$core.pragma('dart2js:noInline')
  static JettyConnectRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<JettyConnectRequest>(
          JettyConnectRequest.$_createMessage);
  static JettyConnectRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get from => $_getSZ(0);
  @$pb.TagNumber(1)
  set from($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasFrom() => $_has(0);
  @$pb.TagNumber(1)
  void clearFrom() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get target => $_getSZ(1);
  @$pb.TagNumber(2)
  set target($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);
}

class SubscribeConnectRequest extends $pb.GeneratedMessage {
  factory SubscribeConnectRequest() => SubscribeConnectRequest._();

  SubscribeConnectRequest._();

  factory SubscribeConnectRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubscribeConnectRequest()..mergeFromBuffer(data, registry);
  factory SubscribeConnectRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SubscribeConnectRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SubscribeConnectRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: SubscribeConnectRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubscribeConnectRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SubscribeConnectRequest copyWith(
          void Function(SubscribeConnectRequest) updates) =>
      super.copyWith((message) => updates(message as SubscribeConnectRequest))
          as SubscribeConnectRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SubscribeConnectRequest() / SubscribeConnectRequest.new instead')
  static SubscribeConnectRequest create() => SubscribeConnectRequest._();
  static $pb.GeneratedMessage $_createMessage() => SubscribeConnectRequest._();
  @$core.override
  SubscribeConnectRequest createEmptyInstance() => SubscribeConnectRequest._();
  @$core.pragma('dart2js:noInline')
  static SubscribeConnectRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SubscribeConnectRequest>(
          SubscribeConnectRequest.$_createMessage);
  static SubscribeConnectRequest? _defaultInstance;
}

class InfoConnected extends $pb.GeneratedMessage {
  factory InfoConnected({
    InfoDTO? info,
    $core.bool? isConnect,
  }) {
    final result = InfoConnected._();
    if (info != null) result.info = info;
    if (isConnect != null) result.isConnect = isConnect;
    return result;
  }

  InfoConnected._();

  factory InfoConnected.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InfoConnected()..mergeFromBuffer(data, registry);
  factory InfoConnected.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InfoConnected()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'InfoConnected',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: InfoConnected.$_createMessage)
    ..aOM<InfoDTO>(1, _omitFieldNames ? '' : 'info',
        subBuilder: InfoDTO.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'IsConnect', protoName: 'IsConnect')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InfoConnected clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InfoConnected copyWith(void Function(InfoConnected) updates) =>
      super.copyWith((message) => updates(message as InfoConnected))
          as InfoConnected;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use InfoConnected() / InfoConnected.new instead')
  static InfoConnected create() => InfoConnected._();
  static $pb.GeneratedMessage $_createMessage() => InfoConnected._();
  @$core.override
  InfoConnected createEmptyInstance() => InfoConnected._();
  @$core.pragma('dart2js:noInline')
  static InfoConnected getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<InfoConnected>(
          InfoConnected.$_createMessage);
  static InfoConnected? _defaultInstance;

  @$pb.TagNumber(1)
  InfoDTO get info => $_getN(0);
  @$pb.TagNumber(1)
  set info(InfoDTO value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasInfo() => $_has(0);
  @$pb.TagNumber(1)
  void clearInfo() => $_clearField(1);
  @$pb.TagNumber(1)
  InfoDTO ensureInfo() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.bool get isConnect => $_getBF(1);
  @$pb.TagNumber(2)
  set isConnect($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsConnect() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsConnect() => $_clearField(2);
}

class NewForwardMsg extends $pb.GeneratedMessage {
  factory NewForwardMsg({
    $core.bool? isStart,
    ForwardDTO? forward,
  }) {
    final result = NewForwardMsg._();
    if (isStart != null) result.isStart = isStart;
    if (forward != null) result.forward = forward;
    return result;
  }

  NewForwardMsg._();

  factory NewForwardMsg.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NewForwardMsg()..mergeFromBuffer(data, registry);
  factory NewForwardMsg.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NewForwardMsg()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'NewForwardMsg',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: NewForwardMsg.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'IsStart', protoName: 'IsStart')
    ..aOM<ForwardDTO>(2, _omitFieldNames ? '' : 'forward',
        subBuilder: ForwardDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NewForwardMsg clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NewForwardMsg copyWith(void Function(NewForwardMsg) updates) =>
      super.copyWith((message) => updates(message as NewForwardMsg))
          as NewForwardMsg;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use NewForwardMsg() / NewForwardMsg.new instead')
  static NewForwardMsg create() => NewForwardMsg._();
  static $pb.GeneratedMessage $_createMessage() => NewForwardMsg._();
  @$core.override
  NewForwardMsg createEmptyInstance() => NewForwardMsg._();
  @$core.pragma('dart2js:noInline')
  static NewForwardMsg getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<NewForwardMsg>(
          NewForwardMsg.$_createMessage);
  static NewForwardMsg? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get isStart => $_getBF(0);
  @$pb.TagNumber(1)
  set isStart($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIsStart() => $_has(0);
  @$pb.TagNumber(1)
  void clearIsStart() => $_clearField(1);

  @$pb.TagNumber(2)
  ForwardDTO get forward => $_getN(1);
  @$pb.TagNumber(2)
  set forward(ForwardDTO value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasForward() => $_has(1);
  @$pb.TagNumber(2)
  void clearForward() => $_clearField(2);
  @$pb.TagNumber(2)
  ForwardDTO ensureForward() => $_ensure(1);
}

class CurrentSpeedMsg extends $pb.GeneratedMessage {
  factory CurrentSpeedMsg({
    $fixnum.Int64? up,
    $fixnum.Int64? down,
  }) {
    final result = CurrentSpeedMsg._();
    if (up != null) result.up = up;
    if (down != null) result.down = down;
    return result;
  }

  CurrentSpeedMsg._();

  factory CurrentSpeedMsg.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CurrentSpeedMsg()..mergeFromBuffer(data, registry);
  factory CurrentSpeedMsg.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CurrentSpeedMsg()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CurrentSpeedMsg',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: CurrentSpeedMsg.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'up', $pb.PbFieldType.OF6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'down', $pb.PbFieldType.OF6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CurrentSpeedMsg clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CurrentSpeedMsg copyWith(void Function(CurrentSpeedMsg) updates) =>
      super.copyWith((message) => updates(message as CurrentSpeedMsg))
          as CurrentSpeedMsg;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CurrentSpeedMsg() / CurrentSpeedMsg.new instead')
  static CurrentSpeedMsg create() => CurrentSpeedMsg._();
  static $pb.GeneratedMessage $_createMessage() => CurrentSpeedMsg._();
  @$core.override
  CurrentSpeedMsg createEmptyInstance() => CurrentSpeedMsg._();
  @$core.pragma('dart2js:noInline')
  static CurrentSpeedMsg getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CurrentSpeedMsg>(
          CurrentSpeedMsg.$_createMessage);
  static CurrentSpeedMsg? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get up => $_getI64(0);
  @$pb.TagNumber(1)
  set up($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUp() => $_has(0);
  @$pb.TagNumber(1)
  void clearUp() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get down => $_getI64(1);
  @$pb.TagNumber(2)
  set down($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDown() => $_has(1);
  @$pb.TagNumber(2)
  void clearDown() => $_clearField(2);
}

class GetViewInfoResponse extends $pb.GeneratedMessage {
  factory GetViewInfoResponse({
    $core.int? connectionNum,
    $core.int? onForwardNum,
    $core.String? network,
    NetworkDiagnosticDTO? networkDiagnostic,
    $core.bool? supportsPinnedAddressFallback,
  }) {
    final result = GetViewInfoResponse._();
    if (connectionNum != null) result.connectionNum = connectionNum;
    if (onForwardNum != null) result.onForwardNum = onForwardNum;
    if (network != null) result.network = network;
    if (networkDiagnostic != null) result.networkDiagnostic = networkDiagnostic;
    if (supportsPinnedAddressFallback != null)
      result.supportsPinnedAddressFallback = supportsPinnedAddressFallback;
    return result;
  }

  GetViewInfoResponse._();

  factory GetViewInfoResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetViewInfoResponse()..mergeFromBuffer(data, registry);
  factory GetViewInfoResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetViewInfoResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetViewInfoResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetViewInfoResponse.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'ConnectionNum', protoName: 'ConnectionNum')
    ..aI(2, _omitFieldNames ? '' : 'OnForwardNum', protoName: 'OnForwardNum')
    ..aOS(3, _omitFieldNames ? '' : 'Network', protoName: 'Network')
    ..aOM<NetworkDiagnosticDTO>(4, _omitFieldNames ? '' : 'NetworkDiagnostic',
        protoName: 'NetworkDiagnostic',
        subBuilder: NetworkDiagnosticDTO.$_createMessage)
    ..aOB(5, _omitFieldNames ? '' : 'SupportsPinnedAddressFallback',
        protoName: 'SupportsPinnedAddressFallback')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetViewInfoResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetViewInfoResponse copyWith(void Function(GetViewInfoResponse) updates) =>
      super.copyWith((message) => updates(message as GetViewInfoResponse))
          as GetViewInfoResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use GetViewInfoResponse() / GetViewInfoResponse.new instead')
  static GetViewInfoResponse create() => GetViewInfoResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetViewInfoResponse._();
  @$core.override
  GetViewInfoResponse createEmptyInstance() => GetViewInfoResponse._();
  @$core.pragma('dart2js:noInline')
  static GetViewInfoResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetViewInfoResponse>(
          GetViewInfoResponse.$_createMessage);
  static GetViewInfoResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get connectionNum => $_getIZ(0);
  @$pb.TagNumber(1)
  set connectionNum($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConnectionNum() => $_has(0);
  @$pb.TagNumber(1)
  void clearConnectionNum() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get onForwardNum => $_getIZ(1);
  @$pb.TagNumber(2)
  set onForwardNum($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOnForwardNum() => $_has(1);
  @$pb.TagNumber(2)
  void clearOnForwardNum() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get network => $_getSZ(2);
  @$pb.TagNumber(3)
  set network($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNetwork() => $_has(2);
  @$pb.TagNumber(3)
  void clearNetwork() => $_clearField(3);

  @$pb.TagNumber(4)
  NetworkDiagnosticDTO get networkDiagnostic => $_getN(3);
  @$pb.TagNumber(4)
  set networkDiagnostic(NetworkDiagnosticDTO value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasNetworkDiagnostic() => $_has(3);
  @$pb.TagNumber(4)
  void clearNetworkDiagnostic() => $_clearField(4);
  @$pb.TagNumber(4)
  NetworkDiagnosticDTO ensureNetworkDiagnostic() => $_ensure(3);

  @$pb.TagNumber(5)
  $core.bool get supportsPinnedAddressFallback => $_getBF(4);
  @$pb.TagNumber(5)
  set supportsPinnedAddressFallback($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSupportsPinnedAddressFallback() => $_has(4);
  @$pb.TagNumber(5)
  void clearSupportsPinnedAddressFallback() => $_clearField(5);
}

/// GetVersionResponse describes the running core binary.
class GetVersionResponse extends $pb.GeneratedMessage {
  factory GetVersionResponse({
    $core.String? version,
    $core.String? commit,
    $core.String? date,
    $core.String? go,
    $core.String? platform,
    $core.bool? dirty,
  }) {
    final result = GetVersionResponse._();
    if (version != null) result.version = version;
    if (commit != null) result.commit = commit;
    if (date != null) result.date = date;
    if (go != null) result.go = go;
    if (platform != null) result.platform = platform;
    if (dirty != null) result.dirty = dirty;
    return result;
  }

  GetVersionResponse._();

  factory GetVersionResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetVersionResponse()..mergeFromBuffer(data, registry);
  factory GetVersionResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetVersionResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetVersionResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetVersionResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Version', protoName: 'Version')
    ..aOS(2, _omitFieldNames ? '' : 'Commit', protoName: 'Commit')
    ..aOS(3, _omitFieldNames ? '' : 'Date', protoName: 'Date')
    ..aOS(4, _omitFieldNames ? '' : 'Go', protoName: 'Go')
    ..aOS(5, _omitFieldNames ? '' : 'Platform', protoName: 'Platform')
    ..aOB(6, _omitFieldNames ? '' : 'Dirty', protoName: 'Dirty')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetVersionResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetVersionResponse copyWith(void Function(GetVersionResponse) updates) =>
      super.copyWith((message) => updates(message as GetVersionResponse))
          as GetVersionResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetVersionResponse() / GetVersionResponse.new instead')
  static GetVersionResponse create() => GetVersionResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetVersionResponse._();
  @$core.override
  GetVersionResponse createEmptyInstance() => GetVersionResponse._();
  @$core.pragma('dart2js:noInline')
  static GetVersionResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetVersionResponse>(
          GetVersionResponse.$_createMessage);
  static GetVersionResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get version => $_getSZ(0);
  @$pb.TagNumber(1)
  set version($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearVersion() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get commit => $_getSZ(1);
  @$pb.TagNumber(2)
  set commit($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCommit() => $_has(1);
  @$pb.TagNumber(2)
  void clearCommit() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get date => $_getSZ(2);
  @$pb.TagNumber(3)
  set date($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDate() => $_has(2);
  @$pb.TagNumber(3)
  void clearDate() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get go => $_getSZ(3);
  @$pb.TagNumber(4)
  set go($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasGo() => $_has(3);
  @$pb.TagNumber(4)
  void clearGo() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get platform => $_getSZ(4);
  @$pb.TagNumber(5)
  set platform($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPlatform() => $_has(4);
  @$pb.TagNumber(5)
  void clearPlatform() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get dirty => $_getBF(5);
  @$pb.TagNumber(6)
  set dirty($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDirty() => $_has(5);
  @$pb.TagNumber(6)
  void clearDirty() => $_clearField(6);
}

class ToPubKeyConnectRequest extends $pb.GeneratedMessage {
  factory ToPubKeyConnectRequest({
    $core.String? pubKey,
  }) {
    final result = ToPubKeyConnectRequest._();
    if (pubKey != null) result.pubKey = pubKey;
    return result;
  }

  ToPubKeyConnectRequest._();

  factory ToPubKeyConnectRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ToPubKeyConnectRequest()..mergeFromBuffer(data, registry);
  factory ToPubKeyConnectRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ToPubKeyConnectRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ToPubKeyConnectRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: ToPubKeyConnectRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PubKey', protoName: 'PubKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ToPubKeyConnectRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ToPubKeyConnectRequest copyWith(
          void Function(ToPubKeyConnectRequest) updates) =>
      super.copyWith((message) => updates(message as ToPubKeyConnectRequest))
          as ToPubKeyConnectRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ToPubKeyConnectRequest() / ToPubKeyConnectRequest.new instead')
  static ToPubKeyConnectRequest create() => ToPubKeyConnectRequest._();
  static $pb.GeneratedMessage $_createMessage() => ToPubKeyConnectRequest._();
  @$core.override
  ToPubKeyConnectRequest createEmptyInstance() => ToPubKeyConnectRequest._();
  @$core.pragma('dart2js:noInline')
  static ToPubKeyConnectRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ToPubKeyConnectRequest>(
          ToPubKeyConnectRequest.$_createMessage);
  static ToPubKeyConnectRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get pubKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set pubKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPubKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPubKey() => $_clearField(1);
}

class OpenForwardRequest extends $pb.GeneratedMessage {
  factory OpenForwardRequest({
    $core.String? targetName,
    $core.String? forwardName,
    $core.String? listenAddr,
  }) {
    final result = OpenForwardRequest._();
    if (targetName != null) result.targetName = targetName;
    if (forwardName != null) result.forwardName = forwardName;
    if (listenAddr != null) result.listenAddr = listenAddr;
    return result;
  }

  OpenForwardRequest._();

  factory OpenForwardRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OpenForwardRequest()..mergeFromBuffer(data, registry);
  factory OpenForwardRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OpenForwardRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OpenForwardRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: OpenForwardRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'TargetName', protoName: 'TargetName')
    ..aOS(2, _omitFieldNames ? '' : 'ForwardName', protoName: 'ForwardName')
    ..aOS(3, _omitFieldNames ? '' : 'ListenAddr', protoName: 'ListenAddr')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OpenForwardRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OpenForwardRequest copyWith(void Function(OpenForwardRequest) updates) =>
      super.copyWith((message) => updates(message as OpenForwardRequest))
          as OpenForwardRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use OpenForwardRequest() / OpenForwardRequest.new instead')
  static OpenForwardRequest create() => OpenForwardRequest._();
  static $pb.GeneratedMessage $_createMessage() => OpenForwardRequest._();
  @$core.override
  OpenForwardRequest createEmptyInstance() => OpenForwardRequest._();
  @$core.pragma('dart2js:noInline')
  static OpenForwardRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OpenForwardRequest>(
          OpenForwardRequest.$_createMessage);
  static OpenForwardRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get targetName => $_getSZ(0);
  @$pb.TagNumber(1)
  set targetName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetName() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get forwardName => $_getSZ(1);
  @$pb.TagNumber(2)
  set forwardName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasForwardName() => $_has(1);
  @$pb.TagNumber(2)
  void clearForwardName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get listenAddr => $_getSZ(2);
  @$pb.TagNumber(3)
  set listenAddr($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasListenAddr() => $_has(2);
  @$pb.TagNumber(3)
  void clearListenAddr() => $_clearField(3);
}

class TrustPeerRequest extends $pb.GeneratedMessage {
  factory TrustPeerRequest({
    $core.String? publicKey,
    $core.String? label,
    $core.bool? remove,
  }) {
    final result = TrustPeerRequest._();
    if (publicKey != null) result.publicKey = publicKey;
    if (label != null) result.label = label;
    if (remove != null) result.remove = remove;
    return result;
  }

  TrustPeerRequest._();

  factory TrustPeerRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrustPeerRequest()..mergeFromBuffer(data, registry);
  factory TrustPeerRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrustPeerRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TrustPeerRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TrustPeerRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PublicKey', protoName: 'PublicKey')
    ..aOS(2, _omitFieldNames ? '' : 'Label', protoName: 'Label')
    ..aOB(3, _omitFieldNames ? '' : 'Remove', protoName: 'Remove')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrustPeerRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrustPeerRequest copyWith(void Function(TrustPeerRequest) updates) =>
      super.copyWith((message) => updates(message as TrustPeerRequest))
          as TrustPeerRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TrustPeerRequest() / TrustPeerRequest.new instead')
  static TrustPeerRequest create() => TrustPeerRequest._();
  static $pb.GeneratedMessage $_createMessage() => TrustPeerRequest._();
  @$core.override
  TrustPeerRequest createEmptyInstance() => TrustPeerRequest._();
  @$core.pragma('dart2js:noInline')
  static TrustPeerRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TrustPeerRequest>(
          TrustPeerRequest.$_createMessage);
  static TrustPeerRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get label => $_getSZ(1);
  @$pb.TagNumber(2)
  set label($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLabel() => $_has(1);
  @$pb.TagNumber(2)
  void clearLabel() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get remove => $_getBF(2);
  @$pb.TagNumber(3)
  set remove($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRemove() => $_has(2);
  @$pb.TagNumber(3)
  void clearRemove() => $_clearField(3);
}

class PeerPermissionGrant extends $pb.GeneratedMessage {
  factory PeerPermissionGrant({
    $core.String? capability,
    $core.String? network,
    $core.String? protocol,
    $core.int? portStart,
    $core.int? portEnd,
  }) {
    final result = PeerPermissionGrant._();
    if (capability != null) result.capability = capability;
    if (network != null) result.network = network;
    if (protocol != null) result.protocol = protocol;
    if (portStart != null) result.portStart = portStart;
    if (portEnd != null) result.portEnd = portEnd;
    return result;
  }

  PeerPermissionGrant._();

  factory PeerPermissionGrant.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerPermissionGrant()..mergeFromBuffer(data, registry);
  factory PeerPermissionGrant.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerPermissionGrant()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PeerPermissionGrant',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: PeerPermissionGrant.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Capability', protoName: 'Capability')
    ..aOS(2, _omitFieldNames ? '' : 'Network', protoName: 'Network')
    ..aOS(3, _omitFieldNames ? '' : 'Protocol', protoName: 'Protocol')
    ..aI(4, _omitFieldNames ? '' : 'PortStart',
        protoName: 'PortStart', fieldType: $pb.PbFieldType.OU3)
    ..aI(5, _omitFieldNames ? '' : 'PortEnd',
        protoName: 'PortEnd', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerPermissionGrant clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerPermissionGrant copyWith(void Function(PeerPermissionGrant) updates) =>
      super.copyWith((message) => updates(message as PeerPermissionGrant))
          as PeerPermissionGrant;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use PeerPermissionGrant() / PeerPermissionGrant.new instead')
  static PeerPermissionGrant create() => PeerPermissionGrant._();
  static $pb.GeneratedMessage $_createMessage() => PeerPermissionGrant._();
  @$core.override
  PeerPermissionGrant createEmptyInstance() => PeerPermissionGrant._();
  @$core.pragma('dart2js:noInline')
  static PeerPermissionGrant getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PeerPermissionGrant>(
          PeerPermissionGrant.$_createMessage);
  static PeerPermissionGrant? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get capability => $_getSZ(0);
  @$pb.TagNumber(1)
  set capability($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCapability() => $_has(0);
  @$pb.TagNumber(1)
  void clearCapability() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get network => $_getSZ(1);
  @$pb.TagNumber(2)
  set network($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNetwork() => $_has(1);
  @$pb.TagNumber(2)
  void clearNetwork() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get protocol => $_getSZ(2);
  @$pb.TagNumber(3)
  set protocol($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasProtocol() => $_has(2);
  @$pb.TagNumber(3)
  void clearProtocol() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get portStart => $_getIZ(3);
  @$pb.TagNumber(4)
  set portStart($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPortStart() => $_has(3);
  @$pb.TagNumber(4)
  void clearPortStart() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get portEnd => $_getIZ(4);
  @$pb.TagNumber(5)
  set portEnd($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPortEnd() => $_has(4);
  @$pb.TagNumber(5)
  void clearPortEnd() => $_clearField(5);
}

class GetPeerPermissionsRequest extends $pb.GeneratedMessage {
  factory GetPeerPermissionsRequest({
    $core.String? publicKey,
  }) {
    final result = GetPeerPermissionsRequest._();
    if (publicKey != null) result.publicKey = publicKey;
    return result;
  }

  GetPeerPermissionsRequest._();

  factory GetPeerPermissionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPeerPermissionsRequest()..mergeFromBuffer(data, registry);
  factory GetPeerPermissionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPeerPermissionsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetPeerPermissionsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetPeerPermissionsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PublicKey', protoName: 'PublicKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPeerPermissionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPeerPermissionsRequest copyWith(
          void Function(GetPeerPermissionsRequest) updates) =>
      super.copyWith((message) => updates(message as GetPeerPermissionsRequest))
          as GetPeerPermissionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetPeerPermissionsRequest() / GetPeerPermissionsRequest.new instead')
  static GetPeerPermissionsRequest create() => GetPeerPermissionsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetPeerPermissionsRequest._();
  @$core.override
  GetPeerPermissionsRequest createEmptyInstance() =>
      GetPeerPermissionsRequest._();
  @$core.pragma('dart2js:noInline')
  static GetPeerPermissionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetPeerPermissionsRequest>(
          GetPeerPermissionsRequest.$_createMessage);
  static GetPeerPermissionsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);
}

class PeerAdvertisedRoute extends $pb.GeneratedMessage {
  factory PeerAdvertisedRoute({
    $core.String? network,
    $core.bool? authorized,
    $core.bool? installed,
    $core.String? state,
    $core.String? detail,
  }) {
    final result = PeerAdvertisedRoute._();
    if (network != null) result.network = network;
    if (authorized != null) result.authorized = authorized;
    if (installed != null) result.installed = installed;
    if (state != null) result.state = state;
    if (detail != null) result.detail = detail;
    return result;
  }

  PeerAdvertisedRoute._();

  factory PeerAdvertisedRoute.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerAdvertisedRoute()..mergeFromBuffer(data, registry);
  factory PeerAdvertisedRoute.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerAdvertisedRoute()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PeerAdvertisedRoute',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: PeerAdvertisedRoute.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Network', protoName: 'Network')
    ..aOB(2, _omitFieldNames ? '' : 'Authorized', protoName: 'Authorized')
    ..aOB(3, _omitFieldNames ? '' : 'Installed', protoName: 'Installed')
    ..aOS(4, _omitFieldNames ? '' : 'State', protoName: 'State')
    ..aOS(5, _omitFieldNames ? '' : 'Detail', protoName: 'Detail')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerAdvertisedRoute clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerAdvertisedRoute copyWith(void Function(PeerAdvertisedRoute) updates) =>
      super.copyWith((message) => updates(message as PeerAdvertisedRoute))
          as PeerAdvertisedRoute;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use PeerAdvertisedRoute() / PeerAdvertisedRoute.new instead')
  static PeerAdvertisedRoute create() => PeerAdvertisedRoute._();
  static $pb.GeneratedMessage $_createMessage() => PeerAdvertisedRoute._();
  @$core.override
  PeerAdvertisedRoute createEmptyInstance() => PeerAdvertisedRoute._();
  @$core.pragma('dart2js:noInline')
  static PeerAdvertisedRoute getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PeerAdvertisedRoute>(
          PeerAdvertisedRoute.$_createMessage);
  static PeerAdvertisedRoute? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get network => $_getSZ(0);
  @$pb.TagNumber(1)
  set network($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNetwork() => $_has(0);
  @$pb.TagNumber(1)
  void clearNetwork() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get authorized => $_getBF(1);
  @$pb.TagNumber(2)
  set authorized($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAuthorized() => $_has(1);
  @$pb.TagNumber(2)
  void clearAuthorized() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get installed => $_getBF(2);
  @$pb.TagNumber(3)
  set installed($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasInstalled() => $_has(2);
  @$pb.TagNumber(3)
  void clearInstalled() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get state => $_getSZ(3);
  @$pb.TagNumber(4)
  set state($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasState() => $_has(3);
  @$pb.TagNumber(4)
  void clearState() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get detail => $_getSZ(4);
  @$pb.TagNumber(5)
  set detail($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDetail() => $_has(4);
  @$pb.TagNumber(5)
  void clearDetail() => $_clearField(5);
}

class GetPeerPermissionsResponse extends $pb.GeneratedMessage {
  factory GetPeerPermissionsResponse({
    $core.Iterable<PeerPermissionGrant>? grants,
    $core.Iterable<PeerAdvertisedRoute>? routes,
    $core.bool? accountPeer,
  }) {
    final result = GetPeerPermissionsResponse._();
    if (grants != null) result.grants.addAll(grants);
    if (routes != null) result.routes.addAll(routes);
    if (accountPeer != null) result.accountPeer = accountPeer;
    return result;
  }

  GetPeerPermissionsResponse._();

  factory GetPeerPermissionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPeerPermissionsResponse()..mergeFromBuffer(data, registry);
  factory GetPeerPermissionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPeerPermissionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetPeerPermissionsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: GetPeerPermissionsResponse.$_createMessage)
    ..pPM<PeerPermissionGrant>(1, _omitFieldNames ? '' : 'Grants',
        protoName: 'Grants', subBuilder: PeerPermissionGrant.$_createMessage)
    ..pPM<PeerAdvertisedRoute>(2, _omitFieldNames ? '' : 'Routes',
        protoName: 'Routes', subBuilder: PeerAdvertisedRoute.$_createMessage)
    ..aOB(3, _omitFieldNames ? '' : 'AccountPeer', protoName: 'AccountPeer')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPeerPermissionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPeerPermissionsResponse copyWith(
          void Function(GetPeerPermissionsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetPeerPermissionsResponse))
          as GetPeerPermissionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetPeerPermissionsResponse() / GetPeerPermissionsResponse.new instead')
  static GetPeerPermissionsResponse create() => GetPeerPermissionsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetPeerPermissionsResponse._();
  @$core.override
  GetPeerPermissionsResponse createEmptyInstance() =>
      GetPeerPermissionsResponse._();
  @$core.pragma('dart2js:noInline')
  static GetPeerPermissionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetPeerPermissionsResponse>(
          GetPeerPermissionsResponse.$_createMessage);
  static GetPeerPermissionsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<PeerPermissionGrant> get grants => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<PeerAdvertisedRoute> get routes => $_getList(1);

  @$pb.TagNumber(3)
  $core.bool get accountPeer => $_getBF(2);
  @$pb.TagNumber(3)
  set accountPeer($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAccountPeer() => $_has(2);
  @$pb.TagNumber(3)
  void clearAccountPeer() => $_clearField(3);
}

class RouteSettings extends $pb.GeneratedMessage {
  factory RouteSettings({
    $core.Iterable<$core.String>? sharedLANs,
    $core.bool? autoRoute,
  }) {
    final result = RouteSettings._();
    if (sharedLANs != null) result.sharedLANs.addAll(sharedLANs);
    if (autoRoute != null) result.autoRoute = autoRoute;
    return result;
  }

  RouteSettings._();

  factory RouteSettings.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RouteSettings()..mergeFromBuffer(data, registry);
  factory RouteSettings.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RouteSettings()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RouteSettings',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: RouteSettings.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'SharedLANs', protoName: 'SharedLANs')
    ..aOB(2, _omitFieldNames ? '' : 'AutoRoute', protoName: 'AutoRoute')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RouteSettings clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RouteSettings copyWith(void Function(RouteSettings) updates) =>
      super.copyWith((message) => updates(message as RouteSettings))
          as RouteSettings;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RouteSettings() / RouteSettings.new instead')
  static RouteSettings create() => RouteSettings._();
  static $pb.GeneratedMessage $_createMessage() => RouteSettings._();
  @$core.override
  RouteSettings createEmptyInstance() => RouteSettings._();
  @$core.pragma('dart2js:noInline')
  static RouteSettings getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RouteSettings>(
          RouteSettings.$_createMessage);
  static RouteSettings? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get sharedLANs => $_getList(0);

  @$pb.TagNumber(2)
  $core.bool get autoRoute => $_getBF(1);
  @$pb.TagNumber(2)
  set autoRoute($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAutoRoute() => $_has(1);
  @$pb.TagNumber(2)
  void clearAutoRoute() => $_clearField(2);
}

class RouteStatusEntry extends $pb.GeneratedMessage {
  factory RouteStatusEntry({
    $core.String? publicKey,
    $core.String? peerName,
    $core.String? network,
    $core.String? gatewayIP,
    $core.String? interface,
    $core.bool? authorized,
    $core.bool? installed,
    $core.String? state,
    $core.String? detail,
    $core.String? updatedAt,
  }) {
    final result = RouteStatusEntry._();
    if (publicKey != null) result.publicKey = publicKey;
    if (peerName != null) result.peerName = peerName;
    if (network != null) result.network = network;
    if (gatewayIP != null) result.gatewayIP = gatewayIP;
    if (interface != null) result.interface = interface;
    if (authorized != null) result.authorized = authorized;
    if (installed != null) result.installed = installed;
    if (state != null) result.state = state;
    if (detail != null) result.detail = detail;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  RouteStatusEntry._();

  factory RouteStatusEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RouteStatusEntry()..mergeFromBuffer(data, registry);
  factory RouteStatusEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RouteStatusEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RouteStatusEntry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: RouteStatusEntry.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PublicKey', protoName: 'PublicKey')
    ..aOS(2, _omitFieldNames ? '' : 'PeerName', protoName: 'PeerName')
    ..aOS(3, _omitFieldNames ? '' : 'Network', protoName: 'Network')
    ..aOS(4, _omitFieldNames ? '' : 'GatewayIP', protoName: 'GatewayIP')
    ..aOS(5, _omitFieldNames ? '' : 'Interface', protoName: 'Interface')
    ..aOB(6, _omitFieldNames ? '' : 'Authorized', protoName: 'Authorized')
    ..aOB(7, _omitFieldNames ? '' : 'Installed', protoName: 'Installed')
    ..aOS(8, _omitFieldNames ? '' : 'State', protoName: 'State')
    ..aOS(9, _omitFieldNames ? '' : 'Detail', protoName: 'Detail')
    ..aOS(10, _omitFieldNames ? '' : 'UpdatedAt', protoName: 'UpdatedAt')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RouteStatusEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RouteStatusEntry copyWith(void Function(RouteStatusEntry) updates) =>
      super.copyWith((message) => updates(message as RouteStatusEntry))
          as RouteStatusEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RouteStatusEntry() / RouteStatusEntry.new instead')
  static RouteStatusEntry create() => RouteStatusEntry._();
  static $pb.GeneratedMessage $_createMessage() => RouteStatusEntry._();
  @$core.override
  RouteStatusEntry createEmptyInstance() => RouteStatusEntry._();
  @$core.pragma('dart2js:noInline')
  static RouteStatusEntry getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RouteStatusEntry>(
          RouteStatusEntry.$_createMessage);
  static RouteStatusEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get peerName => $_getSZ(1);
  @$pb.TagNumber(2)
  set peerName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPeerName() => $_has(1);
  @$pb.TagNumber(2)
  void clearPeerName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get network => $_getSZ(2);
  @$pb.TagNumber(3)
  set network($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNetwork() => $_has(2);
  @$pb.TagNumber(3)
  void clearNetwork() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get gatewayIP => $_getSZ(3);
  @$pb.TagNumber(4)
  set gatewayIP($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasGatewayIP() => $_has(3);
  @$pb.TagNumber(4)
  void clearGatewayIP() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get interface => $_getSZ(4);
  @$pb.TagNumber(5)
  set interface($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasInterface() => $_has(4);
  @$pb.TagNumber(5)
  void clearInterface() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get authorized => $_getBF(5);
  @$pb.TagNumber(6)
  set authorized($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasAuthorized() => $_has(5);
  @$pb.TagNumber(6)
  void clearAuthorized() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get installed => $_getBF(6);
  @$pb.TagNumber(7)
  set installed($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasInstalled() => $_has(6);
  @$pb.TagNumber(7)
  void clearInstalled() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get state => $_getSZ(7);
  @$pb.TagNumber(8)
  set state($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasState() => $_has(7);
  @$pb.TagNumber(8)
  void clearState() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get detail => $_getSZ(8);
  @$pb.TagNumber(9)
  set detail($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasDetail() => $_has(8);
  @$pb.TagNumber(9)
  void clearDetail() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.String get updatedAt => $_getSZ(9);
  @$pb.TagNumber(10)
  set updatedAt($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasUpdatedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearUpdatedAt() => $_clearField(10);
}

class RouteStatusResponse extends $pb.GeneratedMessage {
  factory RouteStatusResponse({
    RouteSettings? settings,
    $core.Iterable<RouteStatusEntry>? routes,
    $core.bool? tunActive,
    $core.String? tunInterface,
    $core.String? tunLocalIP,
  }) {
    final result = RouteStatusResponse._();
    if (settings != null) result.settings = settings;
    if (routes != null) result.routes.addAll(routes);
    if (tunActive != null) result.tunActive = tunActive;
    if (tunInterface != null) result.tunInterface = tunInterface;
    if (tunLocalIP != null) result.tunLocalIP = tunLocalIP;
    return result;
  }

  RouteStatusResponse._();

  factory RouteStatusResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RouteStatusResponse()..mergeFromBuffer(data, registry);
  factory RouteStatusResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RouteStatusResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RouteStatusResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: RouteStatusResponse.$_createMessage)
    ..aOM<RouteSettings>(1, _omitFieldNames ? '' : 'Settings',
        protoName: 'Settings', subBuilder: RouteSettings.$_createMessage)
    ..pPM<RouteStatusEntry>(2, _omitFieldNames ? '' : 'Routes',
        protoName: 'Routes', subBuilder: RouteStatusEntry.$_createMessage)
    ..aOB(3, _omitFieldNames ? '' : 'TunActive', protoName: 'TunActive')
    ..aOS(4, _omitFieldNames ? '' : 'TunInterface', protoName: 'TunInterface')
    ..aOS(5, _omitFieldNames ? '' : 'TunLocalIP', protoName: 'TunLocalIP')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RouteStatusResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RouteStatusResponse copyWith(void Function(RouteStatusResponse) updates) =>
      super.copyWith((message) => updates(message as RouteStatusResponse))
          as RouteStatusResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use RouteStatusResponse() / RouteStatusResponse.new instead')
  static RouteStatusResponse create() => RouteStatusResponse._();
  static $pb.GeneratedMessage $_createMessage() => RouteStatusResponse._();
  @$core.override
  RouteStatusResponse createEmptyInstance() => RouteStatusResponse._();
  @$core.pragma('dart2js:noInline')
  static RouteStatusResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RouteStatusResponse>(
          RouteStatusResponse.$_createMessage);
  static RouteStatusResponse? _defaultInstance;

  @$pb.TagNumber(1)
  RouteSettings get settings => $_getN(0);
  @$pb.TagNumber(1)
  set settings(RouteSettings value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSettings() => $_has(0);
  @$pb.TagNumber(1)
  void clearSettings() => $_clearField(1);
  @$pb.TagNumber(1)
  RouteSettings ensureSettings() => $_ensure(0);

  @$pb.TagNumber(2)
  $pb.PbList<RouteStatusEntry> get routes => $_getList(1);

  @$pb.TagNumber(3)
  $core.bool get tunActive => $_getBF(2);
  @$pb.TagNumber(3)
  set tunActive($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTunActive() => $_has(2);
  @$pb.TagNumber(3)
  void clearTunActive() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get tunInterface => $_getSZ(3);
  @$pb.TagNumber(4)
  set tunInterface($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTunInterface() => $_has(3);
  @$pb.TagNumber(4)
  void clearTunInterface() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get tunLocalIP => $_getSZ(4);
  @$pb.TagNumber(5)
  set tunLocalIP($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTunLocalIP() => $_has(4);
  @$pb.TagNumber(5)
  void clearTunLocalIP() => $_clearField(5);
}

class SetPeerPermissionRequest extends $pb.GeneratedMessage {
  factory SetPeerPermissionRequest({
    $core.String? publicKey,
    $core.String? capability,
    $core.String? network,
    $core.String? protocol,
    $core.int? portStart,
    $core.int? portEnd,
    $core.bool? remove,
  }) {
    final result = SetPeerPermissionRequest._();
    if (publicKey != null) result.publicKey = publicKey;
    if (capability != null) result.capability = capability;
    if (network != null) result.network = network;
    if (protocol != null) result.protocol = protocol;
    if (portStart != null) result.portStart = portStart;
    if (portEnd != null) result.portEnd = portEnd;
    if (remove != null) result.remove = remove;
    return result;
  }

  SetPeerPermissionRequest._();

  factory SetPeerPermissionRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPeerPermissionRequest()..mergeFromBuffer(data, registry);
  factory SetPeerPermissionRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPeerPermissionRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetPeerPermissionRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: SetPeerPermissionRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PublicKey', protoName: 'PublicKey')
    ..aOS(2, _omitFieldNames ? '' : 'Capability', protoName: 'Capability')
    ..aOS(3, _omitFieldNames ? '' : 'Network', protoName: 'Network')
    ..aOS(4, _omitFieldNames ? '' : 'Protocol', protoName: 'Protocol')
    ..aI(5, _omitFieldNames ? '' : 'PortStart',
        protoName: 'PortStart', fieldType: $pb.PbFieldType.OU3)
    ..aI(6, _omitFieldNames ? '' : 'PortEnd',
        protoName: 'PortEnd', fieldType: $pb.PbFieldType.OU3)
    ..aOB(7, _omitFieldNames ? '' : 'Remove', protoName: 'Remove')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPeerPermissionRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPeerPermissionRequest copyWith(
          void Function(SetPeerPermissionRequest) updates) =>
      super.copyWith((message) => updates(message as SetPeerPermissionRequest))
          as SetPeerPermissionRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetPeerPermissionRequest() / SetPeerPermissionRequest.new instead')
  static SetPeerPermissionRequest create() => SetPeerPermissionRequest._();
  static $pb.GeneratedMessage $_createMessage() => SetPeerPermissionRequest._();
  @$core.override
  SetPeerPermissionRequest createEmptyInstance() =>
      SetPeerPermissionRequest._();
  @$core.pragma('dart2js:noInline')
  static SetPeerPermissionRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetPeerPermissionRequest>(
          SetPeerPermissionRequest.$_createMessage);
  static SetPeerPermissionRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get capability => $_getSZ(1);
  @$pb.TagNumber(2)
  set capability($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCapability() => $_has(1);
  @$pb.TagNumber(2)
  void clearCapability() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get network => $_getSZ(2);
  @$pb.TagNumber(3)
  set network($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNetwork() => $_has(2);
  @$pb.TagNumber(3)
  void clearNetwork() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get protocol => $_getSZ(3);
  @$pb.TagNumber(4)
  set protocol($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProtocol() => $_has(3);
  @$pb.TagNumber(4)
  void clearProtocol() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get portStart => $_getIZ(4);
  @$pb.TagNumber(5)
  set portStart($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPortStart() => $_has(4);
  @$pb.TagNumber(5)
  void clearPortStart() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get portEnd => $_getIZ(5);
  @$pb.TagNumber(6)
  set portEnd($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPortEnd() => $_has(5);
  @$pb.TagNumber(6)
  void clearPortEnd() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get remove => $_getBF(6);
  @$pb.TagNumber(7)
  set remove($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasRemove() => $_has(6);
  @$pb.TagNumber(7)
  void clearRemove() => $_clearField(7);
}

class NetworkDiagnosticDTO extends $pb.GeneratedMessage {
  factory NetworkDiagnosticDTO({
    $core.String? state,
    $core.bool? reachable,
    $core.String? mappedAddr,
    $core.String? mapping,
    $core.String? filtering,
    $core.String? server,
    $core.String? checkedAt,
    $core.String? detail,
    $core.String? scope,
  }) {
    final result = NetworkDiagnosticDTO._();
    if (state != null) result.state = state;
    if (reachable != null) result.reachable = reachable;
    if (mappedAddr != null) result.mappedAddr = mappedAddr;
    if (mapping != null) result.mapping = mapping;
    if (filtering != null) result.filtering = filtering;
    if (server != null) result.server = server;
    if (checkedAt != null) result.checkedAt = checkedAt;
    if (detail != null) result.detail = detail;
    if (scope != null) result.scope = scope;
    return result;
  }

  NetworkDiagnosticDTO._();

  factory NetworkDiagnosticDTO.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NetworkDiagnosticDTO()..mergeFromBuffer(data, registry);
  factory NetworkDiagnosticDTO.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      NetworkDiagnosticDTO()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'NetworkDiagnosticDTO',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: NetworkDiagnosticDTO.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'State', protoName: 'State')
    ..aOB(2, _omitFieldNames ? '' : 'Reachable', protoName: 'Reachable')
    ..aOS(3, _omitFieldNames ? '' : 'MappedAddr', protoName: 'MappedAddr')
    ..aOS(4, _omitFieldNames ? '' : 'Mapping', protoName: 'Mapping')
    ..aOS(5, _omitFieldNames ? '' : 'Filtering', protoName: 'Filtering')
    ..aOS(6, _omitFieldNames ? '' : 'Server', protoName: 'Server')
    ..aOS(7, _omitFieldNames ? '' : 'CheckedAt', protoName: 'CheckedAt')
    ..aOS(8, _omitFieldNames ? '' : 'Detail', protoName: 'Detail')
    ..aOS(9, _omitFieldNames ? '' : 'Scope', protoName: 'Scope')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NetworkDiagnosticDTO clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  NetworkDiagnosticDTO copyWith(void Function(NetworkDiagnosticDTO) updates) =>
      super.copyWith((message) => updates(message as NetworkDiagnosticDTO))
          as NetworkDiagnosticDTO;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use NetworkDiagnosticDTO() / NetworkDiagnosticDTO.new instead')
  static NetworkDiagnosticDTO create() => NetworkDiagnosticDTO._();
  static $pb.GeneratedMessage $_createMessage() => NetworkDiagnosticDTO._();
  @$core.override
  NetworkDiagnosticDTO createEmptyInstance() => NetworkDiagnosticDTO._();
  @$core.pragma('dart2js:noInline')
  static NetworkDiagnosticDTO getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<NetworkDiagnosticDTO>(
          NetworkDiagnosticDTO.$_createMessage);
  static NetworkDiagnosticDTO? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get state => $_getSZ(0);
  @$pb.TagNumber(1)
  set state($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasState() => $_has(0);
  @$pb.TagNumber(1)
  void clearState() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get reachable => $_getBF(1);
  @$pb.TagNumber(2)
  set reachable($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReachable() => $_has(1);
  @$pb.TagNumber(2)
  void clearReachable() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get mappedAddr => $_getSZ(2);
  @$pb.TagNumber(3)
  set mappedAddr($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMappedAddr() => $_has(2);
  @$pb.TagNumber(3)
  void clearMappedAddr() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get mapping => $_getSZ(3);
  @$pb.TagNumber(4)
  set mapping($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMapping() => $_has(3);
  @$pb.TagNumber(4)
  void clearMapping() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get filtering => $_getSZ(4);
  @$pb.TagNumber(5)
  set filtering($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFiltering() => $_has(4);
  @$pb.TagNumber(5)
  void clearFiltering() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get server => $_getSZ(5);
  @$pb.TagNumber(6)
  set server($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasServer() => $_has(5);
  @$pb.TagNumber(6)
  void clearServer() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get checkedAt => $_getSZ(6);
  @$pb.TagNumber(7)
  set checkedAt($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasCheckedAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearCheckedAt() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get detail => $_getSZ(7);
  @$pb.TagNumber(8)
  set detail($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasDetail() => $_has(7);
  @$pb.TagNumber(8)
  void clearDetail() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get scope => $_getSZ(8);
  @$pb.TagNumber(9)
  set scope($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasScope() => $_has(8);
  @$pb.TagNumber(9)
  void clearScope() => $_clearField(9);
}

class ConnectRequest extends $pb.GeneratedMessage {
  factory ConnectRequest({
    $core.String? target,
    $core.String? discoveryPublicKey,
    $core.String? expectedPeerKey,
  }) {
    final result = ConnectRequest._();
    if (target != null) result.target = target;
    if (discoveryPublicKey != null)
      result.discoveryPublicKey = discoveryPublicKey;
    if (expectedPeerKey != null) result.expectedPeerKey = expectedPeerKey;
    return result;
  }

  ConnectRequest._();

  factory ConnectRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConnectRequest()..mergeFromBuffer(data, registry);
  factory ConnectRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConnectRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConnectRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: ConnectRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Target', protoName: 'Target')
    ..aOS(2, _omitFieldNames ? '' : 'DiscoveryPublicKey',
        protoName: 'DiscoveryPublicKey')
    ..aOS(3, _omitFieldNames ? '' : 'ExpectedPeerKey',
        protoName: 'ExpectedPeerKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConnectRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConnectRequest copyWith(void Function(ConnectRequest) updates) =>
      super.copyWith((message) => updates(message as ConnectRequest))
          as ConnectRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ConnectRequest() / ConnectRequest.new instead')
  static ConnectRequest create() => ConnectRequest._();
  static $pb.GeneratedMessage $_createMessage() => ConnectRequest._();
  @$core.override
  ConnectRequest createEmptyInstance() => ConnectRequest._();
  @$core.pragma('dart2js:noInline')
  static ConnectRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ConnectRequest>(
          ConnectRequest.$_createMessage);
  static ConnectRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get target => $_getSZ(0);
  @$pb.TagNumber(1)
  set target($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTarget() => $_has(0);
  @$pb.TagNumber(1)
  void clearTarget() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get discoveryPublicKey => $_getSZ(1);
  @$pb.TagNumber(2)
  set discoveryPublicKey($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDiscoveryPublicKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearDiscoveryPublicKey() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get expectedPeerKey => $_getSZ(2);
  @$pb.TagNumber(3)
  set expectedPeerKey($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedPeerKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedPeerKey() => $_clearField(3);
}

class DiscoveryPreferences extends $pb.GeneratedMessage {
  factory DiscoveryPreferences({
    $core.bool? preferIPv6,
  }) {
    final result = DiscoveryPreferences._();
    if (preferIPv6 != null) result.preferIPv6 = preferIPv6;
    return result;
  }

  DiscoveryPreferences._();

  factory DiscoveryPreferences.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DiscoveryPreferences()..mergeFromBuffer(data, registry);
  factory DiscoveryPreferences.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DiscoveryPreferences()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DiscoveryPreferences',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: DiscoveryPreferences.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'PreferIPv6', protoName: 'PreferIPv6')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiscoveryPreferences clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DiscoveryPreferences copyWith(void Function(DiscoveryPreferences) updates) =>
      super.copyWith((message) => updates(message as DiscoveryPreferences))
          as DiscoveryPreferences;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DiscoveryPreferences() / DiscoveryPreferences.new instead')
  static DiscoveryPreferences create() => DiscoveryPreferences._();
  static $pb.GeneratedMessage $_createMessage() => DiscoveryPreferences._();
  @$core.override
  DiscoveryPreferences createEmptyInstance() => DiscoveryPreferences._();
  @$core.pragma('dart2js:noInline')
  static DiscoveryPreferences getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DiscoveryPreferences>(
          DiscoveryPreferences.$_createMessage);
  static DiscoveryPreferences? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get preferIPv6 => $_getBF(0);
  @$pb.TagNumber(1)
  set preferIPv6($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPreferIPv6() => $_has(0);
  @$pb.TagNumber(1)
  void clearPreferIPv6() => $_clearField(1);
}

class LocalTopology extends $pb.GeneratedMessage {
  factory LocalTopology({
    $core.Iterable<$core.MapEntry<$core.String, TopologyLinks>>? nodes,
    $core.bool? partial,
  }) {
    final result = LocalTopology._();
    if (nodes != null) result.nodes.addEntries(nodes);
    if (partial != null) result.partial = partial;
    return result;
  }

  LocalTopology._();

  factory LocalTopology.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LocalTopology()..mergeFromBuffer(data, registry);
  factory LocalTopology.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LocalTopology()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LocalTopology',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: LocalTopology.$_createMessage)
    ..m<$core.String, TopologyLinks>(1, _omitFieldNames ? '' : 'Nodes',
        protoName: 'Nodes',
        entryClassName: 'LocalTopology.NodesEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OM,
        valueCreator: TopologyLinks.$_createMessage,
        valueDefaultOrMaker: TopologyLinks.getDefault,
        packageName: const $pb.PackageName('JettyNat'))
    ..aOB(2, _omitFieldNames ? '' : 'Partial', protoName: 'Partial')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LocalTopology clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LocalTopology copyWith(void Function(LocalTopology) updates) =>
      super.copyWith((message) => updates(message as LocalTopology))
          as LocalTopology;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LocalTopology() / LocalTopology.new instead')
  static LocalTopology create() => LocalTopology._();
  static $pb.GeneratedMessage $_createMessage() => LocalTopology._();
  @$core.override
  LocalTopology createEmptyInstance() => LocalTopology._();
  @$core.pragma('dart2js:noInline')
  static LocalTopology getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LocalTopology>(
          LocalTopology.$_createMessage);
  static LocalTopology? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbMap<$core.String, TopologyLinks> get nodes => $_getMap(0);

  @$pb.TagNumber(2)
  $core.bool get partial => $_getBF(1);
  @$pb.TagNumber(2)
  set partial($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPartial() => $_has(1);
  @$pb.TagNumber(2)
  void clearPartial() => $_clearField(2);
}

class TopologyLinks extends $pb.GeneratedMessage {
  factory TopologyLinks({
    $core.Iterable<$core.String>? peers,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? relay,
    NetworkDiagnosticDTO? diagnostic,
  }) {
    final result = TopologyLinks._();
    if (peers != null) result.peers.addAll(peers);
    if (relay != null) result.relay.addEntries(relay);
    if (diagnostic != null) result.diagnostic = diagnostic;
    return result;
  }

  TopologyLinks._();

  factory TopologyLinks.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TopologyLinks()..mergeFromBuffer(data, registry);
  factory TopologyLinks.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TopologyLinks()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TopologyLinks',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TopologyLinks.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'Peers', protoName: 'Peers')
    ..m<$core.String, $core.String>(2, _omitFieldNames ? '' : 'Relay',
        protoName: 'Relay',
        entryClassName: 'TopologyLinks.RelayEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('JettyNat'))
    ..aOM<NetworkDiagnosticDTO>(3, _omitFieldNames ? '' : 'diagnostic',
        subBuilder: NetworkDiagnosticDTO.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TopologyLinks clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TopologyLinks copyWith(void Function(TopologyLinks) updates) =>
      super.copyWith((message) => updates(message as TopologyLinks))
          as TopologyLinks;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TopologyLinks() / TopologyLinks.new instead')
  static TopologyLinks create() => TopologyLinks._();
  static $pb.GeneratedMessage $_createMessage() => TopologyLinks._();
  @$core.override
  TopologyLinks createEmptyInstance() => TopologyLinks._();
  @$core.pragma('dart2js:noInline')
  static TopologyLinks getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TopologyLinks>(
          TopologyLinks.$_createMessage);
  static TopologyLinks? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get peers => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbMap<$core.String, $core.String> get relay => $_getMap(1);

  @$pb.TagNumber(3)
  NetworkDiagnosticDTO get diagnostic => $_getN(2);
  @$pb.TagNumber(3)
  set diagnostic(NetworkDiagnosticDTO value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDiagnostic() => $_has(2);
  @$pb.TagNumber(3)
  void clearDiagnostic() => $_clearField(3);
  @$pb.TagNumber(3)
  NetworkDiagnosticDTO ensureDiagnostic() => $_ensure(2);
}

/// Authenticated peers not yet present in the local allowlist require user approval.
class ConnEvent extends $pb.GeneratedMessage {
  factory ConnEvent({
    $core.String? corrId,
    $core.String? connId,
    $core.String? remoteAddr,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? meta,
    $fixnum.Int64? expiresAtUnixMs,
    $core.bool? closed,
  }) {
    final result = ConnEvent._();
    if (corrId != null) result.corrId = corrId;
    if (connId != null) result.connId = connId;
    if (remoteAddr != null) result.remoteAddr = remoteAddr;
    if (meta != null) result.meta.addEntries(meta);
    if (expiresAtUnixMs != null) result.expiresAtUnixMs = expiresAtUnixMs;
    if (closed != null) result.closed = closed;
    return result;
  }

  ConnEvent._();

  factory ConnEvent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConnEvent()..mergeFromBuffer(data, registry);
  factory ConnEvent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConnEvent()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConnEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: ConnEvent.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'corrId')
    ..aOS(2, _omitFieldNames ? '' : 'connId')
    ..aOS(3, _omitFieldNames ? '' : 'remoteAddr')
    ..m<$core.String, $core.String>(4, _omitFieldNames ? '' : 'meta',
        entryClassName: 'ConnEvent.MetaEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('JettyNat'))
    ..aInt64(5, _omitFieldNames ? '' : 'expiresAtUnixMs')
    ..aOB(6, _omitFieldNames ? '' : 'closed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConnEvent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConnEvent copyWith(void Function(ConnEvent) updates) =>
      super.copyWith((message) => updates(message as ConnEvent)) as ConnEvent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ConnEvent() / ConnEvent.new instead')
  static ConnEvent create() => ConnEvent._();
  static $pb.GeneratedMessage $_createMessage() => ConnEvent._();
  @$core.override
  ConnEvent createEmptyInstance() => ConnEvent._();
  @$core.pragma('dart2js:noInline')
  static ConnEvent getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConnEvent>(ConnEvent.$_createMessage);
  static ConnEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get corrId => $_getSZ(0);
  @$pb.TagNumber(1)
  set corrId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCorrId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCorrId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get connId => $_getSZ(1);
  @$pb.TagNumber(2)
  set connId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConnId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConnId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get remoteAddr => $_getSZ(2);
  @$pb.TagNumber(3)
  set remoteAddr($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRemoteAddr() => $_has(2);
  @$pb.TagNumber(3)
  void clearRemoteAddr() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbMap<$core.String, $core.String> get meta => $_getMap(3);

  @$pb.TagNumber(5)
  $fixnum.Int64 get expiresAtUnixMs => $_getI64(4);
  @$pb.TagNumber(5)
  set expiresAtUnixMs($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasExpiresAtUnixMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearExpiresAtUnixMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get closed => $_getBF(5);
  @$pb.TagNumber(6)
  set closed($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasClosed() => $_has(5);
  @$pb.TagNumber(6)
  void clearClosed() => $_clearField(6);
}

class Decision extends $pb.GeneratedMessage {
  factory Decision({
    $core.String? corrId,
    $core.bool? allow,
    $core.bool? write,
    $core.String? reason,
  }) {
    final result = Decision._();
    if (corrId != null) result.corrId = corrId;
    if (allow != null) result.allow = allow;
    if (write != null) result.write = write;
    if (reason != null) result.reason = reason;
    return result;
  }

  Decision._();

  factory Decision.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Decision()..mergeFromBuffer(data, registry);
  factory Decision.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Decision()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Decision',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: Decision.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'corrId')
    ..aOB(2, _omitFieldNames ? '' : 'allow')
    ..aOB(3, _omitFieldNames ? '' : 'write')
    ..aOS(4, _omitFieldNames ? '' : 'reason')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Decision clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Decision copyWith(void Function(Decision) updates) =>
      super.copyWith((message) => updates(message as Decision)) as Decision;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Decision() / Decision.new instead')
  static Decision create() => Decision._();
  static $pb.GeneratedMessage $_createMessage() => Decision._();
  @$core.override
  Decision createEmptyInstance() => Decision._();
  @$core.pragma('dart2js:noInline')
  static Decision getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Decision>(Decision.$_createMessage);
  static Decision? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get corrId => $_getSZ(0);
  @$pb.TagNumber(1)
  set corrId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCorrId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCorrId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allow => $_getBF(1);
  @$pb.TagNumber(2)
  set allow($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllow() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllow() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get write => $_getBF(2);
  @$pb.TagNumber(3)
  set write($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasWrite() => $_has(2);
  @$pb.TagNumber(3)
  void clearWrite() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get reason => $_getSZ(3);
  @$pb.TagNumber(4)
  set reason($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasReason() => $_has(3);
  @$pb.TagNumber(4)
  void clearReason() => $_clearField(4);
}

class SetPeerBlockRequest extends $pb.GeneratedMessage {
  factory SetPeerBlockRequest({
    $core.String? publicKey,
    $core.String? label,
    $core.bool? remove,
    $core.bool? temporary,
  }) {
    final result = SetPeerBlockRequest._();
    if (publicKey != null) result.publicKey = publicKey;
    if (label != null) result.label = label;
    if (remove != null) result.remove = remove;
    if (temporary != null) result.temporary = temporary;
    return result;
  }

  SetPeerBlockRequest._();

  factory SetPeerBlockRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPeerBlockRequest()..mergeFromBuffer(data, registry);
  factory SetPeerBlockRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPeerBlockRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetPeerBlockRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: SetPeerBlockRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'publicKey')
    ..aOS(2, _omitFieldNames ? '' : 'label')
    ..aOB(3, _omitFieldNames ? '' : 'remove')
    ..aOB(4, _omitFieldNames ? '' : 'temporary')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPeerBlockRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPeerBlockRequest copyWith(void Function(SetPeerBlockRequest) updates) =>
      super.copyWith((message) => updates(message as SetPeerBlockRequest))
          as SetPeerBlockRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SetPeerBlockRequest() / SetPeerBlockRequest.new instead')
  static SetPeerBlockRequest create() => SetPeerBlockRequest._();
  static $pb.GeneratedMessage $_createMessage() => SetPeerBlockRequest._();
  @$core.override
  SetPeerBlockRequest createEmptyInstance() => SetPeerBlockRequest._();
  @$core.pragma('dart2js:noInline')
  static SetPeerBlockRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetPeerBlockRequest>(
          SetPeerBlockRequest.$_createMessage);
  static SetPeerBlockRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get label => $_getSZ(1);
  @$pb.TagNumber(2)
  set label($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLabel() => $_has(1);
  @$pb.TagNumber(2)
  void clearLabel() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get remove => $_getBF(2);
  @$pb.TagNumber(3)
  set remove($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRemove() => $_has(2);
  @$pb.TagNumber(3)
  void clearRemove() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get temporary => $_getBF(3);
  @$pb.TagNumber(4)
  set temporary($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTemporary() => $_has(3);
  @$pb.TagNumber(4)
  void clearTemporary() => $_clearField(4);
}

class PeerBlacklist extends $pb.GeneratedMessage {
  factory PeerBlacklist({
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? peers,
  }) {
    final result = PeerBlacklist._();
    if (peers != null) result.peers.addEntries(peers);
    return result;
  }

  PeerBlacklist._();

  factory PeerBlacklist.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerBlacklist()..mergeFromBuffer(data, registry);
  factory PeerBlacklist.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerBlacklist()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PeerBlacklist',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: PeerBlacklist.$_createMessage)
    ..m<$core.String, $core.String>(1, _omitFieldNames ? '' : 'peers',
        entryClassName: 'PeerBlacklist.PeersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('JettyNat'))
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerBlacklist clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerBlacklist copyWith(void Function(PeerBlacklist) updates) =>
      super.copyWith((message) => updates(message as PeerBlacklist))
          as PeerBlacklist;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PeerBlacklist() / PeerBlacklist.new instead')
  static PeerBlacklist create() => PeerBlacklist._();
  static $pb.GeneratedMessage $_createMessage() => PeerBlacklist._();
  @$core.override
  PeerBlacklist createEmptyInstance() => PeerBlacklist._();
  @$core.pragma('dart2js:noInline')
  static PeerBlacklist getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PeerBlacklist>(
          PeerBlacklist.$_createMessage);
  static PeerBlacklist? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbMap<$core.String, $core.String> get peers => $_getMap(0);
}

class PeerTrafficRequest extends $pb.GeneratedMessage {
  factory PeerTrafficRequest({
    $core.String? publicKey,
  }) {
    final result = PeerTrafficRequest._();
    if (publicKey != null) result.publicKey = publicKey;
    return result;
  }

  PeerTrafficRequest._();

  factory PeerTrafficRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerTrafficRequest()..mergeFromBuffer(data, registry);
  factory PeerTrafficRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerTrafficRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PeerTrafficRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: PeerTrafficRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'publicKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerTrafficRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerTrafficRequest copyWith(void Function(PeerTrafficRequest) updates) =>
      super.copyWith((message) => updates(message as PeerTrafficRequest))
          as PeerTrafficRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PeerTrafficRequest() / PeerTrafficRequest.new instead')
  static PeerTrafficRequest create() => PeerTrafficRequest._();
  static $pb.GeneratedMessage $_createMessage() => PeerTrafficRequest._();
  @$core.override
  PeerTrafficRequest createEmptyInstance() => PeerTrafficRequest._();
  @$core.pragma('dart2js:noInline')
  static PeerTrafficRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PeerTrafficRequest>(
          PeerTrafficRequest.$_createMessage);
  static PeerTrafficRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get publicKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set publicKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPublicKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearPublicKey() => $_clearField(1);
}

class PeerTraffic extends $pb.GeneratedMessage {
  factory PeerTraffic({
    $fixnum.Int64? bytesSent,
    $fixnum.Int64? bytesReceived,
    $core.double? lossRate,
  }) {
    final result = PeerTraffic._();
    if (bytesSent != null) result.bytesSent = bytesSent;
    if (bytesReceived != null) result.bytesReceived = bytesReceived;
    if (lossRate != null) result.lossRate = lossRate;
    return result;
  }

  PeerTraffic._();

  factory PeerTraffic.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerTraffic()..mergeFromBuffer(data, registry);
  factory PeerTraffic.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PeerTraffic()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PeerTraffic',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: PeerTraffic.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'bytesSent', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'bytesReceived', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aD(3, _omitFieldNames ? '' : 'lossRate')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerTraffic clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PeerTraffic copyWith(void Function(PeerTraffic) updates) =>
      super.copyWith((message) => updates(message as PeerTraffic))
          as PeerTraffic;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PeerTraffic() / PeerTraffic.new instead')
  static PeerTraffic create() => PeerTraffic._();
  static $pb.GeneratedMessage $_createMessage() => PeerTraffic._();
  @$core.override
  PeerTraffic createEmptyInstance() => PeerTraffic._();
  @$core.pragma('dart2js:noInline')
  static PeerTraffic getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PeerTraffic>(
          PeerTraffic.$_createMessage);
  static PeerTraffic? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get bytesSent => $_getI64(0);
  @$pb.TagNumber(1)
  set bytesSent($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBytesSent() => $_has(0);
  @$pb.TagNumber(1)
  void clearBytesSent() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get bytesReceived => $_getI64(1);
  @$pb.TagNumber(2)
  set bytesReceived($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBytesReceived() => $_has(1);
  @$pb.TagNumber(2)
  void clearBytesReceived() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.double get lossRate => $_getN(2);
  @$pb.TagNumber(3)
  set lossRate($core.double value) => $_setDouble(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLossRate() => $_has(2);
  @$pb.TagNumber(3)
  void clearLossRate() => $_clearField(3);
}

class ForwardBlockedAddresses extends $pb.GeneratedMessage {
  factory ForwardBlockedAddresses({
    $core.Iterable<$core.String>? addresses,
  }) {
    final result = ForwardBlockedAddresses._();
    if (addresses != null) result.addresses.addAll(addresses);
    return result;
  }

  ForwardBlockedAddresses._();

  factory ForwardBlockedAddresses.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ForwardBlockedAddresses()..mergeFromBuffer(data, registry);
  factory ForwardBlockedAddresses.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ForwardBlockedAddresses()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ForwardBlockedAddresses',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: ForwardBlockedAddresses.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'Addresses', protoName: 'Addresses')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ForwardBlockedAddresses clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ForwardBlockedAddresses copyWith(
          void Function(ForwardBlockedAddresses) updates) =>
      super.copyWith((message) => updates(message as ForwardBlockedAddresses))
          as ForwardBlockedAddresses;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ForwardBlockedAddresses() / ForwardBlockedAddresses.new instead')
  static ForwardBlockedAddresses create() => ForwardBlockedAddresses._();
  static $pb.GeneratedMessage $_createMessage() => ForwardBlockedAddresses._();
  @$core.override
  ForwardBlockedAddresses createEmptyInstance() => ForwardBlockedAddresses._();
  @$core.pragma('dart2js:noInline')
  static ForwardBlockedAddresses getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ForwardBlockedAddresses>(
          ForwardBlockedAddresses.$_createMessage);
  static ForwardBlockedAddresses? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get addresses => $_getList(0);
}

/// TunDirectStatus reports the local Windows TUN direct-access state: product
/// owned firewall rules, loopback-only listeners, and enabled inbound Block
/// rules that override Allow rules. It is local rule state only and never
/// claims that a remote peer was tested.
class TunDirectRuleStatus extends $pb.GeneratedMessage {
  factory TunDirectRuleStatus({
    $core.String? name,
    $core.String? displayName,
    $core.String? protocol,
    $core.String? localPort,
    $core.String? remoteAddress,
    $core.String? state,
    $core.String? detail,
    $core.bool? exists,
    $core.bool? enabled,
    $core.bool? matches,
  }) {
    final result = TunDirectRuleStatus._();
    if (name != null) result.name = name;
    if (displayName != null) result.displayName = displayName;
    if (protocol != null) result.protocol = protocol;
    if (localPort != null) result.localPort = localPort;
    if (remoteAddress != null) result.remoteAddress = remoteAddress;
    if (state != null) result.state = state;
    if (detail != null) result.detail = detail;
    if (exists != null) result.exists = exists;
    if (enabled != null) result.enabled = enabled;
    if (matches != null) result.matches = matches;
    return result;
  }

  TunDirectRuleStatus._();

  factory TunDirectRuleStatus.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectRuleStatus()..mergeFromBuffer(data, registry);
  factory TunDirectRuleStatus.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectRuleStatus()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TunDirectRuleStatus',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TunDirectRuleStatus.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..aOS(2, _omitFieldNames ? '' : 'DisplayName', protoName: 'DisplayName')
    ..aOS(3, _omitFieldNames ? '' : 'Protocol', protoName: 'Protocol')
    ..aOS(4, _omitFieldNames ? '' : 'LocalPort', protoName: 'LocalPort')
    ..aOS(5, _omitFieldNames ? '' : 'RemoteAddress', protoName: 'RemoteAddress')
    ..aOS(6, _omitFieldNames ? '' : 'State', protoName: 'State')
    ..aOS(7, _omitFieldNames ? '' : 'Detail', protoName: 'Detail')
    ..aOB(8, _omitFieldNames ? '' : 'Exists', protoName: 'Exists')
    ..aOB(9, _omitFieldNames ? '' : 'Enabled', protoName: 'Enabled')
    ..aOB(10, _omitFieldNames ? '' : 'Matches', protoName: 'Matches')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectRuleStatus clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectRuleStatus copyWith(void Function(TunDirectRuleStatus) updates) =>
      super.copyWith((message) => updates(message as TunDirectRuleStatus))
          as TunDirectRuleStatus;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use TunDirectRuleStatus() / TunDirectRuleStatus.new instead')
  static TunDirectRuleStatus create() => TunDirectRuleStatus._();
  static $pb.GeneratedMessage $_createMessage() => TunDirectRuleStatus._();
  @$core.override
  TunDirectRuleStatus createEmptyInstance() => TunDirectRuleStatus._();
  @$core.pragma('dart2js:noInline')
  static TunDirectRuleStatus getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TunDirectRuleStatus>(
          TunDirectRuleStatus.$_createMessage);
  static TunDirectRuleStatus? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get displayName => $_getSZ(1);
  @$pb.TagNumber(2)
  set displayName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDisplayName() => $_has(1);
  @$pb.TagNumber(2)
  void clearDisplayName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get protocol => $_getSZ(2);
  @$pb.TagNumber(3)
  set protocol($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasProtocol() => $_has(2);
  @$pb.TagNumber(3)
  void clearProtocol() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get localPort => $_getSZ(3);
  @$pb.TagNumber(4)
  set localPort($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLocalPort() => $_has(3);
  @$pb.TagNumber(4)
  void clearLocalPort() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get remoteAddress => $_getSZ(4);
  @$pb.TagNumber(5)
  set remoteAddress($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRemoteAddress() => $_has(4);
  @$pb.TagNumber(5)
  void clearRemoteAddress() => $_clearField(5);

  /// ok | missing | mismatch | disabled | error
  @$pb.TagNumber(6)
  $core.String get state => $_getSZ(5);
  @$pb.TagNumber(6)
  set state($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasState() => $_has(5);
  @$pb.TagNumber(6)
  void clearState() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get detail => $_getSZ(6);
  @$pb.TagNumber(7)
  set detail($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDetail() => $_has(6);
  @$pb.TagNumber(7)
  void clearDetail() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get exists => $_getBF(7);
  @$pb.TagNumber(8)
  set exists($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasExists() => $_has(7);
  @$pb.TagNumber(8)
  void clearExists() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.bool get enabled => $_getBF(8);
  @$pb.TagNumber(9)
  set enabled($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasEnabled() => $_has(8);
  @$pb.TagNumber(9)
  void clearEnabled() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.bool get matches => $_getBF(9);
  @$pb.TagNumber(10)
  set matches($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasMatches() => $_has(9);
  @$pb.TagNumber(10)
  void clearMatches() => $_clearField(10);
}

class TunDirectPeer extends $pb.GeneratedMessage {
  factory TunDirectPeer({
    $core.String? peerName,
    $core.String? interface,
    $core.String? localIP,
    $core.String? remoteIP,
    $core.String? cIDR,
    $core.bool? active,
  }) {
    final result = TunDirectPeer._();
    if (peerName != null) result.peerName = peerName;
    if (interface != null) result.interface = interface;
    if (localIP != null) result.localIP = localIP;
    if (remoteIP != null) result.remoteIP = remoteIP;
    if (cIDR != null) result.cIDR = cIDR;
    if (active != null) result.active = active;
    return result;
  }

  TunDirectPeer._();

  factory TunDirectPeer.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectPeer()..mergeFromBuffer(data, registry);
  factory TunDirectPeer.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectPeer()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TunDirectPeer',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TunDirectPeer.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'PeerName', protoName: 'PeerName')
    ..aOS(2, _omitFieldNames ? '' : 'Interface', protoName: 'Interface')
    ..aOS(3, _omitFieldNames ? '' : 'LocalIP', protoName: 'LocalIP')
    ..aOS(4, _omitFieldNames ? '' : 'RemoteIP', protoName: 'RemoteIP')
    ..aOS(5, _omitFieldNames ? '' : 'CIDR', protoName: 'CIDR')
    ..aOB(6, _omitFieldNames ? '' : 'Active', protoName: 'Active')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectPeer clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectPeer copyWith(void Function(TunDirectPeer) updates) =>
      super.copyWith((message) => updates(message as TunDirectPeer))
          as TunDirectPeer;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TunDirectPeer() / TunDirectPeer.new instead')
  static TunDirectPeer create() => TunDirectPeer._();
  static $pb.GeneratedMessage $_createMessage() => TunDirectPeer._();
  @$core.override
  TunDirectPeer createEmptyInstance() => TunDirectPeer._();
  @$core.pragma('dart2js:noInline')
  static TunDirectPeer getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TunDirectPeer>(
          TunDirectPeer.$_createMessage);
  static TunDirectPeer? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get peerName => $_getSZ(0);
  @$pb.TagNumber(1)
  set peerName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPeerName() => $_has(0);
  @$pb.TagNumber(1)
  void clearPeerName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get interface => $_getSZ(1);
  @$pb.TagNumber(2)
  set interface($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasInterface() => $_has(1);
  @$pb.TagNumber(2)
  void clearInterface() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get localIP => $_getSZ(2);
  @$pb.TagNumber(3)
  set localIP($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLocalIP() => $_has(2);
  @$pb.TagNumber(3)
  void clearLocalIP() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get remoteIP => $_getSZ(3);
  @$pb.TagNumber(4)
  set remoteIP($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRemoteIP() => $_has(3);
  @$pb.TagNumber(4)
  void clearRemoteIP() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get cIDR => $_getSZ(4);
  @$pb.TagNumber(5)
  set cIDR($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCIDR() => $_has(4);
  @$pb.TagNumber(5)
  void clearCIDR() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get active => $_getBF(5);
  @$pb.TagNumber(6)
  set active($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasActive() => $_has(5);
  @$pb.TagNumber(6)
  void clearActive() => $_clearField(6);
}

class TunDirectBlockConflict extends $pb.GeneratedMessage {
  factory TunDirectBlockConflict({
    $core.String? name,
    $core.String? displayName,
    $core.String? program,
    $core.String? protocol,
    $core.String? localPort,
    $core.String? remoteAddress,
    $core.String? profile,
    $core.bool? enabled,
    $core.String? detail,
  }) {
    final result = TunDirectBlockConflict._();
    if (name != null) result.name = name;
    if (displayName != null) result.displayName = displayName;
    if (program != null) result.program = program;
    if (protocol != null) result.protocol = protocol;
    if (localPort != null) result.localPort = localPort;
    if (remoteAddress != null) result.remoteAddress = remoteAddress;
    if (profile != null) result.profile = profile;
    if (enabled != null) result.enabled = enabled;
    if (detail != null) result.detail = detail;
    return result;
  }

  TunDirectBlockConflict._();

  factory TunDirectBlockConflict.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectBlockConflict()..mergeFromBuffer(data, registry);
  factory TunDirectBlockConflict.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectBlockConflict()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TunDirectBlockConflict',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TunDirectBlockConflict.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Name', protoName: 'Name')
    ..aOS(2, _omitFieldNames ? '' : 'DisplayName', protoName: 'DisplayName')
    ..aOS(3, _omitFieldNames ? '' : 'Program', protoName: 'Program')
    ..aOS(4, _omitFieldNames ? '' : 'Protocol', protoName: 'Protocol')
    ..aOS(5, _omitFieldNames ? '' : 'LocalPort', protoName: 'LocalPort')
    ..aOS(6, _omitFieldNames ? '' : 'RemoteAddress', protoName: 'RemoteAddress')
    ..aOS(7, _omitFieldNames ? '' : 'Profile', protoName: 'Profile')
    ..aOB(8, _omitFieldNames ? '' : 'Enabled', protoName: 'Enabled')
    ..aOS(9, _omitFieldNames ? '' : 'Detail', protoName: 'Detail')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectBlockConflict clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectBlockConflict copyWith(
          void Function(TunDirectBlockConflict) updates) =>
      super.copyWith((message) => updates(message as TunDirectBlockConflict))
          as TunDirectBlockConflict;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use TunDirectBlockConflict() / TunDirectBlockConflict.new instead')
  static TunDirectBlockConflict create() => TunDirectBlockConflict._();
  static $pb.GeneratedMessage $_createMessage() => TunDirectBlockConflict._();
  @$core.override
  TunDirectBlockConflict createEmptyInstance() => TunDirectBlockConflict._();
  @$core.pragma('dart2js:noInline')
  static TunDirectBlockConflict getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TunDirectBlockConflict>(
          TunDirectBlockConflict.$_createMessage);
  static TunDirectBlockConflict? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get displayName => $_getSZ(1);
  @$pb.TagNumber(2)
  set displayName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDisplayName() => $_has(1);
  @$pb.TagNumber(2)
  void clearDisplayName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get program => $_getSZ(2);
  @$pb.TagNumber(3)
  set program($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasProgram() => $_has(2);
  @$pb.TagNumber(3)
  void clearProgram() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get protocol => $_getSZ(3);
  @$pb.TagNumber(4)
  set protocol($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProtocol() => $_has(3);
  @$pb.TagNumber(4)
  void clearProtocol() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get localPort => $_getSZ(4);
  @$pb.TagNumber(5)
  set localPort($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLocalPort() => $_has(4);
  @$pb.TagNumber(5)
  void clearLocalPort() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get remoteAddress => $_getSZ(5);
  @$pb.TagNumber(6)
  set remoteAddress($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRemoteAddress() => $_has(5);
  @$pb.TagNumber(6)
  void clearRemoteAddress() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get profile => $_getSZ(6);
  @$pb.TagNumber(7)
  set profile($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasProfile() => $_has(6);
  @$pb.TagNumber(7)
  void clearProfile() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get enabled => $_getBF(7);
  @$pb.TagNumber(8)
  set enabled($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasEnabled() => $_has(7);
  @$pb.TagNumber(8)
  void clearEnabled() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get detail => $_getSZ(8);
  @$pb.TagNumber(9)
  set detail($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasDetail() => $_has(8);
  @$pb.TagNumber(9)
  void clearDetail() => $_clearField(9);
}

class TunDirectListener extends $pb.GeneratedMessage {
  factory TunDirectListener({
    $core.String? protocol,
    $core.String? address,
    $core.int? port,
    $core.String? processName,
    $core.int? processID,
    $core.bool? loopbackOnly,
  }) {
    final result = TunDirectListener._();
    if (protocol != null) result.protocol = protocol;
    if (address != null) result.address = address;
    if (port != null) result.port = port;
    if (processName != null) result.processName = processName;
    if (processID != null) result.processID = processID;
    if (loopbackOnly != null) result.loopbackOnly = loopbackOnly;
    return result;
  }

  TunDirectListener._();

  factory TunDirectListener.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectListener()..mergeFromBuffer(data, registry);
  factory TunDirectListener.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectListener()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TunDirectListener',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TunDirectListener.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Protocol', protoName: 'Protocol')
    ..aOS(2, _omitFieldNames ? '' : 'Address', protoName: 'Address')
    ..aI(3, _omitFieldNames ? '' : 'Port',
        protoName: 'Port', fieldType: $pb.PbFieldType.OU3)
    ..aOS(4, _omitFieldNames ? '' : 'ProcessName', protoName: 'ProcessName')
    ..aI(5, _omitFieldNames ? '' : 'ProcessID',
        protoName: 'ProcessID', fieldType: $pb.PbFieldType.OU3)
    ..aOB(6, _omitFieldNames ? '' : 'LoopbackOnly', protoName: 'LoopbackOnly')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectListener clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectListener copyWith(void Function(TunDirectListener) updates) =>
      super.copyWith((message) => updates(message as TunDirectListener))
          as TunDirectListener;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TunDirectListener() / TunDirectListener.new instead')
  static TunDirectListener create() => TunDirectListener._();
  static $pb.GeneratedMessage $_createMessage() => TunDirectListener._();
  @$core.override
  TunDirectListener createEmptyInstance() => TunDirectListener._();
  @$core.pragma('dart2js:noInline')
  static TunDirectListener getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TunDirectListener>(
          TunDirectListener.$_createMessage);
  static TunDirectListener? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get protocol => $_getSZ(0);
  @$pb.TagNumber(1)
  set protocol($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProtocol() => $_has(0);
  @$pb.TagNumber(1)
  void clearProtocol() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get address => $_getSZ(1);
  @$pb.TagNumber(2)
  set address($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAddress() => $_has(1);
  @$pb.TagNumber(2)
  void clearAddress() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get port => $_getIZ(2);
  @$pb.TagNumber(3)
  set port($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPort() => $_has(2);
  @$pb.TagNumber(3)
  void clearPort() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get processName => $_getSZ(3);
  @$pb.TagNumber(4)
  set processName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProcessName() => $_has(3);
  @$pb.TagNumber(4)
  void clearProcessName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get processID => $_getIZ(4);
  @$pb.TagNumber(5)
  set processID($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasProcessID() => $_has(4);
  @$pb.TagNumber(5)
  void clearProcessID() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get loopbackOnly => $_getBF(5);
  @$pb.TagNumber(6)
  set loopbackOnly($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasLoopbackOnly() => $_has(5);
  @$pb.TagNumber(6)
  void clearLoopbackOnly() => $_clearField(6);
}

class TunDirectStatusResponse extends $pb.GeneratedMessage {
  factory TunDirectStatusResponse({
    $core.String? platform,
    $core.bool? supported,
    $core.bool? tunEnabled,
    $core.Iterable<TunDirectPeer>? peers,
    $core.Iterable<TunDirectRuleStatus>? rules,
    $core.String? ruleState,
    $core.String? ruleDetail,
    $core.Iterable<TunDirectBlockConflict>? blockConflicts,
    $core.Iterable<TunDirectListener>? loopbackListeners,
    $core.Iterable<TunDirectListener>? exposedListeners,
    $core.String? state,
    $core.String? summary,
    $core.String? checkedAt,
    $core.bool? remoteVerified,
    $core.String? notice,
  }) {
    final result = TunDirectStatusResponse._();
    if (platform != null) result.platform = platform;
    if (supported != null) result.supported = supported;
    if (tunEnabled != null) result.tunEnabled = tunEnabled;
    if (peers != null) result.peers.addAll(peers);
    if (rules != null) result.rules.addAll(rules);
    if (ruleState != null) result.ruleState = ruleState;
    if (ruleDetail != null) result.ruleDetail = ruleDetail;
    if (blockConflicts != null) result.blockConflicts.addAll(blockConflicts);
    if (loopbackListeners != null)
      result.loopbackListeners.addAll(loopbackListeners);
    if (exposedListeners != null)
      result.exposedListeners.addAll(exposedListeners);
    if (state != null) result.state = state;
    if (summary != null) result.summary = summary;
    if (checkedAt != null) result.checkedAt = checkedAt;
    if (remoteVerified != null) result.remoteVerified = remoteVerified;
    if (notice != null) result.notice = notice;
    return result;
  }

  TunDirectStatusResponse._();

  factory TunDirectStatusResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectStatusResponse()..mergeFromBuffer(data, registry);
  factory TunDirectStatusResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TunDirectStatusResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TunDirectStatusResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: TunDirectStatusResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'Platform', protoName: 'Platform')
    ..aOB(2, _omitFieldNames ? '' : 'Supported', protoName: 'Supported')
    ..aOB(3, _omitFieldNames ? '' : 'TunEnabled', protoName: 'TunEnabled')
    ..pPM<TunDirectPeer>(4, _omitFieldNames ? '' : 'Peers',
        protoName: 'Peers', subBuilder: TunDirectPeer.$_createMessage)
    ..pPM<TunDirectRuleStatus>(5, _omitFieldNames ? '' : 'Rules',
        protoName: 'Rules', subBuilder: TunDirectRuleStatus.$_createMessage)
    ..aOS(6, _omitFieldNames ? '' : 'RuleState', protoName: 'RuleState')
    ..aOS(7, _omitFieldNames ? '' : 'RuleDetail', protoName: 'RuleDetail')
    ..pPM<TunDirectBlockConflict>(8, _omitFieldNames ? '' : 'BlockConflicts',
        protoName: 'BlockConflicts',
        subBuilder: TunDirectBlockConflict.$_createMessage)
    ..pPM<TunDirectListener>(9, _omitFieldNames ? '' : 'LoopbackListeners',
        protoName: 'LoopbackListeners',
        subBuilder: TunDirectListener.$_createMessage)
    ..pPM<TunDirectListener>(10, _omitFieldNames ? '' : 'ExposedListeners',
        protoName: 'ExposedListeners',
        subBuilder: TunDirectListener.$_createMessage)
    ..aOS(11, _omitFieldNames ? '' : 'State', protoName: 'State')
    ..aOS(12, _omitFieldNames ? '' : 'Summary', protoName: 'Summary')
    ..aOS(13, _omitFieldNames ? '' : 'CheckedAt', protoName: 'CheckedAt')
    ..aOB(14, _omitFieldNames ? '' : 'RemoteVerified',
        protoName: 'RemoteVerified')
    ..aOS(15, _omitFieldNames ? '' : 'Notice', protoName: 'Notice')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectStatusResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TunDirectStatusResponse copyWith(
          void Function(TunDirectStatusResponse) updates) =>
      super.copyWith((message) => updates(message as TunDirectStatusResponse))
          as TunDirectStatusResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use TunDirectStatusResponse() / TunDirectStatusResponse.new instead')
  static TunDirectStatusResponse create() => TunDirectStatusResponse._();
  static $pb.GeneratedMessage $_createMessage() => TunDirectStatusResponse._();
  @$core.override
  TunDirectStatusResponse createEmptyInstance() => TunDirectStatusResponse._();
  @$core.pragma('dart2js:noInline')
  static TunDirectStatusResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TunDirectStatusResponse>(
          TunDirectStatusResponse.$_createMessage);
  static TunDirectStatusResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get platform => $_getSZ(0);
  @$pb.TagNumber(1)
  set platform($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPlatform() => $_has(0);
  @$pb.TagNumber(1)
  void clearPlatform() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get supported => $_getBF(1);
  @$pb.TagNumber(2)
  set supported($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSupported() => $_has(1);
  @$pb.TagNumber(2)
  void clearSupported() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get tunEnabled => $_getBF(2);
  @$pb.TagNumber(3)
  set tunEnabled($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTunEnabled() => $_has(2);
  @$pb.TagNumber(3)
  void clearTunEnabled() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<TunDirectPeer> get peers => $_getList(3);

  @$pb.TagNumber(5)
  $pb.PbList<TunDirectRuleStatus> get rules => $_getList(4);

  /// active | degraded | inactive | stale | error | unsupported
  @$pb.TagNumber(6)
  $core.String get ruleState => $_getSZ(5);
  @$pb.TagNumber(6)
  set ruleState($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRuleState() => $_has(5);
  @$pb.TagNumber(6)
  void clearRuleState() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get ruleDetail => $_getSZ(6);
  @$pb.TagNumber(7)
  set ruleDetail($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasRuleDetail() => $_has(6);
  @$pb.TagNumber(7)
  void clearRuleDetail() => $_clearField(7);

  @$pb.TagNumber(8)
  $pb.PbList<TunDirectBlockConflict> get blockConflicts => $_getList(7);

  @$pb.TagNumber(9)
  $pb.PbList<TunDirectListener> get loopbackListeners => $_getList(8);

  @$pb.TagNumber(10)
  $pb.PbList<TunDirectListener> get exposedListeners => $_getList(9);

  /// ok | warning | error | inactive | unsupported
  @$pb.TagNumber(11)
  $core.String get state => $_getSZ(10);
  @$pb.TagNumber(11)
  set state($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasState() => $_has(10);
  @$pb.TagNumber(11)
  void clearState() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.String get summary => $_getSZ(11);
  @$pb.TagNumber(12)
  set summary($core.String value) => $_setString(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSummary() => $_has(11);
  @$pb.TagNumber(12)
  void clearSummary() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.String get checkedAt => $_getSZ(12);
  @$pb.TagNumber(13)
  set checkedAt($core.String value) => $_setString(12, value);
  @$pb.TagNumber(13)
  $core.bool hasCheckedAt() => $_has(12);
  @$pb.TagNumber(13)
  void clearCheckedAt() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.bool get remoteVerified => $_getBF(13);
  @$pb.TagNumber(14)
  set remoteVerified($core.bool value) => $_setBool(13, value);
  @$pb.TagNumber(14)
  $core.bool hasRemoteVerified() => $_has(13);
  @$pb.TagNumber(14)
  void clearRemoteVerified() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.String get notice => $_getSZ(14);
  @$pb.TagNumber(15)
  set notice($core.String value) => $_setString(14, value);
  @$pb.TagNumber(15)
  $core.bool hasNotice() => $_has(14);
  @$pb.TagNumber(15)
  void clearNotice() => $_clearField(15);
}

class RepairTunDirectRequest extends $pb.GeneratedMessage {
  factory RepairTunDirectRequest({
    $core.bool? confirmDisableBlockConflicts,
    $core.Iterable<$core.String>? disableBlockRuleNames,
  }) {
    final result = RepairTunDirectRequest._();
    if (confirmDisableBlockConflicts != null)
      result.confirmDisableBlockConflicts = confirmDisableBlockConflicts;
    if (disableBlockRuleNames != null)
      result.disableBlockRuleNames.addAll(disableBlockRuleNames);
    return result;
  }

  RepairTunDirectRequest._();

  factory RepairTunDirectRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepairTunDirectRequest()..mergeFromBuffer(data, registry);
  factory RepairTunDirectRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepairTunDirectRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RepairTunDirectRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: RepairTunDirectRequest.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'ConfirmDisableBlockConflicts',
        protoName: 'ConfirmDisableBlockConflicts')
    ..pPS(2, _omitFieldNames ? '' : 'DisableBlockRuleNames',
        protoName: 'DisableBlockRuleNames')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepairTunDirectRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepairTunDirectRequest copyWith(
          void Function(RepairTunDirectRequest) updates) =>
      super.copyWith((message) => updates(message as RepairTunDirectRequest))
          as RepairTunDirectRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RepairTunDirectRequest() / RepairTunDirectRequest.new instead')
  static RepairTunDirectRequest create() => RepairTunDirectRequest._();
  static $pb.GeneratedMessage $_createMessage() => RepairTunDirectRequest._();
  @$core.override
  RepairTunDirectRequest createEmptyInstance() => RepairTunDirectRequest._();
  @$core.pragma('dart2js:noInline')
  static RepairTunDirectRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RepairTunDirectRequest>(
          RepairTunDirectRequest.$_createMessage);
  static RepairTunDirectRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get confirmDisableBlockConflicts => $_getBF(0);
  @$pb.TagNumber(1)
  set confirmDisableBlockConflicts($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConfirmDisableBlockConflicts() => $_has(0);
  @$pb.TagNumber(1)
  void clearConfirmDisableBlockConflicts() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get disableBlockRuleNames => $_getList(1);
}

class RepairTunDirectResponse extends $pb.GeneratedMessage {
  factory RepairTunDirectResponse({
    $core.bool? success,
    $core.String? message,
    TunDirectStatusResponse? status,
    $core.Iterable<$core.String>? disabledBlockRules,
  }) {
    final result = RepairTunDirectResponse._();
    if (success != null) result.success = success;
    if (message != null) result.message = message;
    if (status != null) result.status = status;
    if (disabledBlockRules != null)
      result.disabledBlockRules.addAll(disabledBlockRules);
    return result;
  }

  RepairTunDirectResponse._();

  factory RepairTunDirectResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepairTunDirectResponse()..mergeFromBuffer(data, registry);
  factory RepairTunDirectResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RepairTunDirectResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RepairTunDirectResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'JettyNat'),
      createEmptyInstance: RepairTunDirectResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'Success', protoName: 'Success')
    ..aOS(2, _omitFieldNames ? '' : 'Message', protoName: 'Message')
    ..aOM<TunDirectStatusResponse>(3, _omitFieldNames ? '' : 'Status',
        protoName: 'Status',
        subBuilder: TunDirectStatusResponse.$_createMessage)
    ..pPS(4, _omitFieldNames ? '' : 'DisabledBlockRules',
        protoName: 'DisabledBlockRules')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepairTunDirectResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RepairTunDirectResponse copyWith(
          void Function(RepairTunDirectResponse) updates) =>
      super.copyWith((message) => updates(message as RepairTunDirectResponse))
          as RepairTunDirectResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RepairTunDirectResponse() / RepairTunDirectResponse.new instead')
  static RepairTunDirectResponse create() => RepairTunDirectResponse._();
  static $pb.GeneratedMessage $_createMessage() => RepairTunDirectResponse._();
  @$core.override
  RepairTunDirectResponse createEmptyInstance() => RepairTunDirectResponse._();
  @$core.pragma('dart2js:noInline')
  static RepairTunDirectResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RepairTunDirectResponse>(
          RepairTunDirectResponse.$_createMessage);
  static RepairTunDirectResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get success => $_getBF(0);
  @$pb.TagNumber(1)
  set success($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSuccess() => $_has(0);
  @$pb.TagNumber(1)
  void clearSuccess() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  @$pb.TagNumber(3)
  TunDirectStatusResponse get status => $_getN(2);
  @$pb.TagNumber(3)
  set status(TunDirectStatusResponse value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStatus() => $_has(2);
  @$pb.TagNumber(3)
  void clearStatus() => $_clearField(3);
  @$pb.TagNumber(3)
  TunDirectStatusResponse ensureStatus() => $_ensure(2);

  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get disabledBlockRules => $_getList(3);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
