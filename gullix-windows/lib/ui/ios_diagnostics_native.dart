import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:grpc/grpc.dart';

import '../core/controller.dart';
import '../generated/core_grpc/core_api.pbgrpc.dart' as rpc;

const _iosChannel = MethodChannel('gullix/ios');

Future<void> showIosDiagnostics(
  BuildContext context,
  AppController controller,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _IosDiagnosticsDialog(controller: controller),
  );
}

class _IosDiagnosticsDialog extends StatefulWidget {
  const _IosDiagnosticsDialog({required this.controller});
  final AppController controller;

  @override
  State<_IosDiagnosticsDialog> createState() => _IosDiagnosticsDialogState();
}

class _IosDiagnosticsDialogState extends State<_IosDiagnosticsDialog> {
  bool _busy = false;
  String _output =
      '点击“采集诊断”获取 App Group、VPN、Extension、路由/包桥和 gRPC 探针结果。';
  String? _note;

  Future<Map<String, dynamic>> _call(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async {
    try {
      final result = await _iosChannel.invokeMethod<dynamic>(
        method,
        arguments,
      );
      if (result is Map) return Map<String, dynamic>.from(result);
      return {'ok': true, 'result': result};
    } on PlatformException catch (error) {
      return {'ok': false, 'error': error.message ?? error.code};
    } catch (error) {
      return {'ok': false, 'error': error.toString()};
    }
  }

  Future<Map<String, dynamic>> _provider(
    String message, {
    double timeout = 4,
  }) async {
    try {
      final payload = await _iosChannel.invokeMethod<Map>('providerRequest', {
        'message': message,
        'timeout': timeout,
      });
      if (payload == null) {
        return {'ok': false, 'error': 'provider returned no payload'};
      }
      if (payload['responseTimedOut'] == true) {
        return {'ok': false, 'error': 'provider timed out'};
      }
      if (payload['responseIsNil'] == true) {
        return {'ok': false, 'error': 'provider returned an empty response'};
      }
      final json = payload['responseJSON'];
      if (json is Map) return Map<String, dynamic>.from(json);
      final text = payload['response'] as String? ?? '';
      if (text.isEmpty) return {'ok': false, 'error': 'empty provider response'};
      final decoded = jsonDecode(text);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'ok': false, 'error': 'provider response is not an object'};
    } on PlatformException catch (error) {
      return {'ok': false, 'error': error.message ?? error.code};
    } catch (error) {
      return {'ok': false, 'error': error.toString()};
    }
  }

  Future<Map<String, dynamic>> _grpcProbe() async {
    final control = await _provider('controlInfo', timeout: 4);
    if (control['ok'] != true) {
      return {
        'ok': false,
        'error': control['error'] ?? 'controlInfo unavailable',
      };
    }
    final key = control['passKey'] as String? ?? '';
    final cert = control['controlCertPEM'] as String? ?? '';
    final endpoint = (control['grpcAddr'] as String? ?? '').trim().isEmpty
        ? '127.0.0.1:9000'
        : (control['grpcAddr'] as String).trim();
    final split = endpoint.lastIndexOf(':');
    if (split < 1) return {'ok': false, 'error': 'invalid gRPC endpoint'};
    final host = endpoint
        .substring(0, split)
        .replaceAll('[', '')
        .replaceAll(']', '');
    final port = int.tryParse(endpoint.substring(split + 1));
    if (port == null || key.isEmpty || cert.isEmpty) {
      return {'ok': false, 'error': 'control credentials are incomplete'};
    }
    ClientChannel? channel;
    try {
      channel = ClientChannel(
        host,
        port: port,
        options: ChannelOptions(
          credentials: ChannelCredentials.secure(
            certificates: utf8.encode(cert),
          ),
        ),
      );
      final client = rpc.CoreEngineClient(
        channel,
        options: CallOptions(
          timeout: const Duration(seconds: 5),
          metadata: {'x-gullix-key': key},
        ),
      );
      final version = await client.getVersion(rpc.NullRequest());
      final view = await client.getViewInfo(rpc.NullRequest());
      return {
        'ok': true,
        'endpoint': endpoint,
        'version': version.version,
        'network': view.network,
      };
    } catch (error) {
      return {'ok': false, 'endpoint': endpoint, 'error': error.toString()};
    } finally {
      final active = channel;
      if (active != null) await active.shutdown();
    }
  }

  Future<Map<String, dynamic>> _collect() async {
    final controller = widget.controller;
    final output = <String, dynamic>{
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'gateway': {
        'connected': controller.connected,
        'initialized': controller.gateway.initialized,
        'activated': controller.gateway.activated,
        'accountName': controller.gateway.accountName,
        'dataDirectory': controller.gateway.dataDirectory,
        'error': controller.error,
      },
    };
    final status = await _call('status');
    output['vpn'] = status;
    output['appStorage'] = await _call('storageInfo');
    final vpnState = status['status'] as String? ?? 'unknown';
    if (vpnState == 'connected' || vpnState == 'reasserting') {
      final extension = <String, dynamic>{
        'storageInfo': await _provider('storageInfo'),
        'coreStatus': await _provider('coreStatus'),
        'routeTest': await _provider('routeTest'),
        'bridgeTest': await _provider('bridgeTest', timeout: 6),
      };
      output['extension'] = extension;
      output['grpcProbe'] = await _grpcProbe();
    } else {
      output['extension'] = {
        'skipped': 'Packet Tunnel is not connected ($vpnState)',
      };
    }
    return output;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(() {
          _output = '诊断失败：$error';
          _note = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    final data = await _collect();
    if (!mounted) return;
    setState(() {
      _output = const JsonEncoder.withIndent('  ').convert(data);
    });
  }

  Future<void> _startTunnel() async {
    if (!widget.controller.gateway.initialized) {
      if (mounted) {
        setState(() {
          _output = '请先在正式引导流程中创建本机身份，再使用诊断启动。';
        });
      }
      return;
    }
    final start = await _call('start');
    if (start['ok'] == false) {
      if (mounted) {
        setState(() {
          _output = const JsonEncoder.withIndent(
            '  ',
          ).convert({'start': start});
        });
      }
      return;
    }
    final deadline = DateTime.now().add(const Duration(seconds: 45));
    var state = 'unknown';
    while (DateTime.now().isBefore(deadline)) {
      final status = await _call('status');
      state = status['status'] as String? ?? 'unknown';
      if (state == 'connected') break;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    // Wait for the extension's embedded core before collecting provider data.
    for (var attempt = 0; attempt < 24; attempt++) {
      final status = await _provider('coreStatus', timeout: 2);
      final core = status['status'];
      if (core is Map && core['running'] == true) break;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (mounted) {
      setState(() {
        _note = '诊断启动后的 VPN 状态：$state';
      });
    }
    await _refresh();
  }

  Future<void> _stopTunnel() async {
    await _call('stop');
    await Future<void>.delayed(const Duration(seconds: 1));
    await _refresh();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _output));
    if (mounted) {
      setState(() {
        _note = '已复制诊断 JSON';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('iOS 诊断'),
      content: SizedBox(
        width: 560,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '此面板仅采集诊断信息。诊断启动按钮不代替正式激活流程，也不会创建 PassKey 或读取私钥。',
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(
                  _output,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
            if (_note != null) ...[
              const SizedBox(height: 6),
              Text(_note!, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => _run(_refresh),
                  child: const Text('采集诊断'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _run(_startTunnel),
                  child: const Text('诊断启动 Tunnel'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _run(_stopTunnel),
                  child: const Text('诊断停止 Tunnel'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : _copy,
          child: const Text('复制 JSON'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
