import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import '../fx/fx.dart';
import '../theme.dart';

/// The light, the words and the paper as they are at [t] (0..1), for the
/// rehearsal (see [PastraReady.rehearsal]).
class PastraStill extends StatefulWidget {
  const PastraStill({
    super.key,
    required this.t,
    required this.center,
    required this.height,
    required this.word,
    required this.points,
    this.rtl = false,
  });

  final double t;
  final Offset center;
  final double height;
  final String word;
  final int points;
  final bool rtl;

  @override
  State<PastraStill> createState() => _PastraStillState();
}

class _PastraStillState extends State<PastraStill> {
  _Shown? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final unit = PastraArt.unitFor(widget.height);
    _shown ??= _Shown(
      PastraArt.of(
        word: widget.word,
        points: widget.points,
        sharpness: unit * PastraArt.ratioOf(context),
        rtl: widget.rtl,
        asItIs: true,
      ),
      unit,
    );
  }

  @override
  void dispose() {
    _shown?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rich = !Fx.low.value;
    return CustomPaint(
      painter: PastraLight.still(widget.center, widget.height * 1.2),
      foregroundPainter:
          _TitlePainter(AlwaysStoppedAnimation<double>(widget.t), _shown!, widget.center, paper: rich, shine: rich),
      size: Size.infinite,
    );
  }
}

/// The small light of a pastra on the cloth, under its cards (so it does not
/// colour them): it comes up with the words and goes with them.
class PastraLight extends StatelessWidget {
  const PastraLight({
    super.key,
    required this.center,
    required this.radius,
    this.duration = const Duration(milliseconds: 1500),
    this.ours = true,
  });

  final Offset center;
  final double radius;
  final Duration duration;
  final bool ours;

  /// The light standing still, for the rehearsal.
  static CustomPainter still(Offset center, double radius, {bool ours = true}) =>
      _LightPainter(center, radius, _color(ours), 0.5);

  static Color _color(bool ours) => ours ? const Color(0xFFFFC24A) : PastraColors.coral;

  @override
  Widget build(BuildContext context) {
    final color = _color(ours);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: duration,
      builder: (context, t, _) {
        final up = Curves.easeOut.transform((t / 0.2).clamp(0.0, 1.0)) * (1 - ((t - 0.8) / 0.2).clamp(0.0, 1.0));
        return CustomPaint(painter: _LightPainter(center, radius, color, up), size: Size.infinite);
      },
    );
  }
}

class _LightPainter extends CustomPainter {
  _LightPainter(this.center, this.radius, this.color, this.strength);

  final Offset center;
  final double radius;
  final Color color;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          <Color>[
            color.withValues(alpha: 0.75 * strength),
            color.withValues(alpha: 0.35 * strength),
            color.withValues(alpha: 0),
          ],
          const <double>[0, 0.5, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.strength != strength || old.center != center;
}

/// A pastra is celebrated: the word in shining gold, bent like a rainbow, the
/// points straight under it, exactly over the cards that were taken. Paper
/// pieces burst out from behind it (my team; the other team's pastra is
/// coral, without paper). It plays once and stops.
class PastraTitle extends StatefulWidget {
  const PastraTitle({
    super.key,
    required this.center,
    required this.height,
    required this.word,
    required this.points,
    this.duration = const Duration(milliseconds: 1500),
    this.ours = true,
    this.jack = false,
    this.rtl = false,
    this.name,
  });

  /// The middle of the cards.
  final Offset center;

  /// How high the word "PASTRA!" with its points is drawn.
  final double height;
  final String word;
  final int points;
  final Duration duration;

  /// My team's pastra: gold; the other team's: coral.
  final bool ours;

  /// A jack pastra is a little bigger.
  final bool jack;
  final bool rtl;

  /// Who made it, small above the word (not for my own).
  final String? name;

  @override
  State<PastraTitle> createState() => PastraTitleState();
}

class PastraTitleState extends State<PastraTitle> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration)..forward();
  _Shown? _shown;

  /// Where the word and the points lie.
  @visibleForTesting
  Rect get wordsRect => _shown!.at(_shown!.words).shift(widget.center);

  void _make() {
    _shown?.dispose();
    final art = PastraArt.of(
      word: widget.word,
      points: widget.points,
      sharpness: PastraArt.unitFor(widget.height, jack: widget.jack) * PastraArt.ratioOf(context),
      rtl: widget.rtl,
      ours: widget.ours,
      asItIs: true,
    );
    // It never reaches past the edge of the screen.
    final width = MediaQuery.sizeOf(context).width;
    final room = max(120.0, min(widget.center.dx, width - widget.center.dx) * 2 - 12);
    _shown = _Shown(art, min(PastraArt.unitFor(widget.height, jack: widget.jack), room / art.words.width));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _make();
  }

  @override
  void didUpdateWidget(PastraTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.center.dx != widget.center.dx ||
        oldWidget.height != widget.height ||
        oldWidget.word != widget.word) {
      _make();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _shown?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = RepaintBoundary(
      child: CustomPaint(
        painter: _TitlePainter(_c, _shown!, widget.center, paper: widget.ours && !Fx.low.value, shine: !Fx.low.value),
        size: Size.infinite,
      ),
    );
    final name = widget.name;
    if (name == null || name.isEmpty) return words;
    final top = wordsRect.top;
    return Stack(
      children: <Widget>[
        Positioned.fill(child: words),
        // Right above the word, on a dark plate: readable over the cards of
        // the player across.
        Positioned(
          left: widget.center.dx - 110,
          width: 220,
          top: 0,
          height: max(0, top - 3),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FadeTransition(
              opacity: _c.drive(TweenSequence<double>(<TweenSequenceItem<double>>[
                TweenSequenceItem<double>(tween: Tween<double>(begin: 0, end: 1), weight: 14),
                TweenSequenceItem<double>(tween: ConstantTween<double>(1), weight: 70),
                TweenSequenceItem<double>(tween: Tween<double>(begin: 1, end: 0), weight: 16),
              ])),
              child: DecoratedBox(
                decoration: BoxDecoration(color: const Color(0xE6111316), borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: (widget.height * 0.12).clamp(13.0, 24.0),
                      fontWeight: FontWeight.w700,
                      color: PastraColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A picture of the words while it is on the screen.
class _Shown {
  _Shown(PastraArt art, this.unit)
      : image = art.image.clone(),
        face = art.face.clone(),
        words = art.words,
        bounds = art.bounds;

  final ui.Image image;
  final ui.Image face;
  final Rect words;
  final Rect bounds;

  /// One unit of the picture on the screen.
  final double unit;

  Rect at(Rect r) => Rect.fromLTRB(r.left * unit, r.top * unit, r.right * unit, r.bottom * unit);

  void dispose() {
    image.dispose();
    face.dispose();
  }
}

/// Makes the pictures of the words ahead of time, one by one while nothing
/// moves on the table ([idle]): made only when a pastra happens, the first
/// one would hold the game up for a moment (measured on the web: 50 to 250
/// ms). A picture is worked out when it is first drawn, so each is drawn
/// here as a dot, under the table where nobody sees it.
class PastraReady extends StatefulWidget {
  const PastraReady({
    super.key,
    required this.words,
    required this.height,
    required this.idle,
    this.rtl = false,
    this.rehearsal = const <WidgetBuilder>[],
  });

  final List<({String word, int points, bool ours, bool jack})> words;

  /// See [PastraTitle.height].
  final double height;
  final bool idle;
  final bool rtl;

  /// What moves in a pastra, standing still. Each is drawn in one frame after
  /// the first words are ready, hidden by the cloth: the graphics chip of a
  /// phone prepares a program for everything it draws for the first time, and
  /// all of them together held up the first pastra.
  final List<WidgetBuilder> rehearsal;

  @override
  State<PastraReady> createState() => _PastraReadyState();
}

class _PastraReadyState extends State<PastraReady> {
  Timer? _timer;
  int _done = 0;

  /// How much of the rehearsal is over, and what is drawn in this frame.
  int _rehearsed = 0;
  int? _scene;

  bool get _rehearsing => _done > 0 && _rehearsed < widget.rehearsal.length;

  void _plan() {
    if (_timer != null || !widget.idle || (!_rehearsing && _done >= widget.words.length)) return;
    _timer = Timer(Duration(milliseconds: _rehearsing ? 80 : 500), () {
      _timer = null;
      if (!mounted || !widget.idle) return;
      if (_rehearsing) {
        setState(() => _scene = _rehearsed++);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _scene = null);
          _plan();
        });
        return;
      }
      if (_done >= widget.words.length) return;
      final w = widget.words[_done];
      PastraArt.of(
        word: w.word,
        points: w.points,
        sharpness: PastraArt.unitFor(widget.height, jack: w.jack) * PastraArt.ratioOf(context),
        rtl: widget.rtl,
        ours: w.ours,
      );
      setState(() => _done++);
      _plan();
    });
  }

  /// A font that was still on its way (web) has arrived: once more with it.
  void _fontsChanged() {
    if (!mounted) return;
    PastraArt.renew();
    setState(() => _done = 0);
    _plan();
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _plan();
  }

  @override
  void didUpdateWidget(PastraReady oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The phone was turned or its browser's bars went away: larger words may
    // need sharper pictures.
    if (oldWidget.height != widget.height ||
        oldWidget.rtl != widget.rtl ||
        !listEquals(oldWidget.words, widget.words)) {
      _done = 0;
    }
    _plan();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    return Stack(
      children: <Widget>[
        // Where the cloth surely covers them.
        Center(
          child: SizedBox(
            width: 24,
            height: 2,
            child: RepaintBoundary(child: CustomPaint(painter: _DotsPainter(_done))),
          ),
        ),
        if (scene != null && scene < widget.rehearsal.length)
          Positioned.fill(
            key: ValueKey<String>('rehearsal-$scene'),
            child: ExcludeSemantics(child: widget.rehearsal[scene](context)),
          ),
      ],
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.count);

  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    var x = 0.0;
    for (final art in PastraArt._kept.values) {
      for (final image in <ui.Image>[art.image, art.face]) {
        canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(x, 0, 2, 2),
          Paint(),
        );
        x += 2;
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.count != count;
}

/// The word and the points as a picture, made once for each pastra: bent
/// letters with edges and shadows would be worked out again in every frame.
///
/// Measured in units: a short word with its points is [usualHeight] units
/// high. The middle of [words] is (0, 0).
class PastraArt {
  PastraArt._(this.image, this.face, this.sharpness, this.words, this.bounds, this.arch);

  /// The pictures made so far, the ones used last at the end.
  static final Map<String, PastraArt> _kept = <String, PastraArt>{};
  static const int _keep = 6;

  @visibleForTesting
  static List<PastraArt> get kept => _kept.values.toList();

  /// Points on the screen for one unit, for words [height] high.
  static double unitFor(double height, {bool jack = false}) => height / usualHeight * (jack ? 1.15 : 1);

  /// Pixels per point: enough for soft letters this large.
  static double ratioOf(BuildContext context) => MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);

  /// The picture of these words, made now if there is none that is sharp
  /// enough (a sharper one than needed is fine). In the middle of a pastra
  /// the one that is there is taken [asItIs]: a slightly soft picture is
  /// better than a game that stops.
  static PastraArt of({
    required String word,
    required int points,
    required double sharpness,
    bool rtl = false,
    bool ours = true,
    bool asItIs = false,
  }) {
    final key = '$word $points $ours';
    var art = _kept.remove(key);
    if (art != null && !asItIs && (art._old || art.sharpness < sharpness * 0.8)) {
      art.dispose();
      art = null;
    }
    art ??= make(word: word, points: points, sharpness: sharpness, rtl: rtl, ours: ours);
    _kept[key] = art;
    if (_kept.length > _keep) _kept.remove(_kept.keys.first)!.dispose();
    return art;
  }

  /// New fonts have arrived: the next time there is time for it, every
  /// picture is made again.
  static void renew() {
    for (final art in _kept.values) {
      art._old = true;
    }
  }

  bool _old = false;

  @visibleForTesting
  static void forget() {
    for (final art in _kept.values) {
      art.dispose();
    }
    _kept.clear();
  }

  /// The letters with their edges and their shadow.
  final ui.Image image;

  /// Only the faces of the letters, white: the gleam runs over them.
  final ui.Image face;

  /// Pixels for one unit.
  final double sharpness;

  /// Around the word and the points.
  final Rect words;

  /// What the pictures cover.
  final Rect bounds;

  /// How much lower the ends of the word hang than its middle.
  final double arch;

  /// "PASTRA!" with its points, about.
  static const double usualHeight = 440;

  /// Longer words get smaller letters.
  static const double maxWidth = 1400;

  static const double _letters = 270;
  static const double _pointsSize = 240;

  /// The whole bend, from the first letter to the last.
  static const double _bend = 1.1;
  static const double _side = 16;
  static const double _margin = 60;

  static PastraArt make({
    required String word,
    required int points,
    required double sharpness,
    bool rtl = false,
    bool ours = true,
  }) {
    // The word, as large as it may be.
    var size = _letters;
    var line = _Line.bent(word, size, _bend, rtl);
    if (line.box.width > maxWidth - 40) {
      size *= (maxWidth - 40) / line.box.width;
      line.dispose();
      line = _Line.bent(word, size, _bend, rtl);
    }
    final sum = _Line.straight('+$points', _pointsSize);
    // The points hang under the middle of the arch.
    final sumAt = Offset(0, 62 + sum.box.height);
    final both = line.box.expandToInclude(sum.box.shift(sumAt)).inflate(10);
    final all = Rect.fromLTRB(both.left, both.top, both.right, both.bottom + _side);
    final shift = -all.center;
    final words = all.shift(shift);

    final bounds = words.inflate(_margin);
    void letters(Canvas canvas, _Coat coat, [double down = 0]) {
      canvas
        ..save()
        ..translate(shift.dx, shift.dy + down);
      if (!rtl) line.paint(canvas, coat);
      canvas.translate(sumAt.dx, sumAt.dy);
      sum.paint(canvas, coat);
      canvas.restore();
    }

    // A joined script is drawn straight first; that picture is bent.
    void bent(Canvas canvas, void Function(void Function(_Coat coat, [double down]) put) layers) {
      if (!rtl) return;
      final flat = line.flat;
      final straight = _picture(flat, sharpness, (canvas) {
        layers((coat, [down = 0]) {
          canvas
            ..save()
            ..translate(0, down);
          line.paint(canvas, coat);
          canvas.restore();
        });
      });
      canvas
        ..save()
        ..translate(shift.dx, shift.dy);
      line.bend(canvas, straight, sharpness);
      canvas.restore();
      straight.dispose();
    }

    final look = ours ? _gold : _coral;
    void gold(void Function(_Coat coat, [double down]) put) {
      put(_Coat.shadow, _side);
      final side = _Coat(color: look.side, stroke: 16);
      for (var d = _side; d > 0; d -= 4) {
        put(side, d);
      }
      put(_Coat(color: look.edge, stroke: 15));
      put(_Coat(face: look.face, stroke: 5));
      put(_Coat(face: look.face));
    }

    void white(void Function(_Coat coat, [double down]) put) {
      put(const _Coat(color: Color(0xFFFFFFFF), stroke: 5));
      put(const _Coat(color: Color(0xFFFFFFFF)));
    }

    ui.Image drawn(void Function(void Function(_Coat coat, [double down]) put) layers) =>
        _picture(bounds, sharpness, (canvas) {
          bent(canvas, layers);
          layers((coat, [down = 0]) => letters(canvas, coat, down));
        });

    final image = drawn(gold);
    final face = drawn(white);
    final art = PastraArt._(image, face, sharpness, words, bounds, line.arch);
    line.dispose();
    sum.dispose();
    return art;
  }

  /// What [paint] draws in [area], with [sharpness] pixels for one unit.
  static ui.Image _picture(Rect area, double sharpness, void Function(Canvas canvas) paint) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(sharpness)
      ..translate(-area.left, -area.top);
    paint(canvas);
    final p = recorder.endRecording();
    final image =
        p.toImageSync(max(1, (area.width * sharpness).ceil()), max(1, (area.height * sharpness).ceil()));
    p.dispose();
    return image;
  }

  void dispose() {
    image.dispose();
    face.dispose();
  }

  static const _Look _gold = _Look(
    face: <Color>[
      Color(0xFFFFFCEC),
      Color(0xFFFFEBAA),
      Color(0xFFFBCF57),
      Color(0xFFEFA21C),
      Color(0xFFF1AB28),
      Color(0xFFFFD468),
    ],
    edge: Color(0xFFFFF0A6),
    side: Color(0xFF9A5209),
  );

  static const _Look _coral = _Look(
    face: <Color>[
      Color(0xFFFFF1EA),
      Color(0xFFFFC9B6),
      Color(0xFFFF9C80),
      Color(0xFFE85F3E),
      Color(0xFFEB6A49),
      Color(0xFFFF9E82),
    ],
    edge: Color(0xFFFFD6C8),
    side: Color(0xFF8A2A14),
  );
}

/// The colours of the letters.
class _Look {
  const _Look({required this.face, required this.edge, required this.side});

  /// From the top of a letter to its foot, with the bright line of polished
  /// metal just under the middle.
  final List<Color> face;
  final Color edge;
  final Color side;

  static const List<double> stops = <double>[0, 0.28, 0.52, 0.57, 0.76, 1];
}

/// One layer of the letters: filled, or (with [stroke]) their outline.
class _Coat {
  const _Coat({this.color, this.face, this.stroke = 0, this.shadows});

  final Color? color;
  final List<Color>? face;
  final double stroke;
  final List<Shadow>? shadows;

  /// Dark and soft, so that the gold also reads on the cream cards.
  static const _Coat shadow = _Coat(
    color: Color(0xFF3A1C04),
    shadows: <Shadow>[
      Shadow(color: Color(0xB3140A00), blurRadius: 14),
      Shadow(color: Color(0x59140A00), blurRadius: 34),
    ],
  );
}

/// A line of letters, each at its place on the bend. A joined script (Arabic)
/// cannot be taken apart: it stays straight and its picture is bent ([bend]).
class _Line {
  _Line._(this._glyphs, this._size, this._radius, this._cap, this._joined, this.box, this.arch);

  final List<_Glyph> _glyphs;
  final double _size;

  /// Of the circle the feet of the letters stand on (0: a straight line).
  final double _radius;
  final double _cap;
  final bool _joined;

  /// Around the letters; (0, 0) is the foot of the middle of the line.
  final Rect box;
  final double arch;

  static _Line straight(String text, double size) => _Line._make(text, size, 0, false);
  static _Line bent(String text, double size, double bend, bool rtl) => _Line._make(text, size, bend, rtl);

  static TextStyle _style(double size) => TextStyle(
        fontFamily: appFont,
        fontFamilyFallback: appFontFallback,
        fontSize: size,
        fontWeight: FontWeight.w800,
        height: 1,
      );

  static TextPainter _text(String text, TextStyle style, bool rtl) => TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();

  static _Line _make(String text, double size, double bend, bool rtl) {
    final glyphs = <_Glyph>[];
    final gap = size * 0.045;
    var length = 0.0;
    if (rtl) {
      final whole = _text(text, _style(size), true);
      length = whole.width;
      glyphs.add(_Glyph(text, whole, length / 2, length));
    } else {
      for (final letter in text.characters) {
        final painter = _text(letter, _style(size), false);
        // A space needs no more than a small gap.
        final width = letter.trim().isEmpty ? painter.width * 0.8 : painter.width;
        glyphs.add(_Glyph(letter, painter, length + width / 2, width));
        length += width + gap;
      }
      length -= gap;
    }
    final radius = bend == 0 ? 0.0 : length / bend;
    final cap = size * (rtl ? 0.85 : 0.72);
    final foot = rtl ? size * 0.2 : 0.0;
    Rect? box;
    void corner(double along, double up) {
      final p = radius == 0
          ? Offset(along, -up)
          : Offset(sin(along / radius) * (radius + up), radius - cos(along / radius) * (radius + up));
      final spot = Rect.fromCenter(center: p, width: 0, height: 0);
      box = box?.expandToInclude(spot) ?? spot;
    }

    for (final g in glyphs) {
      g.at -= length / 2;
      for (final along in <double>[g.at - g.width / 2, g.at, g.at + g.width / 2]) {
        corner(along, cap);
        corner(along, -foot);
      }
    }
    final arch = radius == 0 ? 0.0 : radius * (1 - cos(bend / 2));
    return _Line._(glyphs, size, radius, cap, rtl, box ?? Rect.zero, arch);
  }

  /// Around the line while it is still straight, with room for its edges.
  Rect get flat {
    final half = _glyphs.first.width / 2 + 60;
    return Rect.fromLTRB(-half, -_size * 1.3, half, _size * 0.7);
  }

  /// Draws [straight] (a picture of [flat]) along the bend.
  void bend(Canvas canvas, ui.Image straight, double sharpness) {
    final area = flat;
    const steps = 48;
    final places = <Offset>[];
    final spots = <Offset>[];
    for (var i = 0; i <= steps; i++) {
      final x = area.left + area.width * i / steps;
      final turn = x / _radius;
      for (final y in <double>[area.top, area.bottom]) {
        places.add(Offset(sin(turn) * (_radius - y), _radius - cos(turn) * (_radius - y)));
        spots.add(Offset(x - area.left, y - area.top) * sharpness);
      }
    }
    final mesh = ui.Vertices(ui.VertexMode.triangleStrip, places, textureCoordinates: spots);
    canvas.drawVertices(
      mesh,
      BlendMode.srcOver,
      Paint()
        ..shader = ui.ImageShader(
          straight,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
    );
    mesh.dispose();
  }

  void paint(Canvas canvas, _Coat coat) {
    var style = _style(_size);
    if (coat.face == null && coat.stroke == 0) {
      style = style.copyWith(color: coat.color, shadows: coat.shadows);
    } else {
      final paint = Paint()
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      if (coat.face case final face?) {
        paint.shader = ui.Gradient.linear(Offset(0, -_cap), Offset.zero, face, _Look.stops);
      } else {
        paint.color = coat.color!;
      }
      if (coat.stroke > 0) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = coat.stroke;
      }
      style = style.copyWith(foreground: paint);
    }
    final painters = <String, TextPainter>{};
    for (final g in _glyphs) {
      final painter = painters[g.text] ??= _text(g.text, style, _joined);
      final foot = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      canvas.save();
      if (_radius == 0) {
        canvas.translate(g.at, 0);
      } else if (!_joined) {
        canvas
          ..translate(0, _radius)
          ..rotate(g.at / _radius)
          ..translate(0, -_radius);
      }
      painter.paint(canvas, Offset(-painter.width / 2, -foot));
      canvas.restore();
    }
    for (final painter in painters.values) {
      painter.dispose();
    }
  }

  void dispose() {
    for (final painter in <TextPainter>{for (final g in _glyphs) g.painter}) {
      painter.dispose();
    }
  }
}

class _Glyph {
  _Glyph(this.text, this.painter, this.at, this.width);

  final String text;
  final TextPainter painter;

  /// Its middle along the line, from the middle of the line.
  double at;
  final double width;
}

class _TitlePainter extends CustomPainter {
  _TitlePainter(this.anim, this.art, this.center, {required this.paper, required this.shine}) : super(repaint: anim);

  final Animation<double> anim;
  final _Shown art;
  final Offset center;
  final bool paper;
  final bool shine;

  static double _part(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    if (t <= 0 || t >= 1) return;
    final fade = 1 - _part(t, 0.84, 1);
    final unit = art.unit;
    canvas
      ..save()
      ..translate(center.dx, center.dy);
    if (paper) _paper(canvas, t);

    // The word pops up over the cards and stands still.
    canvas.scale(0.35 + 0.65 * Curves.easeOutBack.transform(_part(t, 0, 0.2)));
    final to = art.at(art.bounds);
    final from = Offset.zero & Size(art.image.width.toDouble(), art.image.height.toDouble());
    canvas.drawImageRect(
      art.image,
      from,
      to,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, _part(t, 0, 0.06) * fade),
    );

    // A gleam runs over the gold once.
    final run = _part(t, 0.24, 0.66);
    if (shine && run > 0 && run < 1) {
      final w = art.words;
      final half = w.height * 0.2 * unit;
      final x = ui.lerpDouble(w.left * unit - half * 2, w.right * unit + half * 2, run)!;
      final band = Rect.fromLTRB(x - half * 2, w.top * unit, x + half * 2, w.bottom * unit);
      canvas
        ..clipRect(band)
        ..saveLayer(band.inflate(2), Paint())
        ..drawImageRect(art.face, from, to, Paint()..filterQuality = FilterQuality.medium)
        ..drawRect(
          band.inflate(4),
          Paint()
            ..isAntiAlias = false
            ..blendMode = BlendMode.srcIn
            ..shader = ui.Gradient.linear(
              Offset(x - half, -half * 0.35),
              Offset(x + half, half * 0.35),
              const <Color>[Color(0x00FFFFFF), Color(0xE6FFFFFF), Color(0x00FFFFFF)],
              const <double>[0, 0.5, 1],
            ),
        )
        ..restore();
    }
    canvas.restore();
  }

  /// The paper pieces fly out from behind the word, sink a little and fade.
  void _paper(Canvas canvas, double t) {
    final sheet = PastraConfetti.image;
    if (sheet == null) return;
    final out = Curves.easeOutCubic.transform(_part(t, 0.03, 0.5));
    final alpha = 1 - _part(t, 0.62, 0.95);
    if (out <= 0 || alpha <= 0) return;
    final unit = art.unit;
    // Beside a longer word they fly further.
    final wide = max(1.0, art.words.width / 960);
    final sink = 70 * unit * t * t;
    final places = <RSTransform>[];
    final pieces = <Rect>[];
    final colors = <Color>[];
    final color = Color.fromRGBO(255, 255, 255, alpha);
    for (var i = 0; i < pastraConfetti.length; i++) {
      final p = pastraConfetti[i];
      final turn = (i.isEven ? 1 : -1) * (1.6 + (i % 5) * 0.5) * (1 - out) + (i.isEven ? 0.25 : -0.25) * t;
      places.add(RSTransform.fromComponents(
        rotation: turn,
        scale: unit * (0.4 + 0.6 * out),
        anchorX: p.on.width / 2,
        anchorY: p.on.height / 2,
        translateX: p.to.dx * unit * out * wide * 1.08,
        translateY: p.to.dy * unit * out * 1.08 + sink,
      ));
      pieces.add(p.on);
      colors.add(color);
    }
    canvas.drawAtlas(
      sheet,
      places,
      pieces,
      colors,
      BlendMode.modulate,
      null,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_TitlePainter old) => old.art != art || old.center != center;
}

/// The sheet with the paper pieces (made in Canva).
class PastraConfetti {
  PastraConfetti._();

  static ui.Image? _image;

  /// Null until it is there: then a pastra goes without paper.
  static ui.Image? get image => _image;

  static Future<void> load() async {
    try {
      final data = await rootBundle.load('assets/fx/confetti.webp');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      _image = (await codec.getNextFrame()).image;
    } catch (_) {
      // Only decoration.
    }
  }
}

/// A paper piece: where it is on the sheet, and how far it flies from the
/// middle of the word (in the units of [PastraArt]).
class ConfettiPiece {
  const ConfettiPiece(this.on, this.to);

  final Rect on;
  final Offset to;
}

const List<ConfettiPiece> pastraConfetti = <ConfettiPiece>[
  ConfettiPiece(Rect.fromLTWH(0, 0, 142, 150), Offset(-299, -289)),
  ConfettiPiece(Rect.fromLTWH(142, 0, 145, 147), Offset(272, -288)),
  ConfettiPiece(Rect.fromLTWH(287, 0, 121, 126), Offset(282, 237)),
  ConfettiPiece(Rect.fromLTWH(0, 150, 114, 123), Offset(-287, 218)),
  ConfettiPiece(Rect.fromLTWH(114, 150, 97, 101), Offset(492, 44)),
  ConfettiPiece(Rect.fromLTWH(211, 150, 41, 41), Offset(-466, 150)),
  ConfettiPiece(Rect.fromLTWH(252, 150, 36, 38), Offset(7, -369)),
  ConfettiPiece(Rect.fromLTWH(288, 150, 37, 38), Offset(-83, -332)),
  ConfettiPiece(Rect.fromLTWH(325, 150, 36, 38), Offset(394, 206)),
  ConfettiPiece(Rect.fromLTWH(361, 150, 36, 37), Offset(-546, -11)),
  ConfettiPiece(Rect.fromLTWH(397, 150, 37, 37), Offset(-326, 132)),
  ConfettiPiece(Rect.fromLTWH(434, 150, 37, 36), Offset(158, -281)),
  ConfettiPiece(Rect.fromLTWH(471, 150, 34, 36), Offset(388, -257)),
  ConfettiPiece(Rect.fromLTWH(0, 273, 35, 36), Offset(-369, -217)),
  ConfettiPiece(Rect.fromLTWH(35, 273, 35, 36), Offset(396, -185)),
  ConfettiPiece(Rect.fromLTWH(70, 273, 35, 36), Offset(241, 90)),
  ConfettiPiece(Rect.fromLTWH(105, 273, 33, 35), Offset(-142, -277)),
  ConfettiPiece(Rect.fromLTWH(138, 273, 35, 35), Offset(15, 279)),
  ConfettiPiece(Rect.fromLTWH(173, 273, 32, 34), Offset(126, 297)),
  ConfettiPiece(Rect.fromLTWH(205, 273, 33, 33), Offset(514, -64)),
  ConfettiPiece(Rect.fromLTWH(238, 273, 31, 32), Offset(-481, 42)),
  ConfettiPiece(Rect.fromLTWH(269, 273, 29, 29), Offset(-223, 234)),
  ConfettiPiece(Rect.fromLTWH(298, 273, 28, 28), Offset(-183, -365)),
  ConfettiPiece(Rect.fromLTWH(326, 273, 27, 28), Offset(193, -356)),
  ConfettiPiece(Rect.fromLTWH(353, 273, 28, 28), Offset(101, -334)),
  ConfettiPiece(Rect.fromLTWH(381, 273, 28, 28), Offset(-427, -271)),
  ConfettiPiece(Rect.fromLTWH(409, 273, 29, 28), Offset(64, -269)),
  ConfettiPiece(Rect.fromLTWH(438, 273, 28, 28), Offset(319, -205)),
  ConfettiPiece(Rect.fromLTWH(466, 273, 28, 28), Offset(-497, -203)),
  ConfettiPiece(Rect.fromLTWH(0, 309, 27, 28), Offset(-238, 69)),
  ConfettiPiece(Rect.fromLTWH(27, 309, 27, 28), Offset(201, 147)),
  ConfettiPiece(Rect.fromLTWH(54, 309, 27, 28), Offset(454, 147)),
  ConfettiPiece(Rect.fromLTWH(81, 309, 28, 28), Offset(317, 160)),
  ConfettiPiece(Rect.fromLTWH(109, 309, 28, 28), Offset(-396, 205)),
  ConfettiPiece(Rect.fromLTWH(137, 309, 27, 28), Offset(-77, 305)),
  ConfettiPiece(Rect.fromLTWH(164, 309, 26, 27), Offset(486, -197)),
  ConfettiPiece(Rect.fromLTWH(190, 309, 27, 27), Offset(183, 58)),
  ConfettiPiece(Rect.fromLTWH(217, 309, 27, 27), Offset(-524, 95)),
  ConfettiPiece(Rect.fromLTWH(244, 309, 26, 27), Offset(188, 249)),
  ConfettiPiece(Rect.fromLTWH(270, 309, 26, 27), Offset(-159, 274)),
  ConfettiPiece(Rect.fromLTWH(296, 309, 25, 26), Offset(474, -128)),
  ConfettiPiece(Rect.fromLTWH(321, 309, 25, 25), Offset(-21, -278)),
  ConfettiPiece(Rect.fromLTWH(346, 309, 24, 25), Offset(386, 120)),
  ConfettiPiece(Rect.fromLTWH(370, 309, 23, 24), Offset(-201, -297)),
  ConfettiPiece(Rect.fromLTWH(393, 309, 23, 23), Offset(-432, -173)),
  ConfettiPiece(Rect.fromLTWH(416, 309, 17, 17), Offset(-264, 106)),
];
