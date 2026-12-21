part of 'app.dart';

extension _UpdateDialogs on _GullixShellState {
  Future<void> checkForUpdates() {
    if (_showingUpdate) return Future.value();
    return _showUpdate(Future.sync(widget.loadRelease));
  }

  Future<void> _showUpdate(Future<ReleaseInfo> check) async {
    _showingUpdate = true;
    try {
      final download = await showDialog<bool>(
        context: context,
        builder: (context) => FutureBuilder<ReleaseInfo>(
          future: check,
          builder: (context, snapshot) {
            final release = snapshot.data;
            final available = release != null && release.newer;
            return AlertDialog(
              scrollable: true,
              title: Text(c.tr('检查更新', 'Check for updates')),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(switch (snapshot) {
                      _ when snapshot.hasError => c.tr(
                        '暂时无法获取官网版本，请稍后再试。',
                        'The release is unavailable. Try again later.',
                      ),
                      _ when release == null => c.tr(
                        '正在检查官网发布版本…',
                        'Checking the latest release…',
                      ),
                      _ when available => c.tr(
                        '发现新版本 ${release.version}（当前 $gullixVersion）。请前往官网下载并更新。',
                        'Version ${release.version} is available (installed: $gullixVersion). Download and update from the official website.',
                      ),
                      _ => c.tr(
                        '当前版本 $gullixVersion 已是最新版本，无需更新。',
                        'Version $gullixVersion is already the latest version.',
                      ),
                    }),
                    if (available) ...[
                      const Divider(height: 28),
                      Text(
                        c.tr('更新内容', 'Release notes'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        release.notes.isEmpty
                            ? c.tr('暂无发布说明。', 'Release notes are unavailable.')
                            : release.notes,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(c.tr('关闭', 'Close')),
                ),
                if (available)
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(c.tr('前往官网更新', 'Update from website')),
                  ),
              ],
            );
          },
        ),
      );
      if (download == true && mounted) {
        await openWebAddress(ReleaseInfo.download.toString());
      }
    } finally {
      _showingUpdate = false;
    }
  }
}
