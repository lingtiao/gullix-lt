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
  List<Friend> _friends = const [];
  List<FriendRequestItem> _requests = const [];
  List<ShareCodeInfo> _shares = const [];
  Map<String, List<FriendDevice>> _friendDevices = const {};
  List<TrustRequestItem> _pending = const [];
  List<TrustRequestItem> _outgoing = const [];
  CreatedShareCode? _created;
  bool _loading = true, _busy = false, _singleUse = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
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
      final gateway = widget.controller.gateway;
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
      setState(() {
        _friends = friends;
        _requests = results[1] as List<FriendRequestItem>;
        _shares = results[2] as List<ShareCodeInfo>;
        _pending = results[3] as List<TrustRequestItem>;
        _outgoing = results[4] as List<TrustRequestItem>;
        _friendDevices = devices;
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
    'pending' => '等待对方处理',
    'accepted' => '已同意',
    'accepted_once' => '已同意一次',
    'rejected' => '已拒绝',
    'blocked' => '已拉黑',
    'expired' => '已过期',
    'canceled' => '已取消',
    _ => status,
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('好友与信任'),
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
                        '读取失败：$_error',
                        style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                      ),
                    ),
                  _header(
                    '添加好友',
                    subtitle: '输入对方的激活 Key 发起好友申请；对方同意后双方才能看到彼此的设备。也可以使用对方生成的分享码直接成为好友。',
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _targetKey,
                          decoration: const InputDecoration(
                            labelText: '对方激活 Key（GX1-...）',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run(
                                () => widget.controller.gateway.requestFriend(_targetKey.text),
                                success: '好友申请已发送',
                              ),
                        child: const Text('发送申请'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _joinCode,
                          decoration: const InputDecoration(
                            labelText: '分享码（GS1-...）',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _run(
                                () => widget.controller.gateway.joinShareCode(_joinCode.text),
                                success: '已通过分享码添加好友',
                              ),
                        child: const Text('加入'),
                      ),
                    ],
                  ),
                  if (_requests.any((r) => r.direction == 'incoming' && r.status == 'pending')) ...[
                    _header('收到的好友申请'),
                    for (final request in _requests.where(
                      (r) => r.direction == 'incoming' && r.status == 'pending',
                    ))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(request.username.isEmpty ? _short(request.fromDevicePublicKey) : request.username),
                        subtitle: Text(
                          '${request.fromDeviceName.isEmpty ? '未知设备' : request.fromDeviceName} · ${_short(request.fromDevicePublicKey)}',
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            FilledButton(
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                      () => widget.controller.gateway.respondFriendRequest(
                                        request.requestId,
                                        accept: true,
                                      ),
                                      success: '已同意好友申请',
                                    ),
                              child: const Text('同意'),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _run(
                                      () => widget.controller.gateway.respondFriendRequest(
                                        request.requestId,
                                        accept: false,
                                      ),
                                      success: '已拒绝好友申请',
                                    ),
                              child: const Text('拒绝'),
                            ),
                          ],
                        ),
                      ),
                  ],
                  _header('待处理的信任请求', subtitle: '离线期间收到的请求保存在账号服务中，上线后在这里处理。'),
                  if (_pending.isEmpty)
                    const Text('暂无待处理的信任请求', style: TextStyle(fontSize: 12, color: Colors.grey))
                  else
                    for (final request in _pending)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${request.fromDeviceName.isEmpty ? '未知设备' : request.fromDeviceName}'
                                '${request.fromUsername.isEmpty ? '' : '（${request.fromUsername}）'}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(_short(request.fromDeviceKey), style: const TextStyle(fontSize: 11)),
                              if (request.note.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('备注：${request.note}', style: const TextStyle(fontSize: 12)),
                                ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                children: [
                                  FilledButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(() async {
                                            await widget.controller.gateway.respondTrustRequest(
                                              request.requestId,
                                              'accept',
                                            );
                                            await widget.controller.gateway.trust(
                                              request.fromDeviceKey,
                                              request.fromDeviceName,
                                            );
                                            unawaited(
                                              widget.controller.gateway
                                                  .connectKey(request.fromDeviceKey)
                                                  .catchError((_) {}),
                                            );
                                          }, success: '已信任该设备'),
                                    child: const Text('接受并信任'),
                                  ),
                                  OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                            () => widget.controller.gateway.respondTrustRequest(
                                              request.requestId,
                                              'accept_once',
                                            ),
                                            success: '已同意本次连接',
                                          ),
                                    child: const Text('接受一次'),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                            () => widget.controller.gateway.respondTrustRequest(
                                              request.requestId,
                                              'reject',
                                            ),
                                            success: '已拒绝',
                                          ),
                                    child: const Text('拒绝'),
                                  ),
                                  TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                            () => widget.controller.gateway.respondTrustRequest(
                                              request.requestId,
                                              'block',
                                            ),
                                            success: '已拉黑',
                                          ),
                                    child: const Text('拉黑'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  _header('好友（${_friends.length}）'),
                  if (_friends.isEmpty)
                    const Text('还没有好友', style: TextStyle(fontSize: 12, color: Colors.grey))
                  else
                    for (final friend in _friends) ...[
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(friend.username.isEmpty ? _short(friend.accountId) : friend.username),
                        subtitle: Text(
                          '来源：${friend.source == 'share_code' ? '分享码' : 'Key 好友申请'}',
                        ),
                        trailing: IconButton(
                          tooltip: '解除好友',
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => widget.controller.gateway.removeFriend(friend.id),
                                  success: '已解除好友',
                                ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ),
                      for (final device in _friendDevices[friend.id] ?? const <FriendDevice>[])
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
                              if (widget.controller.snapshot.trusted.containsKey(device.publicKey))
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _statusTag('已信任'),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => widget.controller.gateway.connectKey(device.publicKey),
                                              success: '已发起连接',
                                            ),
                                      child: const Text('连接'),
                                    ),
                                  ],
                                )
                              else
                                OutlinedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(
                                          () => widget.controller.gateway.requestTrust(device.publicKey),
                                          success: '信任请求已发送（对方离线时会保留）',
                                        ),
                                  child: const Text('请求信任'),
                                ),
                            ],
                          ),
                        ),
                      const Divider(height: 18),
                    ],
                  _header('我发出的信任请求'),
                  if (_outgoing.isEmpty)
                    const Text('暂无发出的信任请求', style: TextStyle(fontSize: 12, color: Colors.grey))
                  else
                    for (final request in _outgoing)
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
                                        () => widget.controller.gateway.cancelTrustRequest(request.requestId),
                                        success: '已取消请求',
                                      ),
                                child: const Text('取消'),
                              ),
                          ],
                        ),
                      ),
                  _header('分享码', subtitle: '对方使用分享码后会直接成为好友（无需确认）；默认 7 天有效。'),
                  Row(
                    children: [
                      const Text('一次性使用'),
                      Switch(
                        value: _singleUse,
                        onChanged: _busy ? null : (value) => setState(() => _singleUse = value),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                final created = await widget.controller.gateway.createShareCode(
                                  singleUse: _singleUse,
                                );
                                if (mounted) setState(() => _created = created);
                              }, success: '分享码已创建'),
                        child: const Text('创建分享码'),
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
                              tooltip: '复制分享码',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _created!.code));
                                _notify('分享码已复制');
                              },
                              icon: const Icon(Icons.copy, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_shares.isEmpty)
                    const Text('还没有分享码', style: TextStyle(fontSize: 12, color: Colors.grey))
                  else
                    for (final share in _shares)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${share.codePrefix}…'),
                        subtitle: Text(
                          '到期：${share.expiresAt} · 使用次数：${share.usedCount}'
                          '${share.singleUse ? ' · 一次性' : ''}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _statusTag(share.revoked ? '已撤销' : share.expired ? '已过期' : '有效'),
                            if (!share.revoked && !share.expired)
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _run(
                                        () => widget.controller.gateway.revokeShareCode(share.shareId),
                                        success: '分享码已撤销',
                                      ),
                                child: const Text('撤销'),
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
          child: const Text('刷新'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
