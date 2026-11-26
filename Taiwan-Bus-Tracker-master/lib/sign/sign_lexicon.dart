// Sign lexicon — 3D math primitives, handshapes and keyframed sign definitions
// for the signing avatar (see sign_avatar.dart).
//
// All coordinates are in *signer space* (metres):
//   x = signer's right, y = up (floor = 0), z = signer's forward (toward viewer)
// The right hand is the dominant hand. Positions are WRIST positions; the
// arm is solved with 2-bone IK so only the wrist + hand orientation is authored.
//
// NOTE: these signs are simplified approximations for illustration. They have
// NOT been verified by a Taiwan Sign Language (TSL) signer — have a Deaf
// signer review and correct them before relying on them with real users.

import 'dart:math' as math;

// ─── Vector math ──────────────────────────────────────────────────────────────

class Vec3 {
  final double x, y, z;
  const Vec3(this.x, this.y, this.z);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);
  Vec3 operator -() => Vec3(-x, -y, -z);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(x * x + y * y + z * z);

  Vec3 normalized([Vec3 fallback = const Vec3(0, 1, 0)]) {
    final l = length;
    return l < 1e-9 ? fallback : Vec3(x / l, y / l, z / l);
  }

  Vec3 mirrored() => Vec3(-x, y, z);

  static Vec3 lerp(Vec3 a, Vec3 b, double t) =>
      Vec3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t);
}

/// Normalised direction helper for authoring.
Vec3 v(double x, double y, double z) => Vec3(x, y, z).normalized();

const up = Vec3(0, 1, 0);
const down = Vec3(0, -1, 0);
const fwd = Vec3(0, 0, 1);
const back = Vec3(0, 0, -1);
const right = Vec3(1, 0, 0); // signer's right
const left = Vec3(-1, 0, 0); // signer's left

// ─── Handshapes ───────────────────────────────────────────────────────────────

class HandShape {
  /// Curl per finger 0 (straight) … 1 (fully bent): thumb, index, middle, ring, pinky.
  final List<double> curl;

  /// Thumb abduction: 0 = tucked across the palm, 1 = out to the side.
  final double thumbOut;

  /// Finger spread: 0 = together, 1 = wide.
  final double spread;

  const HandShape(this.curl, {this.thumbOut = 0.2, this.spread = 0});

  static HandShape lerp(HandShape a, HandShape b, double t) => HandShape(
        List.generate(5, (i) => a.curl[i] + (b.curl[i] - a.curl[i]) * t),
        thumbOut: a.thumbOut + (b.thumbOut - a.thumbOut) * t,
        spread: a.spread + (b.spread - a.spread) * t,
      );
}

const Map<String, HandShape> kShapes = {
  'relaxed': HandShape([0.2, 0.25, 0.3, 0.35, 0.4], thumbOut: 0.3, spread: 0.1),
  'flat': HandShape([0, 0, 0, 0, 0], thumbOut: 0.15),
  'open5': HandShape([0, 0, 0, 0, 0], thumbOut: 1, spread: 1),
  'fist': HandShape([0.5, 1, 1, 1, 1], thumbOut: 0),
  'one': HandShape([0.5, 0, 1, 1, 1], thumbOut: 0),
  'two': HandShape([0.5, 0, 0, 1, 1], thumbOut: 0, spread: 0.8),
  'three': HandShape([0.5, 0, 0, 0, 1], thumbOut: 0, spread: 0.7),
  'four': HandShape([0.6, 0, 0, 0, 0], thumbOut: 0, spread: 0.6),
  'thumbUp': HandShape([0, 1, 1, 1, 1], thumbOut: 1),
  'thumbBow': HandShape([0.8, 1, 1, 1, 1], thumbOut: 1),
  'O': HandShape([0.5, 0.6, 0.65, 0.7, 0.75], thumbOut: 0.6),
  'claw': HandShape([0.2, 0.4, 0.4, 0.4, 0.4], thumbOut: 0.8, spread: 0.8),
  'bent': HandShape([0.2, 0.45, 0.45, 0.45, 0.45], thumbOut: 0.3),
  'wiggleA': HandShape([0, 0.45, 0, 0.45, 0], thumbOut: 1, spread: 0.9),
  'wiggleB': HandShape([0, 0, 0.45, 0, 0.45], thumbOut: 1, spread: 0.9),
};

// ─── Poses ────────────────────────────────────────────────────────────────────

class HandPose {
  final Vec3 pos; // wrist
  final Vec3 f; // direction the (straight) fingers point
  final Vec3 n; // palm normal — the direction the palm faces
  final HandShape shape;
  const HandPose(this.pos, this.f, this.n, this.shape);

  HandPose mirrored() =>
      HandPose(pos.mirrored(), f.mirrored(), n.mirrored(), shape);

  static HandPose lerp(HandPose a, HandPose b, double t) => HandPose(
        Vec3.lerp(a.pos, b.pos, t),
        Vec3.lerp(a.f, b.f, t).normalized(b.f),
        Vec3.lerp(a.n, b.n, t).normalized(b.n),
        HandShape.lerp(a.shape, b.shape, t),
      );
}

/// Authoring helper: wrist position, finger direction, palm direction, shape.
/// The palm direction is made perpendicular to the finger direction for you.
HandPose h(double x, double y, double z, Vec3 f, Vec3 n, String shape) {
  final fn = f.normalized();
  final nn = (n - fn * n.dot(fn)).normalized(const Vec3(0, 0, 1));
  return HandPose(Vec3(x, y, z), fn, nn, kShapes[shape]!);
}

class Pose {
  final HandPose r, l;
  final double pitch; // head nod (+ = down)
  final double yaw; // head turn
  final double roll; // head tilt
  final double brow; // 0 neutral … 1 raised (yes/no & wh-questions)
  final double mouth; // 0 closed … 1 open
  const Pose(this.r, this.l,
      {this.pitch = 0, this.yaw = 0, this.roll = 0, this.brow = 0, this.mouth = 0});

  static Pose lerp(Pose a, Pose b, double t) => Pose(
        HandPose.lerp(a.r, b.r, t),
        HandPose.lerp(a.l, b.l, t),
        pitch: a.pitch + (b.pitch - a.pitch) * t,
        yaw: a.yaw + (b.yaw - a.yaw) * t,
        roll: a.roll + (b.roll - a.roll) * t,
        brow: a.brow + (b.brow - a.brow) * t,
        mouth: a.mouth + (b.mouth - a.mouth) * t,
      );
}

final HandPose kRestR = h(0.21, 1.0, 0.06, down, left, 'relaxed');
final HandPose kRestL = kRestR.mirrored();
final Pose kRestPose = Pose(kRestR, kRestL);

// ─── Signs ────────────────────────────────────────────────────────────────────

/// One keyframe. Null fields keep the previous keyframe's value (or the rest
/// pose / neutral face for the first keyframe of a sign).
class KF {
  final HandPose? r, l;
  final double? pitch, yaw, roll, brow, mouth;
  final int ms; // time to move into this keyframe
  final int hold; // time to hold it
  const KF(
      {this.r,
      this.l,
      this.pitch,
      this.yaw,
      this.roll,
      this.brow,
      this.mouth,
      this.ms = 280,
      this.hold = 80});
}

class Sign {
  final List<KF> frames;
  const Sign(this.frames);

  /// Fills in null fields → concrete poses with their timing.
  List<(Pose, int, int)> resolve() {
    final out = <(Pose, int, int)>[];
    HandPose r = kRestR, l = kRestL;
    double pitch = 0, yaw = 0, roll = 0, brow = 0, mouth = 0;
    for (final k in frames) {
      r = k.r ?? r;
      l = k.l ?? l;
      pitch = k.pitch ?? pitch;
      yaw = k.yaw ?? yaw;
      roll = k.roll ?? roll;
      brow = k.brow ?? brow;
      mouth = k.mouth ?? mouth;
      out.add((
        Pose(r, l, pitch: pitch, yaw: yaw, roll: roll, brow: brow, mouth: mouth),
        k.ms,
        k.hold
      ));
    }
    return out;
  }
}

/// A unit the avatar signs, plus the caption shown while it is signed.
class SignToken {
  final String gloss;
  final String caption;
  const SignToken(this.gloss, this.caption);
}

// Reusable left-hand "platform": flat hand, palm up, fingers toward the right.
final _lPlat = h(-0.05, 1.19, 0.30, v(1, 0, 1.2), up, 'flat');
// Left flat hand, palm down (back of hand up).
final _lBack = h(-0.12, 1.22, 0.28, right, down, 'flat');
// Neutral signing location for the dominant hand.
const _nx = 0.12, _ny = 1.32, _nz = 0.30;

const _q = 1.0; // raised brows for questions

HandPose _digit(String shape) => h(_nx, 1.38, _nz, up, fwd, shape);

Sign _number(int d) {
  if (d == 0) {
    return Sign([
      KF(r: _digit('O'), ms: 260, hold: 260),
    ]);
  }
  const shapes = ['one', 'two', 'three', 'four', 'open5'];
  if (d <= 5) {
    return Sign([
      KF(r: _digit(shapes[d - 1]), ms: 260, hold: 260),
    ]);
  }
  // 6–9: left hand shows five, right hand adds 1–4.
  final l5 = h(_nx, 1.38, _nz, up, fwd, 'open5').mirrored();
  return Sign([
    KF(r: _digit(shapes[d - 6]), l: l5, ms: 300, hold: 320),
  ]);
}

final Map<String, Sign> kSigns = {
  'HELLO': Sign([
    KF(r: h(0.16, 1.56, 0.12, v(-0.3, 1, 0.2), fwd, 'flat'), ms: 350),
    KF(r: h(0.30, 1.58, 0.26, v(0.2, 1, 0), fwd, 'flat'), ms: 300, hold: 150),
  ]),
  'THANK-YOU': Sign([
    KF(r: h(0.08, 1.30, 0.30, fwd, left, 'thumbUp'), ms: 320),
    KF(r: h(0.08, 1.30, 0.30, fwd, left, 'thumbBow'), pitch: 0.15, ms: 180),
    KF(r: h(0.08, 1.30, 0.30, fwd, left, 'thumbUp'), pitch: 0, ms: 180),
    KF(r: h(0.08, 1.30, 0.30, fwd, left, 'thumbBow'), pitch: 0.15, ms: 180),
    KF(r: h(0.08, 1.30, 0.30, fwd, left, 'thumbUp'), pitch: 0, ms: 180),
  ]),
  'ME': Sign([
    KF(r: h(0.06, 1.28, 0.22, back, left, 'one'), ms: 300),
    KF(r: h(0.06, 1.28, 0.18, back, left, 'one'), ms: 150, hold: 120),
  ]),
  'YOU': Sign([
    KF(r: h(0.08, 1.30, 0.30, fwd, down, 'one'), ms: 300),
    KF(r: h(0.08, 1.30, 0.38, fwd, down, 'one'), ms: 160, hold: 140),
  ]),
  'WANT': Sign([
    KF(r: h(0.08, 1.25, 0.40, fwd, up, 'claw'), ms: 320),
    KF(r: h(0.06, 1.27, 0.20, fwd, up, 'O'), ms: 300, hold: 120),
  ]),
  'GO': Sign([
    KF(r: h(0.10, 1.30, 0.20, up, fwd, 'one'), ms: 300),
    KF(r: h(0.16, 1.32, 0.46, v(0, 0.3, 1), down, 'one'), ms: 300, hold: 120),
  ]),
  'BUS': Sign([
    // Two fists turning a steering wheel.
    KF(
        r: h(0.12, 1.25, 0.32, v(0, 0.4, 1), left, 'fist'),
        l: h(0.12, 1.25, 0.32, v(0, 0.4, 1), left, 'fist').mirrored(),
        ms: 320),
    KF(
        r: h(0.10, 1.33, 0.32, v(0, 0.4, 1), left, 'fist'),
        l: h(0.10, 1.17, 0.32, v(0, 0.4, 1), left, 'fist').mirrored(),
        ms: 240),
    KF(
        r: h(0.10, 1.17, 0.32, v(0, 0.4, 1), left, 'fist'),
        l: h(0.10, 1.33, 0.32, v(0, 0.4, 1), left, 'fist').mirrored(),
        ms: 300),
    KF(
        r: h(0.12, 1.25, 0.32, v(0, 0.4, 1), left, 'fist'),
        l: h(0.12, 1.25, 0.32, v(0, 0.4, 1), left, 'fist').mirrored(),
        ms: 240),
  ]),
  'STOP': Sign([
    // Edge of the right hand chops down onto the left palm.
    KF(r: h(0.04, 1.40, 0.30, fwd, left, 'flat'), l: _lPlat, ms: 320),
    KF(r: h(0.03, 1.24, 0.30, fwd, left, 'flat'), ms: 160, hold: 160),
  ]),
  'WHERE': Sign([
    KF(r: h(0.12, 1.36, 0.30, up, fwd, 'one'), brow: _q, roll: 0.08, ms: 280),
    KF(r: h(0.18, 1.36, 0.30, v(0.15, 1, 0), fwd, 'one'), ms: 160),
    KF(r: h(0.07, 1.36, 0.30, v(-0.15, 1, 0), fwd, 'one'), ms: 200),
    KF(r: h(0.16, 1.36, 0.30, v(0.15, 1, 0), fwd, 'one'), ms: 200, hold: 120),
  ]),
  'WHEN': Sign([
    // Tap the left wrist (watch).
    KF(
        r: h(0.06, 1.33, 0.29, v(-1, -0.6, 0), fwd, 'one'),
        l: h(-0.06, 1.22, 0.30, right, down, 'fist'),
        brow: _q,
        ms: 320),
    KF(r: h(0.06, 1.28, 0.29, v(-1, -0.6, 0), fwd, 'one'), ms: 140),
    KF(r: h(0.06, 1.33, 0.29, v(-1, -0.6, 0), fwd, 'one'), ms: 140),
    KF(r: h(0.06, 1.28, 0.29, v(-1, -0.6, 0), fwd, 'one'), ms: 140, hold: 120),
  ]),
  'ARRIVE': Sign([
    KF(r: h(0.14, 1.36, 0.12, fwd, down, 'flat'), l: _lPlat, ms: 320),
    KF(r: h(0.03, 1.22, 0.33, fwd, down, 'flat'), ms: 300, hold: 160),
  ]),
  'WAIT': Sign([
    KF(
        r: h(0.12, 1.20, 0.30, fwd, up, 'wiggleA'),
        l: h(0.12, 1.20, 0.30, fwd, up, 'wiggleA').mirrored(),
        ms: 320),
    KF(
        r: h(0.12, 1.20, 0.30, fwd, up, 'wiggleB'),
        l: h(0.12, 1.20, 0.30, fwd, up, 'wiggleB').mirrored(),
        ms: 180),
    KF(
        r: h(0.12, 1.20, 0.30, fwd, up, 'wiggleA'),
        l: h(0.12, 1.20, 0.30, fwd, up, 'wiggleA').mirrored(),
        ms: 180),
    KF(
        r: h(0.12, 1.20, 0.30, fwd, up, 'wiggleB'),
        l: h(0.12, 1.20, 0.30, fwd, up, 'wiggleB').mirrored(),
        ms: 180),
  ]),
  'MINUTE': Sign([
    // Index ticks like a clock hand against the left palm.
    KF(
        r: h(0.04, 1.28, 0.31, up, left, 'one'),
        l: h(-0.03, 1.25, 0.30, up, right, 'flat'),
        ms: 320),
    KF(r: h(0.04, 1.28, 0.31, v(0.6, 0.8, 0), left, 'one'), ms: 260, hold: 120),
  ]),
  'HOW-MANY': Sign([
    KF(r: h(_nx, 1.25, 0.32, fwd, up, 'fist'), brow: _q, ms: 300),
    KF(r: h(_nx, 1.27, 0.34, fwd, up, 'open5'), ms: 200),
    KF(r: h(_nx, 1.25, 0.32, fwd, up, 'fist'), ms: 200),
    KF(r: h(_nx, 1.27, 0.34, fwd, up, 'open5'), ms: 200, hold: 120),
  ]),
  'HELP': Sign([
    KF(r: h(0.02, 1.25, 0.30, fwd, left, 'thumbUp'), l: _lPlat, ms: 320),
    KF(
        r: h(0.02, 1.36, 0.30, fwd, left, 'thumbUp'),
        l: h(-0.05, 1.30, 0.30, v(1, 0, 1.2), up, 'flat'),
        ms: 320,
        hold: 120),
  ]),
  'PLEASE': Sign([
    KF(r: h(0.10, 1.22, 0.18, fwd, up, 'flat'), pitch: 0.1, ms: 300),
    KF(r: h(0.16, 1.20, 0.40, fwd, up, 'flat'), pitch: 0, ms: 320, hold: 120),
  ]),
  'SORRY': Sign([
    KF(r: h(0.03, 1.32, 0.17, up, back, 'fist'), pitch: 0.12, ms: 300),
    KF(r: h(0.06, 1.35, 0.17, up, back, 'fist'), ms: 160),
    KF(r: h(0.03, 1.38, 0.17, up, back, 'fist'), ms: 160),
    KF(r: h(0.00, 1.35, 0.17, up, back, 'fist'), ms: 160),
    KF(r: h(0.03, 1.32, 0.17, up, back, 'fist'), pitch: 0, ms: 160),
  ]),
  'YES': Sign([
    KF(r: h(_nx, _ny, _nz, fwd, down, 'fist'), pitch: 0.2, ms: 280),
    KF(r: h(_nx, _ny, _nz, v(0, -0.7, 1), down, 'fist'), pitch: -0.05, ms: 170),
    KF(r: h(_nx, _ny, _nz, fwd, down, 'fist'), pitch: 0.2, ms: 170),
    KF(r: h(_nx, _ny, _nz, v(0, -0.7, 1), down, 'fist'), pitch: 0, ms: 170),
  ]),
  'NO': Sign([
    KF(r: h(0.10, 1.32, 0.30, up, fwd, 'flat'), yaw: 0.3, ms: 280),
    KF(r: h(0.04, 1.32, 0.30, up, fwd, 'flat'), yaw: -0.3, ms: 170),
    KF(r: h(0.16, 1.32, 0.30, up, fwd, 'flat'), yaw: 0.3, ms: 170),
    KF(r: h(0.06, 1.32, 0.30, up, fwd, 'flat'), yaw: 0, ms: 170),
  ]),
  'GOOD': Sign([
    KF(r: h(0.10, 1.32, 0.28, fwd, left, 'thumbUp'), ms: 300),
    KF(r: h(0.10, 1.32, 0.36, fwd, left, 'thumbUp'), pitch: 0.1, ms: 200, hold: 200),
  ]),
  'NEXT': Sign([
    KF(r: h(0.10, 1.30, 0.22, up, fwd, 'one'), ms: 300),
    KF(r: h(0.16, 1.36, 0.36, v(0, 1, 1), down, 'one'), ms: 180),
    KF(r: h(0.20, 1.30, 0.48, fwd, down, 'one'), ms: 180, hold: 120),
  ]),
  'GET-OFF': Sign([
    // "Legs" (V hand) hop off the vehicle (left hand).
    KF(r: h(0.02, 1.42, 0.30, down, back, 'two'), l: _lBack, ms: 320),
    KF(r: h(0.14, 1.40, 0.34, down, back, 'two'), ms: 180),
    KF(r: h(0.18, 1.18, 0.34, down, back, 'two'), ms: 220, hold: 120),
  ]),
  'GET-ON': Sign([
    KF(r: h(0.18, 1.18, 0.34, down, back, 'two'), l: _lBack, ms: 320),
    KF(r: h(0.14, 1.44, 0.32, down, back, 'two'), ms: 220),
    KF(r: h(0.02, 1.42, 0.30, down, back, 'two'), ms: 180, hold: 120),
  ]),
  'DEAF': Sign([
    KF(r: h(0.15, 1.50, 0.06, up, left, 'one'), ms: 320, hold: 100),
    KF(r: h(0.03, 1.45, 0.15, up, back, 'one'), ms: 260, hold: 120),
  ]),
  'WRITE': Sign([
    // Index "writes" on the left palm — also used for words with no sign.
    KF(r: h(0.00, 1.30, 0.32, v(-0.3, -1, 0.5), left, 'one'), l: _lPlat, ms: 320),
    KF(r: h(0.06, 1.29, 0.30, v(-0.3, -1, 0.5), left, 'one'), ms: 150),
    KF(r: h(0.02, 1.30, 0.34, v(-0.3, -1, 0.5), left, 'one'), ms: 150),
    KF(r: h(0.08, 1.29, 0.32, v(-0.3, -1, 0.5), left, 'one'), ms: 150, hold: 200),
  ]),
  'AGAIN': Sign([
    KF(r: h(0.12, 1.32, 0.30, up, left, 'bent'), l: _lPlat, ms: 320),
    KF(r: h(0.02, 1.26, 0.30, down, left, 'bent'), ms: 260, hold: 120),
  ]),
  'SLOW': Sign([
    KF(r: h(0.04, 1.27, 0.30, fwd, down, 'flat'), l: _lBack, ms: 320),
    KF(r: h(-0.10, 1.27, 0.28, fwd, down, 'flat'), ms: 750, hold: 100),
  ]),
  'UNDERSTAND': Sign([
    KF(r: h(0.15, 1.56, 0.10, up, left, 'one'), ms: 320),
    KF(r: h(0.15, 1.53, 0.10, up, left, 'one'), pitch: 0.12, ms: 140),
    KF(r: h(0.15, 1.56, 0.10, up, left, 'one'), pitch: 0, ms: 140),
    KF(r: h(0.15, 1.53, 0.10, up, left, 'one'), pitch: 0.12, ms: 140),
  ]),
  'TELL': Sign([
    KF(r: h(0.03, 1.45, 0.17, up, back, 'one'), ms: 320),
    KF(r: h(0.06, 1.35, 0.40, fwd, up, 'one'), ms: 280, hold: 120),
  ]),
  'HERE': Sign([
    KF(r: h(0.10, 1.24, 0.32, down, back, 'one'), ms: 300),
    KF(r: h(0.10, 1.19, 0.32, down, back, 'one'), ms: 150),
    KF(r: h(0.10, 1.24, 0.32, down, back, 'one'), ms: 150),
    KF(r: h(0.10, 1.19, 0.32, down, back, 'one'), ms: 150),
  ]),
  'THERE': Sign([
    KF(r: h(0.14, 1.32, 0.28, v(0.5, 0.2, 1), down, 'one'), ms: 300),
    KF(r: h(0.20, 1.33, 0.40, v(0.5, 0.2, 1), down, 'one'), ms: 220, hold: 160),
  ]),
  'PAY': Sign([
    KF(r: h(0.04, 1.27, 0.28, fwd, up, 'O'), l: _lPlat, ms: 320),
    KF(r: h(0.08, 1.25, 0.46, fwd, up, 'O'), ms: 280, hold: 120),
  ]),
  'HOW': Sign([
    KF(
        r: h(0.15, 1.20, 0.30, fwd, up, 'flat'),
        l: h(0.15, 1.20, 0.30, fwd, up, 'flat').mirrored(),
        brow: _q,
        roll: 0.1,
        ms: 300),
    KF(
        r: h(0.21, 1.22, 0.33, fwd, up, 'flat'),
        l: h(0.21, 1.22, 0.33, fwd, up, 'flat').mirrored(),
        ms: 170),
    KF(
        r: h(0.15, 1.20, 0.30, fwd, up, 'flat'),
        l: h(0.15, 1.20, 0.30, fwd, up, 'flat').mirrored(),
        ms: 170),
    KF(
        r: h(0.21, 1.22, 0.33, fwd, up, 'flat'),
        l: h(0.21, 1.22, 0.33, fwd, up, 'flat').mirrored(),
        ms: 170,
        hold: 100),
  ]),
  'CAN': Sign([
    KF(
        r: h(0.12, 1.34, 0.30, fwd, down, 'fist'),
        l: h(0.12, 1.34, 0.30, fwd, down, 'fist').mirrored(),
        ms: 300),
    KF(
        r: h(0.12, 1.22, 0.30, fwd, down, 'fist'),
        l: h(0.12, 1.22, 0.30, fwd, down, 'fist').mirrored(),
        pitch: 0.12,
        ms: 220,
        hold: 120),
  ]),
  'GOODBYE': Sign([
    KF(r: h(0.16, 1.42, 0.30, up, fwd, 'flat'), ms: 300),
    KF(r: h(0.16, 1.42, 0.30, up, fwd, 'bent'), ms: 160),
    KF(r: h(0.16, 1.42, 0.30, up, fwd, 'flat'), ms: 160),
    KF(r: h(0.16, 1.42, 0.30, up, fwd, 'bent'), ms: 160),
    KF(r: h(0.16, 1.42, 0.30, up, fwd, 'flat'), ms: 160),
  ]),
  'LOVE': Sign([
    // Fists crossed over the heart.
    KF(
        r: h(-0.05, 1.31, 0.17, up, back, 'fist'),
        l: h(-0.05, 1.31, 0.19, up, back, 'fist').mirrored(),
        roll: 0.12,
        ms: 360,
        hold: 380),
  ]),
  'NAME': Sign([
    // Right H/V fingers tap across the left ones.
    KF(
        r: h(0.04, 1.33, 0.30, v(-1, 0, 0.6), down, 'two'),
        l: h(-0.06, 1.28, 0.30, v(1, 0, 0.6), back, 'two'),
        ms: 320),
    KF(r: h(0.04, 1.30, 0.30, v(-1, 0, 0.6), down, 'two'), ms: 140),
    KF(r: h(0.04, 1.33, 0.30, v(-1, 0, 0.6), down, 'two'), ms: 140),
    KF(r: h(0.04, 1.30, 0.30, v(-1, 0, 0.6), down, 'two'), ms: 140, hold: 120),
  ]),
  'WHAT': Sign([
    // Index brushes down across the left palm.
    KF(
        r: h(0.03, 1.38, 0.31, v(-0.3, 1, 0.4), fwd, 'one'),
        l: h(-0.04, 1.27, 0.30, up, right, 'flat'),
        brow: _q,
        roll: 0.08,
        ms: 320),
    KF(r: h(0.03, 1.20, 0.33, v(-0.3, 1, 0.4), fwd, 'one'), ms: 260, hold: 150),
  ]),
  'WHO': Sign([
    // Index circles in front of the chin.
    KF(r: h(0.04, 1.42, 0.22, up, back, 'one'), brow: _q, ms: 320),
    KF(r: h(0.07, 1.45, 0.22, up, back, 'one'), ms: 140),
    KF(r: h(0.04, 1.48, 0.22, up, back, 'one'), ms: 140),
    KF(r: h(0.01, 1.45, 0.22, up, back, 'one'), ms: 140),
    KF(r: h(0.04, 1.42, 0.22, up, back, 'one'), ms: 140, hold: 100),
  ]),
  'TOILET': Sign([
    KF(r: h(0.12, 1.34, 0.30, up, fwd, 'O'), ms: 300),
    KF(r: h(0.17, 1.34, 0.30, v(0.2, 1, 0), fwd, 'O'), ms: 150),
    KF(r: h(0.08, 1.34, 0.30, v(-0.2, 1, 0), fwd, 'O'), ms: 170),
    KF(r: h(0.15, 1.34, 0.30, v(0.2, 1, 0), fwd, 'O'), ms: 170, hold: 100),
  ]),
  'NEED': Sign([
    KF(r: h(_nx, 1.32, 0.32, fwd, down, 'bent'), ms: 300),
    KF(r: h(_nx, 1.24, 0.32, v(0, -0.5, 1), down, 'bent'), ms: 160),
    KF(r: h(_nx, 1.32, 0.32, fwd, down, 'bent'), ms: 160),
    KF(r: h(_nx, 1.24, 0.32, v(0, -0.5, 1), down, 'bent'), ms: 160, hold: 100),
  ]),
  'KNOW': Sign([
    KF(r: h(0.12, 1.50, 0.14, up, back, 'flat'), ms: 320),
    KF(r: h(0.11, 1.53, 0.12, up, back, 'flat'), pitch: 0.08, ms: 150),
    KF(r: h(0.12, 1.50, 0.15, up, back, 'flat'), pitch: 0, ms: 150, hold: 100),
  ]),
  'TIME': Sign([
    // Tap the left wrist (watch) — like WHEN, without the question face.
    KF(
        r: h(0.06, 1.33, 0.29, v(-1, -0.6, 0), fwd, 'one'),
        l: h(-0.06, 1.22, 0.30, right, down, 'fist'),
        ms: 320),
    KF(r: h(0.06, 1.28, 0.29, v(-1, -0.6, 0), fwd, 'one'), ms: 150),
    KF(r: h(0.06, 1.33, 0.29, v(-1, -0.6, 0), fwd, 'one'), ms: 150, hold: 100),
  ]),
  'MORNING': Sign([
    // Flat hand rises like the sun over the left forearm.
    KF(
        r: h(0.12, 1.10, 0.31, fwd, up, 'flat'),
        l: h(-0.12, 1.20, 0.30, right, down, 'flat'),
        ms: 340),
    KF(r: h(0.12, 1.38, 0.33, up, back, 'flat'), ms: 420, hold: 160),
  ]),
  'FRIEND': Sign([
    // Hooked index fingers link, then swap.
    KF(
        r: h(0.03, 1.32, 0.30, left, down, 'one'),
        l: h(0.03, 1.27, 0.30, left, up, 'one').mirrored(),
        ms: 340),
    KF(
        r: h(0.03, 1.27, 0.30, left, up, 'one'),
        l: h(0.03, 1.32, 0.30, left, down, 'one').mirrored(),
        ms: 300,
        hold: 120),
  ]),
  'HOME': Sign([
    KF(r: h(0.10, 1.50, 0.13, up, left, 'O'), ms: 320),
    KF(r: h(0.11, 1.45, 0.14, up, left, 'O'), ms: 180),
    KF(r: h(0.10, 1.50, 0.13, up, left, 'O'), ms: 180, hold: 100),
  ]),
  'TRAIN': Sign([
    // Right V slides along the left V "rails".
    KF(
        r: h(0.02, 1.27, 0.24, fwd, down, 'two'),
        l: h(-0.02, 1.22, 0.30, fwd, down, 'two'),
        ms: 320),
    KF(r: h(0.02, 1.27, 0.36, fwd, down, 'two'), ms: 170),
    KF(r: h(0.02, 1.27, 0.24, fwd, down, 'two'), ms: 170),
    KF(r: h(0.02, 1.27, 0.36, fwd, down, 'two'), ms: 170, hold: 100),
  ]),
  'MONEY': Sign([
    KF(r: h(0.04, 1.30, 0.30, fwd, up, 'O'), l: _lPlat, ms: 320),
    KF(r: h(0.04, 1.24, 0.30, fwd, up, 'O'), ms: 150),
    KF(r: h(0.04, 1.30, 0.30, fwd, up, 'O'), ms: 150),
    KF(r: h(0.04, 1.24, 0.30, fwd, up, 'O'), ms: 150, hold: 100),
  ]),
  'WALK': Sign([
    // Two flat hands, palms down, step forward one after the other.
    KF(
        r: h(0.10, 1.22, 0.26, fwd, down, 'flat'),
        l: h(0.10, 1.22, 0.34, fwd, down, 'flat').mirrored(),
        ms: 320),
    KF(
        r: h(0.10, 1.24, 0.36, fwd, down, 'flat'),
        l: h(0.10, 1.20, 0.26, fwd, down, 'flat').mirrored(),
        ms: 230),
    KF(
        r: h(0.10, 1.20, 0.26, fwd, down, 'flat'),
        l: h(0.10, 1.24, 0.36, fwd, down, 'flat').mirrored(),
        ms: 230),
    KF(
        r: h(0.10, 1.24, 0.36, fwd, down, 'flat'),
        l: h(0.10, 1.20, 0.26, fwd, down, 'flat').mirrored(),
        ms: 230),
  ]),
  for (var d = 0; d <= 9; d++) 'D$d': _number(d),
};

/// Caption labels for each gloss.
const Map<String, (String en, String zh)> kGlossLabels = {
  'HELLO': ('Hello', '你好'),
  'THANK-YOU': ('Thank you', '謝謝'),
  'ME': ('I / me', '我'),
  'YOU': ('You', '你'),
  'WANT': ('Want', '要'),
  'GO': ('Go', '去'),
  'BUS': ('Bus', '公車'),
  'STOP': ('Stop', '站'),
  'WHERE': ('Where?', '哪裡？'),
  'WHEN': ('When?', '什麼時候？'),
  'ARRIVE': ('Arrive', '到'),
  'WAIT': ('Wait', '等'),
  'MINUTE': ('Minute', '分鐘'),
  'HOW-MANY': ('How many?', '幾？'),
  'HELP': ('Help', '幫忙'),
  'PLEASE': ('Please', '請'),
  'SORRY': ('Sorry', '對不起'),
  'YES': ('Yes', '是'),
  'NO': ('No', '不'),
  'GOOD': ('Good / OK', '好'),
  'NEXT': ('Next', '下一個'),
  'GET-OFF': ('Get off', '下車'),
  'GET-ON': ('Get on', '上車'),
  'DEAF': ('Deaf', '聽障'),
  'WRITE': ('Write', '寫'),
  'AGAIN': ('Again', '再一次'),
  'SLOW': ('Slow', '慢'),
  'UNDERSTAND': ('Understand', '懂'),
  'TELL': ('Tell', '告訴'),
  'HERE': ('Here', '這裡'),
  'THERE': ('There', '那裡'),
  'PAY': ('Pay', '付錢'),
  'HOW': ('How?', '怎麼？'),
  'CAN': ('Can', '可以'),
  'GOODBYE': ('Goodbye', '再見'),
  'LOVE': ('Love', '愛'),
  'NAME': ('Name', '名字'),
  'WHAT': ('What?', '什麼？'),
  'WHO': ('Who?', '誰？'),
  'TOILET': ('Toilet', '廁所'),
  'NEED': ('Need', '需要'),
  'KNOW': ('Know', '知道'),
  'TIME': ('Time', '時間'),
  'MORNING': ('Morning', '早上'),
  'FRIEND': ('Friend', '朋友'),
  'HOME': ('Home', '家'),
  'TRAIN': ('Train / MRT', '火車 / 捷運'),
  'MONEY': ('Money', '錢'),
  'WALK': ('Walk', '走路'),
};
