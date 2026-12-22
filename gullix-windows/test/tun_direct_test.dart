import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gullix_desktop/main.dart';
import 'package:gullix_desktop/core/controller.dart';
import 'package:gullix_desktop/core/gateway_demo.dart';
import 'package:gullix_desktop/core/models.dart';
import 'package:gullix_desktop/core/release.dart';

TunDirectStatus _status({
  bool supported = true,
  bool tunEnabled = true,
  List<TunDirectPeer> peers = const [],
  List<TunDirectRuleStatus> rules = const [],
  String ruleState = 'active',
  String ruleDetail = '',
  List<TunDirectBlockConflict> blockConflicts = const [],
  List<TunDirectListener> loopbackListeners = const [],
  List<TunDirectListener> exposedListeners = const [],
  String state = 'ok',
  String summary = 'TUN 直连状态正常',
  bool remoteVerified = false,
  String notice = '',
  bool coreUnsupported = false,
}) => TunDirectStatus(
  platform: 'windows',
  supported: supported,
  tunEnabled: tunEnabled,
  peers: peers,
  rules: rules,
  ruleState: ruleState,
  ruleDetail: ruleDetail,
  blockConflicts: blockConflicts,
  loopbackListeners: loopbackListeners,
  exposedListeners: exposedListeners,
  state: state,
  summary: summary,
  checkedAt: '2026-01-01T00:00:00Z',
  remoteVerified: remoteVerified,
  notice: notice,
  coreUnsupported: coreUnsupported,
);

class TunDirectGateway extends DemoGateway {
  @override
  bool get demo => false;
  @override
  bool get initialized => true;
  @override
  bool get activated => true;
  @override
  String get accountName => '测试账号';
  @override
  Future<void> discover() async {}

  bool running = false;

  @override
  Future<void> start() async {
    running = true;
  }

  @override
  Future<void> restart() async {
    running = false;
    await start();
  }

  @override
  Future<CoreSnapshot> refresh() async {
    if (!running) throw const CoreIdle();
    return const CoreSnapshot();
  }

  TunDirectStatus current = _status();
  int statusCalls = 0;
  final List<({List<String> names, bool confirm})> repairs = [];

  @override
  Future<TunDirectStatus> tunDirectStatus() async {
    statusCalls++;
    return current;
  }

  @override
  Future<TunDirectRepairResult> repairTunDirect({
    List<String> disableBlockRuleNames = const [],
    bool confirmDisableBlockConflicts = false,
  }) async {
    repairs.add((
      names: List<String>.of(disableBlockRuleNames),
      confirm: confirmDisableBlockConflicts,
    ));
    return TunDirectRepairResult(
      success: true,
      message: '已应用 TUN 直连规则',
      status: current,
      disabledBlockRules: disableBlockRuleNames,
    );
  }
}

Future<AppController> _pumpSettings(
  WidgetTester tester,
  TunDirectGateway gateway,
) async {
  SharedPreferences.setMockInitialValues({'startCoreOnLaunch': true});
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final controller = AppController(gateway);
  addTearDown(controller.shutdown);
  await controller.initialize();
  expect(controller.connected, isTrue);
  await tester.pumpWidget(
    GullixApp(
      controller: controller,
      loadRelease: () async => const ReleaseInfo(gullixVersion),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('设置').first);
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _finish(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(controller.shutdown);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('active TUN direct status renders rules, peer, hint and disclaimer', (
    tester,
  ) async {
    final gateway = TunDirectGateway()
      ..current = _status(
        peers: const [
          TunDirectPeer(
            peerName: '家里的 NAS',
            interfaceName: 'tun0',
            localIP: '10.240.0.2',
            remoteIP: '10.240.0.3',
            cidr: '10.240.0.0/16',
            active: true,
          ),
        ],
        rules: const [
          TunDirectRuleStatus(
            name: 'gullix-allow',
            displayName: 'Gullix 入站规则',
            protocol: 'TCP/UDP/ICMPv4',
            localPort: 'Any',
            remoteAddress: '10.240.0.0/16',
            state: 'ok',
            detail: '',
            exists: true,
            enabled: true,
            matches: true,
          ),
        ],
      );
    final controller = await _pumpSettings(tester, gateway);

    expect(find.text('TUN 直连服务'), findsOneWidget);
    expect(find.text('TUN 直连状态正常'), findsOneWidget);
    expect(find.text('TUN 直连入站规则'), findsOneWidget);
    expect(
      find.text('已生效 · 仅允许来源 10.240.0.0/16 的入站 TCP/UDP/ICMPv4 访问'),
      findsOneWidget,
    );
    expect(find.text('家里的 NAS · tun0 · 10.240.0.2 → 10.240.0.3'), findsOneWidget);
    expect(find.textContaining('发布服务适用于未开启 TUN'), findsOneWidget);
    expect(
      find.text('以上仅为本机规则与监听状态，不代表已从对端验证可达。'),
      findsOneWidget,
    );
    expect(find.textContaining('规则不完整或未生效'), findsNothing);
    expect(find.textContaining('残留的规则'), findsNothing);
    expect(find.text('应用 TUN 直连规则'), findsOneWidget);
    expect(find.text('重新检查'), findsOneWidget);

    await _finish(tester, controller);
  });

  testWidgets('degraded and stale rule states show details', (tester) async {
    final gateway = TunDirectGateway()
      ..current = _status(
        ruleState: 'degraded',
        ruleDetail: '缺少 UDP 放行规则',
        state: 'warning',
        summary: 'TUN 直连规则需要修复',
        rules: const [
          TunDirectRuleStatus(
            name: 'gullix-allow',
            displayName: 'Gullix 入站规则',
            protocol: 'TCP',
            localPort: 'Any',
            remoteAddress: '10.240.0.0/16',
            state: 'missing',
            detail: '规则缺失',
          ),
        ],
      );
    final controller = await _pumpSettings(tester, gateway);

    expect(find.textContaining('规则不完整或未生效'), findsOneWidget);
    expect(find.textContaining('缺少 UDP 放行规则'), findsOneWidget);
    expect(
      find.text('Gullix 入站规则 · TCP · missing · 规则缺失'),
      findsOneWidget,
    );

    gateway.current = _status(
      ruleState: 'stale',
      state: 'inactive',
      summary: 'TUN 未开启',
    );
    final recheck = find.widgetWithText(TextButton, '重新检查');
    await tester.ensureVisible(recheck);
    await tester.tap(recheck);
    await tester.pumpAndSettle();

    expect(
      find.text('TUN 未开启，但检测到上次运行残留的规则；点击“应用 TUN 直连规则”可清理'),
      findsOneWidget,
    );
    expect(find.textContaining('规则不完整或未生效'), findsNothing);

    await _finish(tester, controller);
  });

  testWidgets('block conflicts open a confirmed repair dialog', (tester) async {
    final gateway = TunDirectGateway()
      ..current = _status(
        state: 'warning',
        summary: '检测到阻止规则',
        blockConflicts: const [
          TunDirectBlockConflict(
            name: 'block-1',
            displayName: '阻止 8080',
            program: 'C:/app.exe',
            protocol: 'TCP',
            localPort: '8080',
            remoteAddress: '*',
            profile: 'Private',
            enabled: true,
          ),
          TunDirectBlockConflict(
            name: 'block-2',
            displayName: '',
            program: '',
            protocol: 'UDP',
            localPort: '53',
            remoteAddress: '*',
            profile: 'Public',
            enabled: true,
          ),
        ],
      );
    final controller = await _pumpSettings(tester, gateway);

    expect(
      find.textContaining('检测到 2 条可能拦截 TUN 直连的入站阻止规则'),
      findsOneWidget,
    );
    expect(
      find.text('阻止 8080 · TCP/8080 · C:/app.exe · Private'),
      findsOneWidget,
    );
    expect(find.text('block-2 · UDP/53 · Any · Public'), findsOneWidget);

    final resolve = find.text('处理阻止规则…');
    await tester.ensureVisible(resolve);
    await tester.tap(resolve);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    final disable = find.widgetWithText(FilledButton, '禁用所选阻止规则');
    expect(tester.widget<FilledButton>(disable).onPressed, isNull);

    await tester.tap(find.text('我了解风险并确认禁用所选阻止规则'));
    await tester.pump();
    expect(tester.widget<FilledButton>(disable).onPressed, isNull);

    await tester.tap(find.text('阻止 8080'));
    await tester.pump();
    expect(tester.widget<FilledButton>(disable).onPressed, isNotNull);

    final before = gateway.statusCalls;
    await tester.tap(disable);
    await tester.pumpAndSettle();
    expect(gateway.repairs, hasLength(1));
    expect(gateway.repairs.single.names, ['block-1']);
    expect(gateway.repairs.single.confirm, isTrue);
    expect(gateway.statusCalls, greaterThan(before));
    expect(find.byType(AlertDialog), findsNothing);

    await tester.ensureVisible(resolve);
    await tester.tap(resolve);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(gateway.repairs, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);

    await _finish(tester, controller);
  });

  testWidgets('loopback and exposed listener lists render with limits', (
    tester,
  ) async {
    final gateway = TunDirectGateway()
      ..current = _status(
        loopbackListeners: [
          for (var i = 0; i < 8; i++)
            TunDirectListener(
              protocol: 'TCP',
              address: '127.0.0.1',
              port: 8000 + i,
              processName: i == 0 ? 'dev-server' : '',
              processID: 100 + i,
              loopbackOnly: true,
            ),
        ],
        exposedListeners: [
          for (var i = 0; i < 5; i++)
            TunDirectListener(
              protocol: 'TCP',
              address: '0.0.0.0',
              port: 9000 + i,
              processName: 'svc',
              processID: 200 + i,
            ),
        ],
      );
    final controller = await _pumpSettings(tester, gateway);

    expect(
      find.text('仅监听 127.0.0.1/::1 的本机服务（TUN 对端无法直连）'),
      findsOneWidget,
    );
    expect(find.text('TCP 127.0.0.1:8000 · dev-server'), findsOneWidget);
    expect(find.text('TCP 127.0.0.1:8001 · pid 101'), findsOneWidget);
    expect(find.text('TCP 127.0.0.1:8006 · pid 106'), findsNothing);
    expect(find.text('另有 2 个…'), findsOneWidget);
    expect(find.text('监听在非回环地址的服务'), findsOneWidget);
    expect(find.text('TCP 0.0.0.0:9000 · svc'), findsOneWidget);
    expect(find.text('TCP 0.0.0.0:9003 · svc'), findsOneWidget);
    expect(find.text('TCP 0.0.0.0:9004 · svc'), findsNothing);
    expect(find.text('另有 1 个…'), findsOneWidget);

    await _finish(tester, controller);
  });

  testWidgets('coreUnsupported shows update-core message without apply', (
    tester,
  ) async {
    final gateway = TunDirectGateway()
      ..current = _status(
        supported: false,
        tunEnabled: false,
        ruleState: 'unsupported',
        state: 'unsupported',
        summary: '当前核心版本不支持 TUN 直连诊断，请更新核心',
        coreUnsupported: true,
      );
    final controller = await _pumpSettings(tester, gateway);

    expect(
      find.text('当前核心版本不支持 TUN 直连诊断，请更新核心。'),
      findsOneWidget,
    );
    expect(find.text('应用 TUN 直连规则'), findsNothing);
    expect(
      find.textContaining('当前系统未启用自动防火墙规则管理'),
      findsNothing,
    );

    await _finish(tester, controller);
  });

  testWidgets('unsupported platform shows manual setup guidance', (
    tester,
  ) async {
    final gateway = TunDirectGateway()
      ..current = _status(
        supported: false,
        tunEnabled: false,
        ruleState: 'unsupported',
        ruleDetail: '仅 Windows 支持自动规则管理',
        state: 'unsupported',
        summary: '当前系统使用手动防火墙配置',
      );
    final controller = await _pumpSettings(tester, gateway);

    expect(
      find.textContaining('当前系统未启用自动防火墙规则管理'),
      findsOneWidget,
    );
    expect(find.text('仅 Windows 支持自动规则管理'), findsOneWidget);
    expect(find.text('应用 TUN 直连规则'), findsNothing);

    await _finish(tester, controller);
  });

  testWidgets('recheck and apply call the gateway and reload status', (
    tester,
  ) async {
    final gateway = TunDirectGateway();
    final controller = await _pumpSettings(tester, gateway);

    final before = gateway.statusCalls;
    final recheck = find.widgetWithText(TextButton, '重新检查');
    await tester.ensureVisible(recheck);
    await tester.tap(recheck);
    await tester.pumpAndSettle();
    expect(gateway.statusCalls, before + 1);

    final apply = find.widgetWithText(FilledButton, '应用 TUN 直连规则');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(gateway.repairs, hasLength(1));
    expect(gateway.repairs.single.names, isEmpty);
    expect(gateway.repairs.single.confirm, isFalse);
    expect(gateway.statusCalls, before + 2);
    expect(find.text('已应用 TUN 直连规则'), findsOneWidget);

    await _finish(tester, controller);
  });

  testWidgets('controller refresh and polling do not reload tun status', (
    tester,
  ) async {
    final gateway = TunDirectGateway();
    final controller = await _pumpSettings(tester, gateway);
    expect(gateway.statusCalls, 1);

    await controller.refresh();
    await tester.pumpAndSettle();
    await controller.refresh();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(gateway.statusCalls, 1);

    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(gateway.statusCalls, 1);

    gateway.running = false;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(controller.connected, isFalse);
    expect(gateway.statusCalls, 1);

    gateway.running = true;
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(controller.connected, isTrue);
    expect(gateway.statusCalls, 2);

    await _finish(tester, controller);
  });
}
