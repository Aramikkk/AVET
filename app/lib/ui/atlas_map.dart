import 'dart:convert';
import 'dart:math' as math;

import 'package:avet/ui/motion.dart';
import 'package:avet/ui/pixel_flag.dart';
import 'package:avet/ui/widgets.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The outlines of the countries (Natural Earth, 1:110m, public domain), each with the point its name stands at; in
/// Mercator's plane, in degrees (x: the longitude, y: down from the equator).
class WorldShapes {
  WorldShapes._(this.paths, this.points);

  final Map<String, Path> paths;
  final Map<String, Offset> points;

  static WorldShapes? ready;
  static Future<WorldShapes>? _loading;

  /// the countries too small for the map's scale: only their point
  static const _small = {
    'SG': Offset(103.8, 1.35),
    'HK': Offset(114.2, 22.3),
    'MV': Offset(73.5, 4.2),
    'LU': Offset(6.1, 49.8),
    'MT': Offset(14.4, 35.9),
    'MC': Offset(7.4, 43.7),
    'BH': Offset(50.6, 26.0),
    // the servers named for Europe as a whole
    'EU': Offset(10, 50),
  };

  static Offset project(double lon, double lat) {
    final l = lat.clamp(-80.0, 84.0) * math.pi / 180;
    return Offset(
      lon,
      -math.log(math.tan(math.pi / 4 + l / 2)) * 180 / math.pi,
    );
  }

  static Future<WorldShapes> load() => _loading ??= () async {
    final raw =
        jsonDecode(await rootBundle.loadString('assets/world.json'))
            as Map<String, dynamic>;
    final paths = <String, Path>{};
    final points = <String, Offset>{};
    raw.forEach((code, v) {
      final m = v as Map<String, dynamic>;
      final c = (m['c'] as List).cast<num>();
      points[code] = project(c[0].toDouble(), c[1].toDouble());
      final path = Path();
      final apart = Path();
      for (final ring in (m['p'] as List)) {
        final r = (ring as List).cast<num>();
        // (Russia's piece west of Lithuania, Kaliningrad, is drawn but not lit with the rest: it drew the eye)
        var west = code == 'RU';
        for (var i = 0; west && i < r.length; i += 2) {
          if (r[i] > 25 || r[i] < 15) west = false;
        }
        if (west) {
          for (var i = 0; i + 1 < r.length; i += 2) {
            final p = project(r[i].toDouble(), r[i + 1].toDouble());
            i == 0 ? apart.moveTo(p.dx, p.dy) : apart.lineTo(p.dx, p.dy);
          }
          apart.close();
          continue;
        }
        for (var i = 0; i + 1 < r.length; i += 2) {
          final p = project(r[i].toDouble(), r[i + 1].toDouble());
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        path.close();
      }
      paths[code] = path;
      if (code == 'RU') paths['RU-39'] = apart;
    });
    _small.forEach((k, v) => points.putIfAbsent(k, () => project(v.dx, v.dy)));
    return ready = WorldShapes._(paths, points);
  }();

  Offset? point(String code) => points[code];
}

/// The map of Atlas's header: the countries' outlines, the phone's country and the server's lit, an arc between them.
/// When the server's country changes, the old arc fades, the map glides to frame the new pair and the new arc is
/// drawn from the phone to the server.
class AtlasMap extends StatefulWidget {
  const AtlasMap({
    super.key,
    required this.home,
    this.homeAt,
    this.homeFlag,
    this.homeLabel,
    this.onHomeTap,
    this.bridge = false,
    this.bridgePlace,
    this.bridgeCity,
    this.topReserve = 0,
    this.bottomReserve = 0,
    required this.server,
    required this.serverFlag,
    required this.serverTitle,
    required this.live,
    required this.colour,
    required this.glow,
    required this.frame,
  });

  /// the two-letter codes of the phone's country and the server's ('' when not known)
  final String home;

  /// where the phone is (longitude, latitude), when known: the point "Вы" goes there instead of its country's middle
  final Offset? homeAt;

  /// the phone's country's flag and its city (or the country) on the chip at the point; none: "Вы"
  final String? homeFlag;
  final String? homeLabel;

  /// a tap on the user's own chip (their city is chosen by hand there)
  final VoidCallback? onHomeTap;

  /// the server is a whitelist one: the way goes by a bridge in Russia (Moscow) first, the plain internet up to it and
  /// the VPN from it on
  final bool bridge;

  /// where the bridge stands (longitude, latitude) and its city, when known; else Moscow
  final Offset? bridgePlace;
  final String? bridgeCity;

  /// the height at the top that the page's own line (the subscriptions) takes: no name is put there
  final double topReserve;

  /// the height at the foot that the page's mark (the logo) takes: no name is put there either
  final double bottomReserve;

  static final _moscow = WorldShapes.project(37.62, 55.75);

  Offset get bridgeAt => bridgePlace == null
      ? _moscow
      : WorldShapes.project(bridgePlace!.dx, bridgePlace!.dy);
  final String server;
  final String? serverFlag;
  final String? serverTitle;
  final bool live;
  final Color colour;
  final Color glow;

  /// where in the widget the pair is framed (the rest of the map shows around it)
  final EdgeInsets frame;

  @override
  State<AtlasMap> createState() => _AtlasMapState();
}

class _AtlasMapState extends State<AtlasMap> with TickerProviderStateMixin {
  WorldShapes? _world = WorldShapes.ready;
  late final _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  late final _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );

  /// the camera: the world point in the middle and the pixels per degree; from where it glides
  Offset? _centre;
  double? _scale;
  Offset _fromCentre = Offset.zero;
  double _fromScale = 1;
  Offset _toCentre = Offset.zero;
  double _toScale = 1;
  Size _size = Size.zero;

  /// the pair framed before the change (its arc fades as the map moves)
  (String, String)? _old;

  @override
  void initState() {
    super.initState();
    if (_world == null) {
      WorldShapes.load().then((w) {
        // (the camera set as soon as the shapes are in: it was set only on a new size or server, and a page laid out
        // before the shapes came, as when the screen opens again over a running VPN, kept an empty map)
        if (!mounted) return;
        setState(() {
          _world = w;
          _aim(animate: false);
        });
      });
    }
    _glide.addListener(() {
      final t = Curves.easeInOutCubic.transform(_glide.value);
      setState(() {
        _centre = Offset.lerp(_fromCentre, _toCentre, t);
        _scale = _fromScale * math.pow(_toScale / _fromScale, t);
      });
    });
    _draw.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _glide.dispose();
    _draw.dispose();
    super.dispose();
  }

  String get _home => widget.home.isEmpty ? 'RU' : widget.home;

  /// the phone's point: its city when known, else its country's middle (Moscow when not even the country is)
  Offset _homePoint(WorldShapes w) {
    final at = widget.homeAt;
    if (at != null) return WorldShapes.project(at.dx, at.dy);
    return w.point(_home) ?? WorldShapes.project(37.6, 55.7);
  }

  @override
  void didUpdateWidget(AtlasMap old) {
    super.didUpdateWidget(old);
    if (old.server != widget.server ||
        old.bridge != widget.bridge ||
        old.bridgePlace != widget.bridgePlace ||
        old.home != widget.home ||
        old.homeAt != widget.homeAt) {
      _old = (old.home.isEmpty ? 'RU' : old.home, old.server);
      _aim(animate: true);
    }
  }

  /// frames the pair (or the one country) in [widget.frame]; glides there when [animate]
  void _aim({required bool animate}) {
    final w = _world;
    if (w == null || _size.isEmpty) return;
    var a = _homePoint(w);
    final b = w.point(widget.server) ?? a;
    // (with a bridge the frame holds it too: the side of the phone reaches to whichever is farther from the server)
    if (widget.bridge && (widget.bridgeAt - b).distance > (a - b).distance) {
      a = widget.bridgeAt;
    }
    // both points always in the frame, close in, the middle leaning a little toward the server's country
    final mid = Offset.lerp(a, b, .58)!;
    final halfW = math.max(
      7.0,
      math.max((a.dx - mid.dx).abs(), (b.dx - mid.dx).abs()) + 2.5,
    );
    final halfH = math.max(
      4.5,
      math.max((a.dy - mid.dy).abs(), (b.dy - mid.dy).abs()) + 2.5,
    );
    final f = widget.frame.deflateRect(Offset.zero & _size);
    final scale = math
        .min(f.width / 2 / halfW, f.height / 2 / halfH)
        .clamp(2.0, 60.0);
    // the frame's middle in the widget is where that middle goes
    final centre = mid - (f.center - _size.center(Offset.zero)) / scale;
    if (!animate || _centre == null || reduceMotionNow) {
      _centre = centre;
      _scale = scale;
      _draw.value = 1;
      _old = null;
      return;
    }
    _fromCentre = _centre!;
    _fromScale = _scale!;
    _toCentre = centre;
    _toScale = scale;
    _glide.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      _old = null;
      _draw.forward(from: 0);
    });
    _draw.value = 0;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      if (size != _size || (_centre == null && _world != null)) {
        _size = size;
        _aim(animate: false);
      }
      final w = _world;
      if (w == null || _centre == null) return const SizedBox.expand();
      final scale = _scale!;
      Offset toScreen(Offset p) =>
          (p - _centre!) * scale + size.center(Offset.zero);
      final home = _homePoint(w);
      final server = w.point(widget.server) ?? home;
      final old = _old;
      final pin = toScreen(server);
      final you = toScreen(home);
      final same = (pin - you).distance < 12;
      final drawn = Curves.easeOutCubic.transform(_draw.value);
      // --- where the three names stand: each under its point (or above it, or aside) so that none runs into another,
      // into the edge or out of the map; and as wide as its words (a long name was cut to 96 pixels: "LTE-Антиглушил…")
      final nameStyle = mono(
        context,
        10.5,
        weight: FontWeight.w800,
        colour: const Color(0xFF14161C),
        spacing: 0,
      );
      final maxText = size.width * .62;
      double textW(String s) => (TextPainter(
        text: TextSpan(text: s, style: nameStyle),
        maxLines: 1,
        textDirection: TextDirection.ltr,
      )..layout()).width.clamp(0.0, maxText);
      const nameH = 24.0;
      const margin = 12.0;
      final taken = <Rect>[];
      Rect place(Offset at, double w) {
        final x = (at.dx - 14)
            .clamp(margin, math.max(margin, size.width - margin - w))
            .toDouble();
        // (never out of the map's width: a name beside its point at the left edge stood half outside)
        Rect box(double left, double top) => Rect.fromLTWH(
          left
              .clamp(margin, math.max(margin, size.width - margin - w))
              .toDouble(),
          top,
          w,
          nameH,
        );
        // the places to try, the best first: under the point, under it but ending at it, above, above ending at it, at the
        // right edge and at the left edge under it, then farther under and farther above; the first free one is taken, and
        // when none is (a crowd on a small map) the one that overlaps the others least
        final base = at.dy + 16;
        final end = (at.dx + 14 - w)
            .clamp(margin, math.max(margin, size.width - margin - w))
            .toDouble();
        final right = size.width - margin - w;
        final tries = <Rect>[
          box(x, base),
          box(end, base),
          box(x, at.dy - 16 - nameH),
          box(end, at.dy - 16 - nameH),
          // beside the point (on the line, but next to its own dot rather than at the far edge)
          box(at.dx - 16 - w, at.dy - nameH / 2 + 12),
          box(at.dx + 16, at.dy - nameH / 2 + 12),
          box(right, base),
          box(margin, base),
          box(x, base + nameH + 8),
          box(end, base + nameH + 8),
          box(x, at.dy - 16 - 2 * nameH - 8),
          box(end, at.dy - 16 - 2 * nameH - 8),
        ];
        // how far a place is outside the room the names have (under the header, over the deck): on a low map (a wide and
        // short screen) no place may be inside, and the one that is the least outside and overlaps least is taken
        double outside(Rect r) {
          final top = math.max(6, widget.topReserve);
          final bottom = size.height - math.max(6, widget.bottomReserve);
          return math.max(0, top - r.top) + math.max(0, r.bottom - bottom);
        }

        // how much a place costs: a real overlap with another name most, a squeeze (less than a little air between them)
        // a little, the distance from its own point (a name at the far edge of the map is worse than one a bit close to
        // another), and the place in the list above
        double cost(Rect r, int index) {
          var overlap = 0.0;
          var squeeze = 0.0;
          for (final o in taken) {
            final hard = o.intersect(r);
            if (hard.width > 0 && hard.height > 0) {
              overlap += hard.width * hard.height;
            }
            final soft = o.inflate(15).intersect(r);
            if (soft.width > 0 && soft.height > 0) {
              squeeze += soft.width * soft.height;
            }
          }
          return outside(r) * 30 +
              overlap * 50 +
              math.min(squeeze, 900) * .15 +
              (r.center - at).distance +
              index * 4;
        }

        Rect? pick;
        var best = double.infinity;
        for (var i = 0; i < tries.length; i++) {
          final r = tries[i];
          final c = cost(r, i);
          if (c < best) {
            best = c;
            pick = r;
          }
        }
        pick ??= tries.first;
        taken.add(pick);
        return pick;
      }

      // (the server's name is the longest and the most free: the others take their places first)
      final homeBox = (!same && drawn > .95)
          ? place(
              you,
              widget.homeLabel == null
                  ? textW('Вы')
                  : 6 +
                        (widget.homeFlag != null ? 14 + 5 : 0) +
                        textW(widget.homeLabel!) +
                        8,
            )
          : null;
      final bridgeBox = (widget.bridge && drawn > .45 && old == null)
          ? place(
              toScreen(widget.bridgeAt),
              7 +
                  textW(
                    'БС${widget.bridgeCity == null ? '' : ' ${widget.bridgeCity}'}',
                  ) +
                  8,
            )
          : null;
      final serverBox = widget.serverTitle == null
          ? null
          : place(pin, 6 + 14 + 5 + textW(widget.serverTitle!) + 8);
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _MapPainter(
                  world: w,
                  centre: _centre!,
                  scale: scale,
                  lit: {_home, widget.server},
                  colour: widget.colour,
                  glow: widget.glow,
                  you: you,
                  pin: pin,
                  bridge: widget.bridge ? toScreen(widget.bridgeAt) : null,
                  drawn: same ? 0 : drawn,
                  live: widget.live,
                  fading: old == null
                      ? null
                      : (
                          toScreen(w.point(old.$1) ?? home),
                          toScreen(w.point(old.$2) ?? home),
                          1 - _glide.value,
                        ),
                ),
              ),
            ),
          ),
          // the phone's place: its country's flag and its city on a chip under the point
          if (homeBox != null)
            Positioned(
              left: homeBox.left,
              top: homeBox.top,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onHomeTap,
                child: widget.homeLabel == null
                    ? Text(
                        'Вы',
                        style: mono(
                          context,
                          12,
                          weight: FontWeight.w700,
                          colour: widget.colour.withValues(alpha: .9),
                          spacing: 0,
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x26000000),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.homeFlag != null) ...[
                              flagMark(widget.homeFlag, width: 14),
                              const SizedBox(width: 5),
                            ],
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: maxText),
                              child: Text(
                                widget.homeLabel!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mono(
                                  context,
                                  10.5,
                                  weight: FontWeight.w800,
                                  colour: const Color(0xFF14161C),
                                  spacing: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          // the bridge's name under its point
          if (bridgeBox != null)
            Positioned(
              left: bridgeBox.left,
              top: bridgeBox.top,
              child: Container(
                padding: const EdgeInsets.fromLTRB(7, 3, 8, 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26000000),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: widget.bridgeCity == null ? 'БС' : 'БС ',
                        style: TextStyle(color: widget.glow),
                      ),
                      // (no city of a guess: only the point is where the bridges usually are)
                      if (widget.bridgeCity != null)
                        TextSpan(text: widget.bridgeCity),
                    ],
                  ),
                  style: mono(
                    context,
                    10.5,
                    weight: FontWeight.w800,
                    colour: const Color(0xFF14161C),
                    spacing: 0,
                  ),
                ),
              ),
            ),
          if (serverBox != null)
            Positioned(
              left: serverBox.left,
              top: serverBox.top,
              child: Opacity(
                opacity: old != null ? 0 : (same ? 1 : drawn),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      flagMark(widget.serverFlag, width: 14),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxText),
                        child: Text(
                          widget.serverTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(
                            context,
                            10.5,
                            weight: FontWeight.w800,
                            colour: const Color(0xFF14161C),
                            spacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    this.bridge,
    required this.world,
    required this.centre,
    required this.scale,
    required this.lit,
    required this.colour,
    required this.glow,
    required this.you,
    required this.pin,
    required this.drawn,
    required this.live,
    required this.fading,
  });

  final WorldShapes world;
  final Offset centre;
  final double scale;
  final Set<String> lit;
  final Color colour;
  final Color glow;
  final Offset you;
  final Offset pin;

  /// the bridge's place on the screen (a whitelist server), or null
  final Offset? bridge;
  final double drawn;
  final bool live;
  final (Offset, Offset, double)? fading;

  static Path _arc(Offset a, Offset b, {double bend = .3}) {
    final mid = (a + b) / 2;
    final d = b - a;
    // bent upward, by a third of the way
    var n = Offset(-d.dy, d.dx) / d.distance;
    if (n.dy > 0) n = -n;
    final top = mid + n * d.distance * bend;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(top.dx, top.dy, b.dx, b.dy);
  }

  void _dashed(Canvas canvas, Path path, double upTo, Paint paint) {
    for (final m in path.computeMetrics()) {
      final end = m.length * upTo;
      for (var d = 0.0; d < end; d += 10) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3, end)), paint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-centre.dx, -centre.dy);
    final fill = Paint()..color = colour.withValues(alpha: .07);
    final litFill = Paint()..color = colour.withValues(alpha: .24);
    final edge = Paint()
      ..color = colour.withValues(alpha: .32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / scale
      ..strokeJoin = StrokeJoin.round;
    final litEdge = Paint()
      ..color = colour.withValues(alpha: .85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 / scale
      ..strokeJoin = StrokeJoin.round;
    // only what can be seen
    final view = Rect.fromCenter(
      center: centre,
      width: size.width / scale,
      height: size.height / scale,
    ).inflate(10);
    world.paths.forEach((code, path) {
      if (!path.getBounds().overlaps(view)) return;
      final on = lit.contains(code);
      canvas.drawPath(path, on ? litFill : fill);
      canvas.drawPath(path, on ? litEdge : edge);
    });
    canvas.restore();

    final line = Paint()
      ..color = glow.withValues(alpha: live ? 1 : .45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final f = fading;
    if (f != null && (f.$1 - f.$2).distance > 12) {
      _dashed(
        canvas,
        _arc(f.$1, f.$2),
        1,
        Paint.from(line)
          ..color = line.color.withValues(alpha: line.color.a * f.$3),
      );
    }
    final via = bridge;
    if (drawn > 0 && via == null) _dashed(canvas, _arc(you, pin), drawn, line);
    if (drawn > 0 && via != null) {
      // up to the bridge: the plain internet by the whitelist, thin and grey; from it on: the VPN, solid and bright
      final first = (drawn / .4).clamp(0.0, 1.0);
      _dashed(
        canvas,
        _arc(you, via, bend: .15),
        first,
        Paint()
          ..color = colour.withValues(alpha: .55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      final second = ((drawn - .4) / .6).clamp(0.0, 1.0);
      if (second > 0) {
        for (final m in _arc(via, pin).computeMetrics()) {
          canvas.drawPath(
            m.extractPath(0, m.length * second),
            Paint()
              ..color = glow.withValues(alpha: live ? 1 : .45)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4
              ..strokeCap = StrokeCap.round,
          );
        }
      }
      // the bridge: a point of its own once the first part reaches it
      if (first >= 1) {
        canvas.drawCircle(via, 11, Paint()..color = glow.withValues(alpha: .2));
        canvas.drawCircle(via, 6, Paint()..color = Colors.white);
        canvas.drawCircle(
          via,
          6,
          Paint()
            ..color = glow
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        );
      }
    }
    // the ends: the phone's small, the server's with a glow (lit once the arc reaches it)
    if (drawn > 0 || (you - pin).distance < 12) {
      // (white with the accent's ring: on a light map a white point alone was not seen)
      canvas.drawCircle(you, 12, Paint()..color = glow.withValues(alpha: .22));
      canvas.drawCircle(you, 6, Paint()..color = Colors.white);
      canvas.drawCircle(
        you,
        6,
        Paint()
          ..color = glow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
    final reach = (you - pin).distance < 12
        ? 1.0
        : ((drawn - .8) / .2).clamp(0.0, 1.0);
    if (f == null && reach > 0) {
      canvas.drawCircle(
        pin,
        22 * reach,
        Paint()..color = glow.withValues(alpha: .18),
      );
      canvas.drawCircle(
        pin,
        13 * reach,
        Paint()..color = glow.withValues(alpha: .35),
      );
      canvas.drawCircle(pin, 7 * reach, Paint()..color = Colors.white);
      canvas.drawCircle(
        pin,
        7 * reach,
        Paint()
          ..color = glow
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) =>
      o.world != world ||
      o.bridge != bridge ||
      !setEquals(o.lit, lit) ||
      o.centre != centre ||
      o.scale != scale ||
      o.drawn != drawn ||
      o.fading != fading ||
      o.colour != colour ||
      o.glow != glow ||
      o.live != live ||
      o.you != you ||
      o.pin != pin;
}
