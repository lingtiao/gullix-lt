import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gullix_desktop/main.dart';
import 'package:gullix_desktop/core/account_service.dart';
import 'package:gullix_desktop/core/controller.dart';
import 'package:gullix_desktop/core/core_autostart.dart';
import 'package:gullix_desktop/core/gateway_demo.dart';
import 'package:gullix_desktop/core/gateway_native.dart';
import 'package:gullix_desktop/core/models.dart';
import 'package:gullix_desktop/core/release.dart';

class LifecycleGateway extends DemoGateway {
  @override
  bool get demo => false;
  @override
  bool get initialized => true;
  bool accountActivated = true;
  @override
  bool get activated => accountActivated;

  bool running = true;
  bool own = false;
  bool coreAutoStartSupportedValue = true;
  bool systemStarted = false;
  bool failConnect = false;
  bool handlesAutoConnectByCore = false;
  Map<String, String> peers = const {};
  CoreSnapshot snapshot = const CoreSnapshot();
  final List<String> connected = [];
  int startCalls = 0,
      spawnCalls = 0,
      stopCalls = 0,
      restartCalls = 0,
      chooseExistingCalls = 0,
      unbindCalls = 0;
  bool failUnbind = false;
  String unbindErrorMessage = '无法连接官网认证服务，请检查网络后重试';
  final List<String> activateCalls = [];
  final List<bool> autoStartCalls = [];
  final List<String?> accountUrlSyncCalls = [];
  final List<bool> autoConnectSyncCalls = [];

  @override
  Map<String, String> get accountPeers => peers;
  @override
  bool get ownsProcess => own;
  @override
  bool get coreAutoStartSupported => coreAutoStartSupportedValue;
  @override
  bool get coreStartedBySystem => systemStarted;
  @override
  String get dataDirectory => r'C:\data\gullix';

  @override
  Future<void> discover() async {}
  @override
  Future<bool> refreshAccountPeers() async => false;
  @override
  Future<CoreSnapshot> refresh() async {
    if (!running) throw const CoreIdle();
    return snapshot;
  }

  @override
  Future<void> start() async {
    startCalls++;
    if (running) {
      own = false;
      return;
    }
    spawnCalls++;
    running = true;
    own = true;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    running = false;
    own = false;
  }

  @override
  Future<void> activate(String key) async {
    activateCalls.add(key);
    accountActivated = true;
  }

  @override
  Future<void> unbindAccount() async {
    unbindCalls++;
    if (failUnbind) {
      throw StateError(unbindErrorMessage);
    }
    accountActivated = false;
  }

  @override
  Future<void> restart() async {
    restartCalls++;
    await stop();
    await start();
  }

  @override
  Future<void> setCoreAutoStart(bool enabled) async {
    if (enabled && !coreAutoStartSupportedValue) {
      throw StateError('unsupported');
    }
    autoStartCalls.add(enabled);
  }

  @override
  Future<void> syncAccountServiceUrl(String? custom) async {
    accountUrlSyncCalls.add(custom);
  }

  @override
  bool get coreHandlesAutoConnect => handlesAutoConnectByCore;

  @override
  Future<void> syncAutoConnectSameAccount(bool enabled) async {
    autoConnectSyncCalls.add(enabled);
  }

  @override
  Future<void> chooseExisting() async {
    chooseExistingCalls++;
  }

  @override
  Future<void> connectKey(String key) async {
    connected.add(key);
    if (failConnect) throw StateError('connect failed');
  }
}

ProcessResult processResult(int exitCode, [String stdout = '', String stderr = '']) =>
    ProcessResult(1, exitCode, stdout, stderr);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('auto-connect connects same-key devices, skipping self, online and lighthouses', () async {
    final self = '1' * 64, online = '2' * 64, lighthouse = '3' * 64;
    final peerA = '4' * 64, peerB = '5' * 64;
    var clock = DateTime(2026, 1, 1, 12);
    final gateway = LifecycleGateway()
      ..snapshot = CoreSnapshot(
        publicKey: self,
        devices: [
          Device(name: 'online', key: online, address: '', status: 'connected'),
        ],
        lighthouses: [
          LighthouseStatus(
            name: 'lh',
            address: '1.2.3.4:5504',
            publicKey: lighthouse,
          ),
        ],
      )
      ..peers = {
        self: 'self',
        online: 'online device',
        lighthouse: 'lighthouse',
        peerA: 'peer-a',
        peerB: 'peer-b',
      };
    final controller = AppController(gateway, now: () => clock);
    addTearDown(controller.shutdown);

    await controller.refresh();
    expect(gateway.connected, unorderedEquals([peerA, peerB]));

    // Within the 45 second cooldown no duplicate connects are issued.
    clock = clock.add(const Duration(seconds: 44));
    await controller.refresh();
    expect(gateway.connected, hasLength(2));

    clock = clock.add(const Duration(seconds: 1));
    await controller.refresh();
    expect(gateway.connected, hasLength(4));

    // Disabling the setting stops automatic connections.
    await controller.setAutoConnectSameAccount(false);
    clock = clock.add(const Duration(minutes: 5));
    await controller.refresh();
    expect(gateway.connected, hasLength(4));
  });

  test('failed auto-connect attempts wait for the cooldown before retrying', () async {
    var clock = DateTime(2026, 1, 1, 12);
    final peer = 'a' * 64;
    final gateway = LifecycleGateway()
      ..failConnect = true
      ..peers = {peer: 'peer'};
    final controller = AppController(gateway, now: () => clock);
    addTearDown(controller.shutdown);

    await controller.refresh();
    expect(gateway.connected, [peer]);

    clock = clock.add(const Duration(seconds: 44));
    await controller.refresh();
    expect(gateway.connected, hasLength(1));

    gateway.failConnect = false;
    clock = clock.add(const Duration(seconds: 1));
    await controller.refresh();
    expect(gateway.connected, hasLength(2));
  });

  test('startup attaches to an existing core without spawning another', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': true});
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);

    await controller.initialize();
    expect(gateway.startCalls, 1);
    expect(gateway.spawnCalls, 0);
    expect(gateway.ownsProcess, isFalse);
    expect(controller.connected, isTrue);
  });

  test('startup starts a core only when none is running', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': true});
    final gateway = LifecycleGateway()..running = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);

    await controller.initialize();
    expect(gateway.startCalls, 1);
    expect(gateway.spawnCalls, 1);
    expect(gateway.ownsProcess, isTrue);
    expect(controller.connected, isTrue);
  });

  test('start-on-launch setting defaults to true and can disable startup', () async {
    SharedPreferences.setMockInitialValues({});
    final gateway = LifecycleGateway()..running = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.startCoreOnLaunch, isTrue);
    expect(controller.autoConnectSameAccount, isTrue);
    expect(controller.coreAutoStart, isFalse);
    expect(controller.closeToTray, isFalse);
    expect(gateway.spawnCalls, 1);
    await controller.shutdown();

    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final offlineGateway = LifecycleGateway()..running = false;
    final offline = AppController(offlineGateway);
    addTearDown(offline.shutdown);
    await offline.initialize();
    expect(offlineGateway.startCalls, 0);
    expect(offlineGateway.spawnCalls, 0);
    expect(offline.connected, isFalse);
  });

  test('GUI shutdown never stops the core', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': true});
    final gateway = LifecycleGateway()..running = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.connected, isTrue);
    expect(gateway.ownsProcess, isTrue);

    await controller.shutdown();
    expect(gateway.stopCalls, 0);
    expect(gateway.running, isTrue);
    expect(gateway.ownsProcess, isTrue);
  });

  test('manual stop reports stopped state and allows starting again', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.connected, isTrue);

    final failure = await controller.run(
      () => controller.gateway.stop(),
      success: 'stopped',
    );
    expect(failure, isNull);
    expect(gateway.stopCalls, 1);
    expect(controller.connected, isFalse);
    expect(controller.error, isNull);

    final started = await controller.startCore();
    expect(started, isNull);
    expect(gateway.spawnCalls, 1);
    expect(gateway.ownsProcess, isTrue);
    expect(controller.connected, isTrue);
  });

  test('core auto-start persists, re-registers on launch and data directory change', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.coreAutoStart, isFalse);
    expect(gateway.autoStartCalls, isEmpty);

    await controller.setCoreAutoStart(true);
    expect(controller.coreAutoStart, isTrue);
    expect(gateway.autoStartCalls, [true]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('coreAutoStart'), isTrue);

    await controller.chooseExisting();
    expect(gateway.chooseExistingCalls, 1);
    expect(gateway.autoStartCalls, [true, true]);

    final reopenedGateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final reopened = AppController(reopenedGateway);
    addTearDown(reopened.shutdown);
    await reopened.initialize();
    expect(reopened.coreAutoStart, isTrue);
    expect(reopenedGateway.autoStartCalls, [true]);

    await reopened.setCoreAutoStart(false);
    expect(reopened.coreAutoStart, isFalse);
    expect(reopenedGateway.autoStartCalls, [true, false]);
    expect(prefs.getBool('coreAutoStart'), isFalse);
  });

  test('closing the window exits the GUI by default', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final gateway = LifecycleGateway()..running = true;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.closeToTray, isFalse);
    expect(gateway.accountUrlSyncCalls, [null]);
  });

  test('a previously saved tray preference is preserved', () async {
    SharedPreferences.setMockInitialValues({
      'startCoreOnLaunch': false,
      'closeToTray': true,
    });
    final gateway = LifecycleGateway()..running = true;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.closeToTray, isTrue);
  });

  test('account service changes sync the data directory mirror file', () async {
    SharedPreferences.setMockInitialValues({
      'startCoreOnLaunch': false,
      accountServiceUrlPreference: 'https://active.example.com',
    });
    final gateway = LifecycleGateway()..running = true;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(gateway.accountUrlSyncCalls, ['https://active.example.com']);

    await controller.setAccountServiceUrl('https://portal.example.com/');
    expect(gateway.accountUrlSyncCalls.last, 'https://portal.example.com');
    await controller.chooseExisting();
    expect(gateway.accountUrlSyncCalls.last, 'https://portal.example.com');

    await controller.setAccountServiceUrl('');
    expect(gateway.accountUrlSyncCalls.last, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(accountServiceUrlPreference), isNull);
    await controller.chooseExisting();
    expect(gateway.accountUrlSyncCalls.last, isNull);
  });

  test('native gateway mirrors the account service address for the launcher', () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('gullix-account-url-');
    addTearDown(() async {
      try {
        await directory.delete(recursive: true);
      } catch (_) {}
    });
    final gateway = NativeGateway(
      directoryOverride: directory.path,
      requireActivation: false,
      enableLighthouses: false,
    );
    addTearDown(gateway.dispose);
    await gateway.discover();
    final mirror = File(
      '${directory.path}${Platform.pathSeparator}config'
      '${Platform.pathSeparator}account-service-url',
    );

    await gateway.syncAccountServiceUrl('https://active.lt12138.top/');
    expect(await mirror.exists(), isTrue);
    expect(await mirror.readAsString(), 'https://active.lt12138.top\n');

    await gateway.syncAccountServiceUrl('https://portal.example.com');
    expect(await mirror.readAsString(), 'https://portal.example.com\n');

    await gateway.syncAccountServiceUrl(null);
    expect(await mirror.exists(), isFalse);

    await gateway.syncAccountServiceUrl('https://active.lt12138.top');
    expect(await mirror.exists(), isTrue);
    await gateway.syncAccountServiceUrl('');
    expect(await mirror.exists(), isFalse);
  });

  test('core-handled auto-connect skips the legacy client loop and syncs the setting', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final gateway = LifecycleGateway()
      ..running = true
      ..handlesAutoConnectByCore = true
      ..peers = {'a' * 64: 'laptop'};
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    await controller.refresh();
    expect(controller.connected, isTrue);
    expect(gateway.connected, isEmpty);
    expect(gateway.autoConnectSyncCalls, [true]);

    await controller.setAutoConnectSameAccount(false);
    expect(gateway.autoConnectSyncCalls, [true, false]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('autoConnectSameAccount'), isFalse);

    await controller.chooseExisting();
    expect(gateway.autoConnectSyncCalls, [true, false, false]);
  });

  test('legacy client auto-connect remains as fallback for older cores', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final gateway = LifecycleGateway()
      ..running = true
      ..peers = {'a' * 64: 'laptop'};
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    await controller.refresh();
    expect(gateway.coreHandlesAutoConnect, isFalse);
    expect(gateway.connected, contains('a' * 64));
  });

  test('native gateway mirrors the same-account auto-connect setting', () async {
    SharedPreferences.setMockInitialValues({});
    final directory = await Directory.systemTemp.createTemp('gullix-auto-connect-');
    addTearDown(() async {
      try {
        await directory.delete(recursive: true);
      } catch (_) {}
    });
    final gateway = NativeGateway(
      directoryOverride: directory.path,
      requireActivation: false,
      enableLighthouses: false,
    );
    addTearDown(gateway.dispose);
    await gateway.discover();
    expect(gateway.coreHandlesAutoConnect, isTrue);
    final mirror = File(
      '${directory.path}${Platform.pathSeparator}config'
      '${Platform.pathSeparator}auto-connect-same-account',
    );
    await gateway.syncAutoConnectSameAccount(true);
    expect(await mirror.readAsString(), '1\n');
    await gateway.syncAutoConnectSameAccount(false);
    expect(await mirror.readAsString(), '0\n');
    expect(await mirror.exists(), isTrue);
  });

  test('core auto-start registrar creates an elevated interactive logon task', () async {
    final calls = <(String, List<String>)>[];
    final registrar = CoreAutoStartRegistrar(
      dataDirectory: r'C:\Users\BHF\AppData\Roaming\Gullix',
      launcherPath: r'C:\Program Files\Gullix\gullix_core_startup.exe',
      supported: true,
      schtasksPath: 'schtasks.exe',
      powershellPath: 'powershell.exe',
      run: (executable, arguments) async {
        calls.add((executable, List.of(arguments)));
        return processResult(0, 'SUCCESS');
      },
    );
    await registrar.setEnabled(true);
    expect(calls, hasLength(2));
    expect(calls.first.$1, 'schtasks.exe');
    expect(calls.first.$2, [
      '/Create',
      '/TN',
      'Gullix Core',
      '/TR',
      '"C:\\Program Files\\Gullix\\gullix_core_startup.exe" '
          '"C:\\Users\\BHF\\AppData\\Roaming\\Gullix"',
      '/SC',
      'ONLOGON',
      '/RL',
      'HIGHEST',
      '/F',
    ]);
    expect(calls.last.$1, 'powershell.exe');
    expect(calls.last.$2, [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      "Set-ScheduledTask -TaskName 'Gullix Core' -Settings "
          '(New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries '
          '-DontStopIfGoingOnBatteries) | Out-Null',
    ]);
  });

  test('core auto-start registrar removes only tasks that exist', () async {
    final calls = <List<String>>[];
    var queryExit = 1;
    final registrar = CoreAutoStartRegistrar(
      dataDirectory: r'C:\data\gullix',
      launcherPath: r'C:\Gullix\gullix_core_startup.exe',
      supported: true,
      schtasksPath: 'schtasks.exe',
      run: (executable, arguments) async {
        calls.add(List.of(arguments));
        return processResult(arguments.first == '/Query' ? queryExit : 0);
      },
    );
    await registrar.setEnabled(false);
    expect(calls, hasLength(1));
    expect(calls.single, ['/Query', '/TN', 'Gullix Core']);

    calls.clear();
    queryExit = 0;
    await registrar.setEnabled(false);
    expect(calls, hasLength(2));
    expect(calls.last, ['/Delete', '/TN', 'Gullix Core', '/F']);
  });

  test('core auto-start registrar surfaces failures and rejects unsupported platforms', () async {
    final failing = CoreAutoStartRegistrar(
      dataDirectory: r'C:\data\gullix',
      launcherPath: r'C:\Gullix\gullix_core_startup.exe',
      supported: true,
      schtasksPath: 'schtasks.exe',
      run: (executable, arguments) async =>
          processResult(1, '', 'Access is denied.'),
    );
    await expectLater(
      failing.setEnabled(true),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Access is denied.'),
        ),
      ),
    );

    var ran = false;
    final unsupported = CoreAutoStartRegistrar(
      dataDirectory: r'C:\data\gullix',
      launcherPath: r'C:\Gullix\gullix_core_startup.exe',
      supported: false,
      schtasksPath: 'schtasks.exe',
      run: (executable, arguments) async {
        ran = true;
        return processResult(0);
      },
    );
    await unsupported.setEnabled(false);
    expect(ran, isFalse);
    await expectLater(
      unsupported.setEnabled(true),
      throwsA(isA<UnsupportedError>()),
    );
  });

  testWidgets('settings can stop the core and start it again', (tester) async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    await tester.pumpWidget(
      GullixApp(
        controller: controller,
        loadRelease: () async => const ReleaseInfo('0.0.0'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置').first);
    await tester.pumpAndSettle();

    expect(find.text('本地核心'), findsOneWidget);
    expect(find.text('运行中 · 独立运行'), findsOneWidget);
    expect(find.textContaining('关闭 Gullix 客户端不会停止核心'), findsOneWidget);
    expect(
      find.text('关闭窗口后留在托盘（核心仍独立运行，可在设置中手动停止核心）'),
      findsOneWidget,
    );

    final stop = find.widgetWithText(OutlinedButton, '停止核心');
    await tester.ensureVisible(stop);
    await tester.tap(stop);
    await tester.pumpAndSettle();
    expect(find.textContaining('Gullix 客户端保持打开'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(gateway.stopCalls, 1);
    expect(controller.connected, isFalse);
    expect(find.text('未运行'), findsOneWidget);

    final start = find.widgetWithText(OutlinedButton, '启动核心');
    expect(start, findsOneWidget);
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(gateway.spawnCalls, 1);
    expect(controller.connected, isTrue);
    expect(find.text('运行中 · 由本客户端启动'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('settings toggle core autostart and same-account auto-connect', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    await tester.pumpWidget(
      GullixApp(
        controller: controller,
        loadRelease: () async => const ReleaseInfo('0.0.0'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置').first);
    await tester.pumpAndSettle();

    final coreRow = find
        .ancestor(of: find.text('开机启动核心'), matching: find.byType(Row))
        .first;
    final coreSwitch = find.descendant(of: coreRow, matching: find.byType(Switch));
    await tester.ensureVisible(coreSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(coreSwitch).value, isFalse);
    await tester.tap(coreSwitch);
    await tester.pumpAndSettle();
    expect(controller.coreAutoStart, isTrue);
    expect(gateway.autoStartCalls, [true]);
    expect(tester.widget<Switch>(coreSwitch).value, isTrue);

    final peerRow = find
        .ancestor(
          of: find.text('自动连接同账号设备'),
          matching: find.byType(Row),
        )
        .first;
    final peerSwitch = find.descendant(of: peerRow, matching: find.byType(Switch));
    await tester.ensureVisible(peerSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(peerSwitch).value, isTrue);
    await tester.tap(peerSwitch);
    await tester.pumpAndSettle();
    expect(controller.autoConnectSameAccount, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('coreAutoStart'), isTrue);
    expect(prefs.getBool('autoConnectSameAccount'), isFalse);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('settings unbind entry can be cancelled without a request', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    await tester.pumpWidget(
      GullixApp(
        controller: controller,
        loadRelease: () async => const ReleaseInfo('0.0.0'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置').first);
    await tester.pumpAndSettle();

    expect(find.text('解绑当前激活 Key'), findsOneWidget);
    final button = find.widgetWithText(TextButton, '解绑 / 切换 Key');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('解绑当前激活 Key？'), findsOneWidget);
    expect(find.textContaining('config/account.json'), findsWidgets);
    expect(find.textContaining('core.ini'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, '取消').last);
    await tester.pumpAndSettle();

    expect(gateway.unbindCalls, 0);
    expect(gateway.stopCalls, 0);
    expect(gateway.accountActivated, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('confirming unbind stops core, clears caches, and reactivates', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false;
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    controller.applySocialState(
      requests: const [
        FriendRequestItem(
          requestId: 'r1',
          direction: 'incoming',
          username: 'alice',
          accountId: 'acct-a',
          status: 'pending',
        ),
      ],
      pending: const [
        TrustRequestItem(requestId: 't1', status: 'pending'),
      ],
      outgoing: const [],
      nextFriends: const [
        Friend(id: 'f1', username: 'bob', accountId: 'acct-b'),
      ],
      devices: {
        'f1': [FriendDevice(name: 'bob-pc', publicKey: 'b' * 64)],
      },
    );
    expect(controller.pendingSocialCount, 2);
    await tester.pumpWidget(
      GullixApp(
        controller: controller,
        loadRelease: () async => const ReleaseInfo('0.0.0'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置').first);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(TextButton, '解绑 / 切换 Key');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('将先停止核心再解绑'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '确认解绑'));
    await tester.pumpAndSettle();
    expect(gateway.stopCalls, 1);
    expect(gateway.unbindCalls, 1);
    expect(gateway.accountActivated, isFalse);
    expect(controller.connected, isFalse);
    expect(controller.pendingSocialCount, 0);
    expect(controller.friends, isEmpty);
    expect(controller.friendDevices, isEmpty);

    expect(find.text('激活这台 Windows 电脑'), findsOneWidget);
    final newKey = 'GX1-${'a' * 64}';
    await tester.enterText(find.byType(TextFormField), newKey);
    await tester.tap(find.widgetWithText(FilledButton, '确定'));
    await tester.pumpAndSettle();
    expect(gateway.activateCalls, [newKey]);
    expect(gateway.accountActivated, isTrue);
    expect(controller.connected, isTrue);
    expect(gateway.spawnCalls, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('unbind failure keeps activation and offers retry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = LifecycleGateway()
      ..running = true
      ..own = false
      ..failUnbind = true
      ..unbindErrorMessage = '设备激活凭据无效，请重新导入激活 Key';
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    await tester.pumpWidget(
      GullixApp(
        controller: controller,
        loadRelease: () async => const ReleaseInfo('0.0.0'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置').first);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(TextButton, '解绑 / 切换 Key');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认解绑'));
    await tester.pumpAndSettle();

    expect(gateway.stopCalls, 1);
    expect(gateway.unbindCalls, 1);
    expect(gateway.accountActivated, isTrue);
    expect(find.text('解绑失败'), findsOneWidget);
    expect(find.textContaining('激活凭据可能已失效'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '重试'), findsOneWidget);

    gateway.failUnbind = false;
    await tester.tap(find.widgetWithText(FilledButton, '重试'));
    await tester.pumpAndSettle();
    expect(gateway.unbindCalls, 2);
    expect(gateway.stopCalls, 1);
    expect(gateway.accountActivated, isFalse);
    expect(find.text('激活这台 Windows 电脑'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消').last);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });
}
