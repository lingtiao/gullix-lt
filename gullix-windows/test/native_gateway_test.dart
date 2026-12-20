import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:gullix_desktop/core/gateway_native.dart';
import 'package:gullix_desktop/core/models.dart';

Future<void> deleteTempDirectory(Directory directory) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (true) {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
      return;
    } on FileSystemException {
      if (DateTime.now().isAfter(deadline)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}

void main() {
  test(
    'native startup reports a configuration failure from the Go process',
    () async {
      SharedPreferences.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'gullix-start-error-',
      );
      final gateway = NativeGateway(
        directoryOverride: directory.path,
        requireActivation: false,
        enableLighthouses: false,
      );
      addTearDown(() async {
        await gateway.dispose();
        final log = File('${directory.path}/logs/core.log');
        if (await log.exists()) {
          await log.delete();
          await log.parent.delete();
        }
        final config = File('${directory.path}/config/core.ini');
        await config.delete();
        await config.parent.delete();
        await directory.delete();
      });
      await File('${directory.path}/config/core.ini')
          .create(recursive: true)
          .then((config) => config.writeAsString('[invalid configuration'));
      await gateway.discover();
      expect(gateway.initialized, isTrue);

      await expectLater(
        gateway.start(),
        throwsA(
          isA<CoreStartError>()
              .having((error) => error.stage, 'stage', CoreStartStage.config)
              .having((error) => error.exitCode, 'exit code', 1),
        ),
      );
      expect(gateway.ownsProcess, isFalse);
    },
    skip: Platform.environment['GULLIX_NATIVE_SMOKE'] != '1',
  );
  test(
    'native Dart adapter initializes, pins TLS, streams and controls the real Go process',
    () async {
      SharedPreferences.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'gullix-dart-smoke-',
      );
      final gateway = NativeGateway(
        enableLighthouses: false,
        directoryOverride: directory.path,
        requireActivation: false,
      );
      StreamSubscription<CoreEvent>? events;
      try {
        await gateway.discover();
        expect(gateway.initialized, isFalse);
        final installedVersion = await gateway.coreVersion();
        expect(installedVersion, startsWith('v'));
        expect(gateway.ownsProcess, isFalse);
        await gateway.createIdentity('Dart测试电脑');
        expect(gateway.initialized, isTrue);
        // Reserve ephemeral ports to avoid collisions with a user's running core.
        final listener = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final grpcPort = listener.port;
        await listener.close();
        final udp = await RawDatagramSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final udpPort = udp.port;
        udp.close();
        final config = File('${directory.path}/config/core.ini');
        final initial = await config.readAsString();
        await config.writeAsString(
          initial
              .replaceFirst('127.0.0.1:9000', '127.0.0.1:$grpcPort')
              .replaceFirst('listenPort = 5502', 'listenPort = $udpPort'),
        );
        final speed = Completer<void>();
        events = gateway.events.listen((event) {
          if (event.up != null && !speed.isCompleted) speed.complete();
        });
        await gateway.start();
        expect(gateway.ownsProcess, isTrue);
        expect(await gateway.coreVersion(), installedVersion);
        final snapshot = await gateway.refresh();
        expect(snapshot.name, 'Dart测试电脑');
        expect(snapshot.publicKey.length, 64);
        expect(snapshot.devices, isEmpty);
        await speed.future.timeout(const Duration(seconds: 5));
        await gateway.publish('127.0.0.1', 'tcp', '3000', 'Dart服务');
        expect((await gateway.refresh()).published.single.note, 'Dart服务');
        final name = (await gateway.refresh()).published.single.name;
        await gateway.deletePublished(name);
        expect((await gateway.refresh()).published, isEmpty);
        final peer = 'ab' * 32;
        await gateway.trust(peer, 'Dart信任测试');
        expect((await gateway.refresh()).trusted[peer], 'Dart信任测试');
        const tun = (
          capability: 'tun.join',
          network: '',
          protocol: '',
          portStart: 0,
          portEnd: 0,
        );
        const blockedTargets = ['192.0.2.0/24', '2001:db8::/32'];
        // Cross-account/manual-trust peers default to no TUN permission and
        // require an explicit tun.join grant before route permissions apply.
        expect(await gateway.peerPermissions(peer), isEmpty);
        await gateway.setPeerPermission(peer, tun);
        expect(await gateway.peerPermissions(peer), [tun]);
        await gateway.setPeerPermission(peer, tun, remove: true);
        expect(await gateway.peerPermissions(peer), isEmpty);
        expect(await gateway.forwardBlockedAddresses(), isEmpty);
        await gateway.setForwardBlockedAddresses(blockedTargets);
        expect(
          await gateway.forwardBlockedAddresses(),
          unorderedEquals(blockedTargets),
        );
        await gateway.saveName('Dart新名称');
        expect((await gateway.refresh()).name, 'Dart测试电脑');
        await gateway.restart();
        expect((await gateway.refresh()).name, 'Dart新名称');
        expect(await gateway.peerPermissions(peer), isEmpty);
        expect(
          await gateway.forwardBlockedAddresses(),
          unorderedEquals(blockedTargets),
        );
        await gateway.setPeerPermission(peer, tun);
        expect(await gateway.peerPermissions(peer), [tun]);
        await gateway.setForwardBlockedAddresses([]);
        expect(await gateway.forwardBlockedAddresses(), isEmpty);
        await gateway.stop();
        expect(gateway.ownsProcess, isFalse);
      } finally {
        await events?.cancel();
        await gateway.dispose();
        final resolved = await directory.resolveSymbolicLinks();
        final tempRoot = await Directory.systemTemp.resolveSymbolicLinks();
        if (!resolved.toLowerCase().startsWith(
          '${tempRoot.toLowerCase()}${Platform.pathSeparator}',
        )) {
          throw StateError('Unexpected temporary directory');
        }
        await deleteTempDirectory(directory);
      }
    },
    skip: Platform.environment['GULLIX_NATIVE_SMOKE'] != '1',
    timeout: const Timeout(Duration(seconds: 90)),
  );
  test(
    'native approval stream responds to the correct peer and enforces temporary and permanent blocks',
    () async {
      SharedPreferences.setMockInitialValues({});
      final root = await Directory.systemTemp.createTemp(
        'gullix-test-approval-',
      );
      final clients = <NativeGateway>[];
      StreamIterator<ConnectionRequest>? incoming;
      Future<(NativeGateway, String)> startPeer(String name) async {
        final directory = await Directory('${root.path}/$name').create();
        final gateway = NativeGateway(
          enableLighthouses: false,
          directoryOverride: directory.path,
          requireActivation: false,
        );
        clients.add(gateway);
        await gateway.discover();
        await gateway.createIdentity(name);
        final tcp = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final udp = await RawDatagramSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final controlPort = tcp.port, peerPort = udp.port;
        await tcp.close();
        udp.close();
        final config = File('${directory.path}/config/core.ini');
        await config.writeAsString(
          (await config.readAsString())
              .replaceFirst('127.0.0.1:9000', '127.0.0.1:$controlPort')
              .replaceFirst('listenPort = 5502', 'listenPort = $peerPort'),
        );
        await gateway.start();
        return (gateway, '127.0.0.1:$peerPort');
      }

      try {
        final (a, _) = await startPeer('requester');
        final (b, endpoint) = await startPeer('receiver');
        final aKey = (await a.refresh()).publicKey;
        final bKey = (await b.refresh()).publicKey;
        await a.trust(
          bKey,
          'receiver',
        ); // Address mode pins the receiver's identity.
        incoming = StreamIterator(b.events.expand((event) => [?event.request]));
        Future<String?> connect() async {
          try {
            await a.connectAddress(endpoint, expectedKey: bKey);
            return null;
          } catch (error) {
            return AppError.describe(error);
          }
        }

        Future<ConnectionRequest> nextRequest() async {
          expect(
            await incoming!.moveNext().timeout(const Duration(seconds: 8)),
            isTrue,
          );
          final request = incoming!.current;
          expect(request.publicKey, aKey);
          expect(request.name, 'requester');
          expect(request.expiresAt.isAfter(DateTime.now()), isTrue);
          return request;
        }

        var connecting = connect();
        final rejected = await nextRequest();
        await b.respondToConnection(rejected.id, allow: false);
        expect(await connecting, contains('接入被拒绝'));

        connecting = connect();
        await nextRequest();
        await b.setPeerBlock(aKey, 'requester', temporary: true);
        expect(await connecting, contains('接入被拒绝'));
        expect(await b.blacklist(), isEmpty);
        expect(await connect(), contains('接入被拒绝'));
        await b.setPeerBlock(aKey, '', remove: true);

        connecting = connect();
        final approved = await nextRequest();
        await b.respondToConnection(approved.id, allow: true, trust: true);
        expect(await connecting, isNull);
        expect((await b.refresh()).trusted[aKey], 'requester');
        expect((await a.peerTraffic(bKey))?.sent, greaterThan(0));

        await b.setPeerBlock(aKey, 'requester');
        await b.restart();
        expect(await b.blacklist(), {aKey: 'requester'});
        final afterRestart = await b.refresh();
        expect(
          afterRestart.devices.any(
            (device) => device.key == aKey && device.online,
          ),
          isFalse,
        );
        await b.setPeerBlock(aKey, '', remove: true);
        expect(await b.blacklist(), isEmpty);
      } finally {
        await incoming?.cancel();
        for (final gateway in clients.reversed) {
          try {
            if (gateway.ownsProcess) {
              await gateway.stop();
            }
          } catch (_) {}
          await gateway.dispose();
        }
        final resolved = await root.resolveSymbolicLinks();
        final tempRoot = await Directory.systemTemp.resolveSymbolicLinks();
        if (!resolved.toLowerCase().startsWith(
          '${tempRoot.toLowerCase()}${Platform.pathSeparator}',
        )) {
          throw StateError('Unexpected temporary directory');
        }
        await deleteTempDirectory(root);
      }
    },
    skip: Platform.environment['GULLIX_NATIVE_SMOKE'] != '1',
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
