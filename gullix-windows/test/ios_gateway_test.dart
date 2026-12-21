import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gullix_desktop/core/gateway_native.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _iosChannel = MethodChannel('gullix/ios');
const _publicKey =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _privateKey =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _accountToken =
    'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';

String _configText() => '''
[KeyConfig]
PublicKey = $_publicKey
PrivateKey = $_privateKey
PassKey = test-pass-key
[CommonConfig]
CoreGRPCAddr = 127.0.0.1:9000
listenPort = 5502
name = Test iPhone
[TunConfig]
On = true
''';

String _accountText() =>
    '{"token":"$_accountToken","username":"tester","publicKey":"$_publicKey","name":"Test iPhone"}';

Future<Directory> _createDataDir({bool withAccount = false}) async {
  final root = await Directory.systemTemp.createTemp('gullix-ios-gateway-');
  await Directory('${root.path}/config').create(recursive: true);
  await File('${root.path}/config/core.ini').writeAsString(_configText());
  if (withAccount) {
    await File(
      '${root.path}/config/account.json',
    ).writeAsString(_accountText());
  }
  return root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_iosChannel, null);
  });

  test('App Group discovery reads the shared identity and account files', () async {
    final root = await _createDataDir(withAccount: true);
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final gateway = NativeGateway(
      iosRuntimeOverride: _iosChannel,
      iosModeOverride: true,
      requireActivation: true,
      enableLighthouses: false,
    );
    addTearDown(gateway.dispose);
    messenger.setMockMethodCallHandler(_iosChannel, (call) async {
      switch (call.method) {
        case 'status':
          return {'status': 'disconnected', 'hasManager': false};
        case 'storageInfo':
          return {
            'appGroupAvailable': true,
            'sharedDataDir': root.path,
            'entitlements': <String, String>{},
          };
        default:
          fail('unexpected iOS call ${call.method}');
      }
    });

    await gateway.discover();
    expect(gateway.initialized, isTrue);
    expect(gateway.activated, isTrue);
    expect(gateway.accountName, 'tester');
    expect(gateway.diagnosticPublicKey, _publicKey);
    expect(gateway.dataDirectory, root.path);
  });

  test('fallback identity creation starts the tunnel with the chosen name', () async {
    final root = await _createDataDir();
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    var vpnState = 'disconnected';
    String? startDeviceName;
    final providerMessages = <String>[];
    const providerDataDir = '/private/var/mobile/Provider/Gullix';
    final gateway = NativeGateway(
      iosRuntimeOverride: _iosChannel,
      iosModeOverride: true,
      requireActivation: false,
      enableLighthouses: false,
    );
    addTearDown(gateway.dispose);

    Map<String, dynamic> providerPayload(Map<String, dynamic> response) => {
      'responseJSON': response,
      'response': jsonEncode(response),
      'responseIsNil': false,
    };

    messenger.setMockMethodCallHandler(_iosChannel, (call) async {
      switch (call.method) {
        case 'status':
          return {'status': vpnState, 'hasManager': vpnState != 'disconnected'};
        case 'storageInfo':
          return {
            'appGroupAvailable': false,
            'sharedDataDir': '',
            'entitlements': <String, String>{},
          };
        case 'start':
          startDeviceName =
              (call.arguments as Map)['deviceName'] as String?;
          vpnState = 'connected';
          return {'status': 'connected', 'started': true};
        case 'stop':
          vpnState = 'disconnected';
          return {'status': 'disconnected'};
        case 'providerRequest':
          final message = (call.arguments as Map)['message'] as String;
          providerMessages.add(message);
          if (message == 'coreStatus') {
            return providerPayload({
              'ok': true,
              'status': {
                'running': true,
                'starting': false,
                'coreVersion': 'v0.1.0-test',
                'error': '',
              },
              'coreStartError': '',
            });
          }
          if (message == 'storageInfo') {
            return providerPayload({
              'ok': true,
              'dataDir': providerDataDir,
              'shared': false,
              'initialized': true,
              'publicKey': _publicKey,
              'deviceName': 'Test iPhone',
              'accountName': '',
              'activated': false,
            });
          }
          fail('unexpected provider message: $message');
        default:
          fail('unexpected iOS call ${call.method}');
      }
    });

    await gateway.discover();
    expect(gateway.initialized, isFalse);
    await gateway.createIdentity('My iPhone');
    expect(startDeviceName, 'My iPhone');
    expect(gateway.initialized, isTrue);
    expect(gateway.dataDirectory, providerDataDir);
    expect(gateway.diagnosticPublicKey, _publicKey);
    expect(gateway.ownsProcess, isTrue);
    expect(providerMessages, containsAll(['coreStatus', 'storageInfo']));
    await gateway.stop();
    expect(gateway.ownsProcess, isFalse);
  });

  test('account activation uses provider JSON and updates account state', () async {
    final root = await _createDataDir();
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    var vpnState = 'connected';
    var accountActivated = false;
    String? startedAction;
    String? startedKey;
    final gateway = NativeGateway(
      iosRuntimeOverride: _iosChannel,
      iosModeOverride: true,
      requireActivation: true,
      enableLighthouses: false,
    );
    addTearDown(gateway.dispose);

    Map<String, dynamic> providerPayload(Map<String, dynamic> response) => {
      'responseJSON': response,
      'response': jsonEncode(response),
      'responseIsNil': false,
    };

    messenger.setMockMethodCallHandler(_iosChannel, (call) async {
      switch (call.method) {
        case 'status':
          return {'status': vpnState, 'hasManager': vpnState != 'disconnected'};
        case 'storageInfo':
          return {
            'appGroupAvailable': true,
            'sharedDataDir': root.path,
            'entitlements': <String, String>{},
          };
        case 'providerRequest':
          final message = (call.arguments as Map)['message'] as String;
          if (message == 'coreStatus') {
            return providerPayload({
              'ok': true,
              'status': {
                'running': true,
                'starting': false,
                'coreVersion': 'v0.1.0-test',
                'error': '',
              },
              'coreStartError': '',
            });
          }
          if (message == 'storageInfo') {
            return providerPayload({
              'ok': true,
              'dataDir': root.path,
              'shared': true,
              'initialized': true,
              'publicKey': _publicKey,
              'deviceName': 'Test iPhone',
              'accountName': accountActivated ? 'tester' : '',
              'activated': accountActivated,
            });
          }
          final decoded = jsonDecode(message) as Map<String, dynamic>;
          expect(decoded['cmd'], 'account');
          startedAction = decoded['action'] as String?;
          startedKey = decoded['key'] as String?;
          final response = <String, dynamic>{
            'ok': true,
            'result': {
              'publicKey': _publicKey,
              'username': 'tester',
              'name': 'Test iPhone',
            },
          };
          if (startedAction == 'activate') accountActivated = true;
          return providerPayload(response);
        default:
          fail('unexpected iOS call ${call.method}');
      }
    });

    await gateway.discover();
    expect(gateway.initialized, isTrue);
    expect(gateway.activated, isFalse);
    await gateway.activate('GX1-${'d' * 64}');
    expect(startedAction, 'activate');
    expect(startedKey, 'GX1-${'d' * 64}');
    expect(gateway.activated, isTrue);
    expect(gateway.accountName, 'tester');
  });

  test('core version falls back to the provider without spawning a process', () async {
    final gateway = NativeGateway(
      iosRuntimeOverride: _iosChannel,
      iosModeOverride: true,
      requireActivation: false,
      enableLighthouses: false,
    );
    addTearDown(gateway.dispose);
    messenger.setMockMethodCallHandler(_iosChannel, (call) async {
      expect(call.method, 'providerRequest');
      final message = (call.arguments as Map)['message'] as String;
      expect(message, 'coreStatus');
      return {
        'responseJSON': {
          'ok': true,
          'status': {
            'running': true,
            'coreVersion': 'v0.1.0-provider',
          },
          'coreStartError': '',
        },
        'responseIsNil': false,
      };
    });
    expect(await gateway.coreVersion(), 'v0.1.0-provider');
  });
}
