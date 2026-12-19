import 'dart:io';

const coreAutoStartTaskName = 'Gullix Core';

typedef CoreAutoStartRunner =
    Future<ProcessResult> Function(String executable, List<String> arguments);

/// Registers the hidden core launcher as a per-user, elevated logon task.
class CoreAutoStartRegistrar {
  CoreAutoStartRegistrar({
    required this.dataDirectory,
    required this.launcherPath,
    CoreAutoStartRunner? run,
    bool? supported,
    String? schtasksPath,
    String? powershellPath,
  }) : _run =
           run ??
           ((executable, arguments) =>
               Process.run(executable, arguments, runInShell: false)),
       supported = supported ?? Platform.isWindows,
       _schtasks = schtasksPath ?? defaultSchtasksPath,
       _powershell = powershellPath ?? defaultPowershellPath;

  static const taskName = coreAutoStartTaskName;

  static String get defaultSchtasksPath {
    final systemRoot = Platform.environment['SystemRoot'];
    if (Platform.isWindows) {
      final root = systemRoot == null || systemRoot.isEmpty
          ? r'C:\Windows'
          : systemRoot;
      return '$root${Platform.pathSeparator}System32'
          '${Platform.pathSeparator}schtasks.exe';
    }
    return 'schtasks.exe';
  }

  static String get defaultPowershellPath {
    final systemRoot = Platform.environment['SystemRoot'];
    if (Platform.isWindows) {
      final root = systemRoot == null || systemRoot.isEmpty
          ? r'C:\Windows'
          : systemRoot;
      return '$root${Platform.pathSeparator}System32'
          '${Platform.pathSeparator}WindowsPowerShell'
          '${Platform.pathSeparator}v1.0'
          '${Platform.pathSeparator}powershell.exe';
    }
    return 'powershell.exe';
  }

  final String dataDirectory;
  final String launcherPath;
  final bool supported;
  final CoreAutoStartRunner _run;
  final String _schtasks;
  final String _powershell;

  String get taskCommand => '"$launcherPath" "$dataDirectory"';

  List<String> get createArguments => [
    '/Create',
    '/TN',
    taskName,
    '/TR',
    taskCommand,
    '/SC',
    'ONLOGON',
    '/RL',
    'HIGHEST',
    '/F',
  ];

  Future<void> setEnabled(bool enabled) async {
    if (!supported) {
      if (enabled) {
        throw UnsupportedError(
          'Core start on sign-in is only supported on Windows',
        );
      }
      return;
    }
    if (!enabled) {
      final query = await _run(_schtasks, ['/Query', '/TN', taskName]);
      if (query.exitCode != 0) return;
      final result = await _run(_schtasks, [
        '/Delete',
        '/TN',
        taskName,
        '/F',
      ]);
      if (result.exitCode != 0) {
        throw StateError('无法取消核心开机自启动：${_describe(result)}');
      }
      return;
    }
    final result = await _run(_schtasks, createArguments);
    if (result.exitCode != 0) {
      throw StateError('无法注册核心开机自启动：${_describe(result)}');
    }
    // Allow the logon task to start on battery power as well.
    try {
      await _run(_powershell, [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        "Set-ScheduledTask -TaskName '$taskName' -Settings "
            '(New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries '
            '-DontStopIfGoingOnBatteries) | Out-Null',
      ]);
    } catch (_) {
      // The task is already registered; battery settings are best effort.
    }
  }

  String _describe(ProcessResult result) {
    final stderr = result.stderr.toString().trim();
    if (stderr.isNotEmpty) return stderr;
    final stdout = result.stdout.toString().trim();
    if (stdout.isNotEmpty) return stdout;
    return 'exit ${result.exitCode}';
  }
}
