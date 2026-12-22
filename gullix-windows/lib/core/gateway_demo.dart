import 'dart:async';
import 'dart:math';

import 'models.dart';
import 'peer_permission_rules.dart';

CoreGateway createGateway() => DemoGateway();

class DemoGateway implements CoreGateway {
  @override
  Map<String, String> get accountPeers => const {};
  @override
  Future<bool> refreshAccountPeers() async => false;
  @override
  Future<String?> coreVersion() async => null;

  final _events = StreamController<CoreEvent>.broadcast();
  final _random = Random(8);
  Timer? _timer;
  bool _running = true;
  String _name = '我的Windows电脑#panda';
  bool _tunEnabled = false;
  bool _autoRoute = true;
  final _devices = <Device>[
    Device(
      name: '家里的 NAS',
      key: 'a' * 64,
      address: '192.168.1.106:5502',
      status: 'connected',
      services: 2,
      since: '2026-11-08 09:32:14',
    ),
    Device(
      name: '工作室电脑',
      key: 'b' * 64,
      address: '10.0.0.18:5502',
      status: 'connected',
      services: 1,
      since: '2026-11-08 10:08:32',
    ),
    Device(
      name: 'Gullix 硬件节点',
      key: 'c' * 64,
      address: '192.168.1.42:5502',
      status: 'disconnected',
    ),
  ];
  final _published = <PublishedService>[
    const PublishedService('TCP_3000', '127.0.0.1:3000', 'TCP', '本地开发服务'),
  ];
  final _active = <ActiveService>[
    const ActiveService(
      'TCP_5000',
      '家里的 NAS',
      '127.0.0.1:15000',
      '127.0.0.1:5000',
      'TCP',
      false,
    ),
  ];
  final Map<String, String> _trusted = {};
  final _tunDenied = <String>{};
  final Map<String, bool> _forwardFull = {};
  final Map<String, List<PeerPermission>> _forwardRules = {};
  final Map<String, String> _blocked = {};
  List<String> _forwardBlockedAddresses = [];
  @override
  bool usesCustomLighthouse = false;
  @override
  LighthouseStatus? customLighthouse;
  @override
  Future<void> configureLighthouse({
    required bool useCustom,
    LighthouseStatus? custom,
  }) async {
    usesCustomLighthouse = useCustom;
    customLighthouse = custom ?? customLighthouse;
  }

  @override
  bool get demo => true;
  @override
  bool get initialized => true;
  @override
  bool get activated => true;
  @override
  String get accountName => '浏览器演示账号';
  @override
  String get diagnosticPublicKey => 'd' * 64;
  @override
  Future<void> activate(String key) async {}
  @override
  Future<void> unbindAccount() async {
    throw UnsupportedError('演示模式不支持解绑激活 Key');
  }
  @override
  bool get ownsProcess => true;
  @override
  bool get coreAutoStartSupported => false;
  @override
  bool get coreStartedBySystem => false;
  @override
  Future<void> setCoreAutoStart(bool enabled) async {
    if (enabled) {
      throw UnsupportedError('演示模式不支持核心开机自启动');
    }
  }

  @override
  Future<void> syncAccountServiceUrl(String? custom) async {}
  @override
  bool get coreHandlesAutoConnect => false;
  @override
  Future<void> syncAutoConnectSameAccount(bool enabled) async {}
  @override
  String get dataDirectory => '浏览器演示 · 不读写真实核心配置';
  @override
  Stream<CoreEvent> get events => _events.stream;
  @override
  Future<void> discover() async {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_running) {
        _events.add(
          CoreEvent(
            '',
            up: 12000 + _random.nextDouble() * 60000,
            down: 250000 + _random.nextDouble() * 1700000,
          ),
        );
      }
    });
  }

  @override
  Future<CoreSnapshot> refresh() async {
    if (!_running) throw StateError('演示核心已停止');
    return CoreSnapshot(
      preferIPv6: _preferIPv6,
      name: _name,
      tunEnabled: _tunEnabled,
      publicKey: 'd' * 64,
      devices: List.of(_devices),
      published: List.of(_published),
      active: List.of(_active),
      trusted: Map.of(_trusted),
    );
  }

  void _event(String s) => _events.add(CoreEvent('演示：$s'));
  @override
  Future<void> createIdentity(String name) async {
    _name = name;
    _running = true;
  }

  @override
  Future<void> chooseExisting() async {
    _event('浏览器不读取本机身份文件');
  }

  @override
  Future<void> start() async {
    _running = true;
    _event('核心已启动');
  }

  @override
  Future<void> stop() async {
    _running = false;
    _event('核心已停止');
  }

  @override
  Future<void> restart() async {
    _running = true;
    _event('核心已重新启动');
  }

  @override
  Future<void> connectAddress(String address, {String? expectedKey}) async {
    _devices.add(
      Device(
        name: '新设备 ${_devices.length + 1}',
        key: ((_devices.length + 1) % 10).toString() * 64,
        address: address,
        status: 'connected',
      ),
    );
    _event('已模拟连接设备');
  }

  @override
  Future<void> connectKey(String key) async {
    _event('已模拟发送公钥发现请求');
  }

  @override
  Future<void> trust(String key, String label, {bool remove = false}) async {
    if (remove) {
      _trusted.remove(key);
    } else {
      _trusted[key] = label;
    }
  }

  bool _knowsPeer(String key) =>
      _trusted.containsKey(key) ||
      accountPeers.containsKey(key) ||
      _devices.any((device) => device.key == key && device.online);

  @override
  Future<List<PeerPermission>> peerPermissions(String key) async {
    if (!_knowsPeer(key)) return const [];
    final result = <PeerPermission>[
      if (!_tunDenied.contains(key)) tunPeerPermission,
    ];
    final fullDefault = accountPeers.containsKey(key);
    final full = _forwardFull[key] ?? fullDefault;
    if (full) {
      result.add(forwardPeerPermission);
    } else {
      result.addAll(_forwardRules[key] ?? const <PeerPermission>[]);
    }
    return result;
  }

  @override
  Future<void> setPeerPermission(
    String key,
    PeerPermission permission, {
    bool remove = false,
  }) async {
    if (!_knowsPeer(key)) throw StateError('只有已准入设备可以设置权限');
    if (permission.capability == 'tun.join') {
      if (permission.network.isNotEmpty ||
          permission.protocol.isNotEmpty ||
          permission.portStart != 0 ||
          permission.portEnd != 0) {
        throw ArgumentError('TUN 权限不支持过滤条件');
      }
      if (remove) {
        _tunDenied.add(key);
        final index = _devices.indexWhere((device) => device.key == key);
        if (index >= 0) _devices[index] = _withoutTun(_devices[index]);
      } else {
        _tunDenied.remove(key);
      }
      return;
    }
    if (permission.capability == 'lan.route') {
      if (permission.network.isEmpty ||
          permission.protocol.isNotEmpty ||
          permission.portStart != 0 ||
          permission.portEnd != 0) {
        throw ArgumentError('局域网路由权限需要且仅需要 Network CIDR');
      }
      return;
    }
    if (permission.capability != 'forward.access') {
      throw ArgumentError('不支持的能力');
    }
    if (isWholeForwardPermission(permission)) {
      _forwardFull[key] = !remove;
      return;
    }
    final problem = forwardRuleProblem(
      network: permission.network,
      protocol: permission.protocol,
      portStart: permission.portStart,
      portEnd: permission.portEnd,
    );
    if (problem != null) throw ArgumentError('无效的转发规则');
    final normalized = buildForwardRulePermission(
      network: permission.network,
      protocol: permission.protocol,
      portStart: permission.portStart,
      portEnd: permission.portEnd,
    );
    final rules = List<PeerPermission>.of(
      _forwardRules[key] ?? const <PeerPermission>[],
    );
    if (remove) {
      rules.removeWhere((rule) => sameForwardRule(rule, normalized));
    } else {
      if (rules.any((rule) => sameForwardRule(rule, normalized))) return;
      if (rules.length >= maxForwardGrantsPerPeer) {
        throw StateError('每台设备最多允许 $maxForwardGrantsPerPeer 条服务访问规则');
      }
      rules.add(normalized);
    }
    _forwardRules[key] = rules;
  }

  @override
  Future<List<PeerAdvertisedRoute>> peerRoutes(String key) async => const [];

  @override
  Future<CoreRouteStatus> routeStatus() async => CoreRouteStatus(
    autoRoute: _autoRoute,
    tunActive: false,
    routes: const [],
  );

  @override
  Future<void> setAutoRoute(bool enabled) async {
    _autoRoute = enabled;
  }

  static const _tunDirectStatus = TunDirectStatus(
    platform: 'demo',
    supported: false,
    tunEnabled: false,
    peers: [],
    rules: [],
    ruleState: 'unsupported',
    ruleDetail: '',
    blockConflicts: [],
    loopbackListeners: [],
    exposedListeners: [],
    state: 'unsupported',
    summary: '演示模式不提供 TUN 直连诊断',
    checkedAt: '',
    remoteVerified: false,
    notice: '演示模式不展示本机防火墙与监听状态，不代表真实 TUN 直连结果',
  );

  @override
  Future<TunDirectStatus> tunDirectStatus() async => _tunDirectStatus;

  @override
  Future<TunDirectRepairResult> repairTunDirect({
    List<String> disableBlockRuleNames = const [],
    bool confirmDisableBlockConflicts = false,
  }) async => const TunDirectRepairResult(
    success: false,
    message: '演示模式不提供 TUN 直连规则修复',
    status: null,
    disabledBlockRules: [],
  );

  @override
  Future<void> respondToConnection(
    String id, {
    required bool allow,
    bool trust = false,
  }) async {}

  @override
  Future<Map<String, String>> blacklist() async => Map.of(_blocked);

  @override
  Future<void> setPeerBlock(
    String key,
    String label, {
    bool remove = false,
    bool temporary = false,
  }) async {
    if (remove) {
      _blocked.remove(key);
    } else if (!temporary) {
      _blocked[key] = label.isEmpty ? key : label;
      _devices.removeWhere((device) => device.key == key);
    }
  }

  @override
  Future<PeerTraffic?> peerTraffic(String key) async => null;

  @override
  Future<void> deviceAction(String name, String action) async {
    final i = _devices.indexWhere((d) => d.name == name || d.key == name);
    if (i < 0) return;
    final d = _devices[i];
    if (action == 'tun' && _tunDenied.contains(d.key)) {
      throw StateError('此设备的 TUN 组网权限已撤销');
    }
    if (action == 'remove') {
      _devices.removeAt(i);
    } else {
      _devices[i] = Device(
        name: d.name,
        key: d.key,
        address: d.address,
        status: action == 'disconnect' ? 'disconnected' : 'connected',
        services: d.services,
        tun: action == 'tun' ? '192.168.90.2' : d.tun,
      );
    }
    _event('设备操作已模拟');
  }

  @override
  Future<List<String>> forwardBlockedAddresses() async =>
      List.of(_forwardBlockedAddresses);

  @override
  Future<void> setForwardBlockedAddresses(List<String> addresses) async {
    _forwardBlockedAddresses = List.of(addresses);
  }

  @override
  Future<List<PublishedService>> remoteServices(String name) async => [
    const PublishedService('TCP_5000', '127.0.0.1:5000', 'TCP', 'NAS 管理页面'),
    const PublishedService('TCP_22', '127.0.0.1:22', 'TCP', 'SSH 终端'),
  ];
  @override
  Future<void> publish(
    String ip,
    String protocol,
    String port,
    String note,
  ) async {
    _published.add(
      PublishedService('${protocol}_$port', '$ip:$port', protocol, note),
    );
    _event('已模拟发布本地服务');
  }

  @override
  Future<void> deletePublished(String name) async {
    _published.removeWhere((s) => s.name == name);
  }

  @override
  Future<void> openService(String device, String name, String address) async {
    final peer = _devices.firstWhere(
      (d) => d.key == device || d.name == device,
    );
    _active.add(
      ActiveService(
        name,
        peer.name,
        address,
        '远端服务',
        name.split('_').first,
        false,
        deviceKey: peer.key,
      ),
    );
  }

  @override
  Future<void> closeService(String device, String name) async {
    _active.removeWhere(
      (s) => (s.deviceKey == device || s.device == device) && s.name == name,
    );
  }

  bool _preferIPv6 = false;

  @override
  Future<void> setPreferIPv6(bool enabled) async => _preferIPv6 = enabled;

  @override
  Future<List<PeerHistory>> connectionHistory(CoreSnapshot snapshot) async => [
    for (final device in snapshot.devices.where((device) => device.online))
      PeerHistory(device.key, device.name, DateTime.now()),
  ];

  @override
  Future<NetworkTopology> topology() async =>
      const NetworkTopology({}, {}, false);

  @override
  Future<void> setTunEnabled(bool enabled) async {
    _tunEnabled = enabled;
    if (!enabled) {
      for (var i = 0; i < _devices.length; i++) {
        _devices[i] = _withoutTun(_devices[i]);
      }
    }
    _event(enabled ? '已允许 TUN 组网，等待双方开启' : '已关闭 TUN 组网');
  }

  Device _withoutTun(Device device) => Device(
    name: device.name,
    key: device.key,
    address: device.address,
    status: device.status,
    services: device.services,
    since: device.since,
    delay: device.delay,
    relayKey: device.relayKey,
    accountPeer: device.accountPeer,
  );

  @override
  Future<void> saveName(String name) async {
    _name = name;
  }

  @override
  Future<List<Friend>> friendList() async => const [];
  @override
  Future<void> requestFriend(String targetKey) async =>
      throw StateError('演示模式不支持好友申请');
  @override
  Future<List<FriendRequestItem>> friendRequests() async => const [];
  @override
  Future<void> respondFriendRequest(
    String requestId, {
    required bool accept,
  }) async => throw StateError('演示模式不支持好友申请');
  @override
  Future<void> removeFriend(String friendId) async {}
  @override
  Future<List<FriendDevice>> friendDevices(String friendId) async => const [];
  @override
  Future<CreatedShareCode> createShareCode({
    int expiresInSeconds = 7 * 24 * 3600,
    bool singleUse = false,
  }) async => throw StateError('演示模式不支持分享码');
  @override
  Future<List<ShareCodeInfo>> shareCodes() async => const [];
  @override
  Future<void> revokeShareCode(String shareId) async {}
  @override
  Future<Friend> joinShareCode(String code) async =>
      throw StateError('演示模式不支持分享码');
  @override
  Future<String> requestTrust(String targetPublicKey, {String note = ''}) async =>
      throw StateError('演示模式不支持信任请求');
  @override
  Future<List<TrustRequestItem>> pendingTrustRequests() async => const [];
  @override
  Future<void> respondTrustRequest(String requestId, String decision) async {}
  @override
  Future<List<TrustRequestItem>> outgoingTrustRequests() async => const [];
  @override
  Future<void> cancelTrustRequest(String requestId) async {}

  @override
  Future<void> dispose() async {
    _timer?.cancel();
    await _events.close();
  }
}
