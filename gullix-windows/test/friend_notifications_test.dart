import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gullix_desktop/main.dart';
import 'package:gullix_desktop/core/account_service.dart';
import 'package:gullix_desktop/core/controller.dart';
import 'package:gullix_desktop/core/gateway_demo.dart';
import 'package:gullix_desktop/core/models.dart';
import 'package:gullix_desktop/core/release.dart';

class SocialGateway extends DemoGateway {
  @override
  bool get demo => false;
  @override
  bool get initialized => true;
  @override
  bool get activated => true;

  Map<String, String> accountPeersOverride = const {};
  @override
  Map<String, String> get accountPeers => accountPeersOverride;
  List<FriendRequestItem> requests = const [];
  List<TrustRequestItem> pending = const [];
  List<TrustRequestItem> outgoing = const [];
  List<Friend> socialFriends = const [];
  Map<String, List<FriendDevice>> devices = const {};
  bool fail = false;
  final trustedKeys = <String>[];
  final connectedKeys = <String>[];
  final answered = <String>[];

  @override
  Future<void> discover() async {}

  @override
  Future<CoreSnapshot> refresh() async => const CoreSnapshot();

  @override
  Future<bool> refreshAccountPeers() async => false;

  @override
  Future<List<FriendRequestItem>> friendRequests() async {
    if (fail) throw StateError('account service unavailable');
    return List.of(requests);
  }

  @override
  Future<List<TrustRequestItem>> pendingTrustRequests() async {
    if (fail) throw StateError('account service unavailable');
    return List.of(pending);
  }

  @override
  Future<List<TrustRequestItem>> outgoingTrustRequests() async {
    if (fail) throw StateError('account service unavailable');
    return List.of(outgoing);
  }

  @override
  Future<List<Friend>> friendList() async {
    if (fail) throw StateError('account service unavailable');
    return List.of(socialFriends);
  }

  @override
  Future<List<FriendDevice>> friendDevices(String friendId) async {
    if (fail) throw StateError('account service unavailable');
    return List.of(devices[friendId] ?? const <FriendDevice>[]);
  }

  @override
  Future<void> respondFriendRequest(
    String requestId, {
    required bool accept,
  }) async {
    answered.add('friend:$requestId:$accept');
    requests = requests.where((r) => r.requestId != requestId).toList();
    if (accept) {
      socialFriends = [
        ...socialFriends,
        const Friend(id: 'f1', username: 'bob', accountId: 'acct-b'),
      ];
      devices = {
        ...devices,
        'f1': [FriendDevice(name: 'bob-pc', publicKey: 'b' * 64)],
      };
    }
  }

  @override
  Future<void> respondTrustRequest(String requestId, String decision) async {
    answered.add('trust:$requestId:$decision');
    pending = pending.where((r) => r.requestId != requestId).toList();
  }

  @override
  Future<void> trust(String key, String label, {bool remove = false}) async {
    trustedKeys.add(key);
  }

  @override
  Future<void> connectKey(String key) async {
    connectedKeys.add(key);
  }
}

FriendRequestItem incomingRequest(String id) => FriendRequestItem(
  requestId: id,
  direction: 'incoming',
  username: 'alice',
  accountId: 'acct-a',
  status: 'pending',
  fromDevicePublicKey: 'c' * 64,
  fromDeviceName: 'alice-pc',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('pollFriends counts pending requests and refreshes friends and devices', () async {
    final gateway = SocialGateway();
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);

    gateway.requests = [
      incomingRequest('fr1'),
      const FriendRequestItem(
        requestId: 'fr2',
        direction: 'outgoing',
        username: 'carol',
        accountId: 'acct-c',
        status: 'pending',
      ),
    ];
    gateway.pending = [
      TrustRequestItem(
        requestId: 'tr1',
        status: 'pending',
        fromDeviceKey: 'd' * 64,
        fromDeviceName: 'alice-pc',
      ),
    ];
    await controller.pollFriends();

    expect(controller.pendingFriendRequestCount, 1);
    expect(controller.pendingTrustRequestCount, 1);
    expect(controller.pendingSocialCount, 2);

    gateway.socialFriends = [
      const Friend(id: 'f1', username: 'alice', accountId: 'acct-a'),
    ];
    gateway.devices = {
      'f1': [FriendDevice(name: 'alice-pc', publicKey: 'e' * 64)],
    };
    await controller.pollFriends();
    expect(controller.friends.single.username, 'alice');
    expect(controller.friendDevices['f1']!.single.name, 'alice-pc');

    gateway.outgoing = [
      TrustRequestItem(
        requestId: 'tr-out',
        status: 'accepted',
        toDeviceKey: 'f' * 64,
        toDeviceName: 'alice-pc',
      ),
    ];
    await controller.pollFriends();
    expect(gateway.trustedKeys, ['f' * 64]);
    expect(gateway.connectedKeys, ['f' * 64]);
  });

  test('poll failure keeps the last known pending requests', () async {
    final gateway = SocialGateway();
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);

    gateway.pending = [
      TrustRequestItem(
        requestId: 'offline-1',
        status: 'pending',
        fromDeviceKey: 'a' * 64,
      ),
    ];
    await controller.pollFriends();
    expect(controller.pendingTrustRequestCount, 1);

    gateway.fail = true;
    await controller.pollFriends();
    expect(controller.pendingSocialCount, 1);
    expect(controller.pendingTrustRequests.single.requestId, 'offline-1');

    gateway.fail = false;
    gateway.pending = const [];
    await controller.pollFriends();
    expect(controller.pendingSocialCount, 0);
  });

  test('applySocialState updates pending counts immediately', () async {
    final gateway = SocialGateway();
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    var notifications = 0;
    controller.addListener(() => notifications++);

    controller.applySocialState(
      requests: [incomingRequest('fr1')],
      pending: const [],
      outgoing: const [],
      nextFriends: const [],
      devices: const {},
    );
    expect(controller.pendingSocialCount, 1);
    expect(notifications, 1);

    controller.applySocialState(
      requests: const [],
      pending: const [],
      outgoing: const [],
      nextFriends: const [],
      devices: const {},
    );
    expect(controller.pendingSocialCount, 0);
    expect(notifications, 2);
  });

  test('same-account peers auto-connect on refresh', () async {
    SharedPreferences.setMockInitialValues({'startCoreOnLaunch': false});
    final gateway = SocialGateway()
      ..accountPeersOverride = {'a' * 64: 'same-account'};
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.refresh();
    expect(gateway.connectedKeys, contains('a' * 64));
  });

  test('account service address validation matches gullix-init rules', () {
    expect(accountServiceUrlProblem(''), isNull);
    expect(accountServiceUrlProblem('https://active.example.com'), isNull);
    expect(accountServiceUrlProblem('https://active.example.com/'), isNull);
    expect(accountServiceUrlProblem('http://127.0.0.1:8788'), isNull);
    expect(
      accountServiceUrlProblem('http://example.com'),
      AccountServiceUrlProblem.insecure,
    );
    expect(
      accountServiceUrlProblem('https://example.com/path'),
      AccountServiceUrlProblem.invalid,
    );
    expect(
      accountServiceUrlProblem('https://example.com?x=1'),
      AccountServiceUrlProblem.invalid,
    );
  });

  test('gullixInitEnvironment only overrides when a custom address is saved', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await gulixInitEnvironment(), isEmpty);

    SharedPreferences.setMockInitialValues({
      accountServiceUrlPreference: 'https://active.example.com/',
    });
    expect(await gulixInitEnvironment(), {
      'GULLIX_PORTAL_URL': 'https://active.example.com',
    });
  });

  test('account service address persists and resets without clearing data', () async {
    SharedPreferences.setMockInitialValues({
      accountServiceUrlPreference: 'https://active.example.com',
    });
    final gateway = SocialGateway();
    final controller = AppController(gateway);
    addTearDown(controller.shutdown);
    await controller.initialize();
    expect(controller.accountServiceUrl, 'https://active.example.com');
    expect(controller.effectiveAccountServiceUrl, 'https://active.example.com');

    expect(
      await controller.setAccountServiceUrl('https://portal.example.com/'),
      isTrue,
    );
    expect(controller.effectiveAccountServiceUrl, 'https://portal.example.com');
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(accountServiceUrlPreference),
      'https://portal.example.com',
    );
    expect(await gulixInitEnvironment(), {
      'GULLIX_PORTAL_URL': 'https://portal.example.com',
    });

    expect(await controller.setAccountServiceUrl(''), isTrue);
    expect(controller.accountServiceUrl, isNull);
    expect(prefs.getString(accountServiceUrlPreference), isNull);
    expect(controller.effectiveAccountServiceUrl, resolveAccountServiceUrl(null));
  });

  testWidgets('pending requests show badges and refresh after handling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = SocialGateway()
      ..requests = [incomingRequest('fr1')]
      ..pending = [
        TrustRequestItem(
          requestId: 'tr1',
          status: 'pending',
          fromDeviceKey: 'd' * 64,
          fromDeviceName: 'carol-pc',
          fromUsername: 'carol',
        ),
      ];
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
    await controller.pollFriends();
    await tester.pumpAndSettle();
    expect(controller.pendingSocialCount, 2);

    await tester.tap(find.byTooltip('设备').first);
    await tester.pumpAndSettle();
    expect(find.text('好友与信任（2 条待处理）'), findsOneWidget);
    await tester.tap(find.text('好友与信任（2 条待处理）'));
    await tester.pumpAndSettle();
    expect(find.text('alice'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '同意'));
    await tester.pumpAndSettle();
    expect(gateway.answered, contains('friend:fr1:true'));
    expect(controller.pendingFriendRequestCount, 0);
    expect(controller.pendingSocialCount, 1);
    final dialog = find.byType(AlertDialog);
    expect(find.descendant(of: dialog, matching: find.text('bob')), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('bob-pc')),
      findsOneWidget,
    );

    gateway.socialFriends = [
      const Friend(id: 'f2', username: 'dave', accountId: 'acct-d'),
    ];
    gateway.devices = {
      'f2': [FriendDevice(name: 'dave-pc', publicKey: 'e' * 64)],
    };
    await controller.pollFriends();
    await tester.pumpAndSettle();
    expect(find.descendant(of: dialog, matching: find.text('dave')), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('dave-pc')),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(TextButton, '拒绝'));
    await tester.pumpAndSettle();
    expect(gateway.answered, contains('trust:tr1:reject'));
    expect(controller.pendingSocialCount, 0);

    await tester.tap(find.widgetWithText(TextButton, '关闭'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, '好友与信任'), findsOneWidget);
    expect(find.textContaining('待处理）'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });

  testWidgets('settings expose an editable account service address', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = SocialGateway();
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

    expect(find.text('账号服务地址'), findsOneWidget);
    expect(find.text(controller.effectiveAccountServiceUrl), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '修改').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField),
      'https://portal.example.com/',
    );
    await tester.tap(find.widgetWithText(FilledButton, '确定'));
    await tester.pumpAndSettle();

    expect(controller.accountServiceUrl, 'https://portal.example.com');
    expect(find.text('https://portal.example.com'), findsOneWidget);
    expect(find.textContaining('可能需要重新激活设备'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(accountServiceUrlPreference),
      'https://portal.example.com',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(controller.shutdown);
  });
}
