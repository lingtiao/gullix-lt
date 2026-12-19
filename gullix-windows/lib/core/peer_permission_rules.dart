import 'models.dart';

const maxForwardGrantsPerPeer = 64;

String normalizeForwardProtocol(String value) => value.trim().toLowerCase();

/// Parses an optional permission port input. Empty means 0 (wildcard when both
/// bounds are empty); invalid or out-of-range values return null.
int? parsePermissionPort(String value) {
  final text = value.trim();
  if (text.isEmpty) return 0;
  final parsed = int.tryParse(text);
  if (parsed == null || parsed < 0 || parsed > 65535) return null;
  return parsed;
}

bool isWholeForwardPermission(PeerPermission permission) =>
    permission.capability == 'forward.access' &&
    permission.network.trim().isEmpty &&
    permission.protocol.trim().isEmpty &&
    permission.portStart == 0 &&
    permission.portEnd == 0;

bool isForwardRulePermission(PeerPermission permission) =>
    permission.capability == 'forward.access' &&
    !isWholeForwardPermission(permission);

/// Returns 'network', 'protocol' or 'port' when the input is invalid.
String? forwardRuleProblem({
  required String network,
  required String protocol,
  required int portStart,
  required int portEnd,
}) {
  final net = network.trim();
  if (net.isNotEmpty) {
    if (net.contains('%')) return 'network';
    final slash = net.indexOf('/');
    if (slash >= 0 && net.indexOf('/', slash + 1) >= 0) return 'network';
    final host = slash < 0 ? net : net.substring(0, slash);
    if (host.isEmpty) return 'network';
    bool? isV4;
    try {
      Uri.parseIPv4Address(host);
      isV4 = true;
    } on FormatException {
      try {
        Uri.parseIPv6Address(host);
        isV4 = false;
      } on FormatException {
        return 'network';
      }
    }
    if (slash >= 0) {
      final bitsText = net.substring(slash + 1);
      if (bitsText.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(bitsText)) {
        return 'network';
      }
      final bits = int.tryParse(bitsText);
      final maxBits = isV4 ? 32 : 128;
      if (bits == null || bits < 0 || bits > maxBits) return 'network';
    }
  }
  final proto = normalizeForwardProtocol(protocol);
  if (proto != '' && proto != 'tcp' && proto != 'udp') return 'protocol';
  if (portStart < 0 || portStart > 65535 || portEnd < 0 || portEnd > 65535) {
    return 'port';
  }
  if (portStart != 0 && portEnd != 0 && portStart > portEnd) return 'port';
  return null;
}

PeerPermission buildForwardRulePermission({
  required String network,
  required String protocol,
  required int portStart,
  required int portEnd,
}) {
  var start = portStart;
  var end = portEnd;
  if (start == 0 && end != 0) start = end;
  if (end == 0 && start != 0) end = start;
  return (
    capability: 'forward.access',
    network: network.trim(),
    protocol: normalizeForwardProtocol(protocol),
    portStart: start,
    portEnd: end,
  );
}

bool sameForwardRule(PeerPermission a, PeerPermission b) =>
    a.capability == b.capability &&
    a.network == b.network &&
    a.protocol == b.protocol &&
    a.portStart == b.portStart &&
    a.portEnd == b.portEnd;
