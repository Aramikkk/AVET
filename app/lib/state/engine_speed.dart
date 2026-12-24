part of 'engine.dart';

/// Speed-test and line-stability methods extracted from [Engine] for readability.
extension EngineSpeed on Engine {
  /// The speed is measured again when the line got much worse: the ping of the last half minute twice the usual and a
  /// hundred ms more, or a fifth of the probes lost; not more often than every ten minutes.
  void _speedIfWorse() {
    // (not on mobile data: its line gets worse and better all day, and each test is traffic paid for)
    if (!_state.on ||
        !_foreground ||
        _state.network == 'mobile' ||
        _state.rules.superLight ||
        Engine.speed.value.running ||
        _lineUnsteady ||
        DateTime.now().difference(_networkChangedAt) <
            const Duration(seconds: 30)) {
      return;
    }
    final last = _state.pings.length > 10
        ? _state.pings.sublist(_state.pings.length - 10)
        : _state.pings;
    if (last.length < 10) return;
    final answered = last.whereType<int>().toList();
    final lost = last.length - answered.length;
    if (answered.isEmpty) return;
    final avg = answered.reduce((a, b) => a + b) / answered.length;
    final base = _speedBase;
    if (base == null) {
      if (lost > 0 || avg > 600) return;
      _speedBase = avg;
      return;
    }
    final worse = (avg > base * 2 && avg - base > 100) || lost >= 2;
    if (!worse) {
      // (the usual follows a better line slowly, a worse one not at all)
      if (avg < base) _speedBase = base * .9 + avg * .1;
      return;
    }
    if (DateTime.now().difference(_speedAt) < const Duration(minutes: 10)) {
      return;
    }
    diag(
      'speed: the line got worse (avg=${avg.round()} ms, usual=${base.round()} ms, lost=$lost/${last.length}), measured again',
    );
    unawaited(_measureWhenSteady());
  }

  /// measures the speed once the tunnel and Auto's initial 10s server test round have settled
  void _speedSoon() => _speedLater(const Duration(seconds: 16));

  /// One measurement waiting at a time: a later reason (Auto moved to another country just after the start, the network
  /// changed again) puts the waiting one off instead of adding a second, so a start does not measure twice in a row.
  void _speedLater(Duration after) {
    _speedTimer?.cancel();
    _speedTimer = Timer(after, () {
      if (_state.on && !_state.rules.superLight) unawaited(_measureWhenSteady());
    });
  }

  /// Whether the line is in a state to be measured: a server is being changed or sought (the bolt, Auto's look after a
  /// silent server), there is no network, or the last answers are lost or very slow. Measured then, the figure was the
  /// bad moment's, and the test ran while Auto was looking for a better server.
  bool get _lineUnsteady {
    if (_state.offline || Engine.bestRunning.value || _carrying) return true;
    if (_lostInRow > 0) return true;
    if (DateTime.now().difference(_rescuedAt) < const Duration(seconds: 45)) {
      return true;
    }
    // (just started: let Auto finish its initial 10s probe round so the first speed test isn't aborted mid-flight)
    if (_state.since != null &&
        DateTime.now().difference(_state.since!) < const Duration(seconds: 14) &&
        _state.pings.length < 2) {
      return true;
    }
    // (the server was changed just now: the choice is settling)
    if (DateTime.now().difference(_serverChangedAt) <
        const Duration(seconds: 12)) {
      return true;
    }
    final last = _state.pings.length > 3
        ? _state.pings.sublist(_state.pings.length - 3)
        : _state.pings;
    if (last.isNotEmpty && last.every((p) => p == null)) return true;
    final answered = last.whereType<int>().toList();
    if (answered.length >= 2 &&
        answered.reduce((a, b) => a + b) / answered.length > 1500) {
      return true;
    }
    return false;
  }

  /// The automatic measurement, when the line is steady; else tried again in twenty seconds (six times at most).
  Future<void> _measureWhenSteady() async {
    if (!_foreground) {
      _speedOwed = true;
      return;
    }
    final now = DateTime.now();
    // (not more often than every ninety seconds, and not while the host's limit is being waited out: the tests asked
    // every half minute were refused with 429 and showed no speed at all)
    if (now.isBefore(_speedCoolUntil) ||
        now.difference(_speedStartedAt) < const Duration(seconds: 90)) {
      return;
    }
    if (_lineUnsteady && _speedWaits < 6) {
      _speedWaits++;
      _speedLater(const Duration(seconds: 20));
      return;
    }
    _speedWaits = 0;
    await measureSpeed();
  }

  /// Measures the speed through the tunnel: a download and an upload to Cloudflare's speed test, six seconds at most
  /// each (some 15 and 5 MB); nothing of the user is sent.
  /// [manual]: asked for by a tap. The full test then, not cut by volume, and its figures as measured (the automatic
  /// one stops at 15 MB each way, to spare the traffic).
  Future<void> measureSpeed({bool manual = false}) async {
    if (Engine.speed.value.running || !_state.on) return;
    final before = Engine.speed.value;
    Engine.speed.value = (
      down: before.down,
      up: before.up,
      direct: before.direct,
      at: before.at,
      running: true,
    );
    // (the ping and the services are not measured meanwhile: they would share the line with the test)
    _speedLimited = false;
    _speedStartedAt = DateTime.now();
    double? direct;
    double? down;
    double? up;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..findProxy = ((_) => 'DIRECT');
    _speedCancelled = false;
    _speedClient = client;
    try {
      // download: four seconds of 25 MB over two connections at once, counted as the direct one is
      // (from the answer on, the first half second left out: the connection speeding up)
      try {
        final sharedWatch = Stopwatch();
        var totalBytes = 0;
        var windowStartUs = 0;
        var windowBaseBytes = 0;
        var windowEndUs = 0;
        final stopAll = Completer<void>();
        void finishWindow() {
          if (sharedWatch.isRunning && windowEndUs == 0) {
            windowEndUs = sharedWatch.elapsedMicroseconds;
          }
          if (!stopAll.isCompleted) stopAll.complete();
        }

        final targetBytes = manual ? 50000000 : 25000000;
        Future<int?> stream() async {
          try {
            final req = await client.getUrl(
              Uri.parse(
                'https://speed.cloudflare.com/__down?bytes=$targetBytes',
              ),
            );
            final res = await req.close().timeout(const Duration(seconds: 8));
            if (res.statusCode != 200) {
              await res.drain<void>().catchError((_) {});
              return res.statusCode;
            }
            if (!sharedWatch.isRunning) sharedWatch.start();
            final localDone = Completer<void>();
            void stopLocal() {
              if (!localDone.isCompleted) localDone.complete();
            }

            final sub = res.listen(
              (chunk) {
                if (stopAll.isCompleted) {
                  stopLocal();
                  return;
                }
                totalBytes += chunk.length;
                final us = sharedWatch.elapsedMicroseconds;
                // Shared warmup across all streams so staggered handshakes never double-count throughput
                if (windowStartUs == 0 &&
                    (us > 500000 || (!manual && totalBytes > 3000000))) {
                  windowStartUs = us;
                  windowBaseBytes = totalBytes;
                }
                if (us >= 4000000 || (!manual && totalBytes >= Engine._speedBytes)) {
                  finishWindow();
                  stopLocal();
                }
              },
              onError: (_) => stopLocal(),
              onDone: stopLocal,
            );
            await Future.any([
              localDone.future,
              stopAll.future,
              Future<void>.delayed(const Duration(milliseconds: 4200)),
            ]);
            await sub.cancel();
            return 200;
          } catch (_) {
            return null;
          }
        }

        final statuses = (await Future.wait([
          for (var i = 0; i < 2; i++) stream(),
        ])).whereType<int>().toList();
        if (sharedWatch.isRunning) {
          if (windowEndUs == 0) windowEndUs = sharedWatch.elapsedMicroseconds;
          sharedWatch.stop();
        }
        final got = windowStartUs > 0
            ? (totalBytes - windowBaseBytes)
            : totalBytes;
        final s = (windowEndUs - windowStartUs) / 1e6;
        if (got > 100000 && s > 0) down = got * 8 / s / 1e6;
        if (down == null) {
          diag(
            'speed: download ${statuses.isEmpty ? 'failed' : statuses.first}, $got bytes',
          );
          // (Cloudflare limits a test asked often: 429; rested for five minutes, not asked again every half minute, and
          // not taken for a server that carries nothing)
          if (statuses.any((st) => st == 429)) {
            _speedLimited = true;
            _speedCoolUntil = DateTime.now().add(const Duration(minutes: 5));
          }
        }
      } catch (e) {
        diag('speed: download failed ${e.runtimeType}');
      }
      // Upload: use a fresh dedicated HttpClient (never reusing the download client whose streams were just cancelled
      // mid-flight, which triggered SocketException on LTE). Retry the 256 KB probe once, and fall back to the probe
      // result if the larger second pass drops.
      HttpClient newUpClient() => HttpClient()
        ..connectionTimeout = const Duration(seconds: 6)
        ..idleTimeout = const Duration(seconds: 6)
        ..findProxy = ((_) => 'DIRECT');
      HttpClient? upClient;
      try {
        Future<double> post(HttpClient hc, int size) async {
          final watch = Stopwatch()..start();
          final req = await hc.postUrl(
            Uri.parse('https://speed.cloudflare.com/__up'),
          );
          req.headers.contentType = ContentType('application', 'octet-stream');
          req.contentLength = size;
          req.add(List<int>.filled(size, 0x61));
          final res = await req.close().timeout(const Duration(seconds: 12));
          await res.drain<void>();
          return watch.elapsedMicroseconds / 1e6;
        }

        const probe = 256 * 1024;
        upClient = newUpClient();
        _speedClient = upClient;
        double first;
        try {
          first = await post(upClient, probe);
        } on SocketException {
          if (_speedCancelled) rethrow;
          upClient.close(force: true);
          upClient = newUpClient();
          _speedClient = upClient;
          first = await post(upClient, probe);
        }
        final rough = probe / first; // bytes a second
        final probeMbit = probe * 8 / first / 1e6;
        // (the first one also opens the connection, so it reads slow: the second, on the same connection, is what counts,
        // unless the line is so slow that the first one already took four seconds)
        if (first > 4) {
          up = probeMbit;
        } else {
          final mobile = _state.network == 'mobile';
          final size = (rough * (mobile ? 4 : 8))
              .clamp(
                probe * 1.0,
                (mobile ? 2.0 : (manual ? 12.0 : 4.0)) * 1024 * 1024,
              )
              .round();
          try {
            final s = await post(upClient, size);
            up = s > 0 ? (size * 8 / s / 1e6) : probeMbit;
            diag(
              'speed: upload ${(first * 1000).round()} ms for 256 KB, then ${(s * 1000).round()} ms for ${(size / 1024).round()} KB',
            );
          } catch (e) {
            if (!_speedCancelled) {
              up = probeMbit;
              diag(
                'speed: upload second pass failed (${e.runtimeType}), using 256 KB probe',
              );
            }
          }
        }
      } catch (e) {
        if (!_speedCancelled) diag('speed: upload failed ${e.runtimeType}');
      } finally {
        upClient?.close(force: true);
        if (identical(_speedClient, upClient)) _speedClient = null;
      }
    } finally {
      client.close(force: true);
      _speedClient = null;
      if (_speedCancelled) {
        // (the server changed while it ran: no result, no direct test, no verdict on the server; tried again soon)
        _speedCancelled = false;
        diag('speed: stopped, the server changed');
        // (in Superlight nothing from before the change of server is brought back)
        final keep = !_state.rules.superLight;
        Engine.speed.value = (
          down: keep ? before.down : null,
          up: keep ? before.up : null,
          direct: keep ? before.direct : null,
          at: keep ? before.at : null,
          running: false,
        );
        _speedBase = null;
        // (the ninety seconds between two tests do not count for one that was stopped)
        _speedStartedAt = DateTime.fromMillisecondsSinceEpoch(0);
        _speedLater(const Duration(seconds: 15));
        // ignore: control_flow_in_finally
        return;
      }
      // the same download past the VPN, by the phone's own network (the service binds it to that network)
      try {
        direct = (await _vpn.invokeMethod<num>('speedDirect', {
          'full': manual,
          'minMbit': down,
        }))?.toDouble();
      } catch (_) {}
      diag(
        'speed: down ${down?.toStringAsFixed(1)} up ${up?.toStringAsFixed(1)} direct ${direct?.toStringAsFixed(1)} Mbit/s',
      );
      // What goes through the VPN goes over the same physical line: the line cannot be slower than what the tunnel just
      // carried over it (even on a manual test, a direct mirror throttled per-IP cannot mean the physical radio carried
      // less than the encrypted tunnel running inside it).
      if (down != null && direct != null && direct < down) {
        direct = down;
      }
      // nothing came through the VPN while the phone's own network works: the server is checked at once (the pings
      // still passed, and the stall watch saw no stuck connections of other apps)
      if (down == null && direct != null && direct > 0 && !_speedLimited) {
        diag(
          'carry: the speed test got nothing through ${_state.current}, checking 100 KB',
        );
        Timer(const Duration(seconds: 1), () => unawaited(_checkCarries()));
      }
      Engine.speed.value = (
        down: down ?? before.down,
        up: up ?? before.up,
        direct: direct ?? before.direct,
        at: down != null || up != null ? DateTime.now() : before.at,
        running: false,
      );
      _speedBase = null;
      _speedAt = DateTime.now();
      if (down == null && up == null) {
        toast('Скорость не замерилась: сервер не ответил');
      }
    }
  }
}
