import 'dart:async';

class Device {
  const Device({
    required this.name,
    required this.key,
    required this.address,
    required this.status,
    this.tun = '',
    this.services = 0,
    this.since = '',
    this.delay = '',
    this.relayKey = '',
    this.accountPeer = false,
    this.friend = false,
  });
  final String name, key, address, status, tun, since, delay, relayKey;
  final int services;
  final bool accountPeer, friend;
  Device withAccountName(String accountName) => Device(
    name: accountName,
    key: key,
    address: address,
    status: status,
    tun: tun,
    services: services,
    since: since,
    delay: delay,
    relayKey: relayKey,
    accountPeer: true,
    friend: friend,
  );
  bool get online =>
      status.toLowerCase() == 'connected' ||
      status == '已连接' ||
      status == 'connect' ||
      status.toLowerCase() == 'online';
}

class PublishedService {
  const PublishedService(this.name, this.address, this.protocol, this.note);
  final String name, address, protocol, note;
}

typedef PeerPermission = ({
  String capability,
  String network,
  String protocol,
  int portStart,
  int portEnd,
});

const tunPeerPermission = (
  capability: 'tun.join',
  network: '',
  protocol: '',
  portStart: 0,
  portEnd: 0,
);

const forwardPeerPermission = (
  capability: 'forward.access',
  network: '',
  protocol: '',
  portStart: 0,
  portEnd: 0,
);

typedef PeerAdvertisedRoute = ({
  String network,
  bool authorized,
  bool installed,
  String state,
  String detail,
});

class CoreRouteStatusEntry {
  const CoreRouteStatusEntry({
    required this.publicKey,
    required this.peerName,
    required this.network,
    required this.gatewayIP,
    required this.interface,
    required this.authorized,
    required this.installed,
    required this.state,
    required this.detail,
    required this.updatedAt,
  });
  final String publicKey, peerName, network, gatewayIP, interface;
  final bool authorized, installed;
  final String state, detail, updatedAt;
}

class CoreRouteStatus {
  const CoreRouteStatus({
    this.sharedLANs = const [],
    this.autoRoute = true,
    this.routes = const [],
    this.tunActive = false,
    this.tunInterface = '',
    this.tunLocalIP = '',
  });
  final List<String> sharedLANs;
  final bool autoRoute;
  final List<CoreRouteStatusEntry> routes;
  final bool tunActive;
  final String tunInterface, tunLocalIP;
}

class TunDirectRuleStatus {
  const TunDirectRuleStatus({
    this.name = '',
    this.displayName = '',
    this.protocol = '',
    this.localPort = '',
    this.remoteAddress = '',
    this.state = '',
    this.detail = '',
    this.exists = false,
    this.enabled = false,
    this.matches = false,
  });
  final String name, displayName, protocol, localPort, remoteAddress;
  final String state, detail;
  final bool exists, enabled, matches;
}

class TunDirectPeer {
  const TunDirectPeer({
    this.peerName = '',
    this.interfaceName = '',
    this.localIP = '',
    this.remoteIP = '',
    this.cidr = '',
    this.active = false,
  });
  final String peerName, interfaceName, localIP, remoteIP, cidr;
  final bool active;
}

class TunDirectBlockConflict {
  const TunDirectBlockConflict({
    this.name = '',
    this.displayName = '',
    this.program = '',
    this.protocol = '',
    this.localPort = '',
    this.remoteAddress = '',
    this.profile = '',
    this.enabled = false,
    this.detail = '',
  });
  final String name, displayName, program, protocol, localPort;
  final String remoteAddress, profile, detail;
  final bool enabled;
}

class TunDirectListener {
  const TunDirectListener({
    this.protocol = '',
    this.address = '',
    this.port = 0,
    this.processName = '',
    this.processID = 0,
    this.loopbackOnly = false,
  });
  final String protocol, address, processName;
  final int port, processID;
  final bool loopbackOnly;
}

class TunDirectStatus {
  const TunDirectStatus({
    this.platform = '',
    this.supported = false,
    this.tunEnabled = false,
    this.peers = const [],
    this.rules = const [],
    this.ruleState = '',
    this.ruleDetail = '',
    this.blockConflicts = const [],
    this.loopbackListeners = const [],
    this.exposedListeners = const [],
    this.state = '',
    this.summary = '',
    this.checkedAt = '',
    this.remoteVerified = false,
    this.notice = '',
    this.coreUnsupported = false,
  });
  final String platform, ruleState, ruleDetail, state, summary, checkedAt, notice;
  final bool supported, tunEnabled, remoteVerified, coreUnsupported;
  final List<TunDirectPeer> peers;
  final List<TunDirectRuleStatus> rules;
  final List<TunDirectBlockConflict> blockConflicts;
  final List<TunDirectListener> loopbackListeners, exposedListeners;
}

class TunDirectRepairResult {
  const TunDirectRepairResult({
    required this.success,
    required this.message,
    this.status,
    this.disabledBlockRules = const [],
  });
  final bool success;
  final String message;
  final TunDirectStatus? status;
  final List<String> disabledBlockRules;
}

class ActiveService {
  const ActiveService(
    this.name,
    this.device,
    this.local,
    this.remote,
    this.protocol,
    this.hosting, {
    this.deviceKey = '',
  });
  final String name, device, local, remote, protocol, deviceKey;
  final bool hosting;
}

class LighthouseStatus {
  const LighthouseStatus({
    required this.name,
    required this.address,
    required this.publicKey,
    this.state = 'waiting',
    this.latencyMs,
    this.checkedAt,
    this.stabilityScore,
    this.successRate,
    this.selected = false,
    this.managedRelay = false,
    this.community = false,
  });
  final String name, address, publicKey, state;
  final int? latencyMs;
  final DateTime? checkedAt;
  final double? stabilityScore, successRate;
  final bool selected, managedRelay, community;
  bool get available => state == 'available';
  bool get validEndpoint {
    final endpoint = Uri.tryParse('udp://$address');
    return name.trim().isNotEmpty &&
        !name.contains(RegExp(r'[|=\r\n\x00]')) &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(publicKey) &&
        address.length <= 260 &&
        !address.contains(RegExp(r'[\s/\\@?#\x00-\x1f]')) &&
        endpoint != null &&
        endpoint.host.isNotEmpty &&
        endpoint.hasPort &&
        endpoint.port >= 1 &&
        endpoint.port <= 65535;
  }

  String get label => switch (state) {
    'available' => '发现服务可用',
    'connecting' => '正在连接',
    'unreachable' => '连接失败，将自动重试',
    'unresponsive' => '连接存在，发现服务未响应',
    _ => '等待核心启动',
  };
}

class CoreSnapshot {
  const CoreSnapshot({
    this.name = '我的电脑',
    this.publicKey = '',
    this.devices = const [],
    this.published = const [],
    this.active = const [],
    this.trusted = const {},
    this.lighthouses = const [],
    this.tunEnabled = false,
    this.preferIPv6 = false,
    this.networkSummary = '',
  });
  final String name, publicKey;
  final bool tunEnabled, preferIPv6;
  final String networkSummary;
  final List<Device> devices;
  final List<PublishedService> published;
  final List<ActiveService> active;
  final Map<String, String> trusted;
  Map<String, String> get trustedDevices => Map.fromEntries(
    trusted.entries.where((e) => !e.value.startsWith('@lighthouse:')),
  );
  final List<LighthouseStatus> lighthouses;
  LighthouseStatus? get bestLighthouse {
    final available = lighthouses.where((v) => v.available).toList()
      ..sort((a, b) {
        if (a.selected != b.selected) return a.selected ? -1 : 1;
        return (a.stabilityScore ?? a.latencyMs?.toDouble() ?? 99999).compareTo(
          b.stabilityScore ?? b.latencyMs?.toDouble() ?? 99999,
        );
      });
    return available.isEmpty ? null : available.first;
  }
}

class PeerHistory {
  const PeerHistory(this.key, this.name, this.connectedAt);
  final String key, name;
  final DateTime connectedAt;
}

class NatObservation {
  const NatObservation(
    this.state,
    this.mapping,
    this.filtering,
    this.checkedAt,
  );
  final String state, mapping, filtering;
  final DateTime? checkedAt;
}

class NetworkTopology {
  const NetworkTopology(
    this.peers,
    this.relays,
    this.partial, {
    this.nat = const {},
  });
  final Map<String, NatObservation> nat;
  final Map<String, List<String>> peers;
  final Map<String, Map<String, String>> relays;
  final bool partial;
}

class ConnectionRequest {
  const ConnectionRequest(
    this.id,
    this.publicKey,
    this.name,
    this.address,
    this.expiresAt,
  );
  final String id, publicKey, name, address;
  final DateTime expiresAt;
}

enum ConnectionChoice { accept, trust, decline, pause, block }

class PeerTraffic {
  const PeerTraffic(this.sent, this.received, this.lossRate);
  final int sent, received;
  final double lossRate;
}

class CoreIdle implements Exception {
  const CoreIdle();
}

class CoreStartTimeout implements Exception {
  const CoreStartTimeout();
}

enum CoreStartStage {
  dataDirectory('data-directory'),
  config('config'),
  network('network'),
  controlInterface('control-interface'),
  tun('tun'),
  internal('internal');

  const CoreStartStage(this.code);
  final String code;

  static CoreStartStage? fromCode(Object? code) =>
      values.where((stage) => stage.code == code).firstOrNull;
}

class CoreStartError implements Exception {
  const CoreStartError({this.stage, this.exitCode});

  final CoreStartStage? stage;
  final int? exitCode;
}

class CoreCommunicationError implements Exception {
  const CoreCommunicationError();
}

enum AndroidVpnFailure {
  permissionRequired,
  restricted,
  promptUnavailable,
  serviceUnavailable,
}

class AndroidVpnError implements Exception {
  const AndroidVpnError(this.failure);

  final AndroidVpnFailure failure;
}

class CoreEvent {
  const CoreEvent(
    this.message, {
    this.error = false,
    this.diagnosticSource,
    this.unexpectedExit = false,
    this.networkChanged = false,
    this.up,
    this.down,
    this.request,
    this.closedRequestId,
    this.approvalsReset = false,
  });
  final ConnectionRequest? request;
  final String? closedRequestId;
  final bool approvalsReset;
  final String message;
  final bool error;
  final String? diagnosticSource;
  final bool unexpectedExit;
  final bool networkChanged;
  final double? up, down;
}

class Friend {
  const Friend({
    required this.id,
    required this.username,
    required this.accountId,
    this.source = '',
    this.createdAt = '',
  });
  final String id, username, accountId, source, createdAt;
}

class FriendRequestItem {
  const FriendRequestItem({
    required this.requestId,
    required this.direction,
    required this.username,
    required this.accountId,
    required this.status,
    this.fromDevicePublicKey = '',
    this.fromDeviceName = '',
    this.createdAt = '',
    this.expiresAt = '',
  });
  final String requestId, direction, username, accountId, status;
  final String fromDevicePublicKey, fromDeviceName, createdAt, expiresAt;
}

class FriendDevice {
  const FriendDevice({
    required this.name,
    required this.publicKey,
    this.lastSeenAt,
  });
  final String name, publicKey;
  final String? lastSeenAt;
}

class ShareCodeInfo {
  const ShareCodeInfo({
    required this.shareId,
    required this.codePrefix,
    required this.expiresAt,
    required this.singleUse,
    required this.usedCount,
    required this.revoked,
    required this.expired,
  });
  final String shareId, codePrefix, expiresAt;
  final bool singleUse, revoked, expired;
  final int usedCount;
}

class CreatedShareCode {
  const CreatedShareCode({
    required this.shareId,
    required this.code,
    required this.expiresAt,
    required this.singleUse,
  });
  final String shareId, code, expiresAt;
  final bool singleUse;
}

class TrustRequestItem {
  const TrustRequestItem({
    required this.requestId,
    required this.status,
    this.fromDeviceKey = '',
    this.fromDeviceName = '',
    this.fromUsername = '',
    this.toDeviceKey = '',
    this.toDeviceName = '',
    this.note = '',
    this.createdAt = '',
    this.expiresAt = '',
    this.respondedAt,
  });
  final String requestId, status;
  final String fromDeviceKey, fromDeviceName, fromUsername;
  final String toDeviceKey, toDeviceName, note, createdAt, expiresAt;
  final String? respondedAt;
}

abstract class CoreGateway {
  bool get demo;
  bool get initialized;
  bool get activated;
  String get accountName;
  String get diagnosticPublicKey;
  Map<String, String> get accountPeers;
  Future<bool> refreshAccountPeers();
  Future<void> activate(String key);
  Future<void> unbindAccount();
  bool get ownsProcess;
  bool get coreAutoStartSupported;
  bool get coreStartedBySystem;
  Future<void> setCoreAutoStart(bool enabled);
  Future<void> syncAccountServiceUrl(String? custom);
  bool get coreHandlesAutoConnect;
  Future<void> syncAutoConnectSameAccount(bool enabled);
  String get dataDirectory;
  bool get usesCustomLighthouse;
  LighthouseStatus? get customLighthouse;
  Future<void> configureLighthouse({
    required bool useCustom,
    LighthouseStatus? custom,
  });
  Stream<CoreEvent> get events;
  Future<void> discover();
  Future<CoreSnapshot> refresh();
  Future<String?> coreVersion();
  Future<void> createIdentity(String name);
  Future<void> chooseExisting();
  Future<void> start();
  Future<void> stop();
  Future<void> restart();
  Future<void> connectAddress(String address, {String? expectedKey});
  Future<void> connectKey(String key);
  Future<void> trust(String key, String label, {bool remove = false});
  Future<List<PeerPermission>> peerPermissions(String key);
  Future<void> setPeerPermission(
    String key,
    PeerPermission permission, {
    bool remove = false,
  });
  Future<List<PeerAdvertisedRoute>> peerRoutes(String key);
  Future<CoreRouteStatus> routeStatus();
  Future<void> setAutoRoute(bool enabled);
  Future<TunDirectStatus> tunDirectStatus();
  Future<TunDirectRepairResult> repairTunDirect({
    List<String> disableBlockRuleNames = const [],
    bool confirmDisableBlockConflicts = false,
  });
  Future<void> respondToConnection(
    String id, {
    required bool allow,
    bool trust = false,
  });
  Future<Map<String, String>> blacklist();
  Future<void> setPeerBlock(
    String key,
    String label, {
    bool remove = false,
    bool temporary = false,
  });
  Future<PeerTraffic?> peerTraffic(String key);
  Future<void> deviceAction(String name, String action);
  Future<List<Friend>> friendList();
  Future<void> requestFriend(String targetKey);
  Future<List<FriendRequestItem>> friendRequests();
  Future<void> respondFriendRequest(String requestId, {required bool accept});
  Future<void> removeFriend(String friendId);
  Future<List<FriendDevice>> friendDevices(String friendId);
  Future<CreatedShareCode> createShareCode({
    int expiresInSeconds = 7 * 24 * 3600,
    bool singleUse = false,
  });
  Future<List<ShareCodeInfo>> shareCodes();
  Future<void> revokeShareCode(String shareId);
  Future<Friend> joinShareCode(String code);
  Future<String> requestTrust(String targetPublicKey, {String note = ''});
  Future<List<TrustRequestItem>> pendingTrustRequests();
  Future<void> respondTrustRequest(String requestId, String decision);
  Future<List<TrustRequestItem>> outgoingTrustRequests();
  Future<void> cancelTrustRequest(String requestId);
  Future<List<String>> forwardBlockedAddresses();
  Future<void> setForwardBlockedAddresses(List<String> addresses);
  Future<List<PublishedService>> remoteServices(String name);
  Future<void> publish(String ip, String protocol, String port, String note);
  Future<void> deletePublished(String name);
  Future<void> openService(String device, String name, String address);
  Future<void> closeService(String device, String name);
  Future<void> saveName(String name);
  Future<void> setTunEnabled(bool enabled);
  Future<void> setPreferIPv6(bool enabled);
  Future<NetworkTopology> topology();
  Future<List<PeerHistory>> connectionHistory(CoreSnapshot snapshot);
  Future<void> dispose();
}

String formatRate(double value) {
  if (value >= 1024 * 1024) {
    return '${(value / 1024 / 1024).toStringAsFixed(1)} MB/s';
  }
  if (value >= 1024) return '${(value / 1024).toStringAsFixed(1)} KB/s';
  return '${value.toStringAsFixed(0)} B/s';
}
