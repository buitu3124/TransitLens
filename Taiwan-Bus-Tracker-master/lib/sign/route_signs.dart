// Route directions → sign language. Turns a TripPlan (walk → bus → get off →
// walk) into caption text plus the signs the avatar performs for each step,
// and pulls the destination out of what the user typed.

import '../services/trip_planner.dart';
import '../utils/app_strings.dart';
import 'phrase_engine.dart';
import 'sign_lexicon.dart';

class RouteSignStep {
  final TripStep step;
  final String title; // big line, e.g. "Take bus 25"
  final String detail; // small line
  final List<SignToken> tokens;
  const RouteSignStep(this.step, this.title, this.detail, this.tokens);
}

class RouteSigns {
  RouteSigns._();

  static SignToken _t(String gloss, AppLanguage lang) =>
      PhraseEngine.tokenFor(gloss, lang);

  /// Digits of [text] as number signs; anything else in it is written.
  static List<SignToken> _number(String text) {
    if (RegExp(r'^\d+$').hasMatch(text)) {
      return [for (final c in text.split('')) SignToken('D$c', c)];
    }
    return [SignToken('WRITE', text)];
  }

  static List<RouteSignStep> steps(TripPlan plan, AppLanguage lang) {
    final zh = lang == AppLanguage.zh;
    final out = <RouteSignStep>[];
    for (var i = 0; i < plan.steps.length; i++) {
      final s = plan.steps[i];
      final last = i == plan.steps.length - 1;
      if (s.kind == TripStepKind.walk) {
        final to = s.toStop ?? (last ? plan.destination : null);
        final mins = s.minutes < 1 ? 1 : s.minutes;
        out.add(RouteSignStep(
          s,
          zh
              ? '步行 ${s.meters} 公尺${to != null ? ' → $to' : ''}'
              : 'Walk ${s.meters} m${to != null ? ' → $to' : ''}',
          zh
              ? '約 $mins 分鐘${s.toStop != null ? '，走到公車站「${s.toStop}」' : last ? '，抵達目的地' : ''}'
              : 'About $mins min${s.toStop != null ? ' to the stop "${s.toStop}"' : last ? ' to your destination' : ''}',
          [
            _t('WALK', lang),
            ..._number('$mins'),
            _t('MINUTE', lang),
            if (s.toStop != null) ...[
              SignToken('WRITE', s.toStop!),
              _t('STOP', lang),
            ] else if (last) ...[
              _t('ARRIVE', lang),
              SignToken('WRITE', plan.destination),
            ],
          ],
        ));
      } else {
        final line = s.line ?? '';
        final eta = s.liveEtaMins;
        out.add(RouteSignStep(
          s,
          zh ? '搭 $line 號公車' : 'Take bus $line',
          [
            if (s.headsign != null) zh ? '往 ${s.headsign}' : 'towards ${s.headsign}',
            if (s.fromStop != null) zh ? '在「${s.fromStop}」上車' : 'from "${s.fromStop}"',
            if (eta != null) zh ? '下一班約 $eta 分鐘後到' : 'next bus in about $eta min',
          ].join(zh ? '，' : ' · '),
          [
            if (eta != null) ...[
              _t('BUS', lang),
              _t('ARRIVE', lang),
              ..._number('$eta'),
              _t('MINUTE', lang),
            ],
            _t('GET-ON', lang),
            _t('BUS', lang),
            ..._number(line),
          ],
        ));
        final stops = s.numStops;
        out.add(RouteSignStep(
          s,
          zh ? '在「${s.toStop}」下車' : 'Get off at ${s.toStop}',
          zh
              ? '坐 $stops 站，約 ${s.minutes} 分鐘'
              : 'Ride $stops stop${stops == 1 ? '' : 's'}, about ${s.minutes} min',
          [
            if (stops > 0) ..._number('$stops'),
            _t('STOP', lang),
            _t('GET-OFF', lang),
            if (s.toStop != null) SignToken('WRITE', s.toStop!),
          ],
        ));
      }
    }
    return out;
  }

  /// Pulls the destination out of a request like "how do i get 2 fengjia",
  /// "我要去逢甲" or "take me to taichung station".
  static String destinationFrom(String input) {
    var s = PhraseEngine.normalizeInput(input).trim();
    // Teencode "go 2 X" = "go to X" (numbers are otherwise kept as-is).
    s = s.replaceAllMapped(
        RegExp(r'\b(go|get|going|way|directions?)\s+2\s+', caseSensitive: false),
        (m) => '${m.group(1)} to ');
    final lead = RegExp(
        r"^(please\s+|pls\s+)?(how\s+(do|can|should)\s+i\s+(get|go)\s+(to\s+)?|"
        r"i\s+(want|need|would like)\s+to\s+go\s+(to\s+)?|i\s+am\s+going\s+(to\s+)?|"
        r"take\s+me\s+(to\s+)?|directions?\s+(to\s+)?|(the\s+)?way\s+to\s+|"
        r"route\s+to\s+|go\s+to\s+|going\s+to\s+|get\s+to\s+|to\s+)",
        caseSensitive: false);
    for (var i = 0; i < 3; i++) {
      final t = s.replaceFirst(lead, '').trim();
      if (t == s) break;
      s = t;
    }
    s = s.replaceAll(RegExp(r'\s*(please|pls|plz)\s*$', caseSensitive: false), '');
    s = s.replaceFirst(RegExp(r'^(請問|請|我要去|我想去|我要到|我想到|要怎麼去|要怎麼到|怎麼去|怎麼到|帶我去|去|到)'), '');
    s = s.replaceFirst(RegExp(r'(要)?(怎麼去|怎麼走|怎麼到|在哪裡|在哪)?[?？。!！]*$'), '');
    return s.trim().isEmpty ? input.trim() : s.trim();
  }
}
