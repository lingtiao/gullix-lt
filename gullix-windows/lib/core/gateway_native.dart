import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:grpc/grpc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../generated/core_grpc/core_api.pbgrpc.dart' as rpc;
import 'account_service.dart';
import 'account_service_storage.dart';
import 'auto_connect_storage.dart';
import 'core_autostart.dart';
import 'models.dart';
import 'lighthouse_health.dart';

part 'lighthouse_native.dart';

CoreGateway createGateway() => NativeGateway();

class NativeGateway with LighthouseManagement implements CoreGateway {
  NativeGateway({
    this.directoryOverride,
    this.requireActivation = true,
    this.enableLighthouses = true,
    this.lighthousePoolOverride,
    MethodChannel? androidRuntimeOverride,
    MethodChannel? iosRuntimeOverride,
    bool? iosModeOverride,
  }) : _androidRuntime =
           androidRuntimeOverride ?? (Platform.isAndroid ? _runtime : null),
       _iosRuntime = iosRuntimeOverride ?? (Platform.isIOS ? _iosChannel : null),
       _iosMode =
           iosModeOverride ?? (Platform.isIOS || iosRuntimeOverride != null);
  static const _runtime = MethodChannel('top.gullix/runtime');
  static const _iosChannel = MethodChannel('gullix/ios');
  static const _coreEvents = EventChannel('top.gullix/coreEvents');
  final MethodChannel? _androidRuntime;
  final MethodChannel? _iosRuntime;
  final bool _iosMode;
  bool _iosVpnActive = false;
  bool _iosDirectDataAccess = false;
  bool _iosAppGroupAvailable = false;
  String _iosAppGroupDataDir = '';
  String _iosControlDir = '';
  String _iosControlPassKey = '';
  String _iosControlCert = '';
  String _iosControlGrpcAddr = '127.0.0.1:9000';
  StreamSubscription<dynamic>? _androidEvents;
  bool _androidActive = false;
  final bool enableLighthouses;
  // Process integration tests inject a local pool; no user-facing override.
  @override
  final List<LighthouseStatus>? lighthousePoolOverride;
  final bool requireActivation;
  bool _activated = false;
  String _accountName = '';
  String _devicePublicKey = '';
  bool _accountVerified = false;
  Map<String, String> _accountPeers = const {};
  DateTime? _accountPeersUntil, _nextAccountPeersRefresh;
  int _accountRevision = 0;
  Future<void> _accountProcessTail = Future<void>.value();

  Future<T> _serializedAccount<T>(Future<T> Function() task) {
    final result = _accountProcessTail.then((_) => task());
    _accountProcessTail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
  @override
  bool get activated => _activated || !requireActivation;
  @override
  String get accountName => _accountName;
  @override
  String get diagnosticPublicKey => _devicePublicKey;
  @override
  Map<String, String> get accountPeers =>
      _accountPeersUntil?.isAfter(DateTime.now()) == true
      ? _accountPeers
      : const {};
  final String? directoryOverride;
  String _directory = '';
  bool _initialized = false, _subscribed = false, _disposed = false;
  Process? _process;
  Process? _stoppingProcess;
  bool _stoppedIntentionally = false;
  String _controlHost = '';
  int _controlPort = 0;
  bool _coreStartedBySystem = false;
  DateTime? _coreOriginCheckedAt;
  ClientChannel? _channel;
  rpc.CoreEngineClient? _client;
  final _events = StreamController<CoreEvent>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  StreamController<rpc.Decision>? _approvalDecisions;
  StreamSubscription<rpc.ConnEvent>? _approvalSubscription;
  bool _approvalUnsupported = false;
  String _ipcKey = '';
  @override
  bool get demo => false;
  @override
  bool get initialized => _initialized;
  @override
  bool get ownsProcess =>
      _process != null || _androidActive || (_iosMode && _iosVpnActive);
  @override
  bool get coreAutoStartSupported => Platform.isWindows;
  @override
  bool get coreStartedBySystem => _coreStartedBySystem;
  @override
  String get dataDirectory => _directory;
  @override
  Stream<CoreEvent> get events => _events.stream;
  @override
  Future<void> discover() async {
    final prefs = await SharedPreferences.getInstance();
    if (_iosMode) {
      await _discoverIOS(prefs);
    } else {
      final basePath =
          directoryOverride ?? (await getApplicationSupportDirectory()).path;
      _directory =
          directoryOverride ??
          prefs.getString('dataDirectory') ??
          '$basePath${Platform.pathSeparator}Gullix';
      _initialized = await File('$_directory/config/core.ini').exists();
      await _readDevicePublicKey();
      await _discoverAccount();
    }
    await loadLighthouseConfiguration();
    if (_androidRuntime != null && !_disposed) {
      _androidEvents ??= _coreEvents.receiveBroadcastStream().listen(
        _onAndroidEvent,
        onError: (Object error) => developer.log(
          'Core event stream unavailable',
          name: 'gullix.core',
          error: error,
        ),
      );
    }
  }

  Future<Map<String, dynamic>> _iosCall(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async {
    final result = await _iosRuntime!.invokeMethod<dynamic>(method, arguments);
    if (result is Map) return Map<String, dynamic>.from(result);
    return <String, dynamic>{'result': result};
  }

  String _iosErrorMessage(Object error) {
    if (error is PlatformException) {
      return error.message ?? error.code;
    }
    return error.toString();
  }

  Future<String> _iosVpnStatus() async {
    final response = await _iosCall('status');
    final status = response['status'] as String? ?? 'invalid';
    _iosVpnActive =
        status == 'connected' ||
        status == 'connecting' ||
        status == 'reasserting';
    return status;
  }

  Future<String> _iosWaitForVpnConnected({
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final deadline = DateTime.now().add(timeout);
    var last = 'unknown';
    while (DateTime.now().isBefore(deadline)) {
      try {
        last = await _iosVpnStatus();
        if (last == 'connected') return last;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError('等待 iOS VPN 连接超时（当前状态：$last）');
  }

  Future<void> _iosWaitForVpnStopped({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    var last = 'unknown';
    while (DateTime.now().isBefore(deadline)) {
      try {
        last = await _iosVpnStatus();
        if (last == 'disconnected' || last == 'invalid') return;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError('等待 iOS VPN 停止超时（当前状态：$last）');
  }

  Future<void> _iosEnsureVpnStarted({String? deviceName}) async {
    var status = await _iosVpnStatus();
    if (status == 'connected') return;
    if (status == 'connecting' || status == 'reasserting') {
      await _iosWaitForVpnConnected();
      return;
    }
    if (status == 'disconnecting') {
      await _iosWaitForVpnStopped();
    }
    final arguments = <String, dynamic>{};
    if (deviceName != null && deviceName.trim().isNotEmpty) {
      arguments['deviceName'] = deviceName.trim();
    }
    try {
      await _iosCall('start', arguments.isEmpty ? null : arguments);
    } on PlatformException catch (error) {
      throw StateError(_iosErrorMessage(error));
    }
    await _iosWaitForVpnConnected();
  }

  Future<void> _iosEnsureCoreRunning({
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final deadline = DateTime.now().add(timeout);
    String? lastError;
    while (DateTime.now().isBefore(deadline)) {
      try {
        final response = await _iosProviderMessage(
          'coreStatus',
          timeout: const Duration(seconds: 2),
        );
        final status = response['status'];
        if (status is Map) {
          if (status['running'] == true) return;
          final startError = (response['coreStartError'] as String? ?? '')
              .trim();
          if (startError.isNotEmpty) {
            throw _IosCoreStartFailure(startError);
          }
          if (status['starting'] != true) {
            final error = (status['error'] as String? ?? '').trim();
            if (error.isNotEmpty && error != 'core not started') {
              lastError = error;
            }
          }
        }
      } on _IosCoreStartFailure catch (error) {
        throw StateError(error.message);
      } on TimeoutException {
        // The provider pipe becomes available as the extension starts.
      } on StateError catch (error) {
        lastError = error.message;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    throw StateError(lastError ?? '等待 iOS 扩展核心启动超时');
  }

  Future<void> _iosEnsureCoreRunningWithRestart({
    required bool canRestart,
  }) async {
    try {
      await _iosEnsureCoreRunning();
      return;
    } catch (error) {
      if (!canRestart) rethrow;
      try {
        await _iosProviderMessage(
          'coreStart',
          timeout: const Duration(seconds: 25),
        );
      } catch (_) {
        rethrow;
      }
      await _iosEnsureCoreRunning();
    }
  }

  Future<void> _iosEnsureExtensionReady({String? deviceName}) async {
    final before = await _iosVpnStatus();
    await _iosEnsureVpnStarted(deviceName: deviceName);
    await _iosEnsureCoreRunningWithRestart(
      canRestart: before == 'connected',
    );
    await _iosRefreshStorageFromProvider();
  }

  Future<String> _iosPortalUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return normalizeAccountServiceUrl(
        prefs.getString(accountServiceUrlPreference) ?? '',
      );
    } catch (_) {
      return '';
    }
  }

  Future<Map<String, dynamic>> _iosAccountRequest(
    String action, {
    String? key,
    Map<String, dynamic>? payload,
    Duration timeout = const Duration(seconds: 35),
  }) async {
    final portalUrl = await _iosPortalUrl();
    final message = <String, dynamic>{
      'cmd': 'account',
      'action': action,
      'portalUrl': portalUrl,
      'key': ?key,
      'payload': ?payload,
    };
    final response = await _iosProviderMessage(
      jsonEncode(message),
      timeout: timeout,
    );
    if (response['ok'] != true) {
      final code = response['code'] as String? ?? 'error';
      final error = response['error'] as String? ?? '账号服务请求失败';
      throw _IosAccountFailure(code, error);
    }
    final result = response['result'];
    if (result is Map) return Map<String, dynamic>.from(result);
    return <String, dynamic>{'value': result};
  }

  Future<void> _iosAccountAction(String action, {String? key}) async {
    try {
      final result = await _iosAccountRequest(action, key: key);
      if (action == 'check' || action == 'activate') {
        final publicKey = result['publicKey'] as String? ?? '';
        final username = result['username'] as String? ?? '';
        if (publicKey.isNotEmpty &&
            _devicePublicKey.isNotEmpty &&
            publicKey != _devicePublicKey) {
          _activated = false;
          _accountName = '';
          _accountVerified = false;
          _clearAccountPeers();
          throw StateError('官网认证响应与本机身份不匹配');
        }
        if (publicKey.isNotEmpty && _devicePublicKey.isEmpty) {
          _devicePublicKey = publicKey;
        }
        _activated = publicKey.isNotEmpty && username.isNotEmpty;
        _accountName = _activated ? username : '';
        _accountVerified = _activated;
        if (!_accountVerified) {
          _clearAccountPeers();
          throw StateError('官网认证响应与本机身份不匹配');
        }
      }
    } on _IosAccountFailure catch (error) {
      if (error.code == 'auth' ||
          error.message.contains('尚未激活') ||
          error.message.contains('解绑') ||
          error.message.contains('不可用')) {
        _activated = false;
        _accountName = '';
        _accountVerified = false;
        _clearAccountPeers();
      }
      throw StateError(error.message);
    }
  }

  Future<Map<String, dynamic>> _iosProviderMessage(
    String message, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    Map<String, dynamic>? payload;
    try {
      final raw = await _iosRuntime!.invokeMethod<Map>('providerRequest', {
        'message': message,
        'timeout': timeout.inMilliseconds / 1000.0,
      });
      if (raw != null) payload = Map<String, dynamic>.from(raw);
    } on PlatformException catch (error) {
      throw StateError(_iosErrorMessage(error));
    }
    if (payload == null) throw StateError('iOS Extension 无响应');
    if (payload['responseTimedOut'] == true) {
      throw TimeoutException('iOS Extension provider 超时');
    }
    if (payload['responseIsNil'] == true) {
      throw StateError('iOS Extension 尚未就绪');
    }
    final json = payload['responseJSON'];
    if (json is Map) return Map<String, dynamic>.from(json);
    final text = payload['response'] as String? ?? '';
    if (text.isEmpty) throw StateError('iOS Extension 返回为空');
    final decoded = jsonDecode(text);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw StateError('iOS Extension 返回格式无效');
  }

  Future<bool> _iosSamePath(String left, String right) async {
    if (left == right) return true;
    var a = left;
    var b = right;
    try {
      a = await Directory(left).resolveSymbolicLinks();
    } catch (_) {}
    try {
      b = await Directory(right).resolveSymbolicLinks();
    } catch (_) {}
    return a == b;
  }

  Future<Map<String, dynamic>> _iosRefreshStorageFromProvider() async {
    final info = await _iosProviderMessage(
      'storageInfo',
      timeout: const Duration(seconds: 5),
    );
    if (info['ok'] != true) {
      throw StateError(info['error'] as String? ?? 'storageInfo failed');
    }
    final dataDir = (info['dataDir'] as String? ?? '').trim();
    final shared = info['shared'] == true;
    var direct = false;
    if (shared && dataDir.isNotEmpty && _iosAppGroupDataDir.isNotEmpty) {
      direct = await _iosSamePath(dataDir, _iosAppGroupDataDir);
    }
    _iosDirectDataAccess = direct;
    if (dataDir.isNotEmpty) _directory = dataDir;
    _initialized = info['initialized'] == true;
    _devicePublicKey = info['publicKey'] as String? ?? '';
    _accountName = info['accountName'] as String? ?? '';
    _activated = info['activated'] == true;
    return info;
  }

  Future<void> _iosLoadProviderControlInfo() async {
    final info = await _iosProviderMessage(
      'controlInfo',
      timeout: const Duration(seconds: 5),
    );
    if (info['ok'] != true) {
      throw StateError(info['error'] as String? ?? 'controlInfo failed');
    }
    _iosControlDir = (info['dataDir'] as String? ?? '').trim();
    _iosControlPassKey = info['passKey'] as String? ?? '';
    _iosControlCert = info['controlCertPEM'] as String? ?? '';
    _iosControlGrpcAddr =
        (info['grpcAddr'] as String? ?? '').trim().isEmpty
        ? '127.0.0.1:9000'
        : (info['grpcAddr'] as String).trim();
    if (_iosControlDir.isNotEmpty) _directory = _iosControlDir;
    if (_iosControlPassKey.isEmpty || _iosControlCert.isEmpty) {
      throw StateError('无法读取核心控制凭据');
    }
  }

  Future<void> _discoverIOS(SharedPreferences prefs) async {
    await _iosVpnStatus().catchError((Object _) => 'invalid');
    if (directoryOverride != null) {
      _directory = directoryOverride!;
      _iosDirectDataAccess = true;
      _initialized = await File('$_directory/config/core.ini').exists();
      await _readDevicePublicKey();
      await _discoverAccount();
      return;
    }
    Map<String, dynamic> storage = const {};
    try {
      storage = await _iosCall('storageInfo');
    } catch (error) {
      developer.log(
        'iOS storage info unavailable',
        name: 'gullix.ios',
        error: error,
      );
    }
    final sharedDir = (storage['sharedDataDir'] as String? ?? '').trim();
    _iosAppGroupAvailable =
        storage['appGroupAvailable'] == true && sharedDir.isNotEmpty;
    _iosAppGroupDataDir = sharedDir;
    if (_iosAppGroupAvailable) {
      _directory = sharedDir;
      _iosDirectDataAccess = true;
      _initialized = await File('$_directory/config/core.ini').exists();
      await _readDevicePublicKey();
      await _discoverAccount();
    } else {
      _directory = '';
      _iosDirectDataAccess = false;
      _initialized = false;
      if (_iosVpnActive) {
        try {
          await _iosRefreshStorageFromProvider();
        } catch (_) {}
      }
    }
  }

  void _onAndroidEvent(dynamic event) {
    if (_disposed || event is! String) return;
    if (event == 'GULLIX_NETWORK') {
      _lastLighthouseProbe = DateTime(2000);
      _events.add(const CoreEvent('', networkChanged: true));
      return;
    }
    const exit = 'GULLIX_EXIT ';
    if (!event.startsWith(exit)) {
      _onDiagnostic(event);
      return;
    }
    final code = int.tryParse(event.substring(exit.length));
    if (code == null) return;
    // The service may already be restarting. Re-read its state and the TLS
    // certificate on the next refresh, even if the old streams haven't ended.
    _subscribed = false;
    if (!_stoppedIntentionally) {
      _events.add(
        CoreEvent('本地核心已退出，代码 $code', error: true, unexpectedExit: true),
      );
    }
  }

  void _onDiagnostic(String line) {
    const marker = 'GULLIX_DIAGNOSTIC ';
    if (!_disposed &&
        line.length <= marker.length + 120 &&
        line.startsWith(marker)) {
      _events.add(
        CoreEvent('', diagnosticSource: line.substring(marker.length)),
      );
    }
  }

  Future<bool> _androidReady() async {
    final state = await _androidRuntime!.invokeMethod<String>('coreState');
    _androidActive = state == 'running' || state == 'starting';
    return state == 'running';
  }

  Future<void> _readDevicePublicKey() async {
    _devicePublicKey = '';
    if (!_initialized) return;
    try {
      final config = _parseIni(
        await File('$_directory/config/core.ini').readAsString(),
      );
      _devicePublicKey = config['KeyConfig']?['PublicKey'] ?? '';
    } on Exception {
      // Discovery can continue with an unreadable configuration.
    }
  }

  Future<void> _discoverAccount() async {
    _clearAccountPeers();
    _activated = false;
    _accountVerified = false;
    _accountName = '';
    try {
      final data =
          jsonDecode(
                await File('$_directory/config/account.json').readAsString(),
              )
              as Map<String, dynamic>;
      _activated = (data['token'] as String? ?? '').length == 64;
      _accountName = _activated ? data['username'] as String? ?? '' : '';
    } catch (_) {}
  }

  void _clearAccountPeers() {
    _accountRevision++;
    _accountPeers = const {};
    _accountPeersUntil = null;
    _nextAccountPeersRefresh = null;
  }

  @override
  Future<bool> refreshAccountPeers() async {
    final now = DateTime.now();
    if (_disposed ||
        !_activated ||
        (_iosMode && !_iosVpnActive) ||
        _nextAccountPeersRefresh?.isAfter(now) == true) {
      return false;
    }
    _nextAccountPeersRefresh = now.add(const Duration(seconds: 30));
    final revision = _accountRevision;
    if (_iosMode) {
      try {
        final result = await _serializedAccount(() async {
          if (_disposed || revision != _accountRevision) return null;
          return _iosAccountRequest('peers');
        });
        if (result == null || _disposed || revision != _accountRevision) {
          return false;
        }
        final peers = <String, String>{};
        for (final entry in result.entries) {
          final value = entry.value;
          if (value is! String) return false;
          peers[entry.key] = value;
        }
        _accountPeers = Map.unmodifiable(peers);
        _accountPeersUntil = DateTime.now().add(const Duration(seconds: 90));
        return true;
      } on _IosAccountFailure catch (error) {
        if (error.code == 'auth') {
          _accountPeers = const {};
          _accountPeersUntil = null;
          return true;
        }
        return false;
      } catch (_) {
        return false;
      }
    }
    final directory = _directory;
    try {
      final result = await _serializedAccount(() async {
        if (_disposed || revision != _accountRevision) return null;
        return Process.run(
          await _binary('gullix-init'),
          ['--dir', directory, '--account', 'peers'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
          environment: await gulixInitEnvironment(),
          includeParentEnvironment: true,
        );
      });
      if (result == null || _disposed || revision != _accountRevision) {
        return false;
      }
      if (result.exitCode == 3) {
        _accountPeers = const {};
        _accountPeersUntil = null;
        return true;
      }
      if (result.exitCode != 0) return false;
      final data = jsonDecode(result.stdout as String);
      if (data is! Map<String, dynamic> ||
          data.values.any((value) => value is! String)) {
        return false;
      }
      _accountPeers = Map.unmodifiable(data.cast<String, String>());
      _accountPeersUntil = DateTime.now().add(const Duration(seconds: 90));
      return true;
    } on Exception {
      return false;
    }
  }

  Future<void> _accountAction(String action, {String? key}) async {
    if (_iosMode) {
      await _iosAccountAction(action, key: key);
      return;
    }
    await _serializedAccount(() async {
      final process = await Process.start(
        await _binary('gullix-init'),
        ['--dir', _directory, '--account', action],
        environment: await gulixInitEnvironment(),
        includeParentEnvironment: true,
        runInShell: false,
      );
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.transform(utf8.decoder).join();
      if (key != null) process.stdin.write(key);
      await process.stdin.close();
      final exit = await process.exitCode;
      final result = await output;
      final failure = await errors;
      if (exit != 0) {
        _accountVerified = false;
        if (failure.contains('解绑') ||
            failure.contains('尚未激活') ||
            failure.contains('不可用')) {
          _activated = false;
          _accountName = '';
          _clearAccountPeers();
        }
        throw StateError(
          failure.trim().isEmpty ? '官网认证未完成，请稍后重试' : failure.trim(),
        );
      }
      final data = jsonDecode(result) as Map<String, dynamic>;
      final publicKey = data['publicKey'] as String? ?? '';
      final username = data['username'] as String? ?? '';
      _activated =
          publicKey.isNotEmpty &&
          publicKey == _devicePublicKey &&
          username.isNotEmpty;
      _accountName = _activated ? username : '';
      _accountVerified = _activated;
      if (!_accountVerified) {
        _clearAccountPeers();
        throw StateError('官网认证响应与本机身份不匹配');
      }
    });
  }

  @override
  Future<void> activate(String key) async {
    if (!_initialized) throw StateError('请先创建本机身份');
    if (_iosMode) {
      await _iosEnsureExtensionReady();
      await _iosAccountAction('activate', key: key.trim());
      await _iosRefreshStorageFromProvider();
      _clearAccountPeers();
      return;
    }
    await _accountAction('activate', key: key.trim());
    _clearAccountPeers();
  }

  @override
  Future<void> unbindAccount() async {
    if (!_initialized) throw StateError('请先创建本机身份');
    if (!activated) throw StateError('当前设备尚未激活');
    if (_iosMode) {
      final before = await _iosVpnStatus();
      final startedHere = before != 'connected';
      await _iosEnsureExtensionReady();
      try {
        await _iosAccountAction('unbind');
      } finally {
        if (startedHere) {
          try {
            await stop();
          } catch (_) {}
        }
      }
      _activated = false;
      _accountName = '';
      _accountVerified = false;
      _clearAccountPeers();
      return;
    }
    await _serializedAccount(() async {
      final process = await Process.start(
        await _binary('gullix-init'),
        ['--dir', _directory, '--account', 'unbind'],
        environment: await gulixInitEnvironment(),
        includeParentEnvironment: true,
        runInShell: false,
      );
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.transform(utf8.decoder).join();
      await process.stdin.close();
      final exit = await process.exitCode;
      final result = await output;
      final failure = await errors;
      if (exit != 0) {
        throw StateError(
          failure.trim().isEmpty ? '解绑请求失败，请稍后重试' : failure.trim(),
        );
      }
      var confirmed = false;
      try {
        final decoded = jsonDecode(result);
        confirmed = decoded is Map<String, dynamic> && decoded['success'] == true;
      } catch (_) {}
      if (!confirmed) throw StateError('解绑响应无效');
      // The CLI removes account.json on success; keep the cleanup defensive.
      final account = File('$_directory/config/account.json');
      if (await account.exists()) await account.delete();
      _activated = false;
      _accountName = '';
      _accountVerified = false;
      _clearAccountPeers();
    });
  }

  Map<String, Map<String, String>> _parseIni(String text) {
    final sections = <String, Map<String, String>>{};
    var section = '';
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith(';')) {
        continue;
      }
      if (line.startsWith('[') && line.endsWith(']')) {
        section = line.substring(1, line.length - 1);
        continue;
      }
      final at = line.indexOf('=');
      if (at < 1) continue;
      var value = line.substring(at + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }
      (sections[section] ??= {})[line.substring(0, at).trim()] = value;
    }
    return sections;
  }

  Future<bool> _attachExistingCore() async {
    for (var attempt = 0; attempt < 5; attempt++) {
      if (_disposed) return false;
      try {
        await _attach();
        return true;
      } catch (_) {
        if (_disposed) return false;
        await Future<void>.delayed(
          Duration(milliseconds: attempt == 0 ? 300 : 400),
        );
      }
    }
    return false;
  }

  Future<bool> _controlPortListening() async {
    if (_controlHost.isEmpty || _controlPort == 0) return false;
    try {
      final socket = await Socket.connect(
        _controlHost,
        _controlPort,
        timeout: const Duration(milliseconds: 500),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    } on TimeoutException {
      // An ambiguous loopback timeout must never start a second core.
      return true;
    }
  }

  File get _coreAutoStartMarker => File(
    '$_directory${Platform.pathSeparator}run'
    '${Platform.pathSeparator}core-autostart.pid',
  );

  Future<void> _clearCoreAutoStartMarker() async {
    try {
      final marker = _coreAutoStartMarker;
      if (await marker.exists()) await marker.delete();
    } catch (_) {}
  }

  Future<void> _refreshCoreOrigin() async {
    if (!Platform.isWindows || _disposed) return;
    final now = DateTime.now();
    final checked = _coreOriginCheckedAt;
    if (checked != null &&
        now.difference(checked) < const Duration(seconds: 30)) {
      return;
    }
    _coreOriginCheckedAt = now;
    var startedBySystem = false;
    try {
      final marker = _coreAutoStartMarker;
      if (await marker.exists()) {
        final pid = int.tryParse((await marker.readAsString()).trim());
        if (pid != null && pid > 0) {
          final result = await Process.run(
            'tasklist.exe',
            ['/FI', 'PID eq $pid', '/FO', 'CSV', '/NH'],
            runInShell: false,
          );
          final output = result.stdout.toString().toLowerCase();
          startedBySystem =
              result.exitCode == 0 && output.contains('gullix-core.exe');
        }
      }
    } catch (_) {
      startedBySystem = false;
    }
    if (_disposed) return;
    _coreStartedBySystem = startedBySystem;
  }

  Future<void> _terminateOwnedProcess(Process process) async {
    try {
      process.kill();
    } catch (_) {}
    try {
      await process.exitCode.timeout(const Duration(milliseconds: 900));
    } on TimeoutException {
      throw StateError('无法结束由本客户端启动的核心进程');
    }
  }

  @override
  Future<void> syncAccountServiceUrl(String? custom) =>
      syncAccountServiceUrlFile(_directory, custom);

  @override
  bool get coreHandlesAutoConnect => true;

  @override
  Future<void> syncAutoConnectSameAccount(bool enabled) =>
      syncAutoConnectSameAccountFile(_directory, enabled);

  @override
  Future<void> setCoreAutoStart(bool enabled) async {
    if (!coreAutoStartSupported) {
      if (enabled) {
        throw StateError('目前仅 Windows 支持核心开机自启动');
      }
      return;
    }
    if (enabled) {
      if (_directory.isEmpty) throw StateError('尚未选择数据目录');
      final launcher = File(
        '${File(Platform.resolvedExecutable).parent.path}'
        '${Platform.pathSeparator}gullix_core_startup.exe',
      );
      if (!await launcher.exists()) {
        throw StateError('缺少核心自启动启动器 gullix_core_startup.exe，请重新安装 Gullix');
      }
      await _binary('gullix-core');
      await CoreAutoStartRegistrar(
        dataDirectory: _directory,
        launcherPath: launcher.absolute.path,
      ).setEnabled(true);
      return;
    }
    await CoreAutoStartRegistrar(
      dataDirectory: _directory,
      launcherPath: '',
    ).setEnabled(false);
  }

  Future<void> _attach() async {
    if (!_initialized) throw StateError('尚未创建本机身份，请先开始使用');
    if (requireActivation && !_accountVerified) {
      await _accountAction('check');
    }
    String key;
    String endpoint;
    List<int> certificates;
    if (_iosMode && !_iosDirectDataAccess) {
      await _iosLoadProviderControlInfo();
      key = _iosControlPassKey;
      endpoint = _iosControlGrpcAddr;
      certificates = utf8.encode(_iosControlCert);
    } else {
      final config = _parseIni(
        await File('$_directory/config/core.ini').readAsString(),
      );
      key = config['KeyConfig']?['PassKey'] ?? '';
      endpoint =
          config['CommonConfig']?['CoreGRPCAddr'] ?? '127.0.0.1:9000';
      final cert = File('$_directory/config/control-cert.pem');
      if (!await cert.exists()) throw StateError('核心尚未启动，未找到本地控制证书');
      certificates = await cert.readAsBytes();
    }
    if (key.isEmpty) throw StateError('本地通信密钥为空，配置需要修复');
    final split = endpoint.lastIndexOf(':');
    if (split < 1) throw StateError('控制接口地址无效');
    final host = endpoint
        .substring(0, split)
        .replaceAll('[', '')
        .replaceAll(']', '');
    if (host != 'localhost' &&
        !(InternetAddress.tryParse(host)?.isLoopback ?? false)) {
      throw StateError('仅允许连接本机回环控制接口');
    }
    final port = int.parse(endpoint.substring(split + 1));
    _controlHost = host;
    _controlPort = port;
    await _closeChannel();
    if (_disposed) return;
    _channel = ClientChannel(
      host,
      port: port,
      options: ChannelOptions(
        credentials: ChannelCredentials.secure(certificates: certificates),
      ),
    );
    _client = rpc.CoreEngineClient(
      _channel!,
      options: CallOptions(
        timeout: const Duration(seconds: 20),
        metadata: {'x-gullix-key': key},
      ),
    );
    try {
      await _client!.getViewInfo(
        rpc.NullRequest(),
        options: CallOptions(timeout: const Duration(seconds: 1)),
      );
    } catch (_) {
      await _closeChannel();
      rethrow;
    }
    if (_disposed) return;
    _ipcKey = key;
    _subscribe(key);
    _subscribeApprovals();
  }

  void _subscribe(String key) {
    if (_subscribed) return;
    _subscribed = true;
    final options = CallOptions(
      timeout: const Duration(days: 1),
      metadata: {'x-gullix-key': key},
    );
    void failed(Object e) {
      _subscribed = false;
      if (e is GrpcError &&
          (e.code == StatusCode.cancelled ||
              e.code == StatusCode.unavailable ||
              e.code == StatusCode.deadlineExceeded)) {
        return;
      }
      if (!_disposed) _events.add(CoreEvent(AppError.describe(e), error: true));
    }

    _subscriptions.add(
      _client!
          .subscribeCurrentSpeed(
            rpc.SubscribeConnectRequest(),
            options: options,
          )
          .listen(
            (s) {
              _events.add(
                CoreEvent('', up: s.up.toDouble(), down: s.down.toDouble()),
              );
            },
            onError: failed,
            onDone: () {
              _subscribed = false;
            },
          ),
    );
    _subscriptions.add(
      _client!
          .subscribeCoreMsg(rpc.SubscribeConnectRequest(), options: options)
          .listen((s) {
            _events.add(CoreEvent(s.message, error: s.level >= 3));
          }, onError: failed),
    );
    _subscriptions.add(
      _client!
          .subscribeConnect(rpc.SubscribeConnectRequest(), options: options)
          .listen((s) {
            _events.add(
              CoreEvent('${s.info.name} ${s.isConnect ? '已连接' : '已断开'}'),
            );
          }, onError: failed),
    );
    _subscriptions.add(
      _client!
          .subscribeForward(rpc.SubscribeConnectRequest(), options: options)
          .listen((s) {
            _events.add(CoreEvent('${s.isStart ? '已建立' : '已停止'}服务转发'));
          }, onError: failed),
    );
  }

  void _subscribeApprovals() {
    if (_approvalDecisions != null || _approvalUnsupported) return;
    final decisions = StreamController<rpc.Decision>();
    _approvalDecisions = decisions;
    void ended() {
      if (!identical(_approvalDecisions, decisions)) return;
      _approvalDecisions = null;
      _approvalSubscription = null;
      unawaited(decisions.close());
      if (!_disposed) _events.add(const CoreEvent('', approvalsReset: true));
    }

    // A null timeout requires a separate stub because call options inherit the
    // regular unary deadline from `api`.
    final approvalClient = rpc.CoreEngineClient(
      _channel!,
      options: CallOptions(metadata: {'x-gullix-key': _ipcKey}),
    );
    _approvalSubscription = approvalClient
        .bindConnectEvent(decisions.stream)
        .listen(
          (event) {
            if (event.corrId.isEmpty || _disposed) return;
            if (event.closed) {
              _events.add(CoreEvent('', closedRequestId: event.corrId));
            } else {
              _events.add(
                CoreEvent(
                  '',
                  request: ConnectionRequest(
                    event.corrId,
                    event.connId,
                    event.meta['name'] ?? event.connId,
                    event.remoteAddr,
                    DateTime.fromMillisecondsSinceEpoch(
                      event.expiresAtUnixMs.toInt(),
                    ),
                  ),
                ),
              );
            }
          },
          onError: (Object error) {
            if (error is GrpcError && error.code == StatusCode.unimplemented) {
              _approvalUnsupported = true;
            }
            ended();
          },
          onDone: ended,
          cancelOnError: true,
        );
  }

  @override
  rpc.CoreEngineClient get api {
    if (_client == null) throw StateError('本地核心未连接');
    return _client!;
  }

  @override
  Future<String?> coreVersion() async {
    const timeout = Duration(seconds: 2);
    final client = _client;
    if (client != null) {
      try {
        final response = await client.getVersion(
          rpc.NullRequest(),
          options: CallOptions(timeout: timeout),
        );
        final version = response.version.trim();
        return version.isEmpty ? null : version;
      } on GrpcError catch (error) {
        if (error.code == StatusCode.unimplemented) return null;
        rethrow;
      }
    }

    if (_iosMode) {
      try {
        final response = await _iosProviderMessage(
          'coreStatus',
          timeout: const Duration(seconds: 3),
        );
        final status = response['status'];
        if (status is Map) {
          final version = (status['coreVersion'] as String? ?? '').trim();
          if (version.isNotEmpty) return version;
        }
      } catch (_) {}
      return null;
    }
    final process = await Process.start(await _binary('gullix-core'), [
      '--version',
    ]);
    try {
      final (exitCode, output, _, _) = await (
        process.exitCode,
        process.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .join(),
        process.stderr.drain<void>(),
        process.stdin.close(),
      ).wait.timeout(timeout);
      if (exitCode != 0) return null;
      return RegExp(r'^Gullix-core (\S+) \(').firstMatch(output)?.group(1);
    } on TimeoutException {
      process.kill();
      return null;
    }
  }

  @override
  Future<CoreSnapshot> refresh() async {
    // The Android service can outlive an engine or restart its child between
    // polls. Don't try stale sockets while the child is being recovered.
    if (_androidRuntime != null && !await _androidReady()) {
      if (_channel != null) await _closeChannel();
      throw const CoreIdle();
    }
    if (_iosMode) {
      final status = await _iosVpnStatus();
      if (status != 'connected') {
        if (_channel != null) await _closeChannel();
        throw const CoreIdle();
      }
      _iosVpnActive = true;
    }
    try {
      if (_client == null || !_subscribed) await _attach();
      _stoppedIntentionally = false;
      _subscribeApprovals();
      final config = await api.getCoreConfig(rpc.GetCoreConfigRequest());
      if (!config.success) throw StateError('无法读取核心配置');
      final devices = await api.getAllConnections(
        rpc.GetAllConnectionsRequest(),
      );
      final active = await api.getOnForwardServers(
        rpc.GetOnForwardServersRequest(),
      );
      final published = await api.getMyForwardServers(rpc.NullRequest());
      final network = await api.getViewInfo(rpc.NullRequest());
      var preferIPv6 = false;
      try {
        preferIPv6 = (await api.getDiscoveryPreferences(
          rpc.NullRequest(),
        )).preferIPv6;
      } on GrpcError catch (e) {
        if (e.code != StatusCode.unimplemented) rethrow;
      }
      if (enableLighthouses) {
        unawaited(maintainLighthouses(config.data.publicKey));
      }
      if (ownsProcess) {
        _coreStartedBySystem = false;
      } else {
        await _refreshCoreOrigin();
      }
      return CoreSnapshot(
        name: config.data.name,
        tunEnabled:
            config.data.tunOn &&
            (!Platform.isAndroid ||
                await _runtime.invokeMethod<bool>('isVpnReady') == true) &&
            (!_iosMode || _iosVpnActive),
        preferIPv6: preferIPv6,
        networkSummary: network.network,
        publicKey: config.data.publicKey,
        trusted: Map.of(config.data.whitelist),
        lighthouses: lighthouseStatuses,
        devices: devices.list
            .where(
              (d) => !(config.data.whitelist[d.publicKey] ?? '').startsWith(
                '@lighthouse:',
              ),
            )
            .map(
              (d) => Device(
                name: d.name,
                key: d.publicKey,
                address: d.addr,
                status: d.status,
                tun: d.tunAddr,
                services: d.forwardNum,
                since: d.connectTime,
                delay: d.delay,
                relayKey: d.relayPublicKey,
              ),
            )
            .toList(),
        published: published.list.map(_published).toList(),
        active: active.list
            .map(
              (s) => ActiveService(
                s.name,
                s.targetName,
                s.master ? s.rAddr : s.lAddr,
                s.master ? s.lAddr : s.rAddr,
                s.proto,
                !s.master,
                deviceKey: s.targetPublicKey,
              ),
            )
            .toList(),
      );
    } catch (e) {
      await _closeChannel();
      if (_stoppedIntentionally) throw const CoreIdle();
      if (_androidRuntime != null) {
        if (!await _androidReady()) throw const CoreIdle();
        if (e is GrpcError) {
          if (e.code == StatusCode.deadlineExceeded ||
              e.code == StatusCode.unavailable) {
            throw const CoreCommunicationError();
          }
        }
      }
      if (_iosMode) {
        String status = '';
        try {
          status = await _iosVpnStatus();
        } catch (_) {}
        if (status.isNotEmpty && status != 'connected') {
          throw const CoreIdle();
        }
        if (e is GrpcError &&
            (e.code == StatusCode.deadlineExceeded ||
                e.code == StatusCode.unavailable)) {
          throw const CoreCommunicationError();
        }
      }
      rethrow;
    }
  }

  PublishedService _published(rpc.ForwardServerDTO s) =>
      PublishedService(s.name, s.lAddr, s.proto, s.notice);
  Future<String> _binary(String name) async {
    if (Platform.isAndroid) {
      final directory = await _runtime.invokeMethod<String>(
        'nativeLibraryDirectory',
      );
      final binary = 'lib${name.replaceAll('-', '_')}.so';
      final file = File('$directory/$binary');
      if (directory != null && await file.exists()) return file.path;
      throw StateError('缺少 Android 核心文件 $binary，请检查 APK');
    }
    final exe = File(Platform.resolvedExecutable).parent.path;
    final binary = Platform.isWindows ? '$name.exe' : name;
    for (final path in [
      '$exe/runtime/$binary',
      '$exe/../Resources/runtime/$binary',
      '${Directory.current.path}/runtime/$binary',
    ]) {
      if (await File(path).exists()) return File(path).absolute.path;
    }
    throw StateError('缺少 $binary，请检查安装包的 runtime 目录');
  }

  @override
  Future<void> createIdentity(String name) async {
    if (_initialized) throw StateError('已有身份，拒绝覆盖');
    if (_iosMode) {
      await _iosEnsureExtensionReady(deviceName: name);
      if (!_initialized) throw StateError('身份初始化未完成');
      return;
    }
    final binary = await _binary('gullix-init');
    await Directory(_directory).create(recursive: true);
    final result = await Process.run(
      binary,
      ['--dir', _directory, '--name', name],
      environment: await gulixInitEnvironment(),
      includeParentEnvironment: true,
      runInShell: false,
    );
    if (result.exitCode != 0) throw StateError(result.stderr.toString().trim());
    _initialized = await File('$_directory/config/core.ini').exists();
    if (!_initialized) throw StateError('身份初始化未完成');
    await _readDevicePublicKey();
  }

  @override
  Future<void> chooseExisting() async {
    if (_iosMode) {
      throw StateError('iOS 不支持选择数据目录；身份由 Packet Tunnel 共享或创建');
    }
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: '选择包含 config/core.ini 的 Gullix 数据目录',
    );
    if (path == null) throw StateError('未选择数据目录');
    if (!await File('$path/config/core.ini').exists()) {
      throw StateError('此目录中没有 config/core.ini');
    }
    if (_androidRuntime != null) await _androidReady();
    if (ownsProcess) throw StateError('请先停止本客户端启动的核心');
    await _closeChannel();
    _directory = path;
    _initialized = true;
    await _readDevicePublicKey();
    await _discoverAccount();
    await loadLighthouseConfiguration();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dataDirectory', path);
  }

  @override
  Future<void> start() async {
    _stoppedIntentionally = false;
    if (_iosMode) {
      await _iosEnsureExtensionReady();
      if (!_initialized) throw StateError('请先创建或选择本机身份');
      if (requireActivation && !_accountVerified) {
        await _accountAction('check');
      }
      if (_disposed) return;
      await _attach();
      _iosVpnActive = true;
      return;
    }
    if (!_initialized) throw StateError('请先创建或选择本机身份');
    if (requireActivation) await _accountAction('check');
    if (_disposed) return;
    if (_androidRuntime != null) return _startAndroidCore();
    // Attach to an existing core first (for example one started at sign-in or
    // by another GUI instance) so a second core is never launched blindly.
    if (await _attachExistingCore()) return;
    if (_disposed) return;
    if (await _controlPortListening()) {
      throw StateError(
        '本地核心控制端口已被占用，但连接或认证失败。请检查核心版本与数据目录，或稍后重试；不会启动第二个核心。',
      );
    }
    if (_disposed) return;
    if (_process != null) throw StateError('核心进程仍在运行，请查看日志或先停止核心');
    await _clearCoreAutoStartMarker();
    _coreStartedBySystem = false;
    _coreOriginCheckedAt = null;
    final process = await Process.start(
      await _binary('gullix-core'),
      [
        '--data-dir',
        _directory,
        '--no-pause',
      ],
      workingDirectory: _directory,
      environment: {
        'GULLIX_DIAGNOSTIC_EVENTS': '1',
        ...await gulixInitEnvironment(),
      },
      runInShell: false,
      mode: ProcessStartMode.normal,
    );
    // The core is independent of this GUI: no --managed flag and no stdin
    // ownership. Closing the GUI must leave the core running.
    unawaited(
      process.stdin.close().then((_) {}, onError: (Object _) {}),
    );
    _process = process;
    // Drain both pipes; raw process text may contain sensitive operational data.
    process.stdout.drain<void>();
    CoreStartStage? startupStage;
    const startErrorMarker = 'GULLIX_START_ERROR ';
    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach((line) {
          if (line.startsWith(startErrorMarker)) {
            startupStage ??= CoreStartStage.fromCode(
              line.substring(startErrorMarker.length),
            );
          } else {
            _onDiagnostic(line);
          }
        })
        .catchError((Object error) {
          developer.log(
            'Core stderr unavailable',
            name: 'gullix.core',
            error: error,
          );
        });
    int? exitCode;
    process.exitCode.then((code) {
      exitCode = code;
      if (identical(_process, process)) {
        _process = null;
        if (!_disposed) {
          final unexpected = code != 0 && !identical(_stoppingProcess, process);
          _events.add(
            CoreEvent(
              '本地核心已退出，代码 $code',
              error: unexpected,
              unexpectedExit: unexpected,
            ),
          );
        }
      }
      if (identical(_stoppingProcess, process)) _stoppingProcess = null;
    });
    Object? last;
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (_disposed) return;
      if (exitCode != null) break;
      try {
        await _attach();
        if (exitCode == null) return;
        break;
      } catch (e) {
        last = e;
      }
    }
    if (_disposed) return;
    if (exitCode != null) {
      // Process exit can arrive before the last stderr line is delivered.
      await stderrDone.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () {},
      );
      if (_disposed) return;
      throw CoreStartError(stage: startupStage, exitCode: exitCode);
    }
    developer.log(
      'Core IPC did not become ready',
      name: 'gullix.core',
      error: last,
    );
    throw const CoreStartTimeout();
  }

  Future<void> _startAndroidCore() async {
    try {
      if (!await _androidReady()) {
        if (_disposed) return;
        final ready = await _androidRuntime!
            .invokeMethod<bool>('startCore', {'dataDirectory': _directory})
            .timeout(const Duration(seconds: 18));
        if (ready != true) throw const CoreStartError();
        _androidActive = true;
      }
      // A failed UI attachment must not terminate an existing background core.
      if (!_disposed) await _attach();
    } on PlatformException catch (error) {
      if (error.code == 'core_start_failed') {
        final details = error.details;
        final stage = details is Map ? details['stage'] : null;
        final exitCode = details is Map ? details['exitCode'] : null;
        throw CoreStartError(
          stage: CoreStartStage.fromCode(stage),
          exitCode: exitCode is int ? exitCode : null,
        );
      }
      if (error.code != 'core_unavailable') rethrow;
      throw StateError('无法启动 Android 后台服务，请返回应用后重试');
    } on TimeoutException {
      throw const CoreStartTimeout();
    } on GrpcError {
      throw const CoreCommunicationError();
    }
  }

  @override
  Future<void> stop() async {
    if (_iosMode) {
      _stoppedIntentionally = true;
      await _closeChannel();
      try {
        await _iosCall('stop');
        await _iosWaitForVpnStopped();
      } catch (_) {
        _stoppedIntentionally = false;
        rethrow;
      }
      _iosVpnActive = false;
      _iosControlPassKey = '';
      _iosControlCert = '';
      return;
    }
    if (_androidRuntime != null) {
      _stoppedIntentionally = true;
      try {
        // Cancel service retries before the child exits. Sending closeCore
        // directly would look like an unexpected exit to the supervisor.
        await _androidRuntime.invokeMethod<void>('stopCore');
        _androidActive = false;
      } catch (_) {
        _stoppedIntentionally = false;
        rethrow;
      }
      await _closeChannel();
      return;
    }
    final process = _process;
    if (_client == null) {
      try {
        await _attach();
      } catch (_) {}
    }
    if (_client == null) {
      if (process != null) {
        // The GUI spawned this process and never attached; it is safe to end it.
        _stoppedIntentionally = true;
        await _terminateOwnedProcess(process);
        _process = null;
        _coreStartedBySystem = false;
        await _clearCoreAutoStartMarker();
        await _closeChannel();
        return;
      }
      throw StateError('未连接到本地核心');
    }
    _stoppedIntentionally = true;
    _stoppingProcess = process;
    var exited = false;
    try {
      await _cancelSubscriptions();
      var closeAccepted = false;
      try {
        final response = await api.closeCore(
          rpc.GetAllConnectionsRequest(),
          options: CallOptions(timeout: const Duration(milliseconds: 1500)),
        );
        closeAccepted = response.success;
      } catch (_) {}
      if (process != null) {
        try {
          await process.exitCode.timeout(const Duration(seconds: 5));
          exited = true;
        } on TimeoutException {
          // Only a core spawned by this GUI may be terminated directly.
          await _terminateOwnedProcess(process);
          exited = true;
        }
      } else {
        final deadline = DateTime.now().add(const Duration(seconds: 6));
        while (DateTime.now().isBefore(deadline)) {
          if (!await _controlPortListening()) break;
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        exited = !await _controlPortListening();
        if (!exited) {
          throw StateError(
            closeAccepted
                ? '核心未在预期时间内退出，请稍后重试'
                : '核心没有响应停止请求，可能版本过旧或尚未就绪',
          );
        }
      }
    } catch (_) {
      _stoppedIntentionally = false;
      rethrow;
    } finally {
      if (identical(_stoppingProcess, process)) _stoppingProcess = null;
      if (exited) {
        _process = null;
        _coreStartedBySystem = false;
        _coreOriginCheckedAt = null;
        await _clearCoreAutoStartMarker();
      }
      await _closeChannel();
    }
  }

  @override
  Future<void> restart() async {
    if (_iosMode) {
      await stop();
      await start();
      return;
    }
    if (_androidRuntime != null) {
      await stop();
      await start();
      return;
    }
    if (_process != null || _client != null) {
      await stop();
    }
    await start();
  }

  void _check(rpc.BaseResponse response) {
    if (!response.success) {
      throw StateError(
        response.message.isEmpty ? '核心拒绝了此操作' : response.message,
      );
    }
  }

  @override
  Future<void> connectAddress(String address, {String? expectedKey}) =>
      _connectTarget(address, expectedKey: expectedKey);

  @override
  Future<void> connectKey(String key) => _connectTarget(key);

  Future<void> _connectTarget(String target, {String? expectedKey}) async {
    try {
      if (expectedKey != null) {
        final capabilities = await api.getViewInfo(rpc.NullRequest());
        if (!capabilities.supportsPinnedAddressFallback) {
          throw StateError('本地核心版本过旧，请退出旧客户端并安装新版 Gullix。');
        }
      }
      _check(
        await api.connect(
          rpc.ConnectRequest(target: target, expectedPeerKey: expectedKey),
          options: CallOptions(timeout: const Duration(minutes: 3)),
        ),
      );
    } on GrpcError catch (e) {
      if (e.code != StatusCode.unimplemented) rethrow;
      throw StateError('本地核心版本过旧，请退出旧客户端并安装新版 Gullix。');
    }
  }

  @override
  Future<void> trust(String key, String label, {bool remove = false}) async {
    _check(
      await api.trustPeer(
        rpc.TrustPeerRequest(publicKey: key, label: label, remove: remove),
      ),
    );
  }

  @override
  Future<List<PeerPermission>> peerPermissions(String key) async {
    final response = await api.getPeerPermissions(
      rpc.GetPeerPermissionsRequest(publicKey: key.toLowerCase()),
    );
    return [
      for (final grant in response.grants)
        (
          capability: grant.capability,
          network: grant.network,
          protocol: grant.protocol,
          portStart: grant.portStart,
          portEnd: grant.portEnd,
        ),
    ];
  }

  @override
  Future<void> setPeerPermission(
    String key,
    PeerPermission permission, {
    bool remove = false,
  }) async {
    _check(
      await api.setPeerPermission(
        rpc.SetPeerPermissionRequest(
          publicKey: key.toLowerCase(),
          capability: permission.capability,
          network: permission.network,
          protocol: permission.protocol,
          portStart: permission.portStart,
          portEnd: permission.portEnd,
          remove: remove,
        ),
      ),
    );
  }

  @override
  Future<List<PeerAdvertisedRoute>> peerRoutes(String key) async {
    final response = await api.getPeerPermissions(
      rpc.GetPeerPermissionsRequest(publicKey: key.toLowerCase()),
    );
    return [
      for (final route in response.routes)
        (
          network: route.network,
          authorized: route.authorized,
          installed: route.installed,
          state: route.state,
          detail: route.detail,
        ),
    ];
  }

  @override
  Future<CoreRouteStatus> routeStatus() async {
    final response = await api.getRouteStatus(rpc.NullRequest());
    final settings = response.settings;
    return CoreRouteStatus(
      sharedLANs: [for (final lan in settings.sharedLANs) lan],
      autoRoute: settings.autoRoute,
      tunActive: response.tunActive,
      tunInterface: response.tunInterface,
      tunLocalIP: response.tunLocalIP,
      routes: [
        for (final entry in response.routes)
          CoreRouteStatusEntry(
            publicKey: entry.publicKey,
            peerName: entry.peerName,
            network: entry.network,
            gatewayIP: entry.gatewayIP,
            interface: entry.interface,
            authorized: entry.authorized,
            installed: entry.installed,
            state: entry.state,
            detail: entry.detail,
            updatedAt: entry.updatedAt,
          ),
      ],
    );
  }

  @override
  Future<void> setAutoRoute(bool enabled) async {
    final current = await api.getRouteSettings(rpc.NullRequest());
    _check(
      await api.setRouteSettings(
        rpc.RouteSettings(
          sharedLANs: current.sharedLANs,
          autoRoute: enabled,
        ),
      ),
    );
  }

  TunDirectListener _mapTunDirectListener(rpc.TunDirectListener listener) =>
      TunDirectListener(
        protocol: listener.protocol,
        address: listener.address,
        port: listener.port,
        processName: listener.processName,
        processID: listener.processID,
        loopbackOnly: listener.loopbackOnly,
      );

  TunDirectStatus _mapTunDirectStatus(rpc.TunDirectStatusResponse response) =>
      TunDirectStatus(
        platform: response.platform,
        supported: response.supported,
        tunEnabled: response.tunEnabled,
        peers: [
          for (final peer in response.peers)
            TunDirectPeer(
              peerName: peer.peerName,
              interfaceName: peer.interface,
              localIP: peer.localIP,
              remoteIP: peer.remoteIP,
              cidr: peer.cIDR,
              active: peer.active,
            ),
        ],
        rules: [
          for (final rule in response.rules)
            TunDirectRuleStatus(
              name: rule.name,
              displayName: rule.displayName,
              protocol: rule.protocol,
              localPort: rule.localPort,
              remoteAddress: rule.remoteAddress,
              state: rule.state,
              detail: rule.detail,
              exists: rule.exists,
              enabled: rule.enabled,
              matches: rule.matches,
            ),
        ],
        ruleState: response.ruleState,
        ruleDetail: response.ruleDetail,
        blockConflicts: [
          for (final conflict in response.blockConflicts)
            TunDirectBlockConflict(
              name: conflict.name,
              displayName: conflict.displayName,
              program: conflict.program,
              protocol: conflict.protocol,
              localPort: conflict.localPort,
              remoteAddress: conflict.remoteAddress,
              profile: conflict.profile,
              enabled: conflict.enabled,
              detail: conflict.detail,
            ),
        ],
        loopbackListeners: [
          for (final listener in response.loopbackListeners)
            _mapTunDirectListener(listener),
        ],
        exposedListeners: [
          for (final listener in response.exposedListeners)
            _mapTunDirectListener(listener),
        ],
        state: response.state,
        summary: response.summary,
        checkedAt: response.checkedAt,
        remoteVerified: response.remoteVerified,
        notice: response.notice,
      );

  @override
  Future<TunDirectStatus> tunDirectStatus() async {
    try {
      final response = await api.getTunDirectStatus(rpc.NullRequest());
      return _mapTunDirectStatus(response);
    } on GrpcError catch (e) {
      if (e.code != StatusCode.unimplemented) rethrow;
      return const TunDirectStatus(
        state: 'unsupported',
        ruleState: 'unsupported',
        summary: '当前核心版本不支持 TUN 直连诊断，请更新核心',
        coreUnsupported: true,
      );
    }
  }

  @override
  Future<TunDirectRepairResult> repairTunDirect({
    List<String> disableBlockRuleNames = const [],
    bool confirmDisableBlockConflicts = false,
  }) async {
    try {
      final response = await api.repairTunDirect(
        rpc.RepairTunDirectRequest(
          confirmDisableBlockConflicts: confirmDisableBlockConflicts,
          disableBlockRuleNames: disableBlockRuleNames,
        ),
      );
      return TunDirectRepairResult(
        success: response.success,
        message: response.message,
        status: response.hasStatus()
            ? _mapTunDirectStatus(response.status)
            : null,
        disabledBlockRules: [
          for (final name in response.disabledBlockRules) name,
        ],
      );
    } on GrpcError catch (e) {
      if (e.code != StatusCode.unimplemented) rethrow;
      return const TunDirectRepairResult(
        success: false,
        message: '当前核心版本不支持 TUN 直连规则修复，请更新核心',
      );
    }
  }

  @override
  Future<void> respondToConnection(
    String id, {
    required bool allow,
    bool trust = false,
  }) async {
    final decisions = _approvalDecisions;
    if (decisions == null || decisions.isClosed) {
      throw StateError('接入审批已断开');
    }
    decisions.add(
      rpc.Decision(corrId: id, allow: allow, write: allow && trust),
    );
  }

  @override
  Future<Map<String, String>> blacklist() async =>
      Map.of((await api.getPeerBlacklist(rpc.NullRequest())).peers);

  @override
  Future<void> setPeerBlock(
    String key,
    String label, {
    bool remove = false,
    bool temporary = false,
  }) async {
    _check(
      await api.setPeerBlock(
        rpc.SetPeerBlockRequest(
          publicKey: key,
          label: label,
          remove: remove,
          temporary: temporary,
        ),
      ),
    );
  }

  @override
  Future<PeerTraffic?> peerTraffic(String key) async {
    try {
      final data = await api.getPeerTraffic(
        rpc.PeerTrafficRequest(publicKey: key),
      );
      return PeerTraffic(
        data.bytesSent.toInt(),
        data.bytesReceived.toInt(),
        data.lossRate,
      );
    } on GrpcError catch (e) {
      if (e.code != StatusCode.notFound && e.code != StatusCode.unimplemented) {
        rethrow;
      }
      return null;
    }
  }

  @override
  Future<void> deviceAction(String name, String action) async {
    final request = rpc.GetInfoByNameRequest(name: name);
    final response = switch (action) {
      'disconnect' => await api.disconnectInfoByName(request),
      'reconnect' => await api.connect(
        rpc.ConnectRequest(target: name),
        options: CallOptions(timeout: const Duration(minutes: 3)),
      ),
      'remove' => await api.removeInfoByName(request),
      'tun' => await api.startTunMode(request),
      _ => throw StateError('未知设备操作'),
    };
    _check(response);
  }

  @override
  Future<List<String>> forwardBlockedAddresses() async => List.of(
    (await api.getForwardBlockedAddresses(rpc.NullRequest())).addresses,
  );

  @override
  Future<void> setForwardBlockedAddresses(List<String> addresses) async {
    _check(
      await api.setForwardBlockedAddresses(
        rpc.ForwardBlockedAddresses(addresses: addresses),
      ),
    );
  }

  @override
  Future<List<PublishedService>> remoteServices(String name) async {
    final result = await api.getInfoForwards(
      rpc.GetInfoByNameRequest(name: name),
    );
    if (!result.success) throw StateError('无法读取远端服务');
    return result.list.map(_published).toList();
  }

  @override
  Future<void> publish(
    String ip,
    String protocol,
    String port,
    String note,
  ) async {
    _check(
      await api.setNewForward(
        rpc.SetNewForwardRequest(
          iP: ip,
          proto: protocol,
          ports: [port],
          notice: note,
        ),
      ),
    );
  }

  @override
  Future<void> deletePublished(String name) async {
    _check(
      await api.deleteForward(
        rpc.DeleteForwardServerRequest(forwardName: [name]),
      ),
    );
  }

  @override
  Future<void> openService(String device, String name, String address) async {
    _check(
      await api.openForward(
        rpc.OpenForwardRequest(
          targetName: device,
          forwardName: name,
          listenAddr: address,
        ),
      ),
    );
  }

  @override
  Future<void> closeService(String device, String name) async {
    _check(
      await api.stopOnForwardServer(
        rpc.StopOnForwardServerRequest(infoName: device, forwardName: name),
      ),
    );
  }

  @override
  Future<void> saveName(String name) async {
    final result = await api.getCoreConfig(rpc.GetCoreConfigRequest());
    if (!result.success) throw StateError('无法读取配置');
    final config = result.data.deepCopy()..name = name;
    _check(await api.updateConfig(rpc.UpdateConfigRequest(data: config)));
  }

  Future<bool> _startAndroidVpn({required bool requestPermission}) async {
    try {
      return await _runtime.invokeMethod<bool>('startVpn', {
            'dataDirectory': _directory,
            'requestPermission': requestPermission,
          }) ==
          true;
    } on PlatformException catch (e) {
      developer.log('Android VPN startup failed', name: 'gullix.vpn', error: e);
      throw AndroidVpnError(switch (e.code) {
        'vpn_permission_required' => AndroidVpnFailure.permissionRequired,
        'vpn_restricted' => AndroidVpnFailure.restricted,
        'vpn_prompt_unavailable' => AndroidVpnFailure.promptUnavailable,
        _ => AndroidVpnFailure.serviceUnavailable,
      });
    }
  }

  @override
  Future<void> setTunEnabled(bool enabled) async {
    if (_iosMode) {
      if (!enabled) {
        throw StateError('iOS 上 TUN 随 Packet Tunnel 运行；停止核心/Tunnel 可关闭 TUN');
      }
      if (!activated) throw StateError('请先激活设备');
      await _iosEnsureExtensionReady();
      if (!_initialized) throw StateError('请先创建或选择本机身份');
      if (requireActivation && !_accountVerified) {
        await _accountAction('check');
      }
      if (_client == null || !_subscribed) await _attach();
    }
    if (Platform.isAndroid &&
        enabled &&
        !await _startAndroidVpn(requestPermission: true)) {
      throw const AndroidVpnError(AndroidVpnFailure.permissionRequired);
    }
    try {
      final result = await api.getCoreConfig(rpc.GetCoreConfigRequest());
      if (!result.success) throw StateError('无法读取配置');
      final config = result.data.deepCopy()..tunOn = enabled;
      _check(
        await api.updateConfig(
          rpc.UpdateConfigRequest(data: config),
          options: Platform.isMacOS && enabled
              ? CallOptions(timeout: const Duration(seconds: 125))
              : null,
        ),
      );
    } catch (_) {
      if (Platform.isAndroid && enabled) {
        await _runtime.invokeMethod<void>('stopVpn');
      }
      rethrow;
    }
    if (Platform.isAndroid && !enabled) {
      await _runtime.invokeMethod<void>('stopVpn');
    }
  }

  @override
  Future<void> setPreferIPv6(bool enabled) async {
    _check(
      await api.setDiscoveryPreferences(
        rpc.DiscoveryPreferences(preferIPv6: enabled),
      ),
    );
    _lastLighthouseProbe = DateTime(2000);
  }

  @override
  Future<List<PeerHistory>> connectionHistory(CoreSnapshot snapshot) async {
    if (snapshot.publicKey.isEmpty) return [];
    if (_iosMode && !_iosDirectDataAccess) return [];
    final history = File('$_directory/tmp/jetty_nat_history.jsonl');
    if (!await history.exists()) return [];
    final file = await history.open();
    try {
      final length = await file.length();
      const maxBytes = 256 * 1024;
      final offset = length > maxBytes ? length - maxBytes : 0;
      await file.setPosition(offset);
      final lines = const LineSplitter().convert(
        utf8.decode(await file.read(length - offset), allowMalformed: true),
      );
      final seen = <String>{
        snapshot.publicKey,
        ...snapshot.lighthouses.map((site) => site.publicKey),
      };
      final trusted = snapshot.trustedDevices;
      final entries = <PeerHistory>[];
      for (final line
          in (offset > 0 ? lines.skip(1).toList() : lines).reversed) {
        Object? value;
        try {
          value = jsonDecode(line);
        } on FormatException {
          continue;
        }
        if (value is! Map || value['status'] != 'Online') continue;
        final key = value['public_key'];
        final date = value['connect_time'];
        if (key is! String || date is! String || !trusted.containsKey(key)) {
          continue;
        }
        final time = DateTime.tryParse(date);
        if (time == null || !seen.add(key)) continue;
        final name = value['node_id'];
        entries.add(
          PeerHistory(
            key,
            name is String && name.isNotEmpty ? name : key,
            time,
          ),
        );
        if (entries.length == 100) break;
      }
      return entries;
    } finally {
      await file.close();
    }
  }

  @override
  Future<NetworkTopology> topology() async {
    final result = await api.getLocalTopology(
      rpc.NullRequest(),
      options: CallOptions(timeout: const Duration(seconds: 5)),
    );
    return NetworkTopology(
      result.nodes.map((key, value) => MapEntry(key, List.of(value.peers))),
      result.nodes.map((key, value) => MapEntry(key, Map.of(value.relay))),
      result.partial,
      nat: {
        for (final entry in result.nodes.entries)
          if (entry.value.hasDiagnostic())
            entry.key: NatObservation(
              entry.value.diagnostic.state,
              entry.value.diagnostic.mapping,
              entry.value.diagnostic.filtering,
              DateTime.tryParse(entry.value.diagnostic.checkedAt),
            ),
      },
    );
  }

  static List<Map<String, dynamic>> _maps(Object? value) => value is List
      ? value
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
      : const [];

  static List<Friend> _parseFriends(Object? value) => _maps(value)
      .map(
        (f) => Friend(
          id: f['friendId'] as String? ?? '',
          username: f['username'] as String? ?? '',
          accountId: f['accountId'] as String? ?? '',
          source: f['source'] as String? ?? '',
          createdAt: f['createdAt'] as String? ?? '',
        ),
      )
      .where((f) => f.id.isNotEmpty)
      .toList();

  Future<Map<String, dynamic>> _deviceAction(
    String action,
    Map<String, dynamic> input,
  ) {
    if (_iosMode) {
      return _serializedAccount(() async {
        if (!_iosVpnActive) throw StateError('请先启动核心');
        try {
          return await _iosAccountRequest(action, payload: input);
        } on _IosAccountFailure catch (error) {
          throw StateError(error.message);
        }
      });
    }
    return _serializedAccount(() async {
      final process = await Process.start(
        await _binary('gullix-init'),
        ['--dir', _directory, '--account', action],
        environment: await gulixInitEnvironment(),
        includeParentEnvironment: true,
        runInShell: false,
      );
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.transform(utf8.decoder).join();
      process.stdin.write(jsonEncode(input));
      await process.stdin.close();
      final exit = await process.exitCode;
      final result = await output;
      final failure = await errors;
      if (exit != 0) {
        throw StateError(
          failure.trim().isEmpty ? '账号服务请求失败，请稍后重试' : failure.trim(),
        );
      }
      final decoded = jsonDecode(result);
      if (decoded is! Map<String, dynamic>) {
        throw StateError('账号服务响应无效');
      }
      return decoded;
    });
  }

  @override
  Future<List<Friend>> friendList() async =>
      _parseFriends((await _deviceAction('friend-list', {}))['friends']);

  @override
  Future<void> requestFriend(String targetKey) async {
    await _deviceAction('friend-request', {'targetKey': targetKey.trim()});
  }

  @override
  Future<List<FriendRequestItem>> friendRequests() async {
    final data = await _deviceAction('friend-requests', {});
    FriendRequestItem parse(Map<String, dynamic> r, String direction) =>
        FriendRequestItem(
          requestId: r['requestId'] as String? ?? '',
          direction: direction,
          username: r['username'] as String? ?? '',
          accountId: r['accountId'] as String? ?? '',
          status: r['status'] as String? ?? '',
          fromDevicePublicKey: r['fromDevicePublicKey'] as String? ?? '',
          fromDeviceName: r['fromDeviceName'] as String? ?? '',
          createdAt: r['createdAt'] as String? ?? '',
          expiresAt: r['expiresAt'] as String? ?? '',
        );
    return [
      ..._maps(data['incoming']).map((r) => parse(r, 'incoming')),
      ..._maps(data['outgoing']).map((r) => parse(r, 'outgoing')),
    ];
  }

  @override
  Future<void> respondFriendRequest(
    String requestId, {
    required bool accept,
  }) async {
    await _deviceAction('friend-respond', {
      'requestId': requestId,
      'accept': accept,
    });
  }

  @override
  Future<void> removeFriend(String friendId) async {
    await _deviceAction('friend-remove', {'friendId': friendId});
  }

  @override
  Future<List<FriendDevice>> friendDevices(String friendId) async {
    final data = await _deviceAction('friend-devices', {'friendId': friendId});
    return _maps(data['devices'])
        .map(
          (d) => FriendDevice(
            name: d['name'] as String? ?? '',
            publicKey: d['publicKey'] as String? ?? '',
            lastSeenAt: d['lastSeenAt'] as String?,
          ),
        )
        .where((d) => d.publicKey.isNotEmpty)
        .toList();
  }

  @override
  Future<CreatedShareCode> createShareCode({
    int expiresInSeconds = 7 * 24 * 3600,
    bool singleUse = false,
  }) async {
    final data = await _deviceAction('share-create', {
      'expiresInSeconds': expiresInSeconds,
      'singleUse': singleUse,
    });
    return CreatedShareCode(
      shareId: data['shareId'] as String? ?? '',
      code: data['code'] as String? ?? '',
      expiresAt: data['expiresAt'] as String? ?? '',
      singleUse: data['singleUse'] as bool? ?? false,
    );
  }

  @override
  Future<List<ShareCodeInfo>> shareCodes() async {
    final data = await _deviceAction('share-list', {});
    return _maps(data['shares'])
        .map(
          (s) => ShareCodeInfo(
            shareId: s['shareId'] as String? ?? '',
            codePrefix: s['codePrefix'] as String? ?? '',
            expiresAt: s['expiresAt'] as String? ?? '',
            singleUse: s['singleUse'] as bool? ?? false,
            usedCount: (s['usedCount'] as num?)?.toInt() ?? 0,
            revoked: s['revoked'] as bool? ?? false,
            expired: s['expired'] as bool? ?? false,
          ),
        )
        .where((s) => s.shareId.isNotEmpty)
        .toList();
  }

  @override
  Future<void> revokeShareCode(String shareId) async {
    await _deviceAction('share-revoke', {'shareId': shareId});
  }

  @override
  Future<Friend> joinShareCode(String code) async {
    final data = await _deviceAction('share-join', {'code': code.trim()});
    final friends = _parseFriends([data['friend']]);
    if (friends.isEmpty) throw StateError('加入分享响应无效');
    return friends.first;
  }

  @override
  Future<String> requestTrust(String targetPublicKey, {String note = ''}) async {
    final data = await _deviceAction('trust-request', {
      'targetPublicKey': targetPublicKey,
      'note': note,
    });
    return data['requestId'] as String? ?? '';
  }

  @override
  Future<List<TrustRequestItem>> pendingTrustRequests() async {
    final data = await _deviceAction('trust-pending', {});
    return _maps(data['pending'])
        .map(
          (r) => TrustRequestItem(
            requestId: r['requestId'] as String? ?? '',
            status: r['status'] as String? ?? 'pending',
            fromDeviceKey: r['fromDeviceKey'] as String? ?? '',
            fromDeviceName: r['fromDeviceName'] as String? ?? '',
            fromUsername: r['fromUsername'] as String? ?? '',
            note: r['note'] as String? ?? '',
            createdAt: r['createdAt'] as String? ?? '',
            expiresAt: r['expiresAt'] as String? ?? '',
          ),
        )
        .where((r) => r.requestId.isNotEmpty)
        .toList();
  }

  @override
  Future<void> respondTrustRequest(String requestId, String decision) async {
    await _deviceAction('trust-respond', {
      'requestId': requestId,
      'decision': decision,
    });
  }

  @override
  Future<List<TrustRequestItem>> outgoingTrustRequests() async {
    final data = await _deviceAction('trust-outgoing', {});
    return _maps(data['outgoing'])
        .map(
          (r) => TrustRequestItem(
            requestId: r['requestId'] as String? ?? '',
            status: r['status'] as String? ?? '',
            toDeviceKey: r['toDeviceKey'] as String? ?? '',
            toDeviceName: r['toDeviceName'] as String? ?? '',
            note: r['note'] as String? ?? '',
            createdAt: r['createdAt'] as String? ?? '',
            expiresAt: r['expiresAt'] as String? ?? '',
            respondedAt: r['respondedAt'] as String?,
          ),
        )
        .where((r) => r.requestId.isNotEmpty)
        .toList();
  }

  @override
  Future<void> cancelTrustRequest(String requestId) async {
    await _deviceAction('trust-cancel', {'requestId': requestId});
  }

  Future<void> _cancelSubscriptions() async {
    final approvals = _approvalSubscription;
    final decisions = _approvalDecisions;
    _approvalSubscription = null;
    _approvalDecisions = null;
    _approvalUnsupported = false;
    _ipcKey = '';
    if (decisions != null) unawaited(decisions.close());
    if (approvals != null) {
      await approvals.cancel();
      if (!_disposed) _events.add(const CoreEvent('', approvalsReset: true));
    }
    _subscribed = false;
    final subscriptions = List.of(_subscriptions);
    _subscriptions.clear();
    await Future.wait(subscriptions.map((s) => s.cancel()));
  }

  Future<void> _closeChannel() async {
    await _cancelSubscriptions();
    await _channel?.shutdown();
    _channel = null;
    _client = null;
    _coreStartedBySystem = false;
    _coreOriginCheckedAt = null;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _androidEvents?.cancel();
    // Exiting the GUI only releases its own connection. The core keeps running
    // independently; stopping it is an explicit user action via stop().
    await _closeChannel();
    await _events.close();
  }
}

class AppError {
  static String describe(Object error) {
    if (error is GrpcError) return error.message ?? '本地核心通信失败';
    return error.toString();
  }
}

class _IosCoreStartFailure implements Exception {
  _IosCoreStartFailure(this.message);
  final String message;
}

class _IosAccountFailure implements Exception {
  _IosAccountFailure(this.code, this.message);
  final String code;
  final String message;
}
