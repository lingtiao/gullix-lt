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

  Future<void> managePeerPermissions(String key, String name) async {
    var permissions = c.gateway.peerPermissions(key);
    var saving = false;
    String? saveError;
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
              if (failure == null) permissions = c.gateway.peerPermissions(key);
            });
          }

          return AlertDialog(
            scrollable: true,
            title: Text(c.tr('设备权限', 'Device permissions')),
            content: SizedBox(
              width: 480,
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
                      return Column(
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(c.tr('允许 TUN 组网', 'Allow TUN networking')),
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
                            value: snapshot.requireData.contains(tunPeerPermission),
                            onChanged: saving
                                ? null
                                : (value) => save(tunPeerPermission, value, 'TUN'),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(c.tr('允许访问发布服务', 'Allow published services')),
                            subtitle: Text(
                              isAccountPeer
                                  ? c.tr(
                                      '同账号设备默认可访问本机已发布服务；关闭后撤销。',
                                      'Same-account devices can access published services by default; turn off to revoke.',
                                    )
                                  : c.tr(
                                      '跨账号/手动信任设备默认拒绝访问本机已发布服务；开启后允许。',
                                      'Cross-account and manually trusted devices are denied access to published services by default; enable to allow.',
                                    ),
                            ),
                            value: snapshot.requireData
                                .contains(forwardPeerPermission),
                            onChanged: saving
                                ? null
                                : (value) => save(
                                    forwardPeerPermission,
                                    value,
                                    c.tr('服务访问', 'Service access'),
                                  ),
                          ),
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
  }
}
