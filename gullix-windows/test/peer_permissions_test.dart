import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gullix_desktop/main.dart';
import 'package:gullix_desktop/core/controller.dart';
import 'package:gullix_desktop/core/gateway_demo.dart';
import 'package:gullix_desktop/core/models.dart';
import 'package:gullix_desktop/core/peer_permission_rules.dart';

class PermissionGateway extends DemoGateway {
  PermissionGateway({
    this.accountPeer = false,
    List<PeerAdvertisedRoute>? routes,
  }) : _routes = routes ?? const [],
       _fullForward = accountPeer,
       _tunAllowed = accountPeer;

  bool accountPeer;
  bool _fullForward;
  bool _tunAllowed;
  List<PeerAdvertisedRoute> _routes;
  final List<PeerPermission> _rules = [];
  final List<({String key, PeerPermission permission, bool remove})> calls = [];
  String? error;

  @override
  Map<String, String> get accountPeers =>
      accountPeer ? {'a' * 64: 'account peer'} : const {};

  @override
  Future<List<PeerAdvertisedRoute>> peerRoutes(String key) async => _routes;

  @override
  Future<List<PeerPermission>> peerPermissions(String key) async => [
    if (_tunAllowed) tunPeerPermission,
    if (_fullForward) forwardPeerPermission else ..._rules,
  ];

  @override
  Future<void> setPeerPermission(
    String key,
    PeerPermission permission, {
    bool remove = false,
  }) async {
    calls.add((key: key, permission: permission, remove: remove));
    if (error case final message?) throw StateError(message);
    if (permission.capability == 'lan.route') {
      _routes = [
        for (final route in _routes)
          if (route.network == permission.network)
            (
              network: route.network,
              authorized: !remove,
              installed: !remove,
              state: remove ? 'denied' : 'installed',
              detail: remove ? '未授权访问该局域网网段' : '路由已安装',
            )
          else
            route,
      ];
      return;
    }
    if (permission.capability == 'tun.join') {
      _tunAllowed = !remove;
      return;
    }
    if (isWholeForwardPermission(permission)) {
      _fullForward = !remove;
      return;
    }
    final normalized = buildForwardRulePermission(
      network: permission.network,
      protocol: permission.protocol,
      portStart: permission.portStart,
      portEnd: permission.portEnd,
    );
    if (remove) {
      _rules.removeWhere((rule) => sameForwardRule(rule, normalized));
    } else if (!_rules.any((rule) => sameForwardRule(rule, normalized))) {
      _rules.add(normalized);
    }
  }
}

Future<AppController> openPeerPermissions(
  WidgetTester tester,
  PermissionGateway gateway,
) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1280, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final wantAccountPeer = gateway.accountPeer;
  // The demo device list shows account peers in a separate section, so open
  // the device card first and then expose the account-peer flag for the dialog.
  gateway.accountPeer = false;
  final controller = AppController(gateway);
  addTearDown(controller.shutdown);
  await controller.initialize();
  await tester.pumpWidget(GullixApp(controller: controller));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('设备').first);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, '家里的 NAS');
  await tester.pumpAndSettle();
  await tester.tap(find.text('设备详情'));
  await tester.pumpAndSettle();
  gateway.accountPeer = wantAccountPeer;
  await tester.tap(find.text('设备权限'));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  testWidgets('same-account permissions show defaults and manage fine rules', (
    tester,
  ) async {
    final gateway = PermissionGateway(accountPeer: true);
    final controller = await openPeerPermissions(tester, gateway);

    final tun = find.widgetWithText(SwitchListTile, '允许 TUN 组网');
    final forwardAll = find.widgetWithText(
      SwitchListTile,
      '允许访问全部已发布服务',
    );
    expect(tester.widget<SwitchListTile>(tun).value, isTrue);
    expect(tester.widget<SwitchListTile>(forwardAll).value, isTrue);
    expect(find.textContaining('同账号设备默认允许全部已发布服务'), findsOneWidget);
    expect(find.textContaining('同账号设备默认允许组网'), findsOneWidget);
    expect(find.textContaining('多条规则取并集'), findsOneWidget);
    expect(find.textContaining('全局转发目标黑名单始终优先'), findsOneWidget);
    // Rule editor is only shown when full access is off.
    expect(find.widgetWithText(FilledButton, '添加规则'), findsNothing);

    await tester.ensureVisible(forwardAll);
    await tester.tap(forwardAll);
    await tester.pumpAndSettle();
    expect(gateway.calls.last.remove, isTrue);
    expect(gateway.calls.last.permission, (
      capability: 'forward.access',
      network: '',
      protocol: '',
      portStart: 0,
      portEnd: 0,
    ));
    expect(tester.widget<SwitchListTile>(forwardAll).value, isFalse);
    expect(find.text('暂无规则（默认拒绝所有已发布服务）'), findsOneWidget);

    final networkField = find.byKey(
      const ValueKey('permission-rule-network'),
    );
    final protocolField = find.byKey(
      const ValueKey('permission-rule-protocol'),
    );
    final portStartField = find.byKey(
      const ValueKey('permission-rule-port-start'),
    );
    await tester.ensureVisible(networkField);
    await tester.enterText(networkField, '10.20.0.0/16');
    await tester.ensureVisible(protocolField);
    await tester.tap(protocolField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('TCP').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(portStartField);
    await tester.enterText(portStartField, '8080');
    final addButton = find.widgetWithText(FilledButton, '添加规则');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(gateway.calls.last.remove, isFalse);
    expect(gateway.calls.last.permission, (
      capability: 'forward.access',
      network: '10.20.0.0/16',
      protocol: 'tcp',
      portStart: 8080,
      portEnd: 8080,
    ));
    expect(find.text('10.20.0.0/16'), findsOneWidget);
    expect(find.textContaining('TCP · 8080'), findsOneWidget);

    await tester.tap(find.byTooltip('删除规则'));
    await tester.pumpAndSettle();
    expect(gateway.calls.last.remove, isTrue);
    expect(gateway.calls.last.permission, (
      capability: 'forward.access',
      network: '10.20.0.0/16',
      protocol: 'tcp',
      portStart: 8080,
      portEnd: 8080,
    ));
    expect(find.text('暂无规则（默认拒绝所有已发布服务）'), findsOneWidget);

    // Re-enabling full access sends empty forward.access fields.
    await tester.ensureVisible(forwardAll);
    await tester.tap(forwardAll);
    await tester.pumpAndSettle();
    expect(gateway.calls.last.remove, isFalse);
    expect(gateway.calls.last.permission, (
      capability: 'forward.access',
      network: '',
      protocol: '',
      portStart: 0,
      portEnd: 0,
    ));
    expect(tester.widget<SwitchListTile>(forwardAll).value, isTrue);

    // TUN switch still uses tun.join with empty fields.
    await tester.ensureVisible(tun);
    await tester.tap(tun);
    await tester.pumpAndSettle();
    expect(gateway.calls.last.permission, (
      capability: 'tun.join',
      network: '',
      protocol: '',
      portStart: 0,
      portEnd: 0,
    ));
    expect(gateway.calls.last.remove, isTrue);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('cross-account defaults, input validation, and core errors', (
    tester,
  ) async {
    final gateway = PermissionGateway(accountPeer: false);
    final controller = await openPeerPermissions(tester, gateway);

    final forwardAll = find.widgetWithText(
      SwitchListTile,
      '允许访问全部已发布服务',
    );
    expect(tester.widget<SwitchListTile>(forwardAll).value, isFalse);
    expect(
      find.textContaining('跨账号/手动信任设备默认拒绝访问已发布服务'),
      findsOneWidget,
    );
    expect(find.textContaining('同账号设备默认允许全部；跨账号/手动信任设备默认拒绝'), findsOneWidget);
    expect(find.text('暂无规则（默认拒绝所有已发布服务）'), findsOneWidget);

    // Client-side validation rejects an invalid network without calling the core.
    final networkField = find.byKey(
      const ValueKey('permission-rule-network'),
    );
    await tester.ensureVisible(networkField);
    await tester.enterText(networkField, '999.1.1.1/8');
    final addButton = find.widgetWithText(FilledButton, '添加规则');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(gateway.calls, isEmpty);
    expect(find.textContaining('请输入有效的目标地址或 CIDR'), findsOneWidget);

    await tester.enterText(networkField, '192.168.1.0/24');
    final portField = find.byKey(
      const ValueKey('permission-rule-port-start'),
    );
    await tester.ensureVisible(portField);
    await tester.enterText(portField, '70000');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(gateway.calls, isEmpty);
    expect(find.textContaining('端口必须为 0–65535 的整数'), findsOneWidget);

    await tester.enterText(portField, '53');
    gateway.error = '核心拒绝了该服务访问规则';
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(gateway.calls, hasLength(1));
    expect(gateway.calls.single.remove, isFalse);
    expect(find.text('核心拒绝了该服务访问规则'), findsOneWidget);
    expect(find.text('暂无规则（默认拒绝所有已发布服务）'), findsOneWidget);

    gateway.error = null;
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();
    expect(gateway.calls, hasLength(2));
    expect(find.text('192.168.1.0/24'), findsOneWidget);
    expect(find.textContaining('任意协议 · 53'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('advertised LAN routes are denied by default and toggle lan.route grant', (
    tester,
  ) async {
    final gateway = PermissionGateway(
      accountPeer: false,
      routes: const [
        (
          network: '192.168.2.0/24',
          authorized: false,
          installed: false,
          state: 'denied',
          detail: '未授权访问该局域网网段',
        ),
      ],
    );
    final controller = await openPeerPermissions(tester, gateway);
    expect(find.text('对端共享局域网路由'), findsOneWidget);
    final routeSwitch = find.widgetWithText(
      SwitchListTile,
      '192.168.2.0/24',
    );
    expect(routeSwitch, findsOneWidget);
    expect(tester.widget<SwitchListTile>(routeSwitch).value, isFalse);
    await tester.ensureVisible(routeSwitch);
    await tester.tap(routeSwitch);
    await tester.pumpAndSettle();
    expect(gateway.calls.single.permission, (
      capability: 'lan.route',
      network: '192.168.2.0/24',
      protocol: '',
      portStart: 0,
      portEnd: 0,
    ));
    expect(gateway.calls.single.remove, isFalse);
    expect(tester.widget<SwitchListTile>(routeSwitch).value, isTrue);
    await tester.ensureVisible(routeSwitch);
    await tester.tap(routeSwitch);
    await tester.pumpAndSettle();
    expect(gateway.calls.last.permission.capability, 'lan.route');
    expect(gateway.calls.last.remove, isTrue);
    expect(tester.widget<SwitchListTile>(routeSwitch).value, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });
}
