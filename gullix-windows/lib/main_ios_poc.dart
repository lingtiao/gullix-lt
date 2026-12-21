import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('gullix/ios_poc');

void main() {
  runApp(const GullixIosPocApp());
}

class GullixIosPocApp extends StatelessWidget {
  const GullixIosPocApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gullix iOS TrollStore PoC',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00A896)),
        useMaterial3: true,
      ),
      home: const IosPocPage(),
    );
  }
}

class IosPocPage extends StatefulWidget {
  const IosPocPage({super.key});

  @override
  State<IosPocPage> createState() => _IosPocPageState();
}

class _IosPocPageState extends State<IosPocPage> {
  bool _busy = false;
  String _output = '尚未调用。请先点击“启动 Tunnel”，再查询状态或 Ping Extension。';

  Future<void> _invoke(String method) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _output = '调用 $method ...';
    });
    try {
      final dynamic result = await _channel.invokeMethod<dynamic>(method);
      final String text;
      if (result is String) {
        text = result;
      } else {
        text = const JsonEncoder.withIndent('  ').convert(result);
      }
      if (!mounted) return;
      setState(() {
        _output = '$method 返回:\n$text';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _output = '$method 失败:\ncode: ${error.code}\nmessage: ${error.message}\ndetails: ${error.details}';
      });
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() {
        _output = '$method 失败: 当前平台未注册 iOS PoC 原生通道。\n$error';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _output = '$method 失败:\n$error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Gullix iOS TrollStore PoC')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Gullix iOS TrollStore PoC', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const Text(
                        'PoC 用于验证 TrollStore 安装、VPN 授权、Extension 启动与消息通信。'
                        'Phase 1 已链接 Go 核心库，但仅验证核心启停、TUN 包桥与路由诊断，不转发业务流量。',
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '启动 Tunnel 会同时启动嵌入式核心；Core 状态/启停、路由与包桥诊断通过 sendProviderMessage 查询。',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '最低 iOS 15.0；需 TrollStore 2。TrollStore 对 NetworkExtension entitlement 的支持需真机验证。',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : () => _invoke('status'),
                child: const Text('查询 VPN 状态'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : () => _invoke('start'),
                child: const Text('启动 Tunnel'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('ping'),
                child: const Text('Ping Extension'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('stop'),
                child: const Text('停止 Tunnel'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => _invoke('version'),
                child: const Text('查询 PoC 版本'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('coreStatus'),
                child: const Text('Core 状态'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('coreStart'),
                child: const Text('启动 Core（需 Tunnel 已连接）'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('coreStop'),
                child: const Text('停止 Core'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('routeTest'),
                child: const Text('Route 诊断'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _invoke('bridgeTest'),
                child: const Text('包桥诊断'),
              ),
              const SizedBox(height: 16),
              Text('返回结果 / 错误', style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 180),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  _output,
                  style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
