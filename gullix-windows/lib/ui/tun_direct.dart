part of 'app.dart';

extension _TunDirectSection on _GullixShellState {
  void _handleTunDirectChange() {
    if (!mounted) return;
    final wasConnected = _tunDirectConnected;
    _tunDirectConnected = c.connected;
    if (page != 3 || _tunDirectInFlight || !c.connected) return;
    final initialLoad = _tunDirectStatus == null && _tunDirectError == null;
    final reconnected = !wasConnected;
    if (!initialLoad && !reconnected) return;
    unawaited(_loadTunDirectStatus(showLoading: _tunDirectStatus == null));
  }

  Future<void> _loadTunDirectStatus({bool showLoading = false}) async {
    if (_tunDirectInFlight) {
      _tunDirectReloadQueued = true;
      return;
    }
    if (mounted) {
      update(() {
        _tunDirectInFlight = true;
        if (showLoading) _tunDirectError = null;
      });
    } else {
      _tunDirectInFlight = true;
    }
    try {
      final next = await c.gateway.tunDirectStatus();
      if (!mounted) return;
      update(() {
        _tunDirectStatus = next;
        _tunDirectError = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_tunDirectStatus == null) {
        update(() {
          _tunDirectError = e;
        });
      }
    } finally {
      if (mounted) {
        update(() {
          _tunDirectInFlight = false;
        });
      } else {
        _tunDirectInFlight = false;
      }
      if (_tunDirectReloadQueued && mounted) {
        _tunDirectReloadQueued = false;
        unawaited(_loadTunDirectStatus());
      }
    }
  }

  Future<TunDirectRepairResult?> _runTunDirectRepair({
    List<String> disableBlockRuleNames = const [],
    bool confirmDisableBlockConflicts = false,
  }) async {
    if (_tunDirectInFlight) return null;
    update(() {
      _tunDirectInFlight = true;
    });
    TunDirectRepairResult? result;
    try {
      result = await c.gateway.repairTunDirect(
        disableBlockRuleNames: disableBlockRuleNames,
        confirmDisableBlockConflicts: confirmDisableBlockConflicts,
      );
      if (!mounted) return result;
      final repaired = result;
      final text = repaired.message.isNotEmpty
          ? repaired.message
          : repaired.success
          ? c.tr('TUN 直连规则已更新', 'TUN direct rules updated')
          : c.tr('TUN 直连规则更新失败', 'Failed to update TUN direct rules');
      toast(text, error: !repaired.success);
    } catch (e) {
      if (!mounted) return null;
      toast(c.localizedError(e), error: true);
    } finally {
      if (mounted) {
        update(() {
          _tunDirectInFlight = false;
        });
      } else {
        _tunDirectInFlight = false;
      }
    }
    if (mounted) {
      unawaited(_loadTunDirectStatus());
    }
    return result;
  }

  Future<void> _showTunDirectBlockDialog(TunDirectStatus status) async {
    final selected = <String>{};
    var confirmed = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final canDisable = selected.isNotEmpty && confirmed;
          return AlertDialog(
            title: Text(c.tr('处理阻止规则', 'Resolve blocking rules')),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.tr(
                        '以下阻止规则会覆盖 Gullix 的入站允许规则。禁用后，这些程序/端口在其他网络上的防护会减弱。Gullix 只禁用（不删除）你确认的规则，可随时在 Windows 防火墙中重新启用。',
                        'The following blocking rules override Gullix inbound allow rules. Disabling them weakens protection for these programs/ports on other networks. Gullix only disables (does not delete) the rules you confirm; you can re-enable them in Windows Firewall at any time.',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    for (final conflict in status.blockConflicts)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selected.contains(conflict.name),
                        title: Text(
                          conflict.displayName.isEmpty
                              ? conflict.name
                              : conflict.displayName,
                        ),
                        subtitle: Text(
                          '${conflict.protocol}/${conflict.localPort} · ${conflict.program.isEmpty ? 'Any' : conflict.program} · ${conflict.profile}',
                        ),
                        onChanged: (value) {
                          setDialogState(() {
                            if (value == true) {
                              selected.add(conflict.name);
                            } else {
                              selected.remove(conflict.name);
                            }
                          });
                        },
                      ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: confirmed,
                      title: Text(
                        c.tr(
                          '我了解风险并确认禁用所选阻止规则',
                          'I understand the risk and confirm disabling the selected blocking rules',
                        ),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          confirmed = value == true;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(c.tr('取消', 'Cancel')),
              ),
              FilledButton(
                onPressed: canDisable
                    ? () {
                        final names = selected.toList(growable: false);
                        Navigator.pop(dialogContext);
                        unawaited(
                          _runTunDirectRepair(
                            disableBlockRuleNames: names,
                            confirmDisableBlockConflicts: true,
                          ),
                        );
                      }
                    : null,
                child: Text(
                  c.tr('禁用所选阻止规则', 'Disable selected blocking rules'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _tunDirectSummary(TunDirectStatus status) {
    if (status.summary.isNotEmpty) return status.summary;
    return switch (status.state) {
      'ok' => c.tr('TUN 直连状态正常', 'TUN direct status is OK'),
      'warning' => c.tr('TUN 直连存在警告', 'TUN direct status has warnings'),
      'error' => c.tr('TUN 直连检查失败', 'TUN direct check failed'),
      'inactive' => c.tr('TUN 未开启', 'TUN is off'),
      'unsupported' => c.tr(
        'TUN 直连诊断不可用',
        'TUN direct diagnostics are unavailable',
      ),
      _ => c.tr('TUN 直连状态未知', 'TUN direct status unknown'),
    };
  }

  String _tunDirectRuleText(TunDirectStatus status) {
    final base = switch (status.ruleState) {
      'active' => c.tr(
        '已生效 · 仅允许来源 10.240.0.0/16 的入站 TCP/UDP/ICMPv4 访问',
        'Active · allows inbound TCP/UDP/ICMPv4 from 10.240.0.0/16 only',
      ),
      'degraded' => c.tr(
        '规则不完整或未生效；请点击“应用 TUN 直连规则”重新应用',
        'Rules incomplete or inactive; click "Apply TUN direct rules" to re-apply',
      ),
      'stale' => c.tr(
        'TUN 未开启，但检测到上次运行残留的规则；点击“应用 TUN 直连规则”可清理',
        'TUN off but stale rules from a previous run were found; click "Apply TUN direct rules" to clean them up',
      ),
      'inactive' => c.tr(
        'TUN 未开启，无需入站规则',
        'TUN off; no inbound rules needed',
      ),
      'error' => c.tr('检查或应用规则失败', 'Rule check or apply failed'),
      _ => c.tr('规则状态未知', 'Rule state unknown'),
    };
    return status.ruleDetail.isEmpty ? base : '$base · ${status.ruleDetail}';
  }

  String _tunDirectListenerLine(TunDirectListener listener) =>
      '${listener.protocol} ${listener.address}:${listener.port} · ${listener.processName.isEmpty ? 'pid ${listener.processID}' : listener.processName}';

  Widget tunDirectSection() {
    if (!windows && !macOS && !(!kIsWeb && Platform.isLinux)) {
      return const SizedBox.shrink();
    }
    if (!_tunDirectStarted) {
      _tunDirectStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(
            _loadTunDirectStatus(
              showLoading: _tunDirectStatus == null,
            ),
          );
        }
      });
    }
    final status = _tunDirectStatus;
    if (status == null) {
      if (_tunDirectError != null) {
        return Column(
          children: [
            const Divider(),
            settingRow(
              Icons.shield_outlined,
              c.tr('TUN 直连服务', 'TUN direct services'),
              c.localizedError(_tunDirectError!),
              TextButton(
                onPressed: () =>
                    unawaited(_loadTunDirectStatus(showLoading: true)),
                child: Text(c.tr('重试', 'Retry')),
              ),
            ),
          ],
        );
      }
      return Column(
        children: [
          const Divider(),
          settingRow(
            Icons.shield_outlined,
            c.tr('TUN 直连服务', 'TUN direct services'),
            c.tr('正在检查 TUN 直连状态…', 'Checking TUN direct status…'),
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ],
      );
    }
    final supported = status.supported;
    final theme = Theme.of(context);
    final detailStyle = const TextStyle(fontSize: 11);
    final localOnlyText = c.tr(
      '以上仅为本机规则与监听状态，不代表已从对端验证可达。',
      'This is local rule and listener state only; it does not prove remote reachability.',
    );
    final badRules = status.rules
        .where((rule) => rule.state != 'ok')
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        settingRow(
          Icons.shield_outlined,
          c.tr('TUN 直连服务', 'TUN direct services'),
          _tunDirectSummary(status),
          supported
              ? Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(
                      onPressed: _tunDirectInFlight
                          ? null
                          : () => unawaited(
                              _loadTunDirectStatus(
                                showLoading: _tunDirectStatus == null,
                              ),
                            ),
                      child: Text(c.tr('重新检查', 'Re-check')),
                    ),
                    FilledButton(
                      onPressed: _tunDirectInFlight || !c.connected
                          ? null
                          : () => unawaited(_runTunDirectRepair()),
                      child: Text(
                        c.tr('应用 TUN 直连规则', 'Apply TUN direct rules'),
                      ),
                    ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
        if (status.coreUnsupported)
          Padding(
            padding: const EdgeInsets.only(left: 44, bottom: 8),
            child: Text(
              c.tr(
                '当前核心版本不支持 TUN 直连诊断，请更新核心。',
                'The running core does not support TUN direct diagnostics; update the core.',
              ),
              style: detailStyle,
            ),
          )
        else if (!supported) ...[
          Padding(
            padding: const EdgeInsets.only(left: 44, bottom: 8),
            child: Text(
              c.tr(
                '当前系统未启用自动防火墙规则管理，请手工放行来自 Gullix 虚拟网段（10.240.0.0/16）的入站连接，并确保服务监听在 0.0.0.0 或 TUN 地址。',
                'Automatic firewall rule management is not enabled on this system. Manually allow inbound traffic from the Gullix overlay (10.240.0.0/16) and bind services to 0.0.0.0 or the TUN address.',
              ),
              style: detailStyle,
            ),
          ),
          if (status.ruleDetail.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 8),
              child: Text(status.ruleDetail, style: detailStyle),
            ),
        ] else ...[
          settingRow(
            Icons.verified_user_outlined,
            c.tr('TUN 直连入站规则', 'TUN direct inbound rules'),
            _tunDirectRuleText(status),
            const SizedBox.shrink(),
          ),
          if (badRules.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final rule in badRules)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${rule.displayName} · ${rule.protocol} · ${rule.state}${rule.detail.isEmpty ? '' : ' · ${rule.detail}'}',
                        style: detailStyle,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 44, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (status.peers.isNotEmpty)
                  for (final peer in status.peers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${peer.peerName} · ${peer.interfaceName} · ${peer.localIP} → ${peer.remoteIP}',
                        style: detailStyle,
                      ),
                    )
                else
                  Text(
                    c.tr('当前没有活跃的 TUN 对端', 'No active TUN peers'),
                    style: detailStyle,
                  ),
              ],
            ),
          ),
          if (status.blockConflicts.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.tr(
                      '检测到 ${status.blockConflicts.length} 条可能拦截 TUN 直连的入站阻止规则（阻止规则优先于允许规则）',
                      '${status.blockConflicts.length} inbound blocking rule(s) may override the allow rules (block rules take precedence)',
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final conflict in status.blockConflicts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${conflict.displayName.isEmpty ? conflict.name : conflict.displayName} · ${conflict.protocol}/${conflict.localPort} · ${conflict.program.isEmpty ? 'Any' : conflict.program} · ${conflict.profile}',
                        style: detailStyle,
                      ),
                    ),
                  TextButton(
                    onPressed: () =>
                        unawaited(_showTunDirectBlockDialog(status)),
                    child: Text(
                      c.tr('处理阻止规则…', 'Resolve blocking rules…'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (status.loopbackListeners.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.tr(
                      '仅监听 127.0.0.1/::1 的本机服务（TUN 对端无法直连）',
                      'Local services listening only on 127.0.0.1/::1 (not reachable over TUN)',
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final listener in status.loopbackListeners.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _tunDirectListenerLine(listener),
                        style: detailStyle,
                      ),
                    ),
                  if (status.loopbackListeners.length > 6)
                    Text(
                      c.tr(
                        '另有 ${status.loopbackListeners.length - 6} 个…',
                        '${status.loopbackListeners.length - 6} more…',
                      ),
                      style: detailStyle,
                    ),
                ],
              ),
            ),
          ],
          if (status.exposedListeners.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 44, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.tr(
                      '监听在非回环地址的服务',
                      'Services on non-loopback addresses',
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final listener in status.exposedListeners.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _tunDirectListenerLine(listener),
                        style: detailStyle,
                      ),
                    ),
                  if (status.exposedListeners.length > 4)
                    Text(
                      c.tr(
                        '另有 ${status.exposedListeners.length - 4} 个…',
                        '${status.exposedListeners.length - 4} more…',
                      ),
                      style: detailStyle,
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 44, bottom: 8),
            child: Text(
              c.tr(
                '发布服务适用于未开启 TUN 或需要显式服务级权限的场景；开启 TUN 后，服务需监听 0.0.0.0 或 TUN 地址，且系统防火墙放行，对端才能直接访问 TUN IP:端口。仅监听 127.0.0.1 的服务无法通过 TUN 直连，请改为监听 LAN/TUN 地址或使用发布服务。',
                'Published services cover TUN-off setups or explicit per-service permissions. With TUN on, a service listening on 0.0.0.0 or the TUN address is reachable at TUN-IP:port once the firewall allows it. Services bound only to 127.0.0.1 cannot be reached over TUN; rebind them to a LAN/TUN address or use published services.',
              ),
              style: detailStyle,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 44, bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.notice.isNotEmpty ? status.notice : localOnlyText,
                  style: detailStyle,
                ),
                if (!status.remoteVerified &&
                    status.notice.isNotEmpty &&
                    status.notice != localOnlyText)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(localOnlyText, style: detailStyle),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
