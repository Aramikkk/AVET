import 'dart:async';

import 'package:avet/state/diag.dart';
import 'package:avet/ui/motion.dart';
import 'package:avet/ui/slow_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// The phone's tabs, kept alive like an indexed stack. They change in depth: the old tab fades and shrinks a little, the
/// new one comes up in its place. A sideways drag leads the change with the finger; let go past the middle, or with a
/// flick, and it goes on to that tab, otherwise it goes back. A tab chosen in the bar changes the same way.
class BranchSwiper extends StatefulWidget {
  const BranchSwiper({
    super.key,
    required this.index,
    required this.onGoto,
    required this.children,
    this.swipes = true,
    this.position,
  });

  final int index;
  final ValueChanged<int> onGoto;
  final List<Widget> children;

  /// sideways swipes between the tabs (off in super light)
  final bool swipes;

  /// continuous page index (0 .. children.length - 1), updated on every drag & settle frame so a dock can follow 1:1
  final ValueNotifier<double>? position;

  @override
  State<BranchSwiper> createState() => _BranchSwiperState();
}

class _BranchSwiperState extends State<BranchSwiper>
    with TickerProviderStateMixin {
  /// the change of tab: 0 the old one in place, 1 the new one in place
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  /// a drag let go short of the next tab, carried back by a spring from the finger's own speed
  late final _return = AnimationController.unbounded(vsync: this);
  late int _current;
  int? _previous;

  /// 1: the new tab comes in from the right, -1: from the left
  double _direction = 1;

  /// how far the finger has moved the tab, as a share of the width: below 0 towards the next tab
  double _drag = 0;

  /// where a drag let go: the change of tab it starts carries on from there
  double? _from;

  /// the change of tab is a swipe's own (it slides on from where the finger let go), not one asked for by the bar
  bool _swiping = false;

  /// the change of tab is a swipe's (the tabs slide sideways with the finger, as in most apps: they are pictures moved
  /// about, nothing to blend, the lightest motion there is) and not the bar's (the tabs change in depth)
  bool _bySwipe = false;

  /// The tab in front is drawn in a layer of its own from the moment a finger comes down (or a tab is chosen in the bar),
  /// before anything moves: the first frame of a fade (the layer made, the page drawn into it) took 30 ms, and the motion
  /// stood still for it and then jumped.
  bool _armed = false;

  void _disarm() {
    if (!_armed || !mounted) return;
    if (_previous != null || _drag != 0 || _return.isAnimating) return;
    setState(() => _armed = false);
  }

  double _raw = 0;
  double _swipeVelocity = 0;

  void _syncPosition() {
    final p = widget.position;
    if (p == null) return;
    final maxIdx = (widget.children.length - 1).toDouble();
    final rawPos = _previous != null
        ? _previous! + (_current - _previous!) * _slide.value
        : _current - _drag;
    final next = rawPos.clamp(0.0, maxIdx);
    if ((p.value - next).abs() <= 0.0004) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) p.value = next;
      });
    } else {
      p.value = next;
    }
  }

  @override
  void initState() {
    super.initState();
    // worked out now, not on first use: a `late` initialiser read first by the first change of tab saw the NEW tab
    // as the old one, and the first swipe on a cold start went the wrong way
    _current = widget.index;
    _slide.addListener(_syncPosition);
    _return.addListener(() {
      setState(() => _drag = _return.value);
      _syncPosition();
    });
    _syncPosition();
    _watchTimer = Timer.periodic(const Duration(seconds: 1), (_) => _watch());
    _return.addStatusListener((s) {
      if (s != AnimationStatus.completed) return;
      // the spring stops within a hair of its end, not on it: the tab is put exactly in place, or a drag of 0.0005
      // left it a still picture of itself (the home screen stood frozen, its ping half way through a roll)
      if (mounted) setState(() => _drag = 0);
      _syncPosition();
      _disarm();
    });
  }

  @override
  void didUpdateWidget(BranchSwiper old) {
    super.didUpdateWidget(old);
    final index = widget.index;
    if (index == _current) return;
    _direction = index > _current ? 1 : -1;
    if (_from == null) {
      // a tab chosen in the bar: in depth (fade and scale), from the start
      _stopDrive();
      _return.stop();
      _swiping = true;
      _bySwipe = false;
      _previous = _current;
      _current = index;
      _drag = 0;
      _slide.value = 0;
      _syncPosition();
      // one frame in place with the layer made and the new tab drawn, then the motion (see [_armed])
      _armed = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _previous == null) return;
        _drive(
          reduceMotionNow ? null : _Eased(0.32, Curves.easeOutCubic),
          _settled,
        );
      });
      return;
    }
    _swiping = true;
    _bySwipe = true;
    _previous = _current;
    _current = index;
    final from = _from ?? 0;
    _from = null;
    _drag = 0;
    _slide.value = from;
    _syncPosition();
    _drive(
      reduceMotionNow
          ? null
          // the rest of the way goes on at the finger's own speed and slows to rest (a spring sped up after the finger
          // was let go: the motion seemed to stand and then leap)
          : _GoesOn(from, _swipeVelocity),
      _settled,
    );
  }

  void _settled() {
    if (!mounted) return;
    setState(() {
      _previous = null;
      _swiping = false;
    });
    _syncPosition();
    _disarm();
  }

  Ticker? _ticker;
  double _virtual = 0;

  /// a finger is on the tabs (a drag under way)
  bool _finger = false;

  /// the fingers on the tabs, counted from the touches themselves (a drag's end can be missed: a page opened or the
  /// tabs built anew in the middle of one left [_finger] set for good, and the watch waited on it for ever while the
  /// home screen stood a still picture that took no touch)
  int _pointers = 0;
  DateTime _touchedAt = DateTime.now();

  /// when the motion of a change of tab last moved (see [_watch])
  DateTime _movedAt = DateTime.now();
  double _lastSlide = 0;
  Timer? _watchTimer;

  /// Something under way: a change of tab, a spring back, a finger. Only then is a tab a picture of itself.
  bool get _inMotion =>
      _previous != null ||
      _ticker != null ||
      _return.isAnimating ||
      _pointers > 0;

  void _lifted() {
    _pointers = (_pointers - 1).clamp(0, 20);
    _touchedAt = DateTime.now();
  }

  /// A change of tab that stands still is finished, a tab left a hair off its place is put in it: a motion's clock can be
  /// held (a page over the tabs, the app out of sight) and a change of tab left half way stayed a still picture of the
  /// home screen, its figures and its look of before (a dark map under light blocks), until the app was opened anew.
  void _watch() {
    if (!mounted) return;
    final now = DateTime.now();
    if (_slide.value != _lastSlide) {
      _lastSlide = _slide.value;
      _movedAt = now;
      return;
    }
    if (now.difference(_movedAt) < const Duration(seconds: 1)) return;
    // (a finger's lift can be missed as well: five seconds with no touch at all, none is down)
    if (_pointers > 0 &&
        now.difference(_touchedAt) > const Duration(seconds: 5)) {
      diag(
        'tabs: $_pointers finger(s) counted but no touch for 5 s, none taken',
      );
      _pointers = 0;
    }
    // (no finger left on the tabs: a drag whose end was missed is over)
    if (_pointers == 0 && _finger) {
      diag('tabs: a drag without its end, ended');
      _released(DragEndDetails());
    }
    if (_previous != null && _pointers == 0) {
      diag('tabs: a change to tab $_current stood still, finished');
      _stopDrive();
      _slide.value = 1;
      _settled();
    } else if (_previous == null &&
        _pointers == 0 &&
        // (a swipe just let go is on its way: its change of tab comes with the next frame, and this clock can tick
        // before it, which was logged as a tab left off its place)
        now.difference(_touchedAt) >= const Duration(seconds: 1) &&
        !_return.isAnimating &&
        _drag != 0) {
      diag(
        'tabs: tab $_current left ${_drag.toStringAsFixed(4)} off its place, put back',
      );
      setState(() => _drag = 0);
      _syncPosition();
      _disarm();
    }
    // (and the tab in front is the one the bar shows)
    if (!_inMotion && _current != widget.index) {
      diag(
        'tabs: tab $_current in front, the bar shows ${widget.index}: set right',
      );
      setState(() => _current = widget.index);
      _syncPosition();
    }
  }

  Duration _last = Duration.zero;

  /// Runs the change of tab along [sim] (to 1) on a clock that never jumps: a frame that came late (a heavy one) moves
  /// the motion on by one frame's time at most, so a slow frame slows it a little instead of making it stand and then
  /// leap. Null: at once.
  void _drive(Simulation? sim, VoidCallback done) {
    _stopDrive();
    if (sim == null) {
      _slide.value = 1;
      done();
      return;
    }
    _virtual = 0;
    _last = Duration.zero;
    _ticker = createTicker((elapsed) {
      final step = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 60);
      _last = elapsed;
      _virtual += step;
      final done0 = sim.isDone(_virtual);
      _slide.value = done0 ? 1 : sim.x(_virtual).clamp(0.0, 1.0);
      if (done0) {
        _stopDrive();
        done();
      }
    })..start();
  }

  void _stopDrive() {
    _ticker?.dispose();
    _ticker = null;
  }

  @override
  void dispose() {
    _watchTimer?.cancel();
    _stopDrive();
    _slide.dispose();
    _return.dispose();
    super.dispose();
  }

  int? _neighbour(double drag) {
    if (drag == 0) return null;
    final next = _current + (drag < 0 ? 1 : -1);
    return next < 0 || next > widget.children.length - 1 ? null : next;
  }

  /// The finger comes down while a change of tab is still on its way (a swipe, one after another): the page that is
  /// coming takes the finger from where it is now, nothing waits for the motion to end and nothing jumps.
  void _takeOver() {
    if (_previous == null) return;
    _stopDrive();
    _drag = _swiping ? (_direction * (1 - _slide.value)).clamp(-1.0, 1.0) : 0;
    _previous = null;
    _swiping = false;
  }

  void _dragStarted(DragStartDetails details) {
    _finger = true;
    _return.stop();
    if (_previous != null) setState(_takeOver);
    _raw = _drag;
    // (no layer to make ready: a swipe slides, nothing fades)
  }

  void _dragged(DragUpdateDetails details) {
    if (_previous != null) setState(_takeOver);
    _return.stop();
    final width = context.size?.width ?? 1;
    _raw += (details.primaryDelta ?? 0) / width;
    // no tab that way: it gives, more and more slowly, and never stops dead
    final shown = _neighbour(_raw) == null
        ? rubberBand(_raw, 1, constant: .35)
        : _raw;
    setState(() => _drag = shown.clamp(-1.0, 1.0));
    _syncPosition();
  }

  /// let go: where the flick would come to rest decides (the nearer of this tab and the next), and what follows
  /// carries on from the finger's own speed
  void _released(DragEndDetails details) {
    _finger = false;
    if (_previous != null || _drag == 0) {
      _disarm();
      return;
    }
    final width = context.size?.width ?? 1;
    final velocity = details.primaryVelocity ?? 0;
    final next = _neighbour(_raw);
    final rest = _raw + projectedTravel(velocity) / width;
    // A short swipe is enough: the finger went a sixth of the width, or would come to rest a quarter of the way over, or
    // left with some speed (the pages asked for half the way or a quick flick, and a short calm swipe slid back as if it
    // had not been seen). A finger that is going back when it lifts has changed its mind.
    final speed = velocity / width;
    final onward = (velocity < 0) == (_raw < 0);
    final back = !onward && speed.abs() > .3;
    final commit =
        next != null &&
        !back &&
        (_raw.abs() > .16 ||
            (onward && (rest.abs() > .25 || speed.abs() > .35)));
    if (commit) {
      _from = _drag.abs();
      _swipeVelocity = velocity.abs() / width;
      if (hapticsNow) unawaited(HapticFeedback.selectionClick());
      widget.onGoto(next);
    } else if (reduceMotionNow) {
      setState(() => _drag = 0);
      _syncPosition();
    } else {
      _return.animateWith(
        SpringSimulation(fluidSpring(damping: .9), _drag, 0, velocity / width),
      );
    }
    _raw = 0;
  }

  /// A page at [x] (0 in place, 1 a whole step away on either side) in depth: no sideways move, the old page goes in
  /// the first half (it fades and shrinks a little), the new one comes in the second.
  Widget _moved(double x, Widget child) {
    // (always the same wrapping, at rest too: a tab taken out of it or put into it was built anew)
    final a = x.abs().clamp(0.0, 1.0);
    // the two pages overlap a little in the middle (each is seen up to .6 of the way): with no overlap there was a moment
    // when neither was seen, and the motion looked as if it stood still there
    // a swipe, or a finger dragging: the tabs slide sideways side by side
    final slide = _previous == null ? _drag != 0 : _bySwipe;
    final opacity = slide ? 1.0 : ((.6 - a) / .6).clamp(0.0, 1.0);
    return Opacity(
      // (armed for the bar's fade: a layer of its own already, see [_armed])
      opacity: !slide && _armed && opacity == 1 ? .999 : opacity,
      child: Transform.scale(
        scale: slide ? 1 : 1 - .06 * a,
        child: FractionalTranslation(
          translation: Offset(slide ? x : 0, 0),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final neighbour = _previous == null ? _neighbour(_drag) : null;
    // every tab in the same wrapping, only its place and state changing: a tab that came into sight was rebuilt
    // in a new wrapping and stayed blank for the first frames of a drag
    // the tab that goes away: the one under the finger while it drags, the one left behind while the change settles
    final sliding = _previous == null ? _drag != 0 : _bySwipe;
    Widget tab(int i, {double x = 0, bool shown = false, bool live = false}) {
      // (a layer of its own for the page: while it slides it is a picture that is moved, not drawn again)
      final content = RepaintBoundary(child: widget.children[i]);
      final freezeTab =
          _inMotion &&
          (sliding
              ? x != 0
              : (_previous != null &&
                    (i == _previous || (i == _current && _slide.value > 0))));
      return Offstage(
        // (each tab keeps its own element whatever its place in the stack: the stack is reordered when the tab in
        // front changes, and without a key a tab took over another's state, its picture too)
        key: ValueKey(i),
        offstage: !shown,
        child: _moved(
          x,
          IgnorePointer(
            ignoring: !live,
            // a tab coming into sight runs its own motions already (its figures and charts): held still until the
            // finger was let go, they all started at once then, and the page seemed to leap
            // the tab going away is a picture of itself while it fades (it was fully seen when the motion began, so
            // the picture is right); the incoming tab stays live for frame 0 so TickerMode rebuilds it, then freezes
            // once _slide.value > 0 so fade+scale composits a single GPU texture instead of re-rasterizing per frame
            // (sliding, both tabs are fully seen: both are pictures while they move, the swipe moves two images
            // and draws nothing)
            child: Frozen(
              frozen: freezeTab,
              child: TickerMode(enabled: live || shown, child: content),
            ),
          ),
        ),
      );
    }

    List<Widget> stack(double t) {
      // (index, place, shown, live)
      final pages = <(int, double, bool, bool)>[];
      for (var i = 0; i < widget.children.length; i++) {
        if (i == _current) {
          final x = _previous == null ? _drag : _direction * (1 - t);
          pages.add((i, x, true, true));
        } else if (i == _previous) {
          pages.add((i, -_direction * t, true, false));
        } else if (i == neighbour) {
          final x = _drag + (_drag < 0 ? 1 : -1);
          pages.add((i, x, true, false));
        } else {
          pages.add((i, 0, false, false));
        }
      }
      // the page in use lies on top (it takes the touches)
      final order = [...pages.where((p) => !p.$4), ...pages.where((p) => p.$4)];
      return [
        for (final p in order) tab(p.$1, x: p.$2, shown: p.$3, live: p.$4),
      ];
    }

    final pages = ClipRect(
      // the pages slide sideways: only the sides are cut (the shadows of the blocks reach past the top and the bottom)
      clipper: const _SideClip(),
      child: AnimatedBuilder(
        animation: _slide,
        builder: (context, _) {
          // (the sheets behind stand still while the pages move)
          if (_ticker != null || _return.isAnimating || _drag != 0) {
            SlowClock.hold();
          }
          return Stack(children: stack(_slide.value));
        },
      ),
    );
    if (!widget.swipes) return pages;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        _pointers++;
        _touchedAt = DateTime.now();
      },
      onPointerMove: (_) => _touchedAt = DateTime.now(),
      onPointerUp: (_) => _lifted(),
      onPointerCancel: (_) => _lifted(),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: _dragStarted,
        onHorizontalDragUpdate: _dragged,
        onHorizontalDragEnd: _released,
        onHorizontalDragCancel: () => _released(DragEndDetails()),
        child: pages,
      ),
    );
  }
}

/// Cuts at the left and the right edge only.
class _SideClip extends CustomClipper<Rect> {
  const _SideClip();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -200, size.width, size.height + 200);

  @override
  bool shouldReclip(_SideClip old) => false;
}

/// A plain eased motion from 0 to 1 over [seconds], as a simulation (for the clock that does not jump).
class _Eased extends Simulation {
  _Eased(this.seconds, this.curve);

  final double seconds;
  final Curve curve;

  @override
  double x(double time) => curve.transform((time / seconds).clamp(0.0, 1.0));

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => time >= seconds;
}

/// The rest of a change of tab after the finger is let go: it starts at the finger's own speed [speed] (widths a second)
/// and slows evenly to rest at 1. A slow finger is helped a little (at most half a second), a fast one is not outrun.
class _GoesOn extends Simulation {
  _GoesOn(this.from, double speed)
    : seconds = speed <= 0
          ? .4
          : (2 * (1 - from) / speed).clamp(.16, .5).toDouble();

  final double from;
  final double seconds;

  @override
  double x(double time) {
    final p = (time / seconds).clamp(0.0, 1.0);
    return from + (1 - from) * (1 - (1 - p) * (1 - p));
  }

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => time >= seconds;
}
