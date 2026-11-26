// Teencode / chat-speak normaliser — offline clean-up of slang, abbreviations,
// stretched letters ("pleaseee") and small typos before phrase matching.
//
//   "wru bus 52 plz"   → "where you bus 52 please"
//   "thx u sooo much"  → "thank you so much"
//   "3Q 偶要下車"       → "謝謝 我要下車"
//
// This is the offline fallback; SignTranslator uses Claude for anything this
// can't untangle (and for other languages, e.g. Vietnamese teencode).

class Teencode {
  Teencode._();

  // English chat-speak → plain words. Only whole tokens are replaced.
  static const Map<String, String> _en = {
    'u': 'you', 'ya': 'you', 'yu': 'you', 'r': 'are', 'ur': 'your', 'urs': 'yours',
    'plz': 'please', 'pls': 'please', 'plis': 'please', 'pleas': 'please',
    'thx': 'thank you', 'thnx': 'thank you', 'tnx': 'thank you', 'ty': 'thank you',
    'tq': 'thank you', 'tks': 'thank you', 'tysm': 'thank you', 'thanx': 'thank you',
    '3q': 'thank you',
    'wru': 'where are you', 'wer': 'where', 'whr': 'where', 'wher': 'where',
    'wen': 'when', 'whn': 'when', 'wat': 'what', 'wut': 'what', 'wht': 'what',
    'hw': 'how', 'hru': 'how are you', 'y': 'why',
    'idk': "i don't know", 'idu': "i don't understand", 'dk': "don't know",
    'dunno': "don't know", 'ik': 'i know',
    'k': 'ok', 'kk': 'ok', 'okie': 'ok', 'oki': 'ok', 'okey': 'ok', 'okay': 'ok',
    'yea': 'yes', 'yeah': 'yes', 'yup': 'yes', 'yep': 'yes', 'ye': 'yes',
    'nah': 'no', 'nope': 'no', 'nop': 'no',
    'sry': 'sorry', 'srry': 'sorry', 'soz': 'sorry',
    'hlp': 'help', 'halp': 'help',
    'gonna': 'going to', 'wanna': 'want to', 'gotta': 'have to', 'lemme': 'let me',
    'cum': 'come', 'kum': 'come', 'gimme': 'give me', 'cuz': 'because', 'coz': 'because', 'bc': 'because',
    'b4': 'before', 'l8r': 'later', 'gr8': 'great', 'c': 'see',
    'n': 'and', 'nxt': 'next', 'stn': 'station', 'stp': 'stop',
    'min': 'minute', 'mins': 'minutes', 'm8': 'mate', 'ppl': 'people',
    'im': 'i am', "i'm": 'i am', 'dont': "don't", 'cant': "can't", 'wont': "won't",
    'doesnt': "doesn't", 'didnt': "didn't",
    'hiii': 'hi', 'hii': 'hi', 'helo': 'hello', 'hallo': 'hello', 'hey': 'hello',
    'bye': 'goodbye', 'cya': 'goodbye',
  };

  // Chinese internet slang / Zhuyin shortcuts → standard words (substring replace).
  static const List<(String, String)> _zh = [
    ('3Q', '謝謝'), ('3q', '謝謝'), ('感恩', '謝謝'),
    ('歹勢', '對不起'), ('拍謝', '對不起'),
    ('蝦米', '什麼'), ('啥', '什麼'), ('甚麼', '什麼'),
    ('母湯', '不行'), ('ㄅ', '吧'), ('ㄇ', '嗎'), ('ㄉ', '的'), ('ㄌ', '了'),
    ('惹', '了'), ('偶', '我'), ('窩', '我'), ('尼', '你'), ('粉', '很'), ('醬', '這樣'),
    ('辣', '啦'), ('灑花', ''), ('哈囉', '你好'), ('安安', '你好'), ('嗨嗨', '你好'),
    ('掰掰', '再見'), ('881', '再見'),
    ('公車站牌', '公車站'), ('站牌', '公車站'),
  ];

  /// Plain-word vocabulary for typo correction (filled by PhraseEngine).
  static Set<String> vocabulary = {};

  static final _cjk = RegExp(r'[一-鿿㄀-ㄯ]');

  static String normalize(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;

    // Spelled-out letters ("C A N", "c-a-n") → one word, so it gets a sign.
    s = s.replaceAllMapped(
        RegExp(r'\b[A-Za-z](?:[\s.,\-]+[A-Za-z]\b){2,}'),
        (m) => m.group(0)!.replaceAll(RegExp(r'[\s.,\-]+'), ''));

    if (_cjk.hasMatch(s)) {
      // 謝ㄌ / 謝啦 → 謝謝 (but leave an existing 謝謝 alone).
      s = s.replaceAll(RegExp(r'(?<!謝)謝[ㄌ啦]'), '謝謝');
      for (final (from, to) in _zh) {
        s = s.replaceAll(from, to);
      }
      // English slang may be mixed in ("3Q 我要 get off").
    }

    final out = <String>[];
    for (final raw in s.split(RegExp(r'\s+'))) {
      if (raw.isEmpty) continue;
      if (_cjk.hasMatch(raw)) {
        out.add(raw);
        continue;
      }
      // Keep trailing punctuation separate from the word.
      final m = RegExp(r"^([A-Za-z0-9']+)(\W*)$").firstMatch(raw);
      if (m == null) {
        out.add(raw);
        continue;
      }
      final word = m.group(1)!;
      final tail = m.group(2)!;
      out.add('${_fixWord(word)}$tail');
    }
    // "thx u" → "thank you you" → "thank you": drop an expanded word repeated.
    return out
        .join(' ')
        .replaceAllMapped(RegExp(r'\b(\w+) \1\b', caseSensitive: false),
            (m) => m.group(1)!);
  }

  static String _fixWord(String word) {
    final lower = word.toLowerCase();
    if (RegExp(r'^\d+$').hasMatch(lower)) return word; // route numbers stay
    final direct = _en[lower];
    if (direct != null) return direct;
    if (vocabulary.contains(lower)) return lower;

    // Stretched letters: "pleaseee" → "please", "sooo" → "so".
    final squashed2 = lower.replaceAllMapped(
        RegExp(r'(.)\1{2,}'), (m) => '${m.group(1)}${m.group(1)}');
    final squashed1 =
        lower.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!);
    for (final cand in [squashed2, squashed1]) {
      if (_en.containsKey(cand)) return _en[cand]!;
      if (vocabulary.contains(cand)) return cand;
    }

    // Small typos: "arive" → "arrive", "plase" → "please".
    if (lower.length >= 4) {
      final maxDist = lower.length >= 7 ? 2 : 1;
      String? best;
      var bestD = maxDist + 1;
      for (final v in vocabulary) {
        if ((v.length - lower.length).abs() > maxDist) continue;
        final d = _distance(lower, v, bestD);
        if (d < bestD) {
          bestD = d;
          best = v;
        }
      }
      if (best != null) return best;
    }
    return squashed1 == lower ? lower : squashed2;
  }

  /// Levenshtein distance, giving up early once it exceeds [cap].
  static int _distance(String a, String b, int cap) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      var rowMin = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
            .reduce((x, y) => x < y ? x : y);
        if (cur[j] < rowMin) rowMin = cur[j];
      }
      if (rowMin >= cap) return cap;
      prev = cur;
    }
    return prev[b.length];
  }
}
