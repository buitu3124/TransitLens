// SignTranslator — AI translation of free text (teencode, slang, typos, any
// language) into a clean phrase + the sequence of signs the avatar can perform.
//
// The AI provider is configured in services/ai_client.dart:
//   OPENAI_API_KEY      → OpenAI Chat Completions (model: OPENAI_MODEL)
//   ANTHROPIC_API_KEY   → Claude Messages API
//   SIGN_AI_ENDPOINT    → your own proxy speaking the Claude Messages format
// The model may only answer with glosses the avatar knows: the JSON schema's
// enum is built from kSigns, so the reply can always be animated. Anything
// without a sign (names, places) comes back as WRITE + the text to show.
//
// Keys are read at build time — put them in sign_ai.local.json (git-ignored)
// and run:  flutter run --dart-define-from-file=sign_ai.local.json
// A key compiled into an app can be extracted from the APK — for a release
// build, use SIGN_AI_ENDPOINT pointing at your own server that adds the key.
// With nothing set (or offline) the app falls back to the offline engine.

import 'dart:convert';
import '../services/ai_client.dart';
import '../utils/app_strings.dart';
import 'phrase_engine.dart';
import 'sign_lexicon.dart';

class SignTranslation {
  final String original; // what the user typed
  final String understood; // plain-language reading of it
  final PhraseMatch phrase; // phrase + signs
  final bool byAI;
  final String? warning; // why AI wasn't used, if it failed
  const SignTranslation(this.original, this.understood, this.phrase,
      {this.byAI = false, this.warning});
}

class SignTranslator {
  SignTranslator._();

  static bool get aiAvailable => AiClient.available;

  /// Translates [input]; never throws — falls back to the offline engine.
  static Future<SignTranslation> translate(String input, AppLanguage lang) async {
    final text = input.trim();
    if (aiAvailable) {
      try {
        final reply = await AiClient.complete(
          system: _systemPrompt(),
          messages: [AiMessage(true, _userTurn(text, lang))],
          jsonSchema: _schema(),
          timeout: const Duration(seconds: 25),
        );
        return _parse(text, lang, reply);
      } on AiException catch (e) {
        return _offline(text, lang, warning: e.message);
      } catch (_) {
        return _offline(text, lang, warning: 'The AI reply could not be read.');
      }
    }
    return _offline(text, lang);
  }

  static SignTranslation _offline(String text, AppLanguage lang,
      {String? warning}) {
    final normalized = PhraseEngine.normalizeInput(text);
    final phrase = PhraseEngine.translate(text, lang);
    return SignTranslation(text, normalized, phrase, warning: warning);
  }

  static String _userTurn(String text, AppLanguage lang) {
    final outLang =
        lang == AppLanguage.zh ? 'Traditional Chinese (Taiwan)' : 'English';
    return 'OUTPUT LANGUAGE: $outLang\nMESSAGE: $text';
  }

  static List<String> get _glossIds => kSigns.keys.toList();

  static String _systemPrompt() {
    final vocab = StringBuffer();
    for (final g in _glossIds) {
      final l = kGlossLabels[g];
      if (l != null) vocab.writeln('$g = ${l.$1} / ${l.$2}');
    }
    return '''
You translate short messages into sign language for a 3D signing avatar in a
Taiwan bus-tracking app. Users talk to Deaf riders, drivers and passengers.

The input may be teencode or chat-speak (e.g. "wru", "plz", "thx", "u r",
stretched letters like "pleaseee"), Chinese internet slang or Zhuyin shortcuts
(e.g. 3Q, 偶, ㄇ, 母湯, 歹勢), Vietnamese teencode (e.g. "ko", "j", "dc", "bít"),
typos, missing punctuation, or a mix of languages. Work out what the person
means, then:

1. "understood": the meaning as one plain, correctly spelled sentence in the
   same language the user wrote in.
2. "phrase": a short, natural, polite phrase in the OUTPUT LANGUAGE given in
   the user turn. This is shown as a caption and may be read aloud.
3. "signs": the signs the avatar performs, using ONLY these glosses:
$vocab
D0 … D9 = single digits. Sign numbers digit by digit (bus 52 → D5, D2).
WRITE = finger-writing on the palm. Use it ONLY for proper names and places
(people, stops, landmarks) — put the whole name in "text" (in the output
language when a common translation exists, e.g. 逢甲 / Fengjia).

Translate MEANING, word or phrase as a whole — never letter by letter:
- Each sign is a whole word or idea. Never spell a word out, never split a word
  into letters, never use WRITE for an ordinary word.
- Map every ordinary word to the closest gloss above, or to a combination
  (e.g. "how much" → MONEY, HOW-MANY; "good morning" → GOOD, MORNING;
  "can you help me" → YOU, HELP, ME, CAN; "I don't know" → ME, KNOW, NO).
  If no gloss fits, leave the word out — the caption still shows it.
- Drop articles, copulas and filler words (a, the, is, do, 的, 了, 嗎).
- Order: topic first, negation (NO) after the verb it negates, question words
  (WHERE, WHEN, WHAT, WHO, HOW, HOW-MANY) at the end. About 2–7 signs.
- "text" is "" for every sign except WRITE and digits (digit → "5").
Never invent glosses that are not in the list.''';
  }

  static Map<String, dynamic> _schema() => {
        'type': 'object',
        'properties': {
          'understood': {'type': 'string'},
          'phrase': {'type': 'string'},
          'signs': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'gloss': {'type': 'string', 'enum': _glossIds},
                'text': {'type': 'string'},
              },
              'required': ['gloss', 'text'],
              'additionalProperties': false,
            },
          },
        },
        'required': ['understood', 'phrase', 'signs'],
        'additionalProperties': false,
      };

  /// Turns the model's JSON reply into avatar tokens.
  static SignTranslation _parse(String text, AppLanguage lang, String reply) {
    final out = jsonDecode(reply) as Map<String, dynamic>;
    final tokens = <SignToken>[];
    final letters = StringBuffer(); // consecutive one-letter WRITEs: C, A, N

    // Never spell: a written word we have a sign for is signed instead.
    void addWritten(String word) {
      final detected = PhraseEngine.literal(word, lang).tokens;
      if (detected.isNotEmpty && detected.every((t) => t.gloss != 'WRITE')) {
        tokens.addAll(detected);
      } else {
        tokens.add(SignToken('WRITE', word));
      }
    }

    void flushLetters() {
      if (letters.isNotEmpty) addWritten(letters.toString());
      letters.clear();
    }

    for (final s in (out['signs'] as List).cast<Map<String, dynamic>>()) {
      final gloss = s['gloss'] as String;
      final shown = (s['text'] as String? ?? '').trim();
      if (!kSigns.containsKey(gloss)) continue; // schema should prevent this
      if (gloss == 'WRITE' && shown.length == 1 &&
          RegExp(r'[A-Za-z]').hasMatch(shown)) {
        letters.write(shown);
        continue;
      }
      flushLetters();
      if (gloss == 'WRITE') {
        if (shown.isNotEmpty) addWritten(shown);
      } else if (gloss.startsWith('D')) {
        tokens.add(SignToken(gloss, gloss.substring(1)));
      } else {
        tokens.add(PhraseEngine.tokenFor(gloss, lang));
      }
    }
    flushLetters();
    if (tokens.isEmpty) throw Exception('no signs');

    final phrase = (out['phrase'] as String).trim();
    return SignTranslation(
      text,
      (out['understood'] as String).trim(),
      PhraseMatch(phrase.isEmpty ? text : phrase, tokens),
      byAI: true,
    );
  }
}
