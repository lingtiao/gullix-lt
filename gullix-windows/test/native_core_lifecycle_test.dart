import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gullix_desktop/core/gateway_native.dart';
import 'package:gullix_desktop/core/models.dart';

Future<int> _freeTcpPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<int> _freeUdpPort() async {
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  socket.close();
  return port;
}

Future<NativeGateway> _gateway(String directory) async {
  final gateway = NativeGateway(
    directoryOverride: directory,
    requireActivation: false,
    enableLighthouses: false,
  );
  await gateway.discover();
  return gateway;
}

void main() {
  test(
    'core survives GUI dispose, attaches without duplicates, and stops via CloseCore',
    () async {
      SharedPreferences.setMockInitialValues({});
      final root = await Directory.systemTemp.createTemp('gullix-lifecycle-');
      final data = await Directory('${root.path}/data').create();
      final gateways = <NativeGateway>[];
      try {
        final owner = await _gateway(data.path);
        gateways.add(owner);
        await owner.createIdentity('LifecycleOwner');
        final grpcPort = await _freeTcpPort();
        final udpPort = await _freeUdpPort();
        final config = File('${data.path}/config/core.ini');
        await config.writeAsString(
          (await config.readAsString())
              .replaceFirst('127.0.0.1:9000', '127.0.0.1:$grpcPort')
              .replaceFirst('listenPort = 5502', 'listenPort = $udpPort'),
        );

        await owner.start();
        expect(owner.ownsProcess, isTrue);
        expect((await owner.refresh()).name, 'LifecycleOwner');

        // Closing the GUI releases its connection but leaves the core running.
        await owner.dispose();
        gateways.remove(owner);

        final second = await _gateway(data.path);
        gateways.add(second);
        await second.start();
        expect(second.ownsProcess, isFalse);
        expect((await second.refresh()).name, 'LifecycleOwner');

        // A core started elsewhere can be stopped through CloseCore alone.
        await second.stop();
        expect(second.ownsProcess, isFalse);
        await expectLater(second.refresh(), throwsA(isA<CoreIdle>()));

        // Starting again spawns a fresh core owned by this GUI.
        await second.start();
        expect(second.ownsProcess, isTrue);
        expect((await second.refresh()).name, 'LifecycleOwner');
        await second.dispose();
        gateways.remove(second);

        // The core still runs after the second GUI exits.
        final third = await _gateway(data.path);
        gateways.add(third);
        await third.start();
        expect(third.ownsProcess, isFalse);
        expect((await third.refresh()).name, 'LifecycleOwner');

        // Restart of an independent core stops it and spawns a new one.
        await third.restart();
        expect(third.ownsProcess, isTrue);
        expect((await third.refresh()).name, 'LifecycleOwner');

        await third.stop();
        expect(third.ownsProcess, isFalse);
        await expectLater(third.refresh(), throwsA(isA<CoreIdle>()));
        await third.dispose();
        gateways.remove(third);
      } finally {
        for (final gateway in gateways) {
          try {
            await gateway.stop();
          } catch (_) {}
          try {
            await gateway.dispose();
          } catch (_) {}
        }
        try {
          await root.delete(recursive: true);
        } catch (_) {}
      }
    },
    skip: Platform.environment['GULLIX_NATIVE_SMOKE'] != '1',
    timeout: const Timeout(Duration(seconds: 120)),
  );
}
