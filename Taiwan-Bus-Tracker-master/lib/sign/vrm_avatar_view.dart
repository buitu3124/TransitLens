// VrmAvatarView — the 3D human signer (VRM model "Seed-san", rendered with
// three.js + three-vrm in a WebView; page in assets/avatar, source in
// tool/avatar). It plays the same signs as [SignAvatar]: each pose from
// sign_lexicon.dart is converted to the page's 26-number hand format.
//
// Falls back to the drawn [SignAvatar] where a WebView isn't available (web,
// desktop, tests), while the model loads, or if the phone has no WebGL.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../design/tokens.dart';
import 'sign_avatar.dart';
import 'sign_lexicon.dart';

/// Credit required by the model's licence (VRM Public License 1.0).
const avatarCredit = 'Seed-san © VirtualCast, Inc.';

/// True on platforms where the 3D avatar can run.
bool get vrmAvatarSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

// ─── Pose conversion ──────────────────────────────────────────────────────────
//
// Page format per hand (see tool/avatar/src/avatar.js): index/middle/ring/
// little × (mcp, pip, dip, spread), thumb (yaw, lift, mcp, ip), wrist (yaw,
// pitch, roll), wrist position (x, y, z). Angles in degrees; positions in
// units around a point just in front of the chin, +x = signer's LEFT, +y up,
// +z toward the viewer. Hand-local frame: x = thumb side, y = fingers,
// z = palm normal. The left hand is sent as a right hand on the mirrored side.

/// Chin-front anchor of the page, in our signer space (metres).
const _anchorY = 1.52, _anchorZ = 0.13;

/// Metres per page unit: sideways/forward from shoulder width (0.36 m ↔ 4.6
/// units); vertical tuned on Seed-san so chest-level signs sit at the chest.
const _unitXZ = 0.36 / 4.6, _unitY = 0.105;

/// Sideways spread direction per finger (toward the thumb = +).
const _spreadSign = [1.0, 0.33, -0.33, -1.0];

/// Converts one hand of our pose to the page's 26 numbers.
List<double> vrmHandArray(HandPose hand, {required bool left}) {
  final hp = left ? hand.mirrored() : hand; // left → mirrored right hand
  final f = hp.f.normalized();
  final n = (hp.n - f * hp.n.dot(f)).normalized(const Vec3(0, 0, 1));
  final s = n.cross(f); // thumb side of a right hand

  // Our signer space → page world (x flips: page +x is the signer's left).
  Vec3 w(Vec3 v) => Vec3(-v.x, v.y, v.z);
  final x = w(s), y = w(f), z = w(n);

  // Rotation with columns (x, y, z) → Euler YXZ (yaw, pitch, roll).
  const deg = 180 / math.pi;
  final m12 = z.y.clamp(-1.0, 1.0);
  final pitch = math.asin(-m12);
  double yaw, roll;
  if (m12.abs() < 0.9999) {
    yaw = math.atan2(z.x, z.z);
    roll = math.atan2(x.y, y.y);
  } else {
    yaw = math.atan2(-x.z, x.x);
    roll = 0;
  }

  // Position. The page pushes low hands forward (the chest is in front of
  // the chin); subtract that so our positions land where they were authored.
  final px = -hp.pos.x / _unitXZ;
  final py = (hp.pos.y - _anchorY) / _unitY;
  final push = ((-py - 0.8) * 0.7).clamp(0.0, 1.8);
  final pz = (hp.pos.z - _anchorZ) / _unitXZ - push;

  final sh = hp.shape;
  return [
    for (var i = 0; i < 4; i++) ...[
      sh.curl[i + 1] * 75,
      sh.curl[i + 1] * 95,
      sh.curl[i + 1] * 60,
      sh.spread * 14 * _spreadSign[i],
    ],
    60 * sh.thumbOut, // thumb yaw: out to the side
    45 - 38 * sh.thumbOut, // thumb lift: across the palm when tucked
    sh.curl[0] * 55,
    sh.curl[0] * 55,
    yaw * deg,
    pitch * deg,
    roll * deg,
    px,
    py,
    pz,
  ];
}

/// The page's timeline for [tokens]: keyframes + the span of each sign.
Map<String, dynamic> vrmTimeline(List<SignToken> tokens, {double speed = 1}) {
  final keys = <Map<String, dynamic>>[];
  final spans = <List<Object>>[];
  var t = 0;

  void key(Pose p) => keys.add({
        'at': t,
        'r': vrmHandArray(p.r, left: false),
        'l': vrmHandArray(p.l, left: true),
      });

  key(kRestPose);
  t += 200;
  key(kRestPose);
  for (final token in tokens) {
    final sign = kSigns[token.gloss] ?? kSigns['WRITE']!;
    final frames = sign.resolve();
    final start = t;
    for (var j = 0; j < frames.length; j++) {
      final (pose, ms, hold) = frames[j];
      t += j == 0 ? math.max(ms, 380) : ms;
      key(pose);
      final h = j == frames.length - 1 ? hold + 140 : hold;
      if (h > 0) {
        t += h;
        key(pose);
      }
    }
    // Ids match the page's facial expressions (THANK_YOU, HELLO, WHERE …).
    spans.add([start, t, token.gloss.replaceAll('-', '_')]);
  }
  t += 520;
  key(kRestPose);
  return {'total': t, 'speed': speed, 'keys': keys, 'spans': spans};
}

// ─── Local server ─────────────────────────────────────────────────────────────

/// Serves assets/avatar/ on the loopback interface. Android's WebView won't
/// let a file:// page fetch the model, so the page is loaded over HTTP.
class _AvatarServer {
  _AvatarServer._();
  static Future<Uri>? _uri;

  static Future<Uri> start() => _uri ??= _bind();

  static Future<Uri> _bind() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final name = req.uri.pathSegments.isEmpty
          ? 'index.html'
          : req.uri.pathSegments.join('/');
      if (name.contains('..')) {
        req.response.statusCode = HttpStatus.forbidden;
        await req.response.close();
        return;
      }
      try {
        final data = await rootBundle.load('assets/avatar/$name');
        req.response.headers.contentType = switch (name.split('.').last) {
          'html' => ContentType.html,
          'js' => ContentType('application', 'javascript', charset: 'utf-8'),
          'json' => ContentType.json,
          _ => ContentType.binary,
        };
        req.response.add(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      } catch (_) {
        req.response.statusCode = HttpStatus.notFound;
      }
      await req.response.close();
    });
    return Uri.parse('http://127.0.0.1:${server.port}/index.html');
  }
}

// ─── Widget ───────────────────────────────────────────────────────────────────

class VrmAvatarView extends StatefulWidget {
  final SignAvatarController controller;
  const VrmAvatarView({super.key, required this.controller});

  @override
  State<VrmAvatarView> createState() => _VrmAvatarViewState();
}

class _VrmAvatarViewState extends State<VrmAvatarView> {
  WebViewController? _web;
  bool _ready = false;
  bool _failed = !vrmAvatarSupported;
  Timer? _loadTimeout;
  int _sentVersion = -1;
  double _sentSpeed = 1;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
    if (!_failed) _init();
  }

  Future<void> _init() async {
    try {
      final uri = await _AvatarServer.start();
      final web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(AppPalette.surface)
        ..addJavaScriptChannel('AvatarBridge', onMessageReceived: _onMessage);
      await web.loadRequest(uri.replace(queryParameters: {'bg': '#171B22'}));
      if (!mounted) return;
      setState(() => _web = web);
      // A phone without WebGL never reports ready: keep the drawn avatar.
      _loadTimeout = Timer(const Duration(seconds: 25), () {
        if (!_ready) _fail();
      });
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (!mounted || _failed) return;
    setState(() => _failed = true);
  }

  void _onMessage(JavaScriptMessage m) {
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(m.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (msg['type']) {
      case 'ready':
        _loadTimeout?.cancel();
        setState(() => _ready = true);
        _play(force: true);
      case 'error':
        if (!_ready) _fail();
      case 'sign':
        if (_ready) {
          widget.controller.reportProgress(msg['index'] as int? ?? -1, true);
        }
      case 'done':
        if (_ready) widget.controller.reportProgress(-1, false);
    }
  }

  void _onController() {
    final c = widget.controller;
    if (c.version != _sentVersion || c.speed != _sentSpeed) _play();
  }

  void _play({bool force = false}) {
    final web = _web;
    final c = widget.controller;
    if (web == null || !_ready) return;
    if (!force && c.version == _sentVersion && c.speed == _sentSpeed) return;
    _sentVersion = c.version;
    _sentSpeed = c.speed;
    final tokens = c.playing ? c.tokens : const <SignToken>[];
    final json = vrmTimeline(tokens, speed: c.speed);
    web.runJavaScript('window.avatar.play(${jsonEncode(json)})');
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    widget.controller.removeListener(_onController);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = SignAvatar(controller: widget.controller);
    if (_failed) return fallback;
    return Stack(
      children: [
        if (_web != null)
          Positioned.fill(child: WebViewWidget(controller: _web!)),
        // The drawn avatar keeps signing until the 3D model is ready.
        if (!_ready) Positioned.fill(child: fallback),
        if (!_ready)
          const Positioned(
            bottom: AppSpace.sm,
            right: AppSpace.md,
            child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        if (_ready)
          Positioned(
            right: AppSpace.sm,
            top: 2,
            child: IgnorePointer(
              child: Text(avatarCredit,
                  style: AppText.micro
                      .copyWith(fontSize: 9, color: AppPalette.textTertiary)),
            ),
          ),
      ],
    );
  }
}
