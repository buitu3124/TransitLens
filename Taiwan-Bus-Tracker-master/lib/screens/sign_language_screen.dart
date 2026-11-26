// SignLanguageScreen — talk with Deaf riders through a 3D signing avatar.
//
//  • Text → Sign: type (or speak) a few words, pick the full phrase the app
//    suggests, and the avatar signs it with a large caption underneath.
//  • Text → Voice: a Deaf rider types or taps a phrase and the phone says it
//    aloud for a hearing person (driver, passenger).

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../design/tokens.dart';
import '../providers/bus_providers.dart';
import '../sign/phrase_engine.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import '../services/place_search.dart';
import '../services/trip_planner.dart';
import '../sign/route_signs.dart';
import '../sign/sign_avatar.dart';
import '../sign/sign_lexicon.dart' show SignToken;
import '../sign/vrm_avatar_view.dart';
import '../sign/sign_translator.dart';
import '../utils/app_strings.dart';

enum _Mode { sign, voice, directions }

class _Msg {
  final _Mode mode;
  final PhraseMatch phrase;
  const _Msg(this.mode, this.phrase);
}

class SignLanguageScreen extends ConsumerStatefulWidget {
  /// Text to translate and sign as soon as the screen opens (e.g. an AI chat
  /// reply sent here with "Sign this").
  final String? initialText;
  const SignLanguageScreen({super.key, this.initialText});

  @override
  ConsumerState<SignLanguageScreen> createState() => _SignLanguageScreenState();
}

class _SignLanguageScreenState extends ConsumerState<SignLanguageScreen> {
  final _avatar = SignAvatarController();
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _tts = FlutterTts();
  final _speech = SpeechToText();
  final _log = <_Msg>[];

  _Mode _mode = _Mode.sign;
  String _caption = '';
  bool _speechReady = false;
  bool _listening = false;
  bool _translating = false;
  SignTranslation? _lastTranslation; // shown as "you typed → understood"

  // Directions mode.
  bool _planning = false;
  String? _routeError;
  String? _routeQuery;
  TripPlan? _plan;
  List<RouteSignStep> _routeSteps = const [];
  bool _approxLocation = false;
  List<int>? _stepStarts; // token index where each step starts (sign all)
  int? _singleStep; // step being signed on its own
  List<PlaceResult> _placeHits = const []; // destination suggestions
  List<SignToken> _chipTokens = const []; // the phrase shown as chips
  int? _chipTap; // chip replayed on its own
  int _chipVersion = -1; // controller version of that single-chip replay
  Timer? _placeDebounce;
  AppLanguage _lang = AppLanguage.zh;

  @override
  void initState() {
    super.initState();
    _avatar.addListener(_onAvatar);
    _input.addListener(() {
      setState(() {});
      _onDestinationTyped();
    });
    final initial = widget.initialText?.trim();
    if (initial != null && initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _input.text = initial;
        _submitTyped();
      });
    }
  }

  @override
  void dispose() {
    _avatar.removeListener(_onAvatar);
    _avatar.dispose();
    _input.dispose();
    _focus.dispose();
    _tts.stop();
    _speech.stop();
    _placeDebounce?.cancel();
    super.dispose();
  }

  void _onAvatar() {
    if (!mounted) return;
    // Chips show the whole phrase; a chip tap replays one sign without
    // replacing the row.
    if (_avatar.version != _chipVersion) {
      _chipTap = null;
      _chipTokens = _avatar.tokens;
    }
    if (!_avatar.playing) _chipTap = null;
    setState(() {
      // While signing a whole route, the caption follows the current step.
      final step = _activeStep;
      if (step != null && step < _routeSteps.length) {
        _caption = _routeSteps[step].title;
      }
    });
  }

  // ─── Actions ──────────────────────────────────────────────────────────────

  Future<void> _send(PhraseMatch phrase) async {
    setState(() {
      _log.insert(0, _Msg(_mode, phrase));
      _input.clear();
    });
    if (_mode == _Mode.sign) {
      _signPhrase(phrase);
    } else {
      _say(phrase.text);
    }
  }

  void _signPhrase(PhraseMatch phrase) {
    setState(() => _caption = phrase.text);
    _avatar.play(phrase.tokens);
  }

  Future<void> _say(String text) async {
    setState(() => _caption = text);
    await _tts.setLanguage(_lang == AppLanguage.zh ? 'zh-TW' : 'en-US');
    await _tts.speak(text);
  }

  /// Send button / enter: translate the typed text (teencode, slang, typos…)
  /// with AI when configured, otherwise offline, then sign or speak it.
  Future<void> _submitTyped() async {
    final text = _input.text.trim();
    if (text.isEmpty || _translating) return;
    if (_mode == _Mode.directions) {
      _input.clear();
      return _planRoute(text);
    }
    setState(() => _translating = true);
    final result = await SignTranslator.translate(text, _lang);
    if (!mounted) return;
    setState(() {
      _translating = false;
      _lastTranslation = result;
    });
    if (result.warning != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              '${result.warning} — ${AppStrings.t(_lang, 'signOfflineUsed')}')));
    }
    _send(result.phrase);
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    if (!_speechReady) {
      _speechReady = await _speech.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
      );
      if (!_speechReady) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(AppStrings.t(_lang, 'voiceUnavailable'))));
        }
        return;
      }
    }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (r) {
        if (!mounted) return;
        _input.text = r.recognizedWords;
        _input.selection =
            TextSelection.collapsed(offset: _input.text.length);
      },
      listenOptions: SpeechListenOptions(
        localeId: _lang == AppLanguage.zh ? 'zh_TW' : 'en_US',
      ),
    );
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppPalette.elevated,
        title: Text(AppStrings.t(_lang, 'signAboutTitle'), style: AppText.title),
        content: Text(AppStrings.t(_lang, 'signAboutBody'),
            style: AppText.body.copyWith(color: AppPalette.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppStrings.t(_lang, 'signGotIt')),
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    _lang = ref.watch(languageProvider);
    final typed = _input.text.trim();
    final suggestions =
        typed.isEmpty ? const <PhraseMatch>[] : PhraseEngine.suggest(typed, _lang);

    return Scaffold(
      backgroundColor: AppPalette.canvas,
      appBar: AppBar(
        backgroundColor: AppPalette.surface,
        title: Text(AppStrings.t(_lang, 'signTitle'), style: AppText.title),
        actions: [
          IconButton(
            tooltip: AppStrings.t(_lang, 'signSpeed'),
            onPressed: () => setState(
                () => _avatar.speed = _avatar.speed == 1.0 ? 0.6 : 1.0),
            icon: Icon(
              _avatar.speed == 1.0
                  ? Icons.speed_rounded
                  : Icons.slow_motion_video_rounded,
              color: _avatar.speed == 1.0
                  ? AppPalette.textSecondary
                  : AppPalette.accent,
            ),
          ),
          IconButton(
            tooltip: AppStrings.t(_lang, 'signAboutTitle'),
            onPressed: _showAbout,
            icon: const Icon(Icons.info_outline_rounded,
                color: AppPalette.textSecondary),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(flex: 11, child: _stage()),
            if (_chipTokens.isNotEmpty) _signChips(),
            _modeSwitch(),
            Expanded(
                flex: 7,
                child: _mode == _Mode.directions
                    ? _directionsPanel()
                    : _conversation()),
            if (_mode == _Mode.directions)
              (_planning ? const SizedBox.shrink() : _placeSuggestions(typed))
            else if (suggestions.isNotEmpty || typed.isNotEmpty)
              _suggestionPanel(suggestions, typed)
            else
              _quickRow(),
            _inputBar(),
          ],
        ),
      ),
    );
  }

  /// Every sign in the phrase as a chip; the one being signed is lit.
  /// Tapping a chip signs just that word.
  Widget _signChips() {
    final tokens = _chipTokens;
    final active = !_avatar.playing
        ? -1
        : _chipTap ?? _avatar.activeIndex;
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        itemCount: tokens.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpace.xs),
        itemBuilder: (_, i) {
          final on = i == active;
          return GestureDetector(
            onTap: () {
              _chipTap = i;
              _chipVersion = _avatar.version + 1; // the play() below
              _avatar.play([tokens[i]]);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: on ? AppPalette.accent : AppPalette.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                tokens[i].caption,
                style: AppText.label.copyWith(
                    color: on ? AppPalette.onAccent : AppPalette.textPrimary,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _stage() {
    final token = _avatar.activeToken;
    return Container(
      margin: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.sm),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        gradient: const RadialGradient(
          center: Alignment(0, -0.3),
          radius: 1.0,
          colors: [Color(0xFF26303D), AppPalette.surface],
        ),
        border: Border.all(color: AppPalette.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: VrmAvatarView(controller: _avatar)),
          // Current sign as a big bubble beside the signer.
          if (token != null)
            Positioned(
              right: AppSpace.md,
              bottom: 72,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 170),
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg, vertical: AppSpace.sm),
                decoration: BoxDecoration(
                  color: const Color(0xE6171B22),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppPalette.textPrimary, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (token.gloss == 'WRITE') ...[
                      const Icon(Icons.edit_rounded,
                          size: 18, color: AppPalette.textPrimary),
                      const SizedBox(width: AppSpace.xs),
                    ],
                    Flexible(
                      child: Text(token.caption,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.title.copyWith(
                              fontSize: 26, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
          if (!_avatar.playing && _avatar.tokens.isNotEmpty)
            Positioned(
              top: AppSpace.xs,
              right: AppSpace.xs,
              child: IconButton(
                tooltip: AppStrings.t(_lang, 'signReplay'),
                onPressed: _avatar.replay,
                icon: const Icon(Icons.replay_rounded,
                    color: AppPalette.textPrimary),
              ),
            ),
          // Big caption so the other person can read along.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg, AppSpace.xl, AppSpace.lg, AppSpace.md),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00171B22), Color(0xE6171B22)],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_translationNote() case final note?) note,
                  Text(
                    _caption.isEmpty
                        ? AppStrings.t(_lang, 'signEmpty')
                        : _caption,
                    textAlign: TextAlign.center,
                    style: _caption.isEmpty
                        ? AppText.caption
                        : AppText.title.copyWith(fontSize: 22, height: 1.3),
                  ),
                ],
              ),
            ),
          ),
          if (_translating)
            Positioned.fill(
              child: ColoredBox(
                color: const Color(0x99171B22),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: AppPalette.accent),
                      const SizedBox(height: AppSpace.md),
                      Text(AppStrings.t(_lang, 'signTranslating'),
                          style: AppText.bodyStrong),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Directions in sign language ─────────────────────────────────────────

  static const _taichungStation = LatLng(24.1369, 120.6857);

  /// Current position, or Taichung Station when location isn't available.
  Future<LatLng> _origin() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _approxLocation = true;
        return _taichungStation;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _approxLocation = true;
        return _taichungStation;
      }
      // A fresh fix can take long indoors: use it if it comes quickly,
      // otherwise the last known position.
      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition()
            .timeout(const Duration(seconds: 6));
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null) {
        _approxLocation = true;
        return _taichungStation;
      }
      _approxLocation = false;
      return LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      _approxLocation = true;
      return _taichungStation;
    }
  }

  /// Display name of a place in the app language.
  String _placeName(PlaceResult p) =>
      _lang == AppLanguage.en && p.shortNameEn.isNotEmpty
          ? p.shortNameEn
          : p.shortName;

  /// Suggestions while typing a destination: the curated list instantly,
  /// then map search results (Nominatim) after a short pause.
  void _onDestinationTyped() {
    if (_mode != _Mode.directions) return;
    final q = RouteSigns.destinationFrom(_input.text);
    _placeDebounce?.cancel();
    if (q.length < 2) {
      if (_placeHits.isNotEmpty) setState(() => _placeHits = const []);
      return;
    }
    _placeDebounce = Timer(const Duration(milliseconds: 600), () async {
      try {
        final hits = await searchPlaces(q, _taichungStation)
            .timeout(const Duration(seconds: 10));
        if (!mounted || RouteSigns.destinationFrom(_input.text) != q) return;
        setState(() => _placeHits = hits);
      } catch (_) {/* suggestions are optional */}
    });
  }

  Future<void> _planRoute(String request, {PlaceResult? place}) async {
    final dest = place != null
        ? _placeName(place)
        : RouteSigns.destinationFrom(request);
    _placeDebounce?.cancel();
    setState(() {
      _planning = true;
      _routeError = null;
      _routeQuery = dest;
      _plan = null;
      _routeSteps = const [];
      _placeHits = const [];
    });
    try {
      final origin = await _origin();
      final plan = await TripPlanner.plan(
        origin: origin,
        destination: place,
        queries: place != null
            ? const []
            : [dest, if (dest != request.trim()) request.trim()],
      ).timeout(const Duration(seconds: 45));
      if (!mounted) return;
      if (plan == null || plan.steps.isEmpty) {
        setState(() {
          _planning = false;
          _routeError = AppStrings.t(_lang, 'signRouteNone');
        });
        return;
      }
      setState(() {
        _planning = false;
        _plan = plan;
        _routeSteps = RouteSigns.steps(plan, _lang);
      });
      _signAllSteps();
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _planning = false;
        _routeError = AppStrings.t(_lang, 'signRouteSlow');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _planning = false;
        _routeError = '${AppStrings.t(_lang, 'signRouteError')}\n($e)';
      });
    }
  }

  /// Under the step list: popular places when empty, matches while typing.
  Widget _placeSuggestions(String typed) {
    final name = _placeName;
    if (typed.isEmpty) {
      return SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          children: [
            for (final p in popularPlaces.take(10))
              _chip('📍 ${name(p)}', () => _planRoute(name(p), place: p)),
          ],
        ),
      );
    }
    final q = RouteSigns.destinationFrom(typed);
    final seen = <String>{};
    final hits = [
      for (final p in [...filterPopularPlaces(q), ..._placeHits])
        if (seen.add('${p.lat.toStringAsFixed(4)},${p.lon.toStringAsFixed(4)}'))
          p,
    ].take(4).toList();
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppPalette.surface,
        border: Border(top: BorderSide(color: AppPalette.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in hits)
            InkWell(
              onTap: () {
                _input.clear();
                _planRoute(name(p), place: p);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: Row(
                  children: [
                    const Icon(Icons.place_outlined,
                        size: 18, color: AppPalette.accent),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name(p),
                              style: AppText.bodyStrong,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          Text(p.displayName,
                              style: AppText.micro,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          InkWell(
            onTap: _submitTyped,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      size: 18, color: AppPalette.textSecondary),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                        '${AppStrings.t(_lang, 'signRouteSearchFor')} “$q”',
                        style: AppText.body),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _signAllSteps() {
    if (_routeSteps.isEmpty) return;
    final tokens = <SignToken>[];
    final starts = <int>[];
    for (final s in _routeSteps) {
      starts.add(tokens.length);
      tokens.addAll(s.tokens);
    }
    setState(() {
      _stepStarts = starts;
      _singleStep = null;
      _caption = _routeSteps.first.title;
    });
    _avatar.play(tokens);
  }

  void _signStep(int i) {
    setState(() {
      _stepStarts = null;
      _singleStep = i;
      _caption = _routeSteps[i].title;
    });
    _avatar.play(_routeSteps[i].tokens);
  }

  /// Step currently being signed (for highlighting and the caption).
  int? get _activeStep {
    if (_mode != _Mode.directions || !_avatar.playing) return null;
    if (_singleStep != null) return _singleStep;
    final starts = _stepStarts;
    final idx = _avatar.activeIndex;
    if (starts == null || idx < 0) return null;
    var step = 0;
    for (var i = 0; i < starts.length; i++) {
      if (idx >= starts[i]) step = i;
    }
    return step;
  }

  Widget _directionsPanel() {
    if (_planning) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppPalette.accent),
            const SizedBox(height: AppSpace.md),
            Text(
                '${AppStrings.t(_lang, 'signRoutePlanning')} ${_routeQuery ?? ''}',
                style: AppText.caption),
          ],
        ),
      );
    }
    if (_plan == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Text(
            _routeError ?? AppStrings.t(_lang, 'signRouteHelp'),
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(
                color: _routeError != null ? AppPalette.warning : null),
          ),
        ),
      );
    }
    final plan = _plan!;
    final active = _activeStep;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.md),
      children: [
        Row(
          children: [
            const Icon(Icons.place_rounded, size: 18, color: AppPalette.accent),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: Text(
                '${plan.destination} · ${plan.totalMinutes} ${_lang == AppLanguage.zh ? '分鐘' : 'min'}',
                style: AppText.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton.icon(
              onPressed: _signAllSteps,
              icon: const Icon(Icons.sign_language_rounded, size: 16),
              label: Text(AppStrings.t(_lang, 'signRouteSignAll')),
            ),
          ],
        ),
        if (_approxLocation)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Text(AppStrings.t(_lang, 'signRouteApprox'),
                style: AppText.micro.copyWith(color: AppPalette.warning)),
          ),
        for (var i = 0; i < _routeSteps.length; i++)
          _stepCard(i, _routeSteps[i], i == active),
      ],
    );
  }

  Widget _stepCard(int i, RouteSignStep s, bool active) {
    final walk = s.step.kind == TripStepKind.walk;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: Material(
        color: active ? AppPalette.accentSoft : AppPalette.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          onTap: () => _signStep(i),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor:
                      active ? AppPalette.accent : AppPalette.surfaceRaised,
                  child: Text('${i + 1}',
                      style: AppText.micro.copyWith(
                          color: active
                              ? AppPalette.onAccent
                              : AppPalette.textPrimary)),
                ),
                const SizedBox(width: AppSpace.md),
                Icon(
                    walk
                        ? Icons.directions_walk_rounded
                        : Icons.directions_bus_rounded,
                    color: AppPalette.accent),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.title, style: AppText.bodyStrong),
                      if (s.detail.isNotEmpty)
                        Text(s.detail, style: AppText.caption),
                    ],
                  ),
                ),
                Icon(Icons.sign_language_outlined,
                    size: 18,
                    color: active ? AppPalette.accent : AppPalette.textTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Small "you typed → understood as" line above the caption, shown only
  /// when the translation actually changed something.
  Widget? _translationNote() {
    final t = _lastTranslation;
    if (t == null || t.phrase.text != _caption) return null;
    final changed = t.original.toLowerCase() != t.phrase.text.toLowerCase();
    if (!changed) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: Text.rich(
        TextSpan(children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
                t.byAI ? Icons.auto_awesome_rounded : Icons.spellcheck_rounded,
                size: 13,
                color: AppPalette.accent),
          ),
          TextSpan(text: ' “${t.original}”  →  ${t.understood}'),
        ]),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppText.caption,
      ),
    );
  }

  Widget _modeSwitch() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<_Mode>(
          segments: [
            ButtonSegment(
              value: _Mode.sign,
              icon: const Icon(Icons.sign_language_rounded, size: 18),
              label: Text(AppStrings.t(_lang, 'signModeSign')),
            ),
            ButtonSegment(
              value: _Mode.voice,
              icon: const Icon(Icons.record_voice_over_rounded, size: 18),
              label: Text(AppStrings.t(_lang, 'signModeVoice')),
            ),
            ButtonSegment(
              value: _Mode.directions,
              icon: const Icon(Icons.directions_bus_rounded, size: 18),
              label: Text(AppStrings.t(_lang, 'signModeRoute')),
            ),
          ],
          selected: {_mode},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _mode = s.first),
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            backgroundColor: WidgetStateProperty.resolveWith((st) =>
                st.contains(WidgetState.selected)
                    ? AppPalette.accentSoft
                    : AppPalette.surface),
            foregroundColor: WidgetStateProperty.resolveWith((st) =>
                st.contains(WidgetState.selected)
                    ? AppPalette.accent
                    : AppPalette.textSecondary),
            side: const WidgetStatePropertyAll(
                BorderSide(color: AppPalette.outline)),
          ),
        ),
      ),
    );
  }

  Widget _conversation() {
    if (_log.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Text(
            AppStrings.t(_lang,
                _mode == _Mode.sign ? 'signHelpSign' : 'signHelpVoice'),
            textAlign: TextAlign.center,
            style: AppText.caption,
          ),
        ),
      );
    }
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(AppSpace.md),
      itemCount: _log.length,
      itemBuilder: (_, i) {
        final m = _log[i];
        final signed = m.mode == _Mode.sign;
        return Align(
          alignment: signed ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onTap: () => signed ? _signPhrase(m.phrase) : _say(m.phrase.text),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 300),
              margin: const EdgeInsets.only(bottom: AppSpace.sm),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md, vertical: AppSpace.sm + 2),
              decoration: BoxDecoration(
                color: signed ? AppPalette.accentSoft : AppPalette.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    signed
                        ? Icons.sign_language_rounded
                        : Icons.volume_up_rounded,
                    size: 16,
                    color: signed ? AppPalette.accent : AppPalette.textSecondary,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Flexible(child: Text(m.phrase.text, style: AppText.body)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _chip(String text, VoidCallback onTap, {bool outlined = false}) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpace.sm),
      child: ActionChip(
        label: Text(text, style: AppText.label.copyWith(
            color: outlined ? AppPalette.textSecondary : AppPalette.textPrimary)),
        onPressed: onTap,
        backgroundColor:
            outlined ? AppPalette.surface : AppPalette.surfaceRaised,
        side: const BorderSide(color: AppPalette.outline),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
    );
  }

  Widget _quickRow() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        children: [
          for (final q in PhraseEngine.quick(_lang)) _chip(q.text, () => _send(q)),
        ],
      ),
    );
  }

  Widget _suggestionPanel(List<PhraseMatch> suggestions, String typed) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppPalette.surface,
        border: Border(top: BorderSide(color: AppPalette.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AppStrings.t(_lang, 'signDidYouMean'), style: AppText.micro),
          const SizedBox(height: AppSpace.xs),
          for (final s in suggestions)
            InkWell(
              onTap: () => _send(s),
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    vertical: AppSpace.sm, horizontal: AppSpace.xs),
                child: Row(
                  children: [
                    const Icon(Icons.auto_awesome_rounded,
                        size: 16, color: AppPalette.accent),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(child: Text(s.text, style: AppText.bodyStrong)),
                    Text('${s.tokens.length}',
                        style: AppText.micro
                            .copyWith(color: AppPalette.textTertiary)),
                    const SizedBox(width: 2),
                    const Icon(Icons.back_hand_outlined,
                        size: 12, color: AppPalette.textTertiary),
                  ],
                ),
              ),
            ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _chip(
                  '${AppStrings.t(_lang, 'signWordByWord')}: “$typed”',
                  () => _send(PhraseEngine.literal(typed, _lang)),
                  outlined: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.sm, AppSpace.sm, AppSpace.sm),
      color: AppPalette.surface,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _focus,
              style: AppText.body,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _submitTyped(),
              decoration: InputDecoration(
                hintText: AppStrings.t(_lang,
                    _listening
                        ? 'signListening'
                        : _mode == _Mode.directions
                            ? 'signRouteHint'
                            : 'signInputHint'),
                hintStyle: AppText.body.copyWith(color: AppPalette.textTertiary),
                filled: true,
                fillColor: AppPalette.surfaceRaised,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md, vertical: AppSpace.md),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: AppStrings.t(_lang, 'signSpeak'),
            onPressed: _toggleMic,
            icon: Icon(
              _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
              color: _listening ? AppPalette.danger : AppPalette.textSecondary,
            ),
          ),
          IconButton.filled(
            tooltip: AppStrings.t(_lang, 'signSend'),
            onPressed:
                _input.text.trim().isEmpty || _translating ? null : _submitTyped,
            style: IconButton.styleFrom(
              backgroundColor: AppPalette.accent,
              foregroundColor: AppPalette.onAccent,
              disabledBackgroundColor: AppPalette.surfaceRaised,
            ),
            icon: Icon(switch (_mode) {
              _Mode.sign => Icons.sign_language_rounded,
              _Mode.voice => Icons.volume_up_rounded,
              _Mode.directions => Icons.directions_rounded,
            }),
          ),
        ],
      ),
    );
  }
}
