part of 'app.dart';

extension _PeerPermissions on _GullixShellState {
  bool _isLighthousePeer(String key) =>
      (c.snapshot.trusted[key] ?? '').startsWith('@lighthouse:') ||
      c.snapshot.lighthouses.any((site) => site.publicKey == key) ||
      c.gateway.customLighthouse?.publicKey == key;

  Widget peerPermissionButton(String key, String name) => IconButton(
    tooltip: c.tr('设备权限', 'Device permissions'),
    onPressed: c.connected && !c.busy
        ? () => managePeerPermissions(key, name)
        : null,
    icon: const Icon(Icons.admin_panel_settings_outlined, size: 19),
  );

  String _forwardRuleErrorText(String code) => switch (code) {
    'network' => c.tr(
      '请输入有效的目标地址或 CIDR（例如 10.0.0.0/8、fd00::/8）',
      'Enter a valid target address or CIDR (for example 10.0.0.0/8 or fd00::/8)',
    ),
    'protocol' => c.tr(
      '协议必须为任意、TCP 或 UDP',
      'Protocol must be Any, TCP or UDP',
    ),
    _ => c.tr(
      '端口范围无效：请输入 0–65535 的整数，且起始端口不能大于结束端口',
      'Invalid port range: use integers between 0 and 65535 with start not greater than end',
    ),
  };

  Future<void> managePeerPermissions(String key, String name) async {
    var permissions = c.gateway.peerPermissions(key);
    var saving = false;
    String? saveError;
    String? ruleError;
    String ruleProtocol = '';
    final ruleNetwork = TextEditingController();
    final rulePortStart = TextEditingController();
    final rulePortEnd = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialog) => StatefulBuilder(
          builder: (context, update) {
            final isAccountPeer = c.gateway.accountPeers.containsKey(key);
            Future<void> save(
              PeerPermission permission,
              bool allowed,
              String label,
            ) async {
              if (saving) return;
              update(() {
                saving = true;
                saveError = null;
                ruleError = null;
              });
              final failure = await c.run(
                () => c.gateway.setPeerPermission(
                  key,
                  permission,
                  remove: !allowed,
                ),
                success: allowed
                    ? '$label：${c.tr('已允许', 'allowed')}'
                    : '$label：${c.tr('已撤销', 'revoked')}',
              );
              if (!context.mounted) return;
              update(() {
                saving = false;
                saveError = failure;
                if (failure == null) {
                  permissions = c.gateway.peerPermissions(key);
                }
              });
            }

            Future<void> saveRule(
              PeerPermission permission, {
              required bool remove,
              bool clearInputs = false,
            }) async {
              if (saving) return;
              update(() {
                saving = true;
                saveError = null;
                ruleError = null;
              });
              final failure = await c.run(
                () => c.gateway.setPeerPermission(
                  key,
                  permission,
                  remove: remove,
                ),
                success: remove
                    ? c.tr('服务访问规则已删除', 'Service access rule removed')
                    : c.tr('服务访问规则已添加', 'Service access rule added'),
              );
              if (!context.mounted) return;
              update(() {
                saving = false;
                if (failure != null) {
                  ruleError = failure;
                  return;
                }
                permissions = c.gateway.peerPermissions(key);
                if (clearInputs) {
                  ruleNetwork.clear();
                  rulePortStart.clear();
                  rulePortEnd.clear();
                  ruleProtocol = '';
                }
              });
            }

            void addRule() {
              if (saving) return;
              final start = parsePermissionPort(rulePortStart.text);
              final end = parsePermissionPort(rulePortEnd.text);
              if (start == null || end == null) {
                update(() {
                  ruleError = c.tr(
                    '端口必须为 0–65535 的整数（留空表示任意）',
                    'Ports must be integers between 0 and 65535 (empty = any)',
                  );
                });
                return;
              }
              final problem = forwardRuleProblem(
                network: ruleNetwork.text,
                protocol: ruleProtocol,
                portStart: start,
                portEnd: end,
              );
              if (problem != null) {
                update(() => ruleError = _forwardRuleErrorText(problem));
                return;
              }
              saveRule(
                buildForwardRulePermission(
                  network: ruleNetwork.text,
                  protocol: ruleProtocol,
                  portStart: start,
                  portEnd: end,
                ),
                remove: false,
                clearInputs: true,
              );
            }

            return AlertDialog(
              scrollable: true,
              title: Text(c.tr('设备权限', 'Device permissions')),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? shortKey(key) : '$name · ${shortKey(key)}',
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<List<PeerPermission>>(
                      future: permissions,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const LinearProgressIndicator();
                        }
                        if (snapshot.hasError) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.localizedError(snapshot.error!)),
                              TextButton(
                                onPressed: () => update(() {
                                  saveError = null;
                                  permissions = c.gateway.peerPermissions(key);
                                }),
                                child: Text(c.tr('重试', 'Retry')),
                              ),
                            ],
                          );
                        }
                        final grants = snapshot.requireData;
                        final forwardAll =
                            grants.contains(forwardPeerPermission);
                        final rules = grants
                            .where(isForwardRulePermission)
                            .toList(growable: false);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                c.tr('允许 TUN 组网', 'Allow TUN networking'),
                              ),
                              subtitle: Text(
                                isAccountPeer
                                    ? c.tr(
                                        '同账号设备默认允许组网；关闭后撤销。实际组网仍需在两端开启 TUN。',
                                        'Same-account devices are allowed by default; turn off to revoke. Enable TUN on both devices to link them.',
                                      )
                                    : c.tr(
                                        '跨账号/手动信任设备默认拒绝；开启后才能组网。',
                                        'Cross-account and manually trusted devices are denied by default; enable to link them.',
                                      ),
                              ),
                              value: grants.contains(tunPeerPermission),
                              onChanged: saving
                                  ? null
                                  : (value) =>
                                        save(tunPeerPermission, value, 'TUN'),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                c.tr(
                                  '允许访问全部已发布服务',
                                  'Allow access to all published services',
                                ),
                              ),
                              subtitle: Text(
                                isAccountPeer
                                    ? c.tr(
                                        '同账号设备默认允许全部已发布服务；关闭后进入默认拒绝，可在下方按规则授权。',
                                        'Same-account devices are allowed to access all published services by default; turning this off switches to deny-by-default with the rules below.',
                                      )
                                    : c.tr(
                                        '跨账号/手动信任设备默认拒绝访问已发布服务；可开启全部允许，或在下方按规则授权。',
                                        'Cross-account and manually trusted devices are denied access to published services by default; enable all access or grant rules below.',
                                      ),
                              ),
                              value: forwardAll,
                              onChanged: saving
                                  ? null
                                  : (value) => save(
                                      forwardPeerPermission,
                                      value,
                                      c.tr('服务访问', 'Service access'),
                                    ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              c.tr(
                                '默认策略：同账号设备默认允许全部；跨账号/手动信任设备默认拒绝。多条规则取并集，仅在未开启“全部允许”时生效；全局转发目标黑名单始终优先，任何规则都无法绕过。',
                                'Defaults: same-account devices are allowed everything; cross-account and manually trusted devices are denied. Multiple rules are combined with OR and apply only while "allow all" is off. The global blocked forwarding targets list always takes precedence and cannot be bypassed by any rule.',
                              ),
                              style: const TextStyle(fontSize: 12, height: 1.5),
                            ),
                            if (!forwardAll) ...[
                              const Divider(height: 24),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      c.tr('服务访问规则', 'Service access rules'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    c.tr(
                                      '未开启“全部允许”时生效',
                                      'Active while "allow all" is off',
                                    ),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (rules.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    c.tr(
                                      '暂无规则（默认拒绝所有已发布服务）',
                                      'No rules yet (all published services are denied by default)',
                                    ),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                )
                              else
                                for (final rule in rules)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: Theme.of(context).dividerColor,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                rule.network.isEmpty
                                                    ? c.tr(
                                                        '任意地址',
                                                        'Any address',
                                                      )
                                                    : rule.network,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 12,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${rule.protocol.isEmpty ? c.tr('任意协议', 'Any protocol') : rule.protocol.toUpperCase()} · ${rule.portStart == 0 && rule.portEnd == 0 ? c.tr('任意端口', 'Any port') : (rule.portStart == rule.portEnd ? '${rule.portStart}' : '${rule.portStart}–${rule.portEnd}')}',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: c.tr('删除规则', 'Delete rule'),
                                          onPressed: saving
                                              ? null
                                              : () => saveRule(
                                                  rule,
                                                  remove: true,
                                                ),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 18,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const ValueKey(
                                  'permission-rule-network',
                                ),
                                controller: ruleNetwork,
                                enabled: !saving,
                                decoration: InputDecoration(
                                  labelText: c.tr(
                                    '目标地址 / CIDR（留空 = 任意）',
                                    'Target address / CIDR (empty = any)',
                                  ),
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: InputDecorator(
                                      decoration: InputDecoration(
                                        labelText: c.tr('协议', 'Protocol'),
                                        isDense: true,
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          key: const ValueKey(
                                            'permission-rule-protocol',
                                          ),
                                          value: ruleProtocol,
                                          isDense: true,
                                          isExpanded: true,
                                          items: [
                                            DropdownMenuItem(
                                              value: '',
                                              child: Text(
                                                c.tr('任意', 'Any'),
                                              ),
                                            ),
                                            const DropdownMenuItem(
                                              value: 'tcp',
                                              child: Text('TCP'),
                                            ),
                                            const DropdownMenuItem(
                                              value: 'udp',
                                              child: Text('UDP'),
                                            ),
                                          ],
                                          onChanged: saving
                                              ? null
                                              : (value) => update(() {
                                                  ruleProtocol = value ?? '';
                                                  ruleError = null;
                                                }),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      key: const ValueKey(
                                        'permission-rule-port-start',
                                      ),
                                      controller: rulePortStart,
                                      enabled: !saving,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: c.tr(
                                          '起始端口',
                                          'Start port',
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      key: const ValueKey(
                                        'permission-rule-port-end',
                                      ),
                                      controller: rulePortEnd,
                                      enabled: !saving,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: c.tr(
                                          '结束端口',
                                          'End port',
                                        ),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FilledButton.icon(
                                  onPressed: saving ? null : addRule,
                                  icon: const Icon(Icons.add, size: 18),
                                  label: Text(
                                    c.tr('添加规则', 'Add rule'),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                c.tr(
                                  '提示：只填一个端口时按单个端口处理；规则按核心规范化后精确匹配删除。',
                                  'Tip: filling only one port grants that single port; rules are deleted by exact normalized match.',
                                ),
                                style: const TextStyle(fontSize: 11),
                              ),
                              if (ruleError case final error?)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    error,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        );
                      },
                    ),
                    if (saving) const LinearProgressIndicator(),
                    if (saveError case final error?)
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: Text(c.tr('关闭', 'Close')),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      ruleNetwork.dispose();
      rulePortStart.dispose();
      rulePortEnd.dispose();
    }
  }
}
