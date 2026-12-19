import 'dart:io';

import 'account_service.dart';

const accountServiceUrlConfigName = 'account-service-url';

/// Mirrors the in-app account service address into the data directory so the
/// hidden sign-in core launcher can inject it as GULLIX_PORTAL_URL.
Future<void> syncAccountServiceUrlFile(
  String directory,
  String? custom,
) async {
  if (directory.isEmpty) return;
  final separator = Platform.pathSeparator;
  final configDirectory = Directory('$directory$separator' 'config');
  final target = File(
    '${configDirectory.path}$separator$accountServiceUrlConfigName',
  );
  final normalized = normalizeAccountServiceUrl(custom ?? '');
  if (normalized.isEmpty) {
    if (await target.exists()) await target.delete();
    return;
  }
  await configDirectory.create(recursive: true);
  final temporary = File('${target.path}.tmp');
  await temporary.writeAsString('$normalized\n', flush: true);
  if (await target.exists()) await target.delete();
  await temporary.rename(target.path);
}
