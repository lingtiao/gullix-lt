import 'dart:io';

const autoConnectSameAccountConfigName = 'auto-connect-same-account';

/// Mirrors the in-app same-account auto-connect setting into the data
/// directory so the core (including sign-in started cores) honours it.
Future<void> syncAutoConnectSameAccountFile(
  String directory,
  bool enabled,
) async {
  if (directory.isEmpty) return;
  final separator = Platform.pathSeparator;
  final configDirectory = Directory('$directory$separator' 'config');
  final target = File(
    '${configDirectory.path}$separator$autoConnectSameAccountConfigName',
  );
  await configDirectory.create(recursive: true);
  final temporary = File('${target.path}.tmp');
  await temporary.writeAsString(enabled ? '1\n' : '0\n', flush: true);
  if (await target.exists()) await target.delete();
  await temporary.rename(target.path);
}
