import 'package:shared_preferences/shared_preferences.dart';

import 'platform_env.dart';

const defaultAccountServiceUrl = 'https://2t2t.top';
const accountServiceUrlPreference = 'accountServiceUrl';

enum AccountServiceUrlProblem { invalid, insecure }

String get environmentAccountServiceUrl =>
    environmentValue('GULLIX_PORTAL_URL')?.trim() ?? '';

String resolveAccountServiceUrl(String? custom) {
  final value = custom?.trim() ?? '';
  if (value.isNotEmpty) return value;
  final inherited = environmentAccountServiceUrl;
  return inherited.isEmpty ? defaultAccountServiceUrl : inherited;
}

String normalizeAccountServiceUrl(String value) {
  final text = value.trim();
  if (text.isEmpty) return '';
  return text.replaceAll(RegExp(r'/+$'), '');
}

AccountServiceUrlProblem? accountServiceUrlProblem(String value) {
  final text = normalizeAccountServiceUrl(value);
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    return AccountServiceUrlProblem.invalid;
  }
  final loopback =
      uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1';
  if (uri.scheme != 'https' && !(uri.scheme == 'http' && loopback)) {
    return AccountServiceUrlProblem.insecure;
  }
  return null;
}

/// Environment overrides for gullix-init. An empty map keeps the inherited
/// environment (including an existing GULLIX_PORTAL_URL).
Future<Map<String, String>> gulixInitEnvironment() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final custom = normalizeAccountServiceUrl(
      prefs.getString(accountServiceUrlPreference) ?? '',
    );
    if (custom.isEmpty) return const {};
    return {'GULLIX_PORTAL_URL': custom};
  } catch (_) {
    return const {};
  }
}
