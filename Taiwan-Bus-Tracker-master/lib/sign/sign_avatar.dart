// SignAvatar — a lightweight 3D signing avatar drawn with CustomPainter.
//
// The upper body is built from capsules, spheres and a flat palm polygon in
// 3D, projected with a perspective camera and depth-sorted each frame. Arms
// are solved with 2-bone IK from the authored wrist positions; each hand has
// five jointed fingers driven by the handshape. Drag sideways to rotate.

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'sign_lexicon.dart';

// ─── Controller ───────────────────────────────────────────────────────────────

class SignAvatarController extends ChangeNotifier {
  List<SignToken> _tokens = const [];
  int _version = 0;
  int _activeIndex = -1;
  bool _playing = false;
  double _speed = 1.0;

  List<SignToken> get tokens => _tokens;
  int get activeIndex => _activeIndex;
  bool get playing => _playing;
  double get speed => _speed;

  /// Index of the sign being performed, or -1 between signs / when idle.
  SignToken? get activeToken =>
      _activeIndex >= 0 && _activeIndex < _tokens.length
          ? _tokens[_activeIndex]
          : null;

  void play(List<SignToken> tokens) {
    _tokens = List.unmodifiable(tokens);
    _version++;
    _playing = tokens.isNotEmpty;
    _activeIndex = -1;
    notifyListeners();
  }

  void replay() => play(_tokens);

  void stop() {
    _version++;
    _playing = false;
    _activeIndex = -1;
    notifyListeners();
  }

  set speed(double s) {
    _speed = s;
    notifyListeners();
  }

  /// Changes every time [play], [replay] or [stop] is called.
  int get version => _version;

  /// For avatar renderers (e.g. the 3D VRM view): which sign is being
  /// performed (-1 = none) and whether playback is still running.
  void reportProgress(int index, bool playing) => _report(index, playing);

  void _report(int index, bool playing) {
    if (index == _activeIndex && playing == _playing) return;
    _activeIndex = index;
    _playing = playing;
    notifyListeners();
  }
}

// ─── Timeline ─────────────────────────────────────────────────────────────────

class _Seg {
  final Pose pose;
  final double move, hold; // ms
  final int token;
  const _Seg(this.pose, this.move, this.hold, this.token);
}

List<_Seg> _buildTimeline(List<SignToken> tokens) {
  final segs = <_Seg>[_Seg(kRestPose, 0, 200, -1)];
  for (var i = 0; i < tokens.length; i++) {
    final sign = kSigns[tokens[i].gloss] ?? kSigns['WRITE']!;
    final frames = sign.resolve();
    for (var j = 0; j < frames.length; j++) {
      final (pose, ms, hold) = frames[j];
      // Give the hands time to travel from the previous sign.
      final move = j == 0 ? math.max(ms, 380).toDouble() : ms.toDouble();
      // Hold the last frame a little so each sign reads clearly.
      final h = j == frames.length - 1 ? hold + 140.0 : hold.toDouble();
      segs.add(_Seg(pose, move, h, i));
    }
  }
  segs.add(_Seg(kRestPose, 520, 0, -1));
  return segs;
}

double _ease(double t) => t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;

// ─── Widget ───────────────────────────────────────────────────────────────────

class SignAvatar extends StatefulWidget {
  final SignAvatarController controller;
  const SignAvatar({super.key, required this.controller});

  @override
  State<SignAvatar> createState() => _SignAvatarState();
}

class _SignAvatarState extends State<SignAvatar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _pose = ValueNotifier<Pose>(kRestPose);
  final _yaw = ValueNotifier<double>(0.0);
  final _clock = ValueNotifier<double>(0.0); // seconds, drives breathing/blinks

  List<_Seg> _timeline = const [];
  bool _timelineDone = true;
  int _seenVersion = -1;
  double _elapsed = 0; // ms of timeline time (speed-adjusted)
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    // Always ticking (paused automatically when the screen is hidden) so the
    // avatar breathes and blinks between signs.
    _ticker = createTicker(_onTick)..start();
    widget.controller.addListener(_onController);
    _onController();
  }

  @override
  void didUpdateWidget(SignAvatar old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
      _onController();
    }
  }

  void _onController() {
    final c = widget.controller;
    if (c._version == _seenVersion) return;
    _seenVersion = c._version;
    if (c.playing) {
      // Start from wherever the avatar is now, so replays never jump.
      _timeline = _buildTimeline(c.tokens);
      _timeline[0] = _Seg(_pose.value, 0, 120, -1);
    } else {
      _timeline = [_Seg(_pose.value, 0, 0, -1), _Seg(kRestPose, 450, 0, -1)];
    }
    _elapsed = 0;
    _timelineDone = false;
  }

  void _onTick(Duration now) {
    final dt = _lastTick == Duration.zero
        ? 0.0
        : (now - _lastTick).inMicroseconds / 1000.0;
    _lastTick = now;
    _clock.value += dt / 1000.0;
    if (_timelineDone) return;
    _elapsed += dt * widget.controller.speed;

    var t = _elapsed;
    for (var k = 0; k < _timeline.length; k++) {
      final seg = _timeline[k];
      if (t < seg.move) {
        final prev = k == 0 ? seg.pose : _timeline[k - 1].pose;
        _pose.value = Pose.lerp(prev, seg.pose, _ease(t / seg.move));
        widget.controller._report(seg.token, true);
        return;
      }
      t -= seg.move;
      if (t < seg.hold) {
        _pose.value = seg.pose;
        widget.controller._report(seg.token, true);
        return;
      }
      t -= seg.hold;
    }
    _pose.value = _timeline.last.pose;
    _timelineDone = true;
    widget.controller._report(-1, false);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _ticker.dispose();
    _pose.dispose();
    _yaw.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: (d) =>
          _yaw.value = (_yaw.value + d.delta.dx * 0.01).clamp(-1.1, 1.1),
      onDoubleTap: () => _yaw.value = 0,
      child: CustomPaint(
        painter: _AvatarPainter(_pose, _yaw, _clock),
        size: Size.infinite,
      ),
    );
  }
}

// ─── Painter ──────────────────────────────────────────────────────────────────
//
// Shading model: a key light from the upper left. Limbs are tapered capsules
// filled with a gradient across their width (lit edge → base → shadow edge),
// round parts use radial gradients, and distant parts are slightly darkened.

class _P {
  final Offset o;
  final double s; // pixels per metre at this depth
  final double z; // depth (toward camera = larger)
  const _P(this.o, this.s, this.z);
}

class _Prim {
  final double z;
  final void Function(Canvas) draw;
  const _Prim(this.z, this.draw);
}

const _skin = Color(0xFFE6B48E);
const _palmSkin = Color(0xFFF0C4A4);
const _shirt = Color(0xFF2C3B52);
const _shirtTrim = Color(0xFF41536F);
const _hair = Color(0xFF2A1D17);
const _iris = Color(0xFF4B3122);
const _lash = Color(0xFF241813);
const _lip = Color(0xFFB8665C);
const _nail = Color(0xFFF6D9CF);

/// Screen-space direction toward the key light (upper left).
const _light = Offset(-0.45, -0.89);

Color _lighten(Color c, double t) => Color.lerp(c, Colors.white, t)!;
Color _darken(Color c, double t) => Color.lerp(c, Colors.black, t)!;

// Body proportions (metres, signer space).
const _shoulderR = Vec3(0.18, 1.44, -0.01);
const _upperArm = 0.28, _foreArm = 0.26;
const _neckPivot = Vec3(0, 1.53, 0);
const _headCenter = Vec3(0, 1.655, 0.012);

// Finger layout: index, middle, ring, pinky.
const _knuckleFwd = [0.085, 0.088, 0.084, 0.077];
const _knuckleSide = [0.026, 0.008, -0.010, -0.026];
const _fingerLen = [
  [0.040, 0.025, 0.020],
  [0.044, 0.028, 0.021],
  [0.041, 0.026, 0.020],
  [0.032, 0.020, 0.018],
];
const _fingerRad = [0.0098, 0.0100, 0.0094, 0.0084]; // at the knuckle
const _thumbLen = [0.038, 0.030, 0.026];
const _deg = math.pi / 180;

class _AvatarPainter extends CustomPainter {
  final ValueNotifier<Pose> pose;
  final ValueNotifier<double> yaw;
  final ValueNotifier<double> clock;
  _AvatarPainter(this.pose, this.yaw, this.clock)
      : super(repaint: Listenable.merge([pose, yaw, clock]));

  late Size _size;
  late double _f, _cos, _sin;
  late List<_Prim> _prims;
  static const _camY = 1.33, _camZ = 1.75;

  _P _proj(Vec3 p) {
    // Signer space → world: signer's right is the viewer's left.
    final x = -p.x, z = p.z;
    final xr = x * _cos + z * _sin;
    final zr = -x * _sin + z * _cos;
    final s = _f / (_camZ - zr);
    return _P(
        Offset(_size.width / 2 + xr * s, _size.height * 0.48 - (p.y - _camY) * s),
        s,
        zr);
  }

  /// Gentle depth darkening so far parts recede.
  Color _fog(Color c, double z) =>
      _darken(c, ((0.16 - z) * 0.5).clamp(0.0, 0.2));

  // ── Drawing helpers ─────────────────────────────────────────────────────

  static Paint _across(Offset a, Offset b, double halfW, Color base,
      {double hi = 0.26, double lo = 0.38}) {
    final d = b - a;
    final len = d.distance;
    var n = len < 0.5 ? const Offset(1, 0) : Offset(-d.dy / len, d.dx / len);
    if (n.dx * _light.dx + n.dy * _light.dy < 0) n = -n; // n → lit side
    final mid = (a + b) / 2;
    return Paint()
      ..shader = ui.Gradient.linear(
        mid + n * halfW,
        mid - n * halfW,
        [_lighten(base, hi), base, _darken(base, lo)],
        const [0.0, 0.45, 1.0],
      );
  }

  static void _taper(Canvas cv, Offset a, double ra, Offset b, double rb, Paint p) {
    cv.drawCircle(a, ra, p);
    cv.drawCircle(b, rb, p);
    final d = b - a;
    final len = d.distance;
    if (len < 0.01) return;
    final n = Offset(-d.dy / len, d.dx / len);
    cv.drawPath(
        Path()..addPolygon([a + n * ra, b + n * rb, b - n * rb, a - n * ra], true),
        p);
  }

  /// A tapered, shaded capsule from [a] (radius [ra]) to [b] (radius [rb]).
  void _limb(Vec3 a, Vec3 b, double ra, double rb, Color c,
      {double bias = 0, bool outline = true, double hi = 0.26}) {
    final pa = _proj(a), pb = _proj(b);
    final z = (pa.z + pb.z) / 2 + bias;
    _prims.add(_Prim(z, (cv) {
      final col = _fog(c, z);
      final wa = ra * pa.s, wb = rb * pb.s;
      if (outline) {
        _taper(cv, pa.o, wa + 0.7, pb.o, wb + 0.7,
            Paint()..color = _darken(col, 0.5).withValues(alpha: 0.55));
      }
      _taper(cv, pa.o, wa, pb.o, wb,
          _across(pa.o, pb.o, math.max(wa, wb), col, hi: hi));
    }));
  }

  void _ball(Vec3 c, double r, Color col, {double bias = 0}) {
    final pc = _proj(c);
    final z = pc.z + bias;
    _prims.add(_Prim(z, (cv) {
      final rad = r * pc.s;
      final base = _fog(col, z);
      cv.drawCircle(
          pc.o,
          rad,
          Paint()
            ..shader = ui.Gradient.radial(
              pc.o + _light * rad * 0.4,
              rad * 1.4,
              [_lighten(base, 0.22), base, _darken(base, 0.35)],
              const [0.0, 0.5, 1.0],
            ));
    }));
  }

  @override
  void paint(Canvas canvas, Size size) {
    _size = size;
    _f = math.min(size.height, size.width * 1.15) * _camZ / 1.05;
    _cos = math.cos(yaw.value);
    _sin = math.sin(yaw.value);
    _prims = <_Prim>[];
    canvas.clipRect(Offset.zero & size);

    final t = clock.value;
    final p = pose.value;
    // Idle life: breathing lifts the chest/shoulders, small head drift, blinks.
    final breath = math.sin(t * 2 * math.pi / 3.8) * 0.0035;
    final lift = Vec3(0, breath, 0);
    final phase = t % 4.3;
    final eyeOpen = phase < 0.08
        ? 1 - phase / 0.08
        : phase < 0.17
            ? (phase - 0.08) / 0.09
            : 1.0;

    _torso(lift);

    // ── Neck ──────────────────────────────────────────────────────────────
    _limb(const Vec3(0, 1.455, -0.012) + lift, const Vec3(0, 1.545, -0.004) + lift,
        0.047, 0.041, _skin, bias: -0.06, outline: false, hi: 0.12);

    // ── Head ──────────────────────────────────────────────────────────────
    final pitch = p.pitch + math.sin(t * 0.45) * 0.015;
    final hYaw = p.yaw + math.sin(t * 0.6) * 0.025;
    _head(p, pitch, hYaw, p.roll, lift, eyeOpen);

    // ── Arms & hands ──────────────────────────────────────────────────────
    for (final isRight in [true, false]) {
      final hp = isRight ? p.r : p.l;
      final side = isRight ? 1.0 : -1.0;
      final shoulder = (isRight ? _shoulderR : _shoulderR.mirrored()) + lift;
      final (elbow, wrist) = _solveArm(shoulder, hp.pos, side);
      _limb(shoulder, elbow, 0.054, 0.043, _shirt);
      // Sleeve ends a little before the wrist; skin shows at the wrist.
      final dir = (wrist - elbow).normalized();
      final cuff = wrist - dir * 0.03;
      _limb(elbow, cuff, 0.042, 0.033, _shirt);
      _limb(cuff - dir * 0.004, cuff + dir * 0.002, 0.035, 0.035, _shirtTrim,
          outline: false, bias: 0.001);
      _limb(cuff, wrist + dir * 0.01, 0.025, 0.024, _skin, bias: 0.0005);
      _hand(hp, isRight, wrist);
    }

    _prims.sort((a, b) => a.z.compareTo(b.z));
    for (final pr in _prims) {
      pr.draw(canvas);
    }
  }

  // ── Torso: shaped shirt with collar ───────────────────────────────────────

  void _torso(Vec3 lift) {
    final pts = <Vec3>[
      const Vec3(0.055, 1.475, -0.03) + lift, // neckline right
      const Vec3(0.17, 1.462, -0.035) + lift, // shoulder slope
      const Vec3(0.225, 1.42, -0.04) + lift, // shoulder point
      const Vec3(0.205, 1.25, -0.04), // armpit / chest side
      const Vec3(0.175, 1.05, -0.04), // waist
      const Vec3(0.18, 0.86, -0.04), // hip
      const Vec3(-0.18, 0.86, -0.04),
      const Vec3(-0.175, 1.05, -0.04),
      const Vec3(-0.205, 1.25, -0.04),
      const Vec3(-0.225, 1.42, -0.04) + lift,
      const Vec3(-0.17, 1.462, -0.035) + lift,
      const Vec3(-0.055, 1.475, -0.03) + lift,
    ];
    final pp = pts.map(_proj).toList();
    final neckL = _proj(const Vec3(0.055, 1.475, -0.03) + lift);
    final neckR = _proj(const Vec3(-0.055, 1.475, -0.03) + lift);
    final dip = _proj(const Vec3(0, 1.425, 0.02) + lift);
    final chest = _proj(const Vec3(0, 1.3, 0.02));
    const z = -0.09;

    _prims.add(_Prim(z, (cv) {
      // Smooth outline through the points (midpoint quadratic curves).
      final path = Path();
      final first = Offset.lerp(pp.last.o, pp.first.o, 0.5)!;
      path.moveTo(first.dx, first.dy);
      for (var i = 0; i < pp.length; i++) {
        final cur = pp[i].o;
        final next = pp[(i + 1) % pp.length].o;
        final mid = Offset.lerp(cur, next, 0.5)!;
        path.quadraticBezierTo(cur.dx, cur.dy, mid.dx, mid.dy);
      }
      path.close();
      final bounds = path.getBounds();
      cv.drawPath(
          path,
          Paint()
            ..color = _darken(_shirt, 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
      cv.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(
              bounds.centerLeft,
              bounds.centerRight,
              [_lighten(_shirt, 0.14), _shirt, _darken(_shirt, 0.32)],
              const [0.0, 0.45, 1.0],
            ));
      // Soft chest highlight and lower-body shadow, kept inside the shirt.
      cv.save();
      cv.clipPath(path);
      cv.drawCircle(
          chest.o,
          bounds.width * 0.42,
          Paint()
            ..shader = ui.Gradient.radial(chest.o + const Offset(-8, -10),
                bounds.width * 0.42, [
              Colors.white.withValues(alpha: 0.07),
              Colors.white.withValues(alpha: 0.0),
            ]));
      cv.drawRect(
          Rect.fromLTRB(bounds.left, bounds.bottom - bounds.height * 0.35,
              bounds.right, bounds.bottom),
          Paint()
            ..shader = ui.Gradient.linear(
                Offset(0, bounds.bottom - bounds.height * 0.35),
                Offset(0, bounds.bottom), [
              Colors.black.withValues(alpha: 0.0),
              Colors.black.withValues(alpha: 0.22),
            ]));
      cv.restore();
      // Crew-neck opening (skin in shadow) and collar trim.
      final neck = Path()
        ..moveTo(neckL.o.dx, neckL.o.dy)
        ..quadraticBezierTo(dip.o.dx, dip.o.dy + (dip.o.dy - neckL.o.dy) * 0.6,
            neckR.o.dx, neckR.o.dy)
        ..close();
      cv.drawPath(neck, Paint()..color = _darken(_skin, 0.28));
      final collar = Path()
        ..moveTo(neckL.o.dx, neckL.o.dy)
        ..quadraticBezierTo(dip.o.dx, dip.o.dy + (dip.o.dy - neckL.o.dy) * 0.6,
            neckR.o.dx, neckR.o.dy);
      cv.drawPath(
          collar,
          Paint()
            ..color = _shirtTrim
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 0.012 * dip.s);
    }));
  }

  // ── Head & face ────────────────────────────────────────────────────────────

  void _head(Pose p, double pitch, double hYaw, double roll, Vec3 lift,
      double eyeOpen) {
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final cy = math.cos(hYaw), sy = math.sin(hYaw);
    final cr = math.cos(roll), sr = math.sin(roll);
    Vec3 head(Vec3 q) {
      var d = q - _neckPivot;
      d = Vec3(d.x * cr - d.y * sr, d.x * sr + d.y * cr, d.z);
      d = Vec3(d.x, d.y * cp - d.z * sp, d.y * sp + d.z * cp);
      d = Vec3(d.x * cy + d.z * sy, d.y, -d.x * sy + d.z * cy);
      return _neckPivot + d - const Vec3(0, 0.045, 0) + lift;
    }

    final hc = _proj(head(_headCenter));
    final upP = _proj(head(_headCenter + const Vec3(0, 0.1, 0)));
    final fwdP = _proj(head(_headCenter + const Vec3(0, 0, 0.1)));
    final angle = math.atan2(upP.o.dx - hc.o.dx, -(upP.o.dy - hc.o.dy));
    // How far the face is turned sideways on screen (−1 … 1).
    final turn = ((fwdP.o.dx - hc.o.dx) / (0.1 * hc.s)).clamp(-1.0, 1.0);
    final facing = math.sqrt(math.max(0.0, 1 - turn * turn));
    final rx = 0.087 * hc.s, ry = 0.106 * hc.s;

    // Shadow under the chin, on the neck.
    final chin = _proj(head(const Vec3(0, 1.56, 0.0)));
    _prims.add(_Prim(hc.z - 0.05, (cv) {
      cv.drawOval(
          Rect.fromCenter(center: chin.o, width: rx * 1.2, height: ry * 0.4),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.22)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    }));

    // Back hair volume.
    _prims.add(_Prim(hc.z - 0.03, (cv) {
      cv.save();
      cv.translate(hc.o.dx, hc.o.dy);
      cv.rotate(angle);
      cv.drawOval(
          Rect.fromCenter(
              center: Offset(-turn * rx * 0.2, -ry * 0.1),
              width: rx * 2.18,
              height: ry * 2.0),
          Paint()
            ..shader = ui.Gradient.radial(Offset(-rx * 0.4, -ry * 0.6), rx * 2.2,
                [_lighten(_hair, 0.12), _hair, _darken(_hair, 0.4)],
                const [0.0, 0.5, 1.0]));
      cv.restore();
    }));

    // Ears.
    for (final sx in [-1.0, 1.0]) {
      _ball(head(Vec3(sx * 0.088, 1.648, 0.0)), 0.021, _skin, bias: -0.045);
    }

    // Face: an egg shape (cranium + narrower jaw), lit from the upper left,
    // with the front hair (fringe) on top.
    _prims.add(_Prim(hc.z, (cv) {
      cv.save();
      cv.translate(hc.o.dx, hc.o.dy);
      cv.rotate(angle);
      final skinPaint = Paint()
        ..shader = ui.Gradient.radial(
            Offset(-rx * 0.35 + turn * rx * 0.2, -ry * 0.35), rx * 2.0,
            [_lighten(_skin, 0.16), _skin, _darken(_skin, 0.3)],
            const [0.0, 0.5, 1.0]);
      final face = Path()
        ..addOval(Rect.fromCenter(
            center: Offset(0, -ry * 0.08), width: rx * 2, height: ry * 1.75))
        ..addOval(Rect.fromCenter(
            center: Offset(turn * rx * 0.12, ry * 0.3),
            width: rx * 1.55,
            height: ry * 1.35));
      cv.drawPath(
          face,
          Paint()
            ..color = _darken(_skin, 0.5).withValues(alpha: 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4);
      cv.drawPath(face, skinPaint);

      // Fringe: hair above a hairline that sweeps across the forehead.
      cv.save();
      cv.clipPath(Path()
        ..addOval(Rect.fromCenter(
            center: Offset(0, -ry * 0.1), width: rx * 2.1, height: ry * 1.85)));
      final shift = turn * rx * 0.45;
      final hairPath = Path()
        ..moveTo(-rx * 1.2, -ry * 1.3)
        ..lineTo(rx * 1.2, -ry * 1.3)
        ..lineTo(rx * 1.2, -ry * 0.05)
        ..quadraticBezierTo(rx * 0.95 + shift, -ry * 0.5, rx * 0.3 + shift,
            -ry * 0.52)
        ..quadraticBezierTo(-rx * 0.2 + shift, -ry * 0.38, -rx * 0.75 + shift,
            -ry * 0.42)
        ..quadraticBezierTo(-rx * 1.0, -ry * 0.3, -rx * 1.2, -ry * 0.02)
        ..close();
      cv.drawPath(
          hairPath,
          Paint()
            ..shader = ui.Gradient.linear(Offset(-rx, -ry), Offset(rx, 0),
                [_lighten(_hair, 0.22), _hair, _darken(_hair, 0.3)],
                const [0.0, 0.5, 1.0]));
      cv.restore();
      cv.restore();
    }));

    // Features are drawn only while they face the camera.
    void feature(Vec3 at, void Function(Canvas, _P) draw) {
      final pp = _proj(head(at));
      if (pp.z - hc.z < 0.03) return;
      _prims.add(_Prim(pp.z, (cv) {
        cv.save();
        cv.translate(pp.o.dx, pp.o.dy);
        cv.rotate(angle);
        draw(cv, pp);
        cv.restore();
      }));
    }

    // Cheeks (soft blush).
    for (final sx in [-1.0, 1.0]) {
      feature(Vec3(sx * 0.048, 1.628, 0.078), (cv, pp) {
        final r = 0.022 * pp.s;
        cv.drawCircle(
            Offset.zero,
            r,
            Paint()
              ..shader = ui.Gradient.radial(Offset.zero, r, [
                const Color(0xFFE88A80).withValues(alpha: 0.22),
                const Color(0x00E88A80),
              ]));
      });
    }

    // Eyes: white, iris, pupil, catch-light, upper lid & lashes; they blink.
    for (final sx in [-1.0, 1.0]) {
      feature(Vec3(sx * 0.033, 1.664, 0.084), (cv, pp) {
        final w = 0.0195 * pp.s * (0.35 + 0.65 * facing);
        final hgt = 0.0105 * pp.s;
        final open = eyeOpen.clamp(0.0, 1.0);
        if (open > 0.15) {
          final eyeRect =
              Rect.fromCenter(center: Offset.zero, width: w, height: hgt * open);
          final eye = Path()..addOval(eyeRect);
          cv.drawPath(eye, Paint()..color = const Color(0xFFF7F2EE));
          cv.save();
          cv.clipPath(eye);
          final irisC = Offset(-turn * w * 0.15, 0);
          cv.drawCircle(irisC, hgt * 0.62, Paint()..color = _iris);
          cv.drawCircle(irisC, hgt * 0.3, Paint()..color = Colors.black);
          cv.drawCircle(irisC + Offset(-hgt * 0.18, -hgt * 0.2), hgt * 0.13,
              Paint()..color = Colors.white.withValues(alpha: 0.9));
          // Lid shadow on the top of the eyeball.
          cv.drawRect(
              Rect.fromLTRB(-w, -hgt, w, -hgt * open * 0.25),
              Paint()..color = _darken(_skin, 0.3).withValues(alpha: 0.25));
          cv.restore();
        }
        // Upper lid line with lashes.
        final lid = Path()
          ..moveTo(-w * 0.55, hgt * 0.05)
          ..quadraticBezierTo(0, -hgt * open * 1.05, w * 0.55, hgt * 0.05);
        cv.drawPath(
            lid,
            Paint()
              ..color = _lash
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = math.max(1.2, 0.0022 * pp.s));
        // Crease above the lid.
        final crease = Path()
          ..moveTo(-w * 0.45, -hgt * 0.75)
          ..quadraticBezierTo(0, -hgt * 1.35, w * 0.45, -hgt * 0.75);
        cv.drawPath(
            crease,
            Paint()
              ..color = _darken(_skin, 0.25).withValues(alpha: 0.6)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8);
      });

      // Eyebrows — raised for questions, inner end lifts most.
      final lift = p.brow * 0.012;
      feature(Vec3(sx * 0.036, 1.69, 0.088), (cv, pp) {
        final w = 0.026 * pp.s * (0.35 + 0.65 * facing);
        final up = lift * pp.s;
        // sx = -1 is the signer's right (viewer's left): inner end is +x.
        final inner = Offset(-sx * w * 0.5, -up * 1.2);
        final outer = Offset(sx * w * 0.5, -up * 0.6 + 0.002 * pp.s);
        final brow = Path()
          ..moveTo(inner.dx, inner.dy)
          ..quadraticBezierTo(sx * w * 0.05, -0.004 * pp.s - up, outer.dx, outer.dy);
        cv.drawPath(
            brow,
            Paint()
              ..color = _hair
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 0.0048 * pp.s);
      });
    }

    // Nose: soft bridge shadow, rounded tip, nostrils.
    feature(const Vec3(0, 1.632, 0.104), (cv, pp) {
      final s = pp.s;
      final side = turn >= 0 ? 1.0 : -1.0;
      cv.drawPath(
          Path()
            ..moveTo(side * 0.004 * s, -0.03 * s)
            ..quadraticBezierTo(side * 0.008 * s, -0.008 * s, side * 0.009 * s,
                0.002 * s),
          Paint()
            ..color = _darken(_skin, 0.3).withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1);
      cv.drawCircle(
          Offset(-turn * 0.004 * s, 0),
          0.0105 * s,
          Paint()
            ..shader = ui.Gradient.radial(Offset(-0.004 * s, -0.004 * s),
                0.013 * s, [_lighten(_skin, 0.12), _skin, _darken(_skin, 0.2)],
                const [0.0, 0.55, 1.0]));
      for (final nx in [-1.0, 1.0]) {
        cv.drawOval(
            Rect.fromCenter(
                center: Offset(nx * 0.0055 * s - turn * 0.004 * s, 0.006 * s),
                width: 0.0045 * s,
                height: 0.0026 * s),
            Paint()..color = _darken(_skin, 0.55).withValues(alpha: 0.7));
      }
    });

    // Mouth: upper & lower lip; opens with p.mouth.
    feature(const Vec3(0, 1.604, 0.092), (cv, pp) {
      final s = pp.s;
      final w = 0.044 * s * (0.4 + 0.6 * facing);
      final h = 0.007 * s;
      final open = p.mouth * h * 1.6;
      if (open > 0.5) {
        cv.drawOval(
            Rect.fromCenter(
                center: Offset(0, open * 0.3), width: w * 0.8, height: open),
            Paint()..color = const Color(0xFF4A1E1C));
      }
      final upper = Path()
        ..moveTo(-w / 2, 0)
        ..cubicTo(-w * 0.25, -h * 0.9, -w * 0.08, -h * 0.55, 0, -h * 0.35)
        ..cubicTo(w * 0.08, -h * 0.55, w * 0.25, -h * 0.9, w / 2, 0)
        ..quadraticBezierTo(0, h * 0.15, -w / 2, 0)
        ..close();
      cv.drawPath(upper, Paint()..color = _darken(_lip, 0.12));
      final lower = Path()
        ..moveTo(-w * 0.42, open + h * 0.1)
        ..quadraticBezierTo(0, open + h * 1.35, w * 0.42, open + h * 0.1)
        ..quadraticBezierTo(0, open + h * 0.25, -w * 0.42, open + h * 0.1)
        ..close();
      cv.drawPath(
          lower,
          Paint()
            ..shader = ui.Gradient.linear(Offset(0, open), Offset(0, open + h * 1.3),
                [_lip, _lighten(_lip, 0.15)]));
      cv.drawPath(
          Path()
            ..moveTo(-w / 2, 0)
            ..quadraticBezierTo(0, h * 0.25 + open * 0.2, w / 2, 0),
          Paint()
            ..color = _darken(_lip, 0.45)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.0);
    });
  }


  // ── Arm IK ─────────────────────────────────────────────────────────────────

  (Vec3, Vec3) _solveArm(Vec3 s, Vec3 target, double side) {
    final d = target - s;
    var len = d.length;
    const maxLen = _upperArm + _foreArm - 0.002;
    final dir = d.normalized(const Vec3(0, -1, 0));
    if (len > maxLen) len = maxLen;
    if (len < 0.08) len = 0.08;
    final wrist = s + dir * len;
    final a = (_upperArm * _upperArm - _foreArm * _foreArm + len * len) / (2 * len);
    final hgt = math.sqrt(math.max(0, _upperArm * _upperArm - a * a));
    final pole = Vec3(side * 0.45, -1, -0.35);
    final perp = (pole - dir * pole.dot(dir)).normalized(Vec3(side, 0, 0));
    return (s + dir * a + perp * hgt, wrist);
  }

  // ── Hand ───────────────────────────────────────────────────────────────────

  void _hand(HandPose hp, bool isRight, Vec3 wrist) {
    final f = hp.f.normalized();
    final n = (hp.n - f * hp.n.dot(f)).normalized(const Vec3(0, 0, 1));
    // Thumb side of the hand (mirror for the left hand).
    final s = isRight ? n.cross(f) : f.cross(n);
    final sh = hp.shape;

    // Does the palm face the camera? (world x is mirrored, then view yaw.)
    final nzWorld = n.x * _sin + n.z * _cos;
    final palmVisible = nzWorld > 0;

    final knuckles = [
      for (var i = 0; i < 4; i++) wrist + f * _knuckleFwd[i] + s * _knuckleSide[i]
    ];
    final palmPts = [
      wrist + s * 0.025 + f * 0.012,
      knuckles[0] + s * 0.004,
      knuckles[1] + f * 0.003,
      knuckles[2] + f * 0.002,
      knuckles[3] - s * 0.004,
      wrist - s * 0.023 + f * 0.01,
    ];
    final pp = palmPts.map(_proj).toList();
    final pz = pp.fold<double>(0, (a, e) => a + e.z) / pp.length;
    _prims.add(_Prim(pz, (cv) {
      final col = _fog(palmVisible ? _palmSkin : _skin, pz);
      final path = Path()..addPolygon([for (final q in pp) q.o], true);
      final b = path.getBounds();
      final sw = 0.016 * pp.first.s;
      cv.drawPath(
          path,
          Paint()
            ..color = _darken(col, 0.45).withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = sw + 1.4);
      final fill = Paint()
        ..shader = ui.Gradient.linear(b.topLeft, b.bottomRight,
            [_lighten(col, 0.14), col, _darken(col, 0.22)], const [0.0, 0.5, 1.0]);
      cv.drawPath(
          path,
          Paint()
            ..shader = fill.shader
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = sw);
      cv.drawPath(path, fill);
      if (palmVisible) {
        // Palm crease.
        final c1 = _proj(wrist + f * 0.05 + s * 0.02).o;
        final c2 = _proj(wrist + f * 0.04 - s * 0.015).o;
        cv.drawLine(
            c1,
            c2,
            Paint()
              ..color = _darken(col, 0.25).withValues(alpha: 0.5)
              ..strokeWidth = 0.9
              ..strokeCap = StrokeCap.round);
      }
    }));

    // Fingers: tapered segments; curl rotates each one toward the palm.
    const spreadSign = [1.0, 0.33, -0.33, -1.0];
    for (var i = 0; i < 4; i++) {
      final c = sh.curl[i + 1];
      final base = (f + s * (math.tan(sh.spread * 9 * _deg) * spreadSign[i]))
          .normalized(f);
      final angles = [c * 75 * _deg, c * 170 * _deg, c * 230 * _deg];
      var a = knuckles[i];
      var r = _fingerRad[i];
      Vec3 lastDir = base;
      for (var j = 0; j < 3; j++) {
        final d = base * math.cos(angles[j]) + n * math.sin(angles[j]);
        final b = a + d * _fingerLen[i][j];
        final r2 = r * (j == 2 ? 0.8 : 0.9);
        _limb(a, b, r, r2, _skin);
        a = b;
        r = r2;
        lastDir = d;
      }
      if (!palmVisible) {
        // Fingernail on the back of the fingertip.
        final back = (n * -1);
        _limb(a - lastDir * 0.011 + back * 0.004, a - lastDir * 0.003 + back * 0.004,
            0.0048, 0.0045, _nail,
            outline: false, bias: 0.0008, hi: 0.15);
      }
    }

    // Thumb: from tucked across the palm (thumbOut 0) to out to the side (1).
    final across = (f * 0.7 + n * 0.7).normalized();
    final out = (f * 0.5 + s * 0.85 + n * 0.12).normalized();
    final seg0 = Vec3.lerp(across, out, sh.thumbOut).normalized(out);
    final bendTo = (-s * 0.8 + n * 0.6);
    final bendPerp = (bendTo - seg0 * bendTo.dot(seg0)).normalized(n);
    final tc = sh.curl[0];
    final thumbAngles = [0.0, tc * 55 * _deg, tc * 110 * _deg];
    var a = wrist + f * 0.02 + s * 0.022 + n * 0.012;
    const thumbRad = [0.0145, 0.0118, 0.0102];
    for (var j = 0; j < 3; j++) {
      final d = seg0 * math.cos(thumbAngles[j]) + bendPerp * math.sin(thumbAngles[j]);
      final b = a + d * _thumbLen[j];
      _limb(a, b, thumbRad[j], j == 2 ? 0.0085 : thumbRad[j + 1], _skin);
      a = b;
    }
  }

  @override
  bool shouldRepaint(_AvatarPainter old) =>
      old.pose != pose || old.yaw != yaw || old.clock != clock;
}
