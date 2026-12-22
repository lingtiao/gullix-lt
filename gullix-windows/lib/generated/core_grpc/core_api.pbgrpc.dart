// This is a generated file - do not edit.
//
// Generated from core_grpc/core_api.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'core_api.pb.dart' as $0;

export 'core_api.pb.dart';

@$pb.GrpcServiceName('JettyNat.CoreEngine')
class CoreEngineClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  CoreEngineClient(super.channel, {super.options, super.interceptors});

  $grpc.ResponseFuture<$0.PeerBlacklist> getPeerBlacklist(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getPeerBlacklist, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> setPeerBlock(
    $0.SetPeerBlockRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setPeerBlock, request, options: options);
  }

  $grpc.ResponseFuture<$0.PeerTraffic> getPeerTraffic(
    $0.PeerTrafficRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getPeerTraffic, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> connect(
    $0.ConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$connect, request, options: options);
  }

  $grpc.ResponseFuture<$0.DiscoveryPreferences> getDiscoveryPreferences(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getDiscoveryPreferences, request,
        options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> setDiscoveryPreferences(
    $0.DiscoveryPreferences request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setDiscoveryPreferences, request,
        options: options);
  }

  $grpc.ResponseFuture<$0.LocalTopology> getLocalTopology(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getLocalTopology, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetInfoForwardsResponse> getMyForwardServers(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getMyForwardServers, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> openForward(
    $0.OpenForwardRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$openForward, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> trustPeer(
    $0.TrustPeerRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$trustPeer, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetPeerPermissionsResponse> getPeerPermissions(
    $0.GetPeerPermissionsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getPeerPermissions, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> setPeerPermission(
    $0.SetPeerPermissionRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setPeerPermission, request, options: options);
  }

  $grpc.ResponseFuture<$0.RouteSettings> getRouteSettings(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getRouteSettings, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> setRouteSettings(
    $0.RouteSettings request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setRouteSettings, request, options: options);
  }

  $grpc.ResponseFuture<$0.RouteStatusResponse> getRouteStatus(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getRouteStatus, request, options: options);
  }

  /// Windows TUN 直连：查询/修复本产品或防火墙规则并诊断冲突（本地状态，不代表远端已验证）。
  $grpc.ResponseFuture<$0.TunDirectStatusResponse> getTunDirectStatus(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getTunDirectStatus, request, options: options);
  }

  $grpc.ResponseFuture<$0.RepairTunDirectResponse> repairTunDirect(
    $0.RepairTunDirectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$repairTunDirect, request, options: options);
  }

  /// 状态查询类
  $grpc.ResponseFuture<$0.GetViewInfoResponse> getViewInfo(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getViewInfo, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetAllConnectionsResponse> getAllConnections(
    $0.GetAllConnectionsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getAllConnections, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetOnForwardServersResponse> getOnForwardServers(
    $0.GetOnForwardServersRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getOnForwardServers, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetCoreConfigResponse> getCoreConfig(
    $0.GetCoreConfigRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getCoreConfig, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetInfoByNameResponse> getInfoByName(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getInfoByName, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetInfoConnectionsResponse> getInfoConnections(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getInfoConnections, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetInfoForwardsResponse> getInfoForwards(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getInfoForwards, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetInfoOnForwardsResponse> getInfoOnForwards(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getInfoOnForwards, request, options: options);
  }

  /// 配置更新类
  $grpc.ResponseFuture<$0.BaseResponse> setNewForward(
    $0.SetNewForwardRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setNewForward, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> stopOnForwardServer(
    $0.StopOnForwardServerRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$stopOnForwardServer, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> updateConfig(
    $0.UpdateConfigRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$updateConfig, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> deleteForward(
    $0.DeleteForwardServerRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$deleteForward, request, options: options);
  }

  /// 控制类
  $grpc.ResponseFuture<$0.BaseResponse> directConnect(
    $0.DirectConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$directConnect, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> jettyConnect(
    $0.JettyConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$jettyConnect, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> disconnectInfoByName(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$disconnectInfoByName, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> removeInfoByName(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$removeInfoByName, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> reconnectInfoByName(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$reconnectInfoByName, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> restartEngine(
    $0.GetAllConnectionsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$restartEngine, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> closeCore(
    $0.GetAllConnectionsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$closeCore, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> startTunMode(
    $0.GetInfoByNameRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$startTunMode, request, options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> toPubKeyConnect(
    $0.ToPubKeyConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$toPubKeyConnect, request, options: options);
  }

  /// 订阅类
  $grpc.ResponseStream<$0.InfoConnected> subscribeConnect(
    $0.SubscribeConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$subscribeConnect, $async.Stream.fromIterable([request]),
        options: options);
  }

  $grpc.ResponseStream<$0.NewForwardMsg> subscribeForward(
    $0.SubscribeConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$subscribeForward, $async.Stream.fromIterable([request]),
        options: options);
  }

  $grpc.ResponseStream<$0.CurrentSpeedMsg> subscribeCurrentSpeed(
    $0.SubscribeConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$subscribeCurrentSpeed, $async.Stream.fromIterable([request]),
        options: options);
  }

  $grpc.ResponseStream<$0.CoreMsg> subscribeCoreMsg(
    $0.SubscribeConnectRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$subscribeCoreMsg, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// Stream unknown inbound peer requests to the local authenticated desktop for approval.
  $grpc.ResponseStream<$0.ConnEvent> bindConnectEvent(
    $async.Stream<$0.Decision> request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$bindConnectEvent, request, options: options);
  }

  $grpc.ResponseFuture<$0.GetVersionResponse> getVersion(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getVersion, request, options: options);
  }

  $grpc.ResponseFuture<$0.ForwardBlockedAddresses> getForwardBlockedAddresses(
    $0.NullRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getForwardBlockedAddresses, request,
        options: options);
  }

  $grpc.ResponseFuture<$0.BaseResponse> setForwardBlockedAddresses(
    $0.ForwardBlockedAddresses request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setForwardBlockedAddresses, request,
        options: options);
  }

  // method descriptors

  static final _$getPeerBlacklist =
      $grpc.ClientMethod<$0.NullRequest, $0.PeerBlacklist>(
          '/JettyNat.CoreEngine/GetPeerBlacklist',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.PeerBlacklist.fromBuffer);
  static final _$setPeerBlock =
      $grpc.ClientMethod<$0.SetPeerBlockRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/SetPeerBlock',
          ($0.SetPeerBlockRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$getPeerTraffic =
      $grpc.ClientMethod<$0.PeerTrafficRequest, $0.PeerTraffic>(
          '/JettyNat.CoreEngine/GetPeerTraffic',
          ($0.PeerTrafficRequest value) => value.writeToBuffer(),
          $0.PeerTraffic.fromBuffer);
  static final _$connect =
      $grpc.ClientMethod<$0.ConnectRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/Connect',
          ($0.ConnectRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$getDiscoveryPreferences =
      $grpc.ClientMethod<$0.NullRequest, $0.DiscoveryPreferences>(
          '/JettyNat.CoreEngine/GetDiscoveryPreferences',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.DiscoveryPreferences.fromBuffer);
  static final _$setDiscoveryPreferences =
      $grpc.ClientMethod<$0.DiscoveryPreferences, $0.BaseResponse>(
          '/JettyNat.CoreEngine/SetDiscoveryPreferences',
          ($0.DiscoveryPreferences value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$getLocalTopology =
      $grpc.ClientMethod<$0.NullRequest, $0.LocalTopology>(
          '/JettyNat.CoreEngine/GetLocalTopology',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.LocalTopology.fromBuffer);
  static final _$getMyForwardServers =
      $grpc.ClientMethod<$0.NullRequest, $0.GetInfoForwardsResponse>(
          '/JettyNat.CoreEngine/GetMyForwardServers',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.GetInfoForwardsResponse.fromBuffer);
  static final _$openForward =
      $grpc.ClientMethod<$0.OpenForwardRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/OpenForward',
          ($0.OpenForwardRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$trustPeer =
      $grpc.ClientMethod<$0.TrustPeerRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/TrustPeer',
          ($0.TrustPeerRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$getPeerPermissions = $grpc.ClientMethod<
          $0.GetPeerPermissionsRequest, $0.GetPeerPermissionsResponse>(
      '/JettyNat.CoreEngine/GetPeerPermissions',
      ($0.GetPeerPermissionsRequest value) => value.writeToBuffer(),
      $0.GetPeerPermissionsResponse.fromBuffer);
  static final _$setPeerPermission =
      $grpc.ClientMethod<$0.SetPeerPermissionRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/SetPeerPermission',
          ($0.SetPeerPermissionRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$getRouteSettings =
      $grpc.ClientMethod<$0.NullRequest, $0.RouteSettings>(
          '/JettyNat.CoreEngine/GetRouteSettings',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.RouteSettings.fromBuffer);
  static final _$setRouteSettings =
      $grpc.ClientMethod<$0.RouteSettings, $0.BaseResponse>(
          '/JettyNat.CoreEngine/SetRouteSettings',
          ($0.RouteSettings value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$getRouteStatus =
      $grpc.ClientMethod<$0.NullRequest, $0.RouteStatusResponse>(
          '/JettyNat.CoreEngine/GetRouteStatus',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.RouteStatusResponse.fromBuffer);
  static final _$getTunDirectStatus =
      $grpc.ClientMethod<$0.NullRequest, $0.TunDirectStatusResponse>(
          '/JettyNat.CoreEngine/GetTunDirectStatus',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.TunDirectStatusResponse.fromBuffer);
  static final _$repairTunDirect =
      $grpc.ClientMethod<$0.RepairTunDirectRequest, $0.RepairTunDirectResponse>(
          '/JettyNat.CoreEngine/RepairTunDirect',
          ($0.RepairTunDirectRequest value) => value.writeToBuffer(),
          $0.RepairTunDirectResponse.fromBuffer);
  static final _$getViewInfo =
      $grpc.ClientMethod<$0.NullRequest, $0.GetViewInfoResponse>(
          '/JettyNat.CoreEngine/GetViewInfo',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.GetViewInfoResponse.fromBuffer);
  static final _$getAllConnections = $grpc.ClientMethod<
          $0.GetAllConnectionsRequest, $0.GetAllConnectionsResponse>(
      '/JettyNat.CoreEngine/GetAllConnections',
      ($0.GetAllConnectionsRequest value) => value.writeToBuffer(),
      $0.GetAllConnectionsResponse.fromBuffer);
  static final _$getOnForwardServers = $grpc.ClientMethod<
          $0.GetOnForwardServersRequest, $0.GetOnForwardServersResponse>(
      '/JettyNat.CoreEngine/GetOnForwardServers',
      ($0.GetOnForwardServersRequest value) => value.writeToBuffer(),
      $0.GetOnForwardServersResponse.fromBuffer);
  static final _$getCoreConfig =
      $grpc.ClientMethod<$0.GetCoreConfigRequest, $0.GetCoreConfigResponse>(
          '/JettyNat.CoreEngine/GetCoreConfig',
          ($0.GetCoreConfigRequest value) => value.writeToBuffer(),
          $0.GetCoreConfigResponse.fromBuffer);
  static final _$getInfoByName =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.GetInfoByNameResponse>(
          '/JettyNat.CoreEngine/GetInfoByName',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.GetInfoByNameResponse.fromBuffer);
  static final _$getInfoConnections = $grpc.ClientMethod<
          $0.GetInfoByNameRequest, $0.GetInfoConnectionsResponse>(
      '/JettyNat.CoreEngine/GetInfoConnections',
      ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
      $0.GetInfoConnectionsResponse.fromBuffer);
  static final _$getInfoForwards =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.GetInfoForwardsResponse>(
          '/JettyNat.CoreEngine/GetInfoForwards',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.GetInfoForwardsResponse.fromBuffer);
  static final _$getInfoOnForwards =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.GetInfoOnForwardsResponse>(
          '/JettyNat.CoreEngine/GetInfoOnForwards',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.GetInfoOnForwardsResponse.fromBuffer);
  static final _$setNewForward =
      $grpc.ClientMethod<$0.SetNewForwardRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/SetNewForward',
          ($0.SetNewForwardRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$stopOnForwardServer =
      $grpc.ClientMethod<$0.StopOnForwardServerRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/StopOnForwardServer',
          ($0.StopOnForwardServerRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$updateConfig =
      $grpc.ClientMethod<$0.UpdateConfigRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/UpdateConfig',
          ($0.UpdateConfigRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$deleteForward =
      $grpc.ClientMethod<$0.DeleteForwardServerRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/DeleteForward',
          ($0.DeleteForwardServerRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$directConnect =
      $grpc.ClientMethod<$0.DirectConnectRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/DirectConnect',
          ($0.DirectConnectRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$jettyConnect =
      $grpc.ClientMethod<$0.JettyConnectRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/JettyConnect',
          ($0.JettyConnectRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$disconnectInfoByName =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/DisconnectInfoByName',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$removeInfoByName =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/RemoveInfoByName',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$reconnectInfoByName =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/ReconnectInfoByName',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$restartEngine =
      $grpc.ClientMethod<$0.GetAllConnectionsRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/RestartEngine',
          ($0.GetAllConnectionsRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$closeCore =
      $grpc.ClientMethod<$0.GetAllConnectionsRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/CloseCore',
          ($0.GetAllConnectionsRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$startTunMode =
      $grpc.ClientMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/StartTunMode',
          ($0.GetInfoByNameRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$toPubKeyConnect =
      $grpc.ClientMethod<$0.ToPubKeyConnectRequest, $0.BaseResponse>(
          '/JettyNat.CoreEngine/ToPubKeyConnect',
          ($0.ToPubKeyConnectRequest value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
  static final _$subscribeConnect =
      $grpc.ClientMethod<$0.SubscribeConnectRequest, $0.InfoConnected>(
          '/JettyNat.CoreEngine/SubscribeConnect',
          ($0.SubscribeConnectRequest value) => value.writeToBuffer(),
          $0.InfoConnected.fromBuffer);
  static final _$subscribeForward =
      $grpc.ClientMethod<$0.SubscribeConnectRequest, $0.NewForwardMsg>(
          '/JettyNat.CoreEngine/SubscribeForward',
          ($0.SubscribeConnectRequest value) => value.writeToBuffer(),
          $0.NewForwardMsg.fromBuffer);
  static final _$subscribeCurrentSpeed =
      $grpc.ClientMethod<$0.SubscribeConnectRequest, $0.CurrentSpeedMsg>(
          '/JettyNat.CoreEngine/SubscribeCurrentSpeed',
          ($0.SubscribeConnectRequest value) => value.writeToBuffer(),
          $0.CurrentSpeedMsg.fromBuffer);
  static final _$subscribeCoreMsg =
      $grpc.ClientMethod<$0.SubscribeConnectRequest, $0.CoreMsg>(
          '/JettyNat.CoreEngine/SubscribeCoreMsg',
          ($0.SubscribeConnectRequest value) => value.writeToBuffer(),
          $0.CoreMsg.fromBuffer);
  static final _$bindConnectEvent =
      $grpc.ClientMethod<$0.Decision, $0.ConnEvent>(
          '/JettyNat.CoreEngine/BindConnectEvent',
          ($0.Decision value) => value.writeToBuffer(),
          $0.ConnEvent.fromBuffer);
  static final _$getVersion =
      $grpc.ClientMethod<$0.NullRequest, $0.GetVersionResponse>(
          '/JettyNat.CoreEngine/GetVersion',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.GetVersionResponse.fromBuffer);
  static final _$getForwardBlockedAddresses =
      $grpc.ClientMethod<$0.NullRequest, $0.ForwardBlockedAddresses>(
          '/JettyNat.CoreEngine/GetForwardBlockedAddresses',
          ($0.NullRequest value) => value.writeToBuffer(),
          $0.ForwardBlockedAddresses.fromBuffer);
  static final _$setForwardBlockedAddresses =
      $grpc.ClientMethod<$0.ForwardBlockedAddresses, $0.BaseResponse>(
          '/JettyNat.CoreEngine/SetForwardBlockedAddresses',
          ($0.ForwardBlockedAddresses value) => value.writeToBuffer(),
          $0.BaseResponse.fromBuffer);
}

@$pb.GrpcServiceName('JettyNat.CoreEngine')
abstract class CoreEngineServiceBase extends $grpc.Service {
  $core.String get $name => 'JettyNat.CoreEngine';

  CoreEngineServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.PeerBlacklist>(
        'GetPeerBlacklist',
        getPeerBlacklist_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.PeerBlacklist value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.SetPeerBlockRequest, $0.BaseResponse>(
        'SetPeerBlock',
        setPeerBlock_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.SetPeerBlockRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PeerTrafficRequest, $0.PeerTraffic>(
        'GetPeerTraffic',
        getPeerTraffic_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.PeerTrafficRequest.fromBuffer(value),
        ($0.PeerTraffic value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ConnectRequest, $0.BaseResponse>(
        'Connect',
        connect_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ConnectRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.DiscoveryPreferences>(
        'GetDiscoveryPreferences',
        getDiscoveryPreferences_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.DiscoveryPreferences value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DiscoveryPreferences, $0.BaseResponse>(
        'SetDiscoveryPreferences',
        setDiscoveryPreferences_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.DiscoveryPreferences.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.LocalTopology>(
        'GetLocalTopology',
        getLocalTopology_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.LocalTopology value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.GetInfoForwardsResponse>(
        'GetMyForwardServers',
        getMyForwardServers_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.GetInfoForwardsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.OpenForwardRequest, $0.BaseResponse>(
        'OpenForward',
        openForward_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.OpenForwardRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.TrustPeerRequest, $0.BaseResponse>(
        'TrustPeer',
        trustPeer_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.TrustPeerRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetPeerPermissionsRequest,
            $0.GetPeerPermissionsResponse>(
        'GetPeerPermissions',
        getPeerPermissions_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetPeerPermissionsRequest.fromBuffer(value),
        ($0.GetPeerPermissionsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SetPeerPermissionRequest, $0.BaseResponse>(
            'SetPeerPermission',
            setPeerPermission_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.SetPeerPermissionRequest.fromBuffer(value),
            ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.RouteSettings>(
        'GetRouteSettings',
        getRouteSettings_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.RouteSettings value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RouteSettings, $0.BaseResponse>(
        'SetRouteSettings',
        setRouteSettings_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.RouteSettings.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.RouteStatusResponse>(
        'GetRouteStatus',
        getRouteStatus_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.RouteStatusResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.TunDirectStatusResponse>(
        'GetTunDirectStatus',
        getTunDirectStatus_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.TunDirectStatusResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RepairTunDirectRequest,
            $0.RepairTunDirectResponse>(
        'RepairTunDirect',
        repairTunDirect_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.RepairTunDirectRequest.fromBuffer(value),
        ($0.RepairTunDirectResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.GetViewInfoResponse>(
        'GetViewInfo',
        getViewInfo_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.GetViewInfoResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetAllConnectionsRequest,
            $0.GetAllConnectionsResponse>(
        'GetAllConnections',
        getAllConnections_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetAllConnectionsRequest.fromBuffer(value),
        ($0.GetAllConnectionsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetOnForwardServersRequest,
            $0.GetOnForwardServersResponse>(
        'GetOnForwardServers',
        getOnForwardServers_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetOnForwardServersRequest.fromBuffer(value),
        ($0.GetOnForwardServersResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetCoreConfigRequest, $0.GetCoreConfigResponse>(
            'GetCoreConfig',
            getCoreConfig_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetCoreConfigRequest.fromBuffer(value),
            ($0.GetCoreConfigResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetInfoByNameRequest, $0.GetInfoByNameResponse>(
            'GetInfoByName',
            getInfoByName_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetInfoByNameRequest.fromBuffer(value),
            ($0.GetInfoByNameResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest,
            $0.GetInfoConnectionsResponse>(
        'GetInfoConnections',
        getInfoConnections_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.GetInfoConnectionsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest,
            $0.GetInfoForwardsResponse>(
        'GetInfoForwards',
        getInfoForwards_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.GetInfoForwardsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest,
            $0.GetInfoOnForwardsResponse>(
        'GetInfoOnForwards',
        getInfoOnForwards_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.GetInfoOnForwardsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.SetNewForwardRequest, $0.BaseResponse>(
        'SetNewForward',
        setNewForward_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.SetNewForwardRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.StopOnForwardServerRequest, $0.BaseResponse>(
            'StopOnForwardServer',
            stopOnForwardServer_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.StopOnForwardServerRequest.fromBuffer(value),
            ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.UpdateConfigRequest, $0.BaseResponse>(
        'UpdateConfig',
        updateConfig_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.UpdateConfigRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.DeleteForwardServerRequest, $0.BaseResponse>(
            'DeleteForward',
            deleteForward_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.DeleteForwardServerRequest.fromBuffer(value),
            ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DirectConnectRequest, $0.BaseResponse>(
        'DirectConnect',
        directConnect_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.DirectConnectRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.JettyConnectRequest, $0.BaseResponse>(
        'JettyConnect',
        jettyConnect_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.JettyConnectRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
        'DisconnectInfoByName',
        disconnectInfoByName_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
        'RemoveInfoByName',
        removeInfoByName_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
        'ReconnectInfoByName',
        reconnectInfoByName_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetAllConnectionsRequest, $0.BaseResponse>(
            'RestartEngine',
            restartEngine_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetAllConnectionsRequest.fromBuffer(value),
            ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetAllConnectionsRequest, $0.BaseResponse>(
            'CloseCore',
            closeCore_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetAllConnectionsRequest.fromBuffer(value),
            ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetInfoByNameRequest, $0.BaseResponse>(
        'StartTunMode',
        startTunMode_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetInfoByNameRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ToPubKeyConnectRequest, $0.BaseResponse>(
        'ToPubKeyConnect',
        toPubKeyConnect_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.ToPubKeyConnectRequest.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SubscribeConnectRequest, $0.InfoConnected>(
            'SubscribeConnect',
            subscribeConnect_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.SubscribeConnectRequest.fromBuffer(value),
            ($0.InfoConnected value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SubscribeConnectRequest, $0.NewForwardMsg>(
            'SubscribeForward',
            subscribeForward_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.SubscribeConnectRequest.fromBuffer(value),
            ($0.NewForwardMsg value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SubscribeConnectRequest, $0.CurrentSpeedMsg>(
            'SubscribeCurrentSpeed',
            subscribeCurrentSpeed_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.SubscribeConnectRequest.fromBuffer(value),
            ($0.CurrentSpeedMsg value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.SubscribeConnectRequest, $0.CoreMsg>(
        'SubscribeCoreMsg',
        subscribeCoreMsg_Pre,
        false,
        true,
        ($core.List<$core.int> value) =>
            $0.SubscribeConnectRequest.fromBuffer(value),
        ($0.CoreMsg value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.Decision, $0.ConnEvent>(
        'BindConnectEvent',
        bindConnectEvent,
        true,
        true,
        ($core.List<$core.int> value) => $0.Decision.fromBuffer(value),
        ($0.ConnEvent value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.GetVersionResponse>(
        'GetVersion',
        getVersion_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.GetVersionResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.NullRequest, $0.ForwardBlockedAddresses>(
        'GetForwardBlockedAddresses',
        getForwardBlockedAddresses_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.NullRequest.fromBuffer(value),
        ($0.ForwardBlockedAddresses value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ForwardBlockedAddresses, $0.BaseResponse>(
        'SetForwardBlockedAddresses',
        setForwardBlockedAddresses_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.ForwardBlockedAddresses.fromBuffer(value),
        ($0.BaseResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.PeerBlacklist> getPeerBlacklist_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getPeerBlacklist($call, await $request);
  }

  $async.Future<$0.PeerBlacklist> getPeerBlacklist(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.BaseResponse> setPeerBlock_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SetPeerBlockRequest> $request) async {
    return setPeerBlock($call, await $request);
  }

  $async.Future<$0.BaseResponse> setPeerBlock(
      $grpc.ServiceCall call, $0.SetPeerBlockRequest request);

  $async.Future<$0.PeerTraffic> getPeerTraffic_Pre($grpc.ServiceCall $call,
      $async.Future<$0.PeerTrafficRequest> $request) async {
    return getPeerTraffic($call, await $request);
  }

  $async.Future<$0.PeerTraffic> getPeerTraffic(
      $grpc.ServiceCall call, $0.PeerTrafficRequest request);

  $async.Future<$0.BaseResponse> connect_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ConnectRequest> $request) async {
    return connect($call, await $request);
  }

  $async.Future<$0.BaseResponse> connect(
      $grpc.ServiceCall call, $0.ConnectRequest request);

  $async.Future<$0.DiscoveryPreferences> getDiscoveryPreferences_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getDiscoveryPreferences($call, await $request);
  }

  $async.Future<$0.DiscoveryPreferences> getDiscoveryPreferences(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.BaseResponse> setDiscoveryPreferences_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.DiscoveryPreferences> $request) async {
    return setDiscoveryPreferences($call, await $request);
  }

  $async.Future<$0.BaseResponse> setDiscoveryPreferences(
      $grpc.ServiceCall call, $0.DiscoveryPreferences request);

  $async.Future<$0.LocalTopology> getLocalTopology_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getLocalTopology($call, await $request);
  }

  $async.Future<$0.LocalTopology> getLocalTopology(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.GetInfoForwardsResponse> getMyForwardServers_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getMyForwardServers($call, await $request);
  }

  $async.Future<$0.GetInfoForwardsResponse> getMyForwardServers(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.BaseResponse> openForward_Pre($grpc.ServiceCall $call,
      $async.Future<$0.OpenForwardRequest> $request) async {
    return openForward($call, await $request);
  }

  $async.Future<$0.BaseResponse> openForward(
      $grpc.ServiceCall call, $0.OpenForwardRequest request);

  $async.Future<$0.BaseResponse> trustPeer_Pre($grpc.ServiceCall $call,
      $async.Future<$0.TrustPeerRequest> $request) async {
    return trustPeer($call, await $request);
  }

  $async.Future<$0.BaseResponse> trustPeer(
      $grpc.ServiceCall call, $0.TrustPeerRequest request);

  $async.Future<$0.GetPeerPermissionsResponse> getPeerPermissions_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetPeerPermissionsRequest> $request) async {
    return getPeerPermissions($call, await $request);
  }

  $async.Future<$0.GetPeerPermissionsResponse> getPeerPermissions(
      $grpc.ServiceCall call, $0.GetPeerPermissionsRequest request);

  $async.Future<$0.BaseResponse> setPeerPermission_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SetPeerPermissionRequest> $request) async {
    return setPeerPermission($call, await $request);
  }

  $async.Future<$0.BaseResponse> setPeerPermission(
      $grpc.ServiceCall call, $0.SetPeerPermissionRequest request);

  $async.Future<$0.RouteSettings> getRouteSettings_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getRouteSettings($call, await $request);
  }

  $async.Future<$0.RouteSettings> getRouteSettings(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.BaseResponse> setRouteSettings_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.RouteSettings> $request) async {
    return setRouteSettings($call, await $request);
  }

  $async.Future<$0.BaseResponse> setRouteSettings(
      $grpc.ServiceCall call, $0.RouteSettings request);

  $async.Future<$0.RouteStatusResponse> getRouteStatus_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getRouteStatus($call, await $request);
  }

  $async.Future<$0.RouteStatusResponse> getRouteStatus(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.TunDirectStatusResponse> getTunDirectStatus_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getTunDirectStatus($call, await $request);
  }

  $async.Future<$0.TunDirectStatusResponse> getTunDirectStatus(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.RepairTunDirectResponse> repairTunDirect_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.RepairTunDirectRequest> $request) async {
    return repairTunDirect($call, await $request);
  }

  $async.Future<$0.RepairTunDirectResponse> repairTunDirect(
      $grpc.ServiceCall call, $0.RepairTunDirectRequest request);

  $async.Future<$0.GetViewInfoResponse> getViewInfo_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getViewInfo($call, await $request);
  }

  $async.Future<$0.GetViewInfoResponse> getViewInfo(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.GetAllConnectionsResponse> getAllConnections_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetAllConnectionsRequest> $request) async {
    return getAllConnections($call, await $request);
  }

  $async.Future<$0.GetAllConnectionsResponse> getAllConnections(
      $grpc.ServiceCall call, $0.GetAllConnectionsRequest request);

  $async.Future<$0.GetOnForwardServersResponse> getOnForwardServers_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetOnForwardServersRequest> $request) async {
    return getOnForwardServers($call, await $request);
  }

  $async.Future<$0.GetOnForwardServersResponse> getOnForwardServers(
      $grpc.ServiceCall call, $0.GetOnForwardServersRequest request);

  $async.Future<$0.GetCoreConfigResponse> getCoreConfig_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetCoreConfigRequest> $request) async {
    return getCoreConfig($call, await $request);
  }

  $async.Future<$0.GetCoreConfigResponse> getCoreConfig(
      $grpc.ServiceCall call, $0.GetCoreConfigRequest request);

  $async.Future<$0.GetInfoByNameResponse> getInfoByName_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return getInfoByName($call, await $request);
  }

  $async.Future<$0.GetInfoByNameResponse> getInfoByName(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.GetInfoConnectionsResponse> getInfoConnections_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return getInfoConnections($call, await $request);
  }

  $async.Future<$0.GetInfoConnectionsResponse> getInfoConnections(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.GetInfoForwardsResponse> getInfoForwards_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return getInfoForwards($call, await $request);
  }

  $async.Future<$0.GetInfoForwardsResponse> getInfoForwards(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.GetInfoOnForwardsResponse> getInfoOnForwards_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return getInfoOnForwards($call, await $request);
  }

  $async.Future<$0.GetInfoOnForwardsResponse> getInfoOnForwards(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.BaseResponse> setNewForward_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SetNewForwardRequest> $request) async {
    return setNewForward($call, await $request);
  }

  $async.Future<$0.BaseResponse> setNewForward(
      $grpc.ServiceCall call, $0.SetNewForwardRequest request);

  $async.Future<$0.BaseResponse> stopOnForwardServer_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.StopOnForwardServerRequest> $request) async {
    return stopOnForwardServer($call, await $request);
  }

  $async.Future<$0.BaseResponse> stopOnForwardServer(
      $grpc.ServiceCall call, $0.StopOnForwardServerRequest request);

  $async.Future<$0.BaseResponse> updateConfig_Pre($grpc.ServiceCall $call,
      $async.Future<$0.UpdateConfigRequest> $request) async {
    return updateConfig($call, await $request);
  }

  $async.Future<$0.BaseResponse> updateConfig(
      $grpc.ServiceCall call, $0.UpdateConfigRequest request);

  $async.Future<$0.BaseResponse> deleteForward_Pre($grpc.ServiceCall $call,
      $async.Future<$0.DeleteForwardServerRequest> $request) async {
    return deleteForward($call, await $request);
  }

  $async.Future<$0.BaseResponse> deleteForward(
      $grpc.ServiceCall call, $0.DeleteForwardServerRequest request);

  $async.Future<$0.BaseResponse> directConnect_Pre($grpc.ServiceCall $call,
      $async.Future<$0.DirectConnectRequest> $request) async {
    return directConnect($call, await $request);
  }

  $async.Future<$0.BaseResponse> directConnect(
      $grpc.ServiceCall call, $0.DirectConnectRequest request);

  $async.Future<$0.BaseResponse> jettyConnect_Pre($grpc.ServiceCall $call,
      $async.Future<$0.JettyConnectRequest> $request) async {
    return jettyConnect($call, await $request);
  }

  $async.Future<$0.BaseResponse> jettyConnect(
      $grpc.ServiceCall call, $0.JettyConnectRequest request);

  $async.Future<$0.BaseResponse> disconnectInfoByName_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return disconnectInfoByName($call, await $request);
  }

  $async.Future<$0.BaseResponse> disconnectInfoByName(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.BaseResponse> removeInfoByName_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return removeInfoByName($call, await $request);
  }

  $async.Future<$0.BaseResponse> removeInfoByName(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.BaseResponse> reconnectInfoByName_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return reconnectInfoByName($call, await $request);
  }

  $async.Future<$0.BaseResponse> reconnectInfoByName(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.BaseResponse> restartEngine_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GetAllConnectionsRequest> $request) async {
    return restartEngine($call, await $request);
  }

  $async.Future<$0.BaseResponse> restartEngine(
      $grpc.ServiceCall call, $0.GetAllConnectionsRequest request);

  $async.Future<$0.BaseResponse> closeCore_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GetAllConnectionsRequest> $request) async {
    return closeCore($call, await $request);
  }

  $async.Future<$0.BaseResponse> closeCore(
      $grpc.ServiceCall call, $0.GetAllConnectionsRequest request);

  $async.Future<$0.BaseResponse> startTunMode_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GetInfoByNameRequest> $request) async {
    return startTunMode($call, await $request);
  }

  $async.Future<$0.BaseResponse> startTunMode(
      $grpc.ServiceCall call, $0.GetInfoByNameRequest request);

  $async.Future<$0.BaseResponse> toPubKeyConnect_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ToPubKeyConnectRequest> $request) async {
    return toPubKeyConnect($call, await $request);
  }

  $async.Future<$0.BaseResponse> toPubKeyConnect(
      $grpc.ServiceCall call, $0.ToPubKeyConnectRequest request);

  $async.Stream<$0.InfoConnected> subscribeConnect_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SubscribeConnectRequest> $request) async* {
    yield* subscribeConnect($call, await $request);
  }

  $async.Stream<$0.InfoConnected> subscribeConnect(
      $grpc.ServiceCall call, $0.SubscribeConnectRequest request);

  $async.Stream<$0.NewForwardMsg> subscribeForward_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SubscribeConnectRequest> $request) async* {
    yield* subscribeForward($call, await $request);
  }

  $async.Stream<$0.NewForwardMsg> subscribeForward(
      $grpc.ServiceCall call, $0.SubscribeConnectRequest request);

  $async.Stream<$0.CurrentSpeedMsg> subscribeCurrentSpeed_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.SubscribeConnectRequest> $request) async* {
    yield* subscribeCurrentSpeed($call, await $request);
  }

  $async.Stream<$0.CurrentSpeedMsg> subscribeCurrentSpeed(
      $grpc.ServiceCall call, $0.SubscribeConnectRequest request);

  $async.Stream<$0.CoreMsg> subscribeCoreMsg_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SubscribeConnectRequest> $request) async* {
    yield* subscribeCoreMsg($call, await $request);
  }

  $async.Stream<$0.CoreMsg> subscribeCoreMsg(
      $grpc.ServiceCall call, $0.SubscribeConnectRequest request);

  $async.Stream<$0.ConnEvent> bindConnectEvent(
      $grpc.ServiceCall call, $async.Stream<$0.Decision> request);

  $async.Future<$0.GetVersionResponse> getVersion_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getVersion($call, await $request);
  }

  $async.Future<$0.GetVersionResponse> getVersion(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.ForwardBlockedAddresses> getForwardBlockedAddresses_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.NullRequest> $request) async {
    return getForwardBlockedAddresses($call, await $request);
  }

  $async.Future<$0.ForwardBlockedAddresses> getForwardBlockedAddresses(
      $grpc.ServiceCall call, $0.NullRequest request);

  $async.Future<$0.BaseResponse> setForwardBlockedAddresses_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ForwardBlockedAddresses> $request) async {
    return setForwardBlockedAddresses($call, await $request);
  }

  $async.Future<$0.BaseResponse> setForwardBlockedAddresses(
      $grpc.ServiceCall call, $0.ForwardBlockedAddresses request);
}
