import 'dart:async';
import 'dart:io';

import 'package:avet/ui/widgets.dart';
import 'package:avet/update/update.dart';
import 'package:flutter/material.dart';

enum _Step {
  idle,
  checking,
  latest,
  none,
  available,
  downloading,
  ready,
  permission,
  failed,
}

/// The program's update on the About page: looks the newest release up on GitHub, downloads its APK with the progress shown
/// and hands it to the system installer.
class UpdateBlock extends StatefulWidget {
  const UpdateBlock({super.key, this.info});

  /// a newer build already found (the daily look): the block begins with it, ready to download
  final UpdateInfo? info;

  @override
  State<UpdateBlock> createState() => _UpdateBlockState();
}

class _UpdateBlockState extends State<UpdateBlock> {
  _Step _step = _Step.idle;
  InstalledVersion? _installed = Updates.last;
  UpdateInfo? _info;
  File? _file;
  double _progress = 0;
  String _error = '';

  /// the file was put into the Downloads: what is said then
  String _saved = '';

  @override
  void initState() {
    super.initState();
    if (widget.info != null) {
      _info = widget.info;
      _step = _Step.available;
    }
    unawaited(_loadInstalled());
  }

  Future<void> _loadInstalled() async {
    try {
      final v = await Updates.installed();
      if (mounted) setState(() => _installed = v);
    } catch (_) {}
  }

  Future<void> _check() async {
    setState(() {
      _step = _Step.checking;
      _error = '';
    });
    try {
      final installed = _installed ?? await Updates.installed();
      final info = await Updates.latest();
      if (!mounted) return;
      setState(() {
        _installed = installed;
        _info = info;
        _step = info == null
            ? _Step.none
            : info.isNewerThan(installed.code)
            ? _Step.available
            : _Step.latest;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _reason(e);
          _step = _Step.failed;
        });
      }
    }
  }

  Future<void> _download() async {
    final info = _info;
    if (info == null) return;
    setState(() {
      _step = _Step.downloading;
      _progress = 0;
      _error = '';
    });
    try {
      final file = await Updates.download(
        info,
        onProgress: (p) {
          if (mounted && (p - _progress).abs() >= .01) {
            setState(() => _progress = p);
          }
        },
      );
      if (!mounted) return;
      _file = file;
      await _install();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _reason(e);
          _step = _Step.failed;
        });
      }
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null) return;
    final r = await Updates.install(file);
    if (!mounted) return;
    setState(() {
      // (a failed start stays on the same card: the file is here and can still be saved and opened by hand)
      _step = r == 'ok' ? _Step.ready : _Step.permission;
      _error = r.startsWith('error')
          ? 'Не удалось запустить установку${r.contains(':') ? ' (${r.split(':').last})' : ''}.'
          : '';
    });
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    final r = await Updates.saveToDownloads(file);
    if (!mounted) return;
    final name = file.path.split(RegExp(r'[\\/]')).last;
    setState(() {
      _saved = r == 'ok'
          ? 'Файл $name сохранён в «Загрузки». Откройте его в файловом менеджере.'
          : 'Сохранить не удалось (${r.split(':').last}). Скачайте файл с GitHub.';
    });
  }

  String _reason(Object e) {
    if (e is FormatException) {
      return 'Файл повреждён или не совпал с опубликованным';
    }
    if (e is SocketException ||
        e is TimeoutException ||
        e is HandshakeException) {
      return 'Нет связи с GitHub. Проверьте интернет и попробуйте ещё раз';
    }
    // (a code of no server's own, as 618: a mobile network with a whitelist answered for GitHub with a page of its own)
    if (e is HttpException) {
      return 'GitHub недоступен в этой сети (${e.message.replaceAll('HTTP ', 'код ')}). Включите VPN или подключитесь к Wi-Fi';
    }
    return 'Что-то пошло не так. Попробуйте ещё раз';
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final soft = Palette.soft(dark);
    final ink = Palette.ink(dark);
    final i = _installed;
    final info = _info;

    // a newer build found, its download and its install: a bright card of the accent with one large button (the plain
    // line with a small "Скачать" at its side was not even noticed)
    final offer =
        _step == _Step.available ||
        _step == _Step.downloading ||
        _step == _Step.ready ||
        _step == _Step.permission ||
        (_step == _Step.failed &&
            info != null &&
            _file == null &&
            i != null &&
            info.isNewerThan(i.code));
    if (offer && info != null) {
      final on = Palette.onAccent;
      String head;
      String sub;
      String? button;
      VoidCallback? action;
      switch (_step) {
        case _Step.downloading:
          head = 'Загрузка ${(_progress * 100).round()}%';
          sub = info.size == 0
              ? 'AVET ${info.version}'
              : '${_mb((info.size * _progress).round())} из ${_mb(info.size)}';
        case _Step.ready:
          head = 'Установите обновление';
          sub =
              'Откроется окно системы: нажмите в нём «Обновить» или «Установить»';
          button = 'Открыть установку снова';
          action = _install;
        case _Step.permission:
          head = _error.isEmpty
              ? 'Нужно разрешение'
              : 'Установка не запустилась';
          sub = _saved.isNotEmpty
              ? _saved
              : _error.isEmpty
              ? 'Разрешите AVET устанавливать приложения, вернитесь и нажмите кнопку ниже. Нет такой настройки (в машине): сохраните файл в «Загрузки»'
              : '$_error Сохраните файл в «Загрузки» и откройте вручную';
          button = 'Установить';
          action = _install;
        case _Step.failed:
          head = 'Не получилось скачать';
          sub = _error;
          button = 'Попробовать ещё раз';
          action = _download;
        default:
          head = 'Доступна версия ${info.version}';
          sub = [
            if (i != null && i.name.isNotEmpty) 'у вас ${i.name}',
            if (info.size > 0) _mb(info.size),
          ].join(' · ');
          button = 'Скачать и установить';
          action = _download;
      }
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(
          color: Palette.red,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Palette.red.withValues(alpha: .35),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: on.withValues(alpha: .18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _step == _Step.failed
                        ? Icons.refresh_rounded
                        : _step == _Step.ready || _step == _Step.permission
                        ? Icons.install_mobile_rounded
                        : Icons.system_update_rounded,
                    color: on,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        head,
                        style: mono(
                          context,
                          17,
                          weight: FontWeight.w800,
                          colour: on,
                          spacing: 0,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            sub,
                            style: mono(
                              context,
                              11.5,
                              colour: on.withValues(alpha: .85),
                              spacing: 0,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (_step == _Step.downloading)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress,
                    minHeight: 10,
                    color: on,
                    backgroundColor: on.withValues(alpha: .22),
                  ),
                ),
              ),
            if (_step == _Step.available && info.notes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  info.notes,
                  style: mono(
                    context,
                    12,
                    colour: on.withValues(alpha: .92),
                    spacing: 0,
                  ),
                ),
              ),
            if (button != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: action,
                    style: FilledButton.styleFrom(
                      backgroundColor: on,
                      foregroundColor: Palette.red,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      button,
                      style: mono(
                        context,
                        14,
                        weight: FontWeight.w800,
                        colour: Palette.red,
                        spacing: 0,
                      ),
                    ),
                  ),
                ),
              ),
            if (_step == _Step.permission)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton(
                    onPressed: _save,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: on,
                      side: BorderSide(color: on, width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'Сохранить файл в «Загрузки»',
                      style: mono(
                        context,
                        13,
                        weight: FontWeight.w800,
                        colour: on,
                        spacing: 0,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // nothing new, or looking: a quiet line with a clear button
    var line = i == null ? ' ' : 'Установлена версия ${i.name}';
    var lineColour = soft;
    IconData? mark;
    String? button;
    VoidCallback? action;
    switch (_step) {
      case _Step.checking:
        line = 'Проверяю обновления…';
      case _Step.latest:
        line = 'Установлена последняя версия ${i?.name ?? ''}';
        mark = Icons.check_circle_rounded;
        button = 'Проверить';
        action = _check;
      case _Step.none:
        line = 'Опубликованных версий пока нет';
        button = 'Проверить';
        action = _check;
      case _Step.failed:
        line = _error;
        lineColour = Palette.alert;
        mark = Icons.error_outline_rounded;
        button = 'Повторить';
        action = info == null ? _check : _download;
      default:
        button = 'Проверить';
        action = _check;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Обновление программы',
                style: mono(context, 13.5, weight: FontWeight.w700),
              ),
            ),
            if (_step == _Step.checking)
              const SizedBox(
                width: 18,
                height: 18,
                child: Padding(
                  padding: EdgeInsets.all(1),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (button != null)
              OutlinedButton(
                onPressed: action,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Palette.red,
                  side: BorderSide(color: Palette.red, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(
                  button,
                  style: mono(
                    context,
                    12.5,
                    weight: FontWeight.w800,
                    colour: Palette.red,
                    spacing: 0,
                  ),
                ),
              ),
          ],
        ),
        if (line.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (mark != null) ...[
                  Icon(
                    mark,
                    size: 16,
                    color: _step == _Step.failed ? Palette.alert : Palette.red,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    line,
                    style: mono(
                      context,
                      11.5,
                      colour: _step == _Step.latest ? ink : lineColour,
                      spacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static String _mb(int bytes) =>
      '${(bytes / 1048576).toStringAsFixed(1).replaceAll('.', ',')} МБ';
}

/// The offer the app makes by itself when the daily look found a newer build: what is new and the download, in a sheet.
class UpdateSheet extends StatelessWidget {
  const UpdateSheet({super.key, required this.info});

  final UpdateInfo info;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Вышла новая версия AVET',
            style: mono(context, 16, weight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          UpdateBlock(info: info),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Позже'),
            ),
          ),
        ],
      ),
    ),
  );
}
