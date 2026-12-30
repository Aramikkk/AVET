import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// The parts of Windows the app asks about apart from the core: the speed past the VPN, the programs there are, the
/// start with Windows, and an update's file.

/// where the line's own speed is measured (as on the phone): Yandex's high-bandwidth mirror first + Selectel fallback
const speedSources = [
  'https://mirror.yandex.ru/ubuntu-releases/24.04/ubuntu-24.04.4-live-server-amd64.iso',
  'https://speedtest.selectel.ru/100MB',
  'https://mirror.yandex.ru/ubuntu-releases/24.04/ubuntu-24.04.4-desktop-amd64.iso',
];

/// The download speed past the VPN, in Mbit/s, or null: four connections at once for up to four seconds, the first half
/// second (the connections speeding up) not counted. [proxy] is the core's door that goes direct (null: no core runs).
/// [full]: asked by hand, not cut by volume.
Future<double?> directSpeed({
  int? proxy,
  bool full = false,
  double minMbit = 0,
  List<String> sources = speedSources,
}) async {
  double? best;
  for (final source in sources) {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..autoUncompress = false
      ..findProxy = ((_) =>
          proxy == null ? 'DIRECT' : 'PROXY 127.0.0.1:$proxy');
    try {
      final parts = await Future.wait([
        for (var i = 0; i < 4; i++) _stream(client, source, full),
      ]);
      final got = parts.whereType<(int, double)>().toList();
      if (got.isEmpty) continue;
      final bytes = got.fold(0, (a, p) => a + p.$1);
      final seconds = got.map((p) => p.$2).reduce(max);
      final candidate = bytes * 8 / seconds / 1e6;
      best = best == null ? candidate : max(best, candidate);
      if (minMbit <= 0 || candidate >= minMbit) return best;
    } finally {
      client.close(force: true);
    }
  }
  return best;
}

/// what one connection carried after its start, and in how long; null when too little to tell by
Future<(int, double)?> _stream(
  HttpClient client,
  String source,
  bool full,
) async {
  final clock = Stopwatch()..start();
  var bytes = 0, from = 0, fromBytes = 0;
  try {
    final req = await client
        .getUrl(Uri.parse(source))
        .timeout(const Duration(seconds: 8));
    final res = await req.close().timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    await for (final chunk in res.timeout(const Duration(seconds: 4))) {
      bytes += chunk.length;
      final at = clock.elapsedMicroseconds;
      if (from == 0 && (at > 500000 || (!full && bytes > 500000))) {
        from = at;
        fromBytes = bytes;
      }
      if (at > 4000000 || (!full && bytes >= 3750000)) break;
    }
  } catch (_) {
    // (cut short: what came still tells)
  }
  final seconds = (clock.elapsedMicroseconds - from) / 1e6;
  final got = bytes - fromBytes;
  return got > 100000 && seconds > 0 ? (got, seconds) : null;
}

/// Runs a script of Windows PowerShell; what it printed, or null when it failed. Values are handed over in the
/// environment, never written into the script.
Future<String?> powershell(
  String script, [
  Map<String, String> values = const {},
]) async {
  try {
    final r = await Process.run(
      'powershell',
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        '[Console]::OutputEncoding = [Text.Encoding]::UTF8; \$ErrorActionPreference = "Stop"; $script',
      ],
      environment: values,
      stdoutEncoding: utf8,
    );
    return r.exitCode == 0 ? '${r.stdout}' : null;
  } catch (_) {
    return null;
  }
}

/// The programs a user can name for a route: what the Start menu leads to, and what is running now. Each with its file's
/// path (by which the core tells it) and its name.
Future<List<Map<String, Object?>>> programs() async {
  final out = await powershell(r'''
$found = @{}
$shell = New-Object -ComObject WScript.Shell
$menus = @("$env:ProgramData\Microsoft\Windows\Start Menu", "$env:APPDATA\Microsoft\Windows\Start Menu")
Get-ChildItem $menus -Recurse -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object {
  try { $to = $shell.CreateShortcut($_.FullName).TargetPath } catch { $to = '' }
  if ($to -like '*.exe' -and $to -notlike "$env:windir\*" -and $_.BaseName -notmatch 'nin?stall|Удалить') {
    if (-not $found.ContainsKey($to)) { $found[$to] = $_.BaseName }
  }
}
Get-Process | Where-Object { $_.Path -and $_.Path -notlike "$env:windir\*" } | ForEach-Object {
  if (-not $found.ContainsKey($_.Path)) { $found[$_.Path] = $_.ProcessName }
}
ConvertTo-Json -Compress @($found.GetEnumerator() | ForEach-Object { @{ pkg = $_.Key; label = $_.Value } })
''');
  if (out == null) return const [];
  try {
    final list = jsonDecode(out) as List;
    return [
      for (final p in list)
        if (p is Map && !'${p['pkg']}'.toLowerCase().endsWith('avet.exe'))
          {'pkg': '${p['pkg']}', 'label': '${p['label']}'},
    ];
  } catch (_) {
    return const [];
  }
}

/// Starts AVET with Windows (or no longer): a task of the scheduler, which can start it with the administrator's rights
/// without asking at every logon. True when done.
Future<bool> setAutostart(bool on, String exe) async {
  final out = await powershell(
    on
        ? r'''
$action = New-ScheduledTaskAction -Execute $env:AVET_EXE -Argument '--autostart'
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
$who = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$how = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit 0
Register-ScheduledTask -TaskName AVET -Action $action -Trigger $trigger -Principal $who -Settings $how -Force | Out-Null
'ok'
'''
        : r'''
Get-ScheduledTask -TaskName AVET -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
'ok'
''',
    {'AVET_EXE': exe},
  );
  return out != null && out.contains('ok');
}

/// Whether Windows starts AVET at the logon (the installer may have made the task too); null when it would not tell.
Future<bool?> autostartOn() async {
  final out = await powershell(
    r"if (Get-ScheduledTask -TaskName AVET -ErrorAction SilentlyContinue) { 'yes' } else { 'no' }",
  );
  if (out == null) return null;
  return out.contains('yes') ? true : (out.contains('no') ? false : null);
}

/// Whether Windows IP forwarding (`IPEnableRouter`) is enabled in the registry.
Future<bool> ipForwardingOn() async {
  try {
    final r = await Process.run('reg', [
      'query',
      r'HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters',
      '/v',
      'IPEnableRouter',
    ]);
    if (r.exitCode != 0) return false;
    return RegExp(
      r'IPEnableRouter\s+REG_DWORD\s+0x0*[1-9a-f][0-9a-f]*\b',
      caseSensitive: false,
    ).hasMatch('${r.stdout}');
  } catch (_) {
    return false;
  }
}

/// Disables Windows IP forwarding (`IPEnableRouter=0`). Requires administrator privileges.
Future<bool> disableIpForwarding() async {
  try {
    final r = await Process.run('reg', [
      'add',
      r'HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters',
      '/v',
      'IPEnableRouter',
      '/t',
      'REG_DWORD',
      '/d',
      '0',
      '/f',
    ]);
    return r.exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// A file's SHA-256 in hex (by Windows' own certutil); empty when it could not be read.
Future<String> fileSha256(String path) async {
  try {
    final r = await Process.run('certutil', ['-hashfile', path, 'SHA256']);
    if (r.exitCode != 0) return '';
    for (final line in const LineSplitter().convert('${r.stdout}')) {
      final hex = line.replaceAll(' ', '').trim().toLowerCase();
      if (RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) return hex;
    }
  } catch (_) {}
  return '';
}
