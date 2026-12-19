part of 'app.dart';

extension _FriendDialogs on _GullixShellState {
  Future<void> friendManager() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _FriendManagerDialog(
        controller: c,
        onMessage: (message, {error = false}) => toast(message, error: error),
      ),
    );
    if (!mounted) return;
    unawaited(c.pollFriends());
  }
}

class _FriendManagerDialog extends StatefulWidget {
  const _FriendManagerDialog({
    required this.controller,
    required this.onMessage,
  });
  final AppController controller;
  final void Function(String message, {bool error}) onMessage;

  @override
  State<_FriendManagerDialog> createState() => _FriendManagerDialogState();
}

class _FriendManagerDialogState extends State<_FriendManagerDialog> {
  final _targetKey = TextEditingController();
  final _joinCode = TextEditingController();
  List<ShareCodeInfo> _shares = const [];
  CreatedShareCode? _created;
  bool _loading = true, _busy = false, _singleUse = false;
  String? _error;

  AppController get _c => widget.controller;
  String _t(String zh, String en) => _c.tr(zh, en);

  @override
  void initState() {
    super.initState();
    _c.addListener(_onControllerChanged);
    _load();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.removeListener(_onControllerChanged);
    _targetKey.dispose();
    _joinCode.dispose();
    super.dispose();
  }

  String _short(String key) =>
      key.length <= 16 ? key : '${key.substring(0, 8)}…${key.substring(key.length - 8)}';

  void _notify(String message, {bool error = false}) =>
      widget.onMessage(message, error: error);

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final gateway = _c.gateway;
      final results = await Future.wait<Object>([
        gateway.friendList(),
        gateway.friendRequests(),
        gateway.shareCodes(),
        gateway.pendingTrustRequests(),
        gateway.outgoingTrustRequests(),
      ]);
      final friends = results[0] as List<Friend>;
      final devices = <String, List<FriendDevice>>{};
      for (final friend in friends) {
        try {
          devices[friend.id] = await gateway.friendDevices(friend.id);
        } catch (_) {
          devices[friend.id] = const [];
        }
      }
      if (!mounted) return;
      _c.applySocialState(
        requests: results[1] as List<FriendRequestItem>,
        pending: results[3] as List<TrustRequestItem>,
        outgoing: results[4] as List<TrustRequestItem>,
        nextFriends: friends,
        devices: devices,
      );
      setState(() {
        _shares = results[2] as List<ShareCodeInfo>;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = AppController.readableError(error);
        _loading = false;
      });
    }
  }

  Future<void> _run(
    Future<void> Function() action, {
    String? success,
    bool reload = true,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (success != null) _notify(success);
      if (reload) await _load();
    } catch (error) {
      _notify(AppController.readableError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _header(String title, {String? subtitle}) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(subtitle, style: const TextStyle(fontSize: 12, height: 1.5)),
          ),
      ],
    ),
  );

  Widget _statusTag(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFEEF2F8),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(text, style: const TextStyle(fontSize: 11)),
  );

  String _trustStatus(String status) => switch (status) {
    'pending' => _t('等待对方处理', 'Awaiting response'),
    'accepted' => _t('已同意', 'Accepted'),
    'accepted_once' => _t('已同意一次', 'Accepted once'),
    'rejected' => _t('已拒绝', 'Rejected'),
    'blocked' => _t('已拉黑', 'Blocked'),
    'expired' => _t('已过期', 'Expired'),
    'canceled' => _t('已取消', 'Canceled'),
    _ => status,
  };

  @override
  Widget build(BuildContext context) {
    final requests = _c.friendRequests;
    final friends = _c.friends;
    final pending = _c.pendingTrustRequests;
    final outgoing = _c.outgoingTrustRequests;
    final friendDevices = _c.friendDevices;
    final incoming = requests
        .where(
          (r) =>
              r.direction == 'incoming' &&
              (r.status.isEmpty || r.status == 'pending'),
        )
        .toList();
    return AlertDialog(
      title: Text(_t('好友与信任', 'Friends & trust')),
      content: SizedBox(
        width: 640,
        height: 620,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SelectableText(
                        _t('读取失败：$_error', 'Load failed: $_error'),
                        style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                      ),
                    ),
                  _header(
                    _t('添加好友', 'Add a friend'),
                    subtitle: _t(
                      '输入对方的激活 Key 发起好友申请；对方同意后双方才能看到彼此的设备。也可以使用对方生成的分享码直接成为好友。',
                      'Send a friend request with the other account’s activation key. Once accepted, both sides can see each other’s devices. You can also join with a share code.',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _targetKey,
                          decoration: InputDecoration(
                            labelText: _t('对方激活 Key（GX1-...）', 'Other account’s activation key (GX1-...)'),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run(
                                () => _c.gateway.requestFriend(_targetKey.text),
                                success: _t('好友申请已发送', 'Friend request sent'),
                              ),
                        child: Text(_t('发送申请', 'Send request')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _joinCode,
                          decoration: InputDecoration(
                            labelText: _t('分享码（GS1-...）', 'Share code (GS1-...)'),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run(
                                () => _c.gateway.joinShareCode(_joinCode.text),
                                success: _t('已通过分享码添加好友', 'Friend added with the share code'),
                              ),
                        child: Text(_t('加入', 'Join')),
                      ),
                    ],
                  ),
                  if (incoming.isNotEmpty) ...[
                    _header(
                      _t('收到的好友申请（${incoming.length}）', 'Incoming friend requests (${incoming.length})'),
                    ),
                    for (final request in incoming)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(request.username.isEmpty ? _short(request.fromDevicePublicKey) : request.username),
                        subtitle: Text(
                          '${request.fromDeviceName.isEmpty ? _t('未知设备', 'Unknown device') : request.fromDeviceName} · ${_short(request.fromDevicePublicKey)}',
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            FilledButton(
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                      () => _c.gateway.respondFriendRequest(
                                        request.requestId,
                                        accept: true,
                                      ),
                                      success: _t('已同意好友申请', 'Friend request accepted'),
                                    ),
                              child: Text(_t('同意', 'Accept')),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                      () => _c.gateway.respondFriendRequest(
                                        request.requestId,
                                        accept: false,
                                      ),
                                      success: _t('已拒绝好友申请', 'Friend request declined'),
                                    ),
                              child: Text(_t('拒绝', 'Decline')),
                            ),
                          ],
                        ),
                      ),
                  ],
                  _header(
                    _t('待处理的信任请求', 'Pending trust requests'),
                    subtitle: _t(
                      '离线期间收到的请求保存在账号服务中，上线后在这里处理。',
                      'Requests received while offline are kept by the account service and appear here when you are back online.',
                    ),
                  ),
                  if (pending.isEmpty)
                    Text(
                      _t('暂无待处理的信任请求', 'No pending trust requests'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    )
                  else
                    for (final request in pending)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${request.fromDeviceName.isEmpty ? _t('未知设备', 'Unknown device') : request.fromDeviceName}'
                                '${request.fromUsername.isEmpty ? '' : '（${request.fromUsername}）'}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(_short(request.fromDeviceKey), style: const TextStyle(fontSize: 11)),
                              if (request.note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    _t('备注：${request.note}', 'Note: ${request.note}'),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                children: [
                                  FilledButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(() async {
                                            await _c.gateway.respondTrustRequest(
                                              request.requestId,
                                              'accept',
                                            );
                                            await _c.gateway.trust(
                                              request.fromDeviceKey,
                                              request.fromDeviceName,
                                            );
                                            unawaited(
                                              _c.gateway
                                                  .connectKey(request.fromDeviceKey)
                                                  .catchError((_) {}),
                                            );
                                          }, success: _t('已信任该设备', 'Device trusted')),
                                    child: Text(_t('接受并信任', 'Accept and trust')),
                                  ),
                                  OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                            () => _c.gateway.respondTrustRequest(
                                              request.requestId,
                                              'accept_once',
                                            ),
                                            success: _t('已同意本次连接', 'Accepted for this connection'),
                                          ),
                                    child: Text(_t('接受一次', 'Accept once')),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                            () => _c.gateway.respondTrustRequest(
                                              request.requestId,
                                              'reject',
                                            ),
                                            success: _t('已拒绝', 'Rejected'),
                                          ),
                                    child: Text(_t('拒绝', 'Decline')),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                            () => _c.gateway.respondTrustRequest(
                                              request.requestId,
                                              'block',
                                            ),
                                            success: _t('已拉黑', 'Blocked'),
                                          ),
                                    child: Text(_t('拉黑', 'Block')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  _header(_t('好友（${friends.length}）', 'Friends (${friends.length})')),
                  if (friends.isEmpty)
                    Text(
                      _t('还没有好友', 'No friends yet'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    )
                  else
                    for (final friend in friends) ...[
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(friend.username.isEmpty ? _short(friend.accountId) : friend.username),
                        subtitle: Text(
                          _t(
                            '来源：${friend.source == 'share_code' ? '分享码' : 'Key 好友申请'}',
                            'Source: ${friend.source == 'share_code' ? 'share code' : 'key request'}',
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: _t('解除好友', 'Remove friend'),
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => _c.gateway.removeFriend(friend.id),
                                  success: _t('已解除好友', 'Friend removed'),
                                ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ),
                      for (final device in friendDevices[friend.id] ?? const <FriendDevice>[])
                        Padding(
                          padding: const EdgeInsets.only(left: 30, top: 2, bottom: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(device.name, style: const TextStyle(fontSize: 13)),
                                    Text(
                                      _short(device.publicKey),
                                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                              if (_c.snapshot.trusted.containsKey(device.publicKey))
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _statusTag(_t('已信任', 'Trusted')),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => _c.gateway.connectKey(device.publicKey),
                                              success: _t('已发起连接', 'Connection started'),
                                            ),
                                      child: Text(_t('连接', 'Connect')),
                                    ),
                                  ],
                                )
                              else
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(
                                          () => _c.gateway.requestTrust(device.publicKey),
                                          success: _t(
                                            '信任请求已发送（对方离线时会保留）',
                                            'Trust request sent (kept while the other device is offline)',
                                          ),
                                        ),
                                  child: Text(_t('请求信任', 'Request trust')),
                                ),
                            ],
                          ),
                        ),
                      const Divider(height: 18),
                    ],
                  _header(_t('我发出的信任请求', 'Outgoing trust requests')),
                  if (outgoing.isEmpty)
                    Text(
                      _t('暂无发出的信任请求', 'No outgoing trust requests'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    )
                  else
                    for (final request in outgoing)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(request.toDeviceName.isEmpty ? _short(request.toDeviceKey) : request.toDeviceName),
                        subtitle: Text(_short(request.toDeviceKey)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _statusTag(_trustStatus(request.status)),
                            if (request.status == 'pending')
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _run(
                                        () => _c.gateway.cancelTrustRequest(request.requestId),
                                        success: _t('已取消请求', 'Request canceled'),
                                      ),
                                child: Text(_t('取消', 'Cancel')),
                              ),
                          ],
                        ),
                      ),
                  _header(
                    _t('分享码', 'Share codes'),
                    subtitle: _t(
                      '对方使用分享码后会直接成为好友（无需确认）；默认 7 天有效。',
                      'Joining with a share code adds a friend immediately without confirmation. Codes are valid for 7 days by default.',
                    ),
                  ),
                  Row(
                    children: [
                      Text(_t('一次性使用', 'Single use')),
                      Switch(
                        value: _singleUse,
                        onChanged: _busy ? null : (value) => setState(() => _singleUse = value),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                final created = await _c.gateway.createShareCode(
                                  singleUse: _singleUse,
                                );
                                if (mounted) setState(() => _created = created);
                              }, success: _t('分享码已创建', 'Share code created')),
                        child: Text(_t('创建分享码', 'Create share code')),
                      ),
                    ],
                  ),
                  if (_created != null)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _created!.code,
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                              ),
                            ),
                            IconButton(
                              tooltip: _t('复制分享码', 'Copy share code'),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _created!.code));
                                _notify(_t('分享码已复制', 'Share code copied'));
                              },
                              icon: const Icon(Icons.copy, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_shares.isEmpty)
                    Text(
                      _t('还没有分享码', 'No share codes yet'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    )
                  else
                    for (final share in _shares)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${share.codePrefix}…'),
                        subtitle: Text(
                          _t(
                            '到期：${share.expiresAt} · 使用次数：${share.usedCount}${share.singleUse ? ' · 一次性' : ''}',
                            'Expires: ${share.expiresAt} · Uses: ${share.usedCount}${share.singleUse ? ' · single use' : ''}',
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _statusTag(
                              share.revoked
                                  ? _t('已撤销', 'Revoked')
                                  : share.expired
                                  ? _t('已过期', 'Expired')
                                  : _t('有效', 'Active'),
                            ),
                            if (!share.revoked && !share.expired)
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _run(
                                        () => _c.gateway.revokeShareCode(share.shareId),
                                        success: _t('分享码已撤销', 'Share code revoked'),
                                      ),
                                child: Text(_t('撤销', 'Revoke')),
                              ),
                          ],
                        ),
                      ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : _load,
          child: Text(_t('刷新', 'Refresh')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(_t('关闭', 'Close')),
        ),
      ],
    );
  }
}
