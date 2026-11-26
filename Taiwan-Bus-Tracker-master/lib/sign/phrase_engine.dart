// Phrase engine — turns a few typed words ("bus 52 when", "下車") into full
// phrases ("When does bus 52 arrive?") plus the sequence of signs the avatar
// performs for them. Falls back to signing word-by-word, and "writes" (with a
// caption) any word that has no sign.

import 'dart:math' as math;
import '../utils/app_strings.dart';
import 'sign_lexicon.dart';
import 'teencode.dart';

class PhraseMatch {
  final String text; // full phrase, in the current language
  final List<SignToken> tokens; // what the avatar signs
  final bool literal; // true = word-by-word, not a phrasebook entry
  const PhraseMatch(this.text, this.tokens, {this.literal = false});
}

class _Phrase {
  final String en, zh;
  final List<String> glosses; // may contain the slots {n} and {place}
  final List<String> kwEn, kwZh;
  final String? enAlt, zhAlt; // used when a slot can't be filled
  const _Phrase(this.en, this.zh, this.glosses, this.kwEn, this.kwZh,
      {this.enAlt, this.zhAlt});

  bool get needsNumber => glosses.contains('{n}');
  bool get needsPlace => glosses.contains('{place}');
}

// Keywords: English entries match a word that STARTS with them ("arriv" →
// arrive/arrives/arriving); multi-word entries match as a phrase.
// Chinese entries match anywhere in the input.
const List<_Phrase> _phrases = [
  _Phrase('Hello!', '你好！', ['HELLO'], ['hello', 'hi', 'hey'], ['你好', '嗨', '哈囉']),
  _Phrase('Thank you!', '謝謝！', ['THANK-YOU'], ['thank', 'thx'], ['謝', '感謝']),
  _Phrase('I am deaf. Please write it down for me.', '我是聽障者，請寫下來給我看。',
      ['ME', 'DEAF', 'PLEASE', 'WRITE'], ['deaf', 'write', 'hearing'],
      ['聽障', '聾', '寫', '聽不到']),
  _Phrase('Where is the bus stop?', '公車站在哪裡？', ['BUS', 'STOP', 'WHERE'],
      ['where', 'stop', 'station'], ['哪', '站牌', '公車站', '車站']),
  _Phrase('Does bus {n} stop here?', '{n} 號公車有停這裡嗎？',
      ['BUS', '{n}', 'STOP', 'HERE'], ['stop', 'here', 'bus'], ['停', '這裡', '這邊'],
      enAlt: 'Does this bus stop here?', zhAlt: '這班公車有停這裡嗎？'),
  _Phrase('When does bus {n} arrive?', '{n} 號公車什麼時候到？',
      ['BUS', '{n}', 'ARRIVE', 'WHEN'], ['when', 'arriv', 'time', 'come', 'bus'],
      ['什麼時候', '何時', '幾點', '到', '來'],
      enAlt: 'When does the bus arrive?', zhAlt: '公車什麼時候到？'),
  _Phrase('How many minutes do I have to wait?', '還要等幾分鐘？',
      ['WAIT', 'MINUTE', 'HOW-MANY'], ['wait', 'how long', 'minut', 'long'],
      ['等', '分鐘', '多久']),
  _Phrase('Please tell me where to get off.', '請告訴我在哪裡下車。',
      ['PLEASE', 'TELL', 'ME', 'GET-OFF', 'WHERE'],
      ['tell', 'get off', 'off', 'where'], ['告訴', '下車', '哪']),
  _Phrase('I want to get off at the next stop.', '我要在下一站下車。',
      ['ME', 'WANT', 'NEXT', 'STOP', 'GET-OFF'],
      ['next', 'get off', 'off', 'want'], ['下一站', '下車', '要']),
  _Phrase('I want to go to {place}.', '我要去{place}。',
      ['ME', 'WANT', 'GO', '{place}'], ['go', 'want', 'to'], ['去', '要', '到'],
      enAlt: 'I want to go there.', zhAlt: '我要去那裡。'),
  _Phrase('I want to take bus {n}.', '我要搭 {n} 號公車。',
      ['ME', 'WANT', 'GET-ON', 'BUS', '{n}'], ['take', 'ride', 'board', 'bus', 'want'],
      ['搭', '坐', '上車', '要'],
      enAlt: 'I want to get on the bus.', zhAlt: '我要上公車。'),
  _Phrase('How do I pay?', '要怎麼付錢？', ['PAY', 'HOW'],
      ['pay', 'fare', 'card', 'money', 'how', 'ticket'],
      ['付', '錢', '刷卡', '悠遊卡', '車資', '怎麼']),
  _Phrase('Can you help me?', '可以幫我嗎？', ['YOU', 'HELP', 'ME', 'CAN'],
      ['help', 'can'], ['幫', '可以']),
  _Phrase('Please sign slowly.', '請慢一點。', ['PLEASE', 'SLOW'],
      ['slow'], ['慢']),
  _Phrase('Please repeat that.', '請再說一次。', ['PLEASE', 'AGAIN'],
      ['again', 'repeat', 'pardon'], ['再', '一次', '重複']),
  _Phrase('I understand.', '我懂了。', ['ME', 'UNDERSTAND'],
      ['understand', 'got it', 'know'], ['懂', '知道', '了解', '明白']),
  _Phrase("I don't understand.", '我不懂。', ['ME', 'UNDERSTAND', 'NO'],
      ["don't understand", 'not understand', 'confus', 'understand'],
      ['不懂', '不知道', '不明白', '不了解']),
  _Phrase('The bus is coming.', '公車來了。', ['BUS', 'ARRIVE'],
      ['coming', 'here', 'bus'], ['來了', '到了']),
  _Phrase('This bus does not go there.', '這班公車沒有到那裡。',
      ['BUS', 'THERE', 'GO', 'NO'], ['not go', "doesn't", 'wrong'],
      ['沒有到', '不到', '錯', '不去']),
  _Phrase('Yes.', '是的。', ['YES'], ['yes', 'yeah', 'yep', 'right'], ['是', '對', '嗯']),
  _Phrase('No.', '不是。', ['NO'], ['no', 'nope', 'not'], ['不是', '不對', '沒有']),
  _Phrase('Okay, good.', '好的。', ['GOOD'], ['ok', 'okay', 'good', 'fine', 'great'],
      ['好', '沒問題', '可以']),
  _Phrase('Sorry.', '對不起。', ['SORRY'], ['sorry', 'excuse'], ['對不起', '抱歉', '不好意思']),
];

/// Phrases offered as one-tap buttons.
const List<int> _quickIdx = [0, 1, 2, 3, 6, 7, 12, 14];


// ─── Word & expression detection ──────────────────────────────────────────────
//
// Multi-word expressions are matched first (longest wins), so "thank you",
// "how much" or "下一站" become whole signs instead of piece-by-piece.

/// English expressions (lower-case, space separated) → signs.
const Map<String, List<String>> _exprEn = {
  // greetings & social
  'hello': ['HELLO'], 'hi': ['HELLO'], 'good morning': ['GOOD', 'MORNING'],
  'morning': ['MORNING'], 'goodbye': ['GOODBYE'], 'good bye': ['GOODBYE'],
  'see you': ['GOODBYE'], 'thank you': ['THANK-YOU'], 'thanks': ['THANK-YOU'],
  'thank': ['THANK-YOU'], 'sorry': ['SORRY'], 'excuse me': ['SORRY'],
  'please': ['PLEASE'], 'i love you': ['ME', 'LOVE', 'YOU'], 'love': ['LOVE'],
  'friend': ['FRIEND'], 'friends': ['FRIEND'],
  // people
  'i': ['ME'], 'me': ['ME'], 'my': ['ME'], 'myself': ['ME'], 'mine': ['ME'],
  'you': ['YOU'], 'your': ['YOU'], 'yours': ['YOU'],
  'name': ['NAME'], 'my name': ['ME', 'NAME'], 'your name': ['YOU', 'NAME'],
  'deaf': ['DEAF'], 'hard of hearing': ['DEAF'],
  // verbs
  'want': ['WANT'], 'want to': ['WANT'], 'would like': ['WANT'], 'like to': ['WANT'],
  'need': ['NEED'], 'need to': ['NEED'], 'have to': ['NEED'], 'must': ['NEED'],
  'go': ['GO'], 'going': ['GO'], 'going to': ['GO'], 'go to': ['GO'], 'goes': ['GO'],
  'go home': ['GO', 'HOME'], 'home': ['HOME'], 'house': ['HOME'],
  'help': ['HELP'], 'help me': ['HELP', 'ME'], 'can': ['CAN'], 'could': ['CAN'],
  'able to': ['CAN'], 'know': ['KNOW'], 'understand': ['UNDERSTAND'],
  'got it': ['UNDERSTAND'], 'tell': ['TELL'], 'tell me': ['TELL', 'ME'],
  'write': ['WRITE'], 'wait': ['WAIT'], 'waiting': ['WAIT'], 'pay': ['PAY'],
  'arrive': ['ARRIVE'], 'arrives': ['ARRIVE'], 'arrived': ['ARRIVE'],
  'come': ['ARRIVE'], 'comes': ['ARRIVE'], 'coming': ['ARRIVE'],
  'get off': ['GET-OFF'], 'getting off': ['GET-OFF'], 'off': ['GET-OFF'],
  'get on': ['GET-ON'], 'board': ['GET-ON'], 'take': ['GET-ON'], 'ride': ['GET-ON'],
  'repeat': ['AGAIN'], 'again': ['AGAIN'], 'one more time': ['AGAIN'],
  'slow': ['SLOW'], 'slowly': ['SLOW'], 'slow down': ['SLOW'],
  // places & things
  'bus': ['BUS'], 'buses': ['BUS'], 'bus stop': ['BUS', 'STOP'],
  'stop': ['STOP'], 'station': ['STOP'], 'next stop': ['NEXT', 'STOP'],
  'next': ['NEXT'], 'train': ['TRAIN'], 'mrt': ['TRAIN'], 'metro': ['TRAIN'],
  'subway': ['TRAIN'], 'toilet': ['TOILET'], 'restroom': ['TOILET'],
  'bathroom': ['TOILET'], 'washroom': ['TOILET'], 'wc': ['TOILET'],
  'money': ['MONEY'], 'cash': ['MONEY'], 'fare': ['MONEY'], 'ticket': ['MONEY'],
  'card': ['PAY'], 'here': ['HERE'], 'there': ['THERE'],
  'time': ['TIME'], 'minute': ['MINUTE'], 'minutes': ['MINUTE'],
  // answers
  'yes': ['YES'], 'no': ['NO'], 'ok': ['GOOD'], 'okay': ['GOOD'],
  'good': ['GOOD'], 'great': ['GOOD'], 'fine': ['GOOD'], 'nice': ['GOOD'],
  // questions
  'where': ['WHERE'], 'when': ['WHEN'], 'what time': ['TIME', 'WHAT'],
  'what': ['WHAT'], 'who': ['WHO'], 'how': ['HOW'],
  'how much': ['MONEY', 'HOW-MANY'], 'how many': ['HOW-MANY'],
  'how long': ['TIME', 'HOW-MANY'],
};

/// Negations: the sign that follows is signed, then NO (e.g. "don't know"
/// → KNOW NO), as sign languages put the negation after the verb.
const Set<String> _negEn = {
  'not', "don't", "doesn't", "didn't", "can't", 'cannot', "won't", 'never',
  "isn't", "aren't",
};

/// English words that carry no sign (articles, copulas, auxiliaries…).
const Set<String> _fillerEn = {
  'a', 'an', 'the', 'is', 'am', 'are', 'was', 'were', 'be', 'been', 'to', 'of',
  'do', 'does', 'did', 'it', "it's", 'its', 'this', 'that', 'at', 'in', 'on',
  'for', 'will', 'would', 'should', 'just', 'so', 'very', 'really', 'and', 'or',
  'some', 'any', 'with', 'from', 'by', 'about', 'there\'s', 'um', 'uh', 'oh',
  'please?', 'also', 'too', 'much', 'there is', 'let', 'let me', 'soon', 'person', 'people', 'someone', 'guy',
};

/// Chinese expressions → signs (substring match, longest first).
const Map<String, List<String>> _exprZh = {
  '你好': ['HELLO'], '哈囉': ['HELLO'], '早安': ['GOOD', 'MORNING'],
  '早上': ['MORNING'], '再見': ['GOODBYE'], '拜拜': ['GOODBYE'],
  '謝謝': ['THANK-YOU'], '感謝': ['THANK-YOU'], '對不起': ['SORRY'],
  '抱歉': ['SORRY'], '不好意思': ['SORRY'], '請問': ['PLEASE'], '請': ['PLEASE'],
  '我愛你': ['ME', 'LOVE', 'YOU'], '愛': ['LOVE'], '朋友': ['FRIEND'],
  '我': ['ME'], '我的': ['ME'], '你': ['YOU'], '妳': ['YOU'], '您': ['YOU'],
  '你的': ['YOU'], '名字': ['NAME'], '叫什麼': ['NAME', 'WHAT'],
  '聽障': ['DEAF'], '聾': ['DEAF'],
  '想要': ['WANT'], '要': ['WANT'], '想': ['WANT'], '需要': ['NEED'],
  '必須': ['NEED'], '得': ['NEED'], '回家': ['GO', 'HOME'], '家': ['HOME'],
  '去': ['GO'], '幫忙': ['HELP'], '幫我': ['HELP', 'ME'], '幫': ['HELP'],
  '可以': ['CAN'], '能': ['CAN'], '會': ['CAN'], '知道': ['KNOW'],
  '懂': ['UNDERSTAND'], '明白': ['UNDERSTAND'], '了解': ['UNDERSTAND'],
  '告訴': ['TELL'], '寫': ['WRITE'], '等': ['WAIT'], '付錢': ['PAY'],
  '付': ['PAY'], '刷卡': ['PAY'], '悠遊卡': ['PAY'], '到了': ['ARRIVE'],
  '到': ['ARRIVE'], '來': ['ARRIVE'], '下車': ['GET-OFF'], '上車': ['GET-ON'],
  '搭': ['GET-ON'], '坐': ['GET-ON'], '再一次': ['AGAIN'], '再說': ['AGAIN'],
  '再': ['AGAIN'], '慢一點': ['SLOW'], '慢': ['SLOW'],
  '公車站': ['BUS', 'STOP'], '公車': ['BUS'], '巴士': ['BUS'],
  '下一站': ['NEXT', 'STOP'], '站': ['STOP'], '下一': ['NEXT'],
  '火車': ['TRAIN'], '捷運': ['TRAIN'], '高鐵': ['TRAIN'],
  '廁所': ['TOILET'], '洗手間': ['TOILET'], '多少錢': ['MONEY', 'HOW-MANY'],
  '錢': ['MONEY'], '車資': ['MONEY'], '這裡': ['HERE'], '這邊': ['HERE'],
  '那裡': ['THERE'], '那邊': ['THERE'], '時間': ['TIME'], '幾點': ['TIME', 'WHAT'],
  '分鐘': ['MINUTE'], '多久': ['TIME', 'HOW-MANY'], '好的': ['GOOD'], '好': ['GOOD'],
  '是的': ['YES'], '對': ['YES'], '不是': ['NO'], '不對': ['NO'], '沒有': ['NO'],
  '哪裡': ['WHERE'], '哪': ['WHERE'], '什麼時候': ['WHEN'], '何時': ['WHEN'],
  '什麼': ['WHAT'], '誰': ['WHO'], '怎麼': ['HOW'], '幾': ['HOW-MANY'],
  '多少': ['HOW-MANY'],
};

/// Chinese negations ("不知道" → KNOW NO).
const List<String> _negZh = ['不', '沒', '別'];

/// Chinese characters that carry no sign on their own.
const Set<String> _fillerZh = {
  '的', '了', '嗎', '呢', '啊', '吧', '喔', '哦', '呀', '啦', '是', '在', '有',
  '個', '一', '下', '這', '那', '就', '也', '都', '還', '很', '和', '跟', '把',
  '被', '給', '號', '班', '點', '嗯',
};

/// Vietnamese words & teencode → signs (lower-case, with or without accents).
const Map<String, List<String>> _exprVi = {
  'xin chào': ['HELLO'], 'chào': ['HELLO'], 'hello': ['HELLO'],
  'cảm ơn': ['THANK-YOU'], 'cám ơn': ['THANK-YOU'], 'cam on': ['THANK-YOU'],
  'camon': ['THANK-YOU'], 'cmon': ['THANK-YOU'], 'tks': ['THANK-YOU'],
  'xin lỗi': ['SORRY'], 'xin loi': ['SORRY'], 'sr': ['SORRY'],
  'tạm biệt': ['GOODBYE'], 'tam biet': ['GOODBYE'], 'bai': ['GOODBYE'],
  'làm ơn': ['PLEASE'], 'lam on': ['PLEASE'], 'vui lòng': ['PLEASE'],
  'tôi': ['ME'], 'toi': ['ME'], 'mình': ['ME'], 'minh': ['ME'], 'tui': ['ME'],
  'tao': ['ME'], 'em': ['ME'],
  'bạn': ['YOU'], 'ban': ['YOU'], 'cậu': ['YOU'], 'anh': ['YOU'], 'chị': ['YOU'],
  'mày': ['YOU'],
  'muốn': ['WANT'], 'muon': ['WANT'], 'mún': ['WANT'], 'cần': ['NEED'],
  'đi': ['GO'], 'di': ['GO'], 'về nhà': ['GO', 'HOME'], 'nhà': ['HOME'],
  'giúp': ['HELP'], 'giup': ['HELP'], 'giúp đỡ': ['HELP'], 'júp': ['HELP'],
  'được': ['CAN'], 'dc': ['CAN'], 'đc': ['CAN'], 'đươc': ['CAN'],
  'biết': ['KNOW'], 'biet': ['KNOW'], 'bít': ['KNOW'], 'bik': ['KNOW'],
  'hiểu': ['UNDERSTAND'], 'hieu': ['UNDERSTAND'],
  'chờ': ['WAIT'], 'đợi': ['WAIT'], 'doi': ['WAIT'],
  'xe buýt': ['BUS'], 'xe bus': ['BUS'], 'xe buyt': ['BUS'], 'buýt': ['BUS'],
  'trạm': ['STOP'], 'tram': ['STOP'], 'trạm xe buýt': ['BUS', 'STOP'],
  'ga': ['TRAIN'], 'tàu': ['TRAIN'], 'tàu điện': ['TRAIN'],
  'xuống xe': ['GET-OFF'], 'xuống': ['GET-OFF'], 'lên xe': ['GET-ON'],
  'đến': ['ARRIVE'], 'tới': ['ARRIVE'], 'den': ['ARRIVE'],
  'tiếp theo': ['NEXT'], 'kế tiếp': ['NEXT'],
  'nhà vệ sinh': ['TOILET'], 'wc': ['TOILET'], 'toilet': ['TOILET'],
  'tiền': ['MONEY'], 'tien': ['MONEY'], 'trả tiền': ['PAY'],
  'bao nhiêu tiền': ['MONEY', 'HOW-MANY'], 'bao nhiêu': ['HOW-MANY'],
  'bn': ['HOW-MANY'], 'mấy': ['HOW-MANY'],
  'ở đâu': ['WHERE'], 'đâu': ['WHERE'], 'o dau': ['WHERE'], 'dau': ['WHERE'],
  'khi nào': ['WHEN'], 'bao giờ': ['WHEN'], 'khi nao': ['WHEN'],
  'mấy giờ': ['TIME', 'WHAT'], 'giờ': ['TIME'], 'phút': ['MINUTE'],
  'gì': ['WHAT'], 'j': ['WHAT'], 'ai': ['WHO'], 'thế nào': ['HOW'],
  'như thế nào': ['HOW'], 'sao': ['HOW'],
  'tên': ['NAME'], 'yêu': ['LOVE'], 'iu': ['LOVE'], 'bạn bè': ['FRIEND'],
  'chậm': ['SLOW'], 'chậm lại': ['SLOW'], 'lại': ['AGAIN'], 'lần nữa': ['AGAIN'],
  'vâng': ['YES'], 'dạ': ['YES'], 'ừ': ['YES'], 'uk': ['YES'], 'ừm': ['YES'],
  'tốt': ['GOOD'], 'ổn': ['GOOD'], 'điếc': ['DEAF'], 'khiếm thính': ['DEAF'],
  'ở đây': ['HERE'], 'đây': ['HERE'], 'ở đó': ['THERE'], 'đó': ['THERE'],
};

/// Vietnamese negations / question tags (không, ko, hông …).
const Set<String> _negVi = {'không', 'khong', 'ko', 'hông', 'hok', 'hem', 'chẳng', 'chưa'};

/// Vietnamese particles with no sign.
const Set<String> _fillerVi = {
  'có', 'là', 'thì', 'nhé', 'nha', 'ạ', 'à', 'ơi', 'của', 'với', 'vậy', 'hả',
  'nhỉ', 'này', 'ở', 'cái', 'đường', 'rồi', 'r', 'luôn', 'nè', 'hen',
};

const Set<String> _questionGlosses = {
  'WHERE', 'WHEN', 'WHAT', 'WHO', 'HOW', 'HOW-MANY',
};

// Words ignored when extracting a destination for "{place}".
const Set<String> _stopEn = {
  'a', 'an', 'the', 'to', 'i', 'me', 'my', 'want', 'wanna', 'go', 'going', 'get',
  'please', 'is', 'at', 'of', 'for', 'bus', 'take', 'how', 'do', 'does', 'can',
  'you', 'we', 'it', 'this', 'that', 'and', 'in', 'on', 'need', 'would', 'like',
};
const List<String> _stopZh = [
  '我', '要', '想', '去', '到', '請', '的', '公車', '搭', '坐', '。', '，', '？', '！',
];

final _numRe = RegExp(r'\d+');
final _cjkRe = RegExp(r'[一-鿿]');

class PhraseEngine {
  PhraseEngine._();

  /// Teencode / slang / typo clean-up applied before any matching.
  static String normalizeInput(String input) {
    if (Teencode.vocabulary.isEmpty) {
      Teencode.vocabulary = {
        for (final k in _exprEn.keys)
          if (!k.contains(' ') && k.length >= 3) k,
        // Known Vietnamese words must not be "typo-corrected" into English.
        for (final k in _exprVi.keys)
          if (!k.contains(' ')) k,
        ..._negVi, ..._fillerVi, ..._fillerEn, ..._negEn,
        'confused', 'so', 'too', 'good', 'see', 'much', 'very', 'soon', 'cool',
      };
    }
    return Teencode.normalize(input).trim();
  }

  /// The sign token for [gloss] with its caption in [lang].
  static SignToken tokenFor(String gloss, AppLanguage lang) => _tok(gloss, lang);

  static String _label(String gloss, AppLanguage lang) {
    final l = kGlossLabels[gloss];
    if (l == null) return gloss;
    return lang == AppLanguage.zh ? l.$2 : l.$1;
  }

  static SignToken _tok(String gloss, AppLanguage lang) =>
      SignToken(gloss, _label(gloss, lang));

  static List<SignToken> _numberTokens(String n) =>
      [for (final c in n.split('')) SignToken('D$c', c)];

  static List<String> _wordsEn(String s) => s
      .toLowerCase()
      // Unicode letters, so Vietnamese "bít", "đường" stay whole words.
      .split(RegExp(r"[^\p{L}\p{M}\p{N}']+", unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();

  static bool _kwHit(String kw, String lowerInput, List<String> words) {
    if (kw.contains(' ')) return ' $lowerInput '.contains(' $kw ');
    return words.any((w) => w == kw || (kw.length >= 4 && w.startsWith(kw)));
  }

  static List<String> _hits(_Phrase p, String input) {
    final lower = input.toLowerCase();
    final words = _wordsEn(input);
    return [
      // Always check both languages so mixed input still works.
      for (final kw in p.kwEn)
        if (_kwHit(kw, lower, words)) kw,
      for (final kw in p.kwZh)
        if (input.contains(kw)) kw,
    ];
  }

  static String _placeFrom(String input, List<String> hits) {
    if (_cjkRe.hasMatch(input)) {
      var s = input.replaceAll(_numRe, '');
      for (final w in [...hits, ..._stopZh]) {
        s = s.replaceAll(w, '');
      }
      return s.trim();
    }
    final hitSet = hits.toSet();
    return _wordsEn(input)
        .where((w) =>
            !_stopEn.contains(w) && !hitSet.contains(w) && !_numRe.hasMatch(w))
        .join(' ');
  }

  static PhraseMatch _build(
      _Phrase p, AppLanguage lang, String? number, String place) {
    final zh = lang == AppLanguage.zh;
    final missing =
        (p.needsNumber && number == null) || (p.needsPlace && place.isEmpty);
    var text = missing
        ? ((zh ? p.zhAlt : p.enAlt) ?? (zh ? p.zh : p.en))
        : (zh ? p.zh : p.en);
    text = text.replaceAll('{n}', number ?? '').replaceAll('{place}', place);

    final tokens = <SignToken>[];
    for (final g in p.glosses) {
      if (g == '{n}') {
        if (number != null) tokens.addAll(_numberTokens(number));
      } else if (g == '{place}') {
        tokens.add(place.isEmpty ? _tok('THERE', lang) : SignToken('WRITE', place));
      } else {
        tokens.add(_tok(g, lang));
      }
    }
    return PhraseMatch(text, tokens);
  }

  static List<(double, _Phrase, PhraseMatch)> _ranked(
      String normalized, AppLanguage lang) {
    final number = _numRe.firstMatch(normalized)?.group(0);
    final scored = <(double, int, _Phrase, PhraseMatch)>[];
    for (var i = 0; i < _phrases.length; i++) {
      final p = _phrases[i];
      final hits = _hits(p, normalized);
      if (hits.isEmpty) continue;
      var score = hits.length.toDouble();
      if (p.needsNumber) score += number != null ? 0.75 : -0.4;
      final place = p.needsPlace ? _placeFrom(normalized, hits) : '';
      if (p.needsPlace) score += place.isNotEmpty ? 0.6 : -0.3;
      scored.add((score, i, p, _build(p, lang, number, place)));
    }
    scored.sort((a, b) {
      final c = b.$1.compareTo(a.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    return [for (final s in scored) (s.$1, s.$3, s.$4)];
  }

  /// Phrasebook ideas for the "say it as" list while typing.
  static List<PhraseMatch> suggest(String input, AppLanguage lang,
      {int max = 4}) {
    final normalized = normalizeInput(input);
    if (normalized.isEmpty) return const [];
    return [for (final r in _ranked(normalized, lang).take(max)) r.$3];
  }

  /// One-tap phrases for the quick-reply row.
  static List<PhraseMatch> quick(AppLanguage lang) =>
      [for (final i in _quickIdx) _build(_phrases[i], lang, null, '')];

  /// Main offline translation: detects the words and expressions in [input]
  /// and signs them. A phrasebook phrase is used only when it says everything
  /// the input says (so "where is the toilet" is never turned into "where is
  /// the bus stop").
  static PhraseMatch translate(String input, AppLanguage lang) {
    final normalized = normalizeInput(input);
    if (normalized.isEmpty) return const PhraseMatch('', []);
    final detected = literal(input, lang);

    final content = {
      for (final t in detected.tokens)
        if (!t.gloss.startsWith('D') && t.gloss != 'PLEASE') t.gloss,
    };
    final hasUnknown = detected.tokens.any((t) => t.gloss == 'WRITE');
    final hasNumber = _numRe.hasMatch(normalized);

    for (final (score, p, match) in _ranked(normalized, lang)) {
      if (score < 1) break;
      if (hasNumber && !p.needsNumber) continue;
      if (hasUnknown && !p.needsPlace) continue;
      final phraseGlosses = p.glosses.toSet();
      // The phrase must say everything typed, and add at most one sign.
      final extra = phraseGlosses.difference(content)
        ..removeWhere((g) => g.startsWith('{'));
      if (content.every(phraseGlosses.contains) && extra.length <= 1) {
        return match;
      }
    }
    return detected;
  }

  /// Detects every known word and expression in [input] (longest match
  /// first) and returns them as whole signs, in sign-language order:
  /// filler words dropped, negation after the verb, question words last.
  /// Only words with no sign at all fall back to WRITE (shown as text).
  static PhraseMatch literal(String input, AppLanguage lang) {
    final normalized = normalizeInput(input);
    final out = <SignToken>[];
    final unknown = <String>[];
    var negatePending = false;

    void flushUnknown(String sep) {
      if (unknown.isEmpty) return;
      out.add(SignToken('WRITE', unknown.join(sep)));
      unknown.clear();
    }

    void emit(List<String> glosses) {
      for (final g in glosses) {
        out.add(_tok(g, lang));
      }
      if (negatePending) {
        out.add(_tok('NO', lang));
        negatePending = false;
      }
    }

    if (_cjkRe.hasMatch(normalized)) {
      final keys = _exprZh.keys.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      var i = 0;
      while (i < normalized.length) {
        final rest = normalized.substring(i);
        final num = _numRe.matchAsPrefix(rest);
        if (num != null) {
          flushUnknown('');
          out.addAll(_numberTokens(num.group(0)!));
          i += num.group(0)!.length;
          continue;
        }
        final key = keys.firstWhere(rest.startsWith, orElse: () => '');
        if (key.isNotEmpty) {
          flushUnknown('');
          emit(_exprZh[key]!);
          i += key.length;
          continue;
        }
        final ch = normalized[i];
        final after = i + 1 < normalized.length ? normalized.substring(i + 1) : '';
        if (_negZh.contains(ch) && keys.any(after.startsWith)) {
          // 不 + known word → sign the word, then NO.
          flushUnknown('');
          negatePending = true;
        } else if (_negZh.contains(ch)) {
          flushUnknown('');
          emit(['NO']);
        } else if (RegExp(r'[\s，。？！、,.?!～~]').hasMatch(ch) ||
            _fillerZh.contains(ch)) {
          flushUnknown('');
        } else {
          unknown.add(ch);
        }
        i++;
      }
      flushUnknown('');
    } else {
      final words = _wordsEn(normalized);
      var i = 0;
      while (i < words.length) {
        final w = words[i];
        if (_numRe.hasMatch(w) && int.tryParse(w) != null) {
          flushUnknown(' ');
          out.addAll(_numberTokens(w));
          i++;
          continue;
        }
        // Longest expression starting here (up to 4 words).
        List<String>? glosses;
        var len = 0;
        for (var n = math.min(4, words.length - i); n >= 1; n--) {
          final key = words.sublist(i, i + n).join(' ');
          final g = _exprEn[key] ?? _exprVi[key];
          if (g != null) {
            glosses = g;
            len = n;
            break;
          }
        }
        if (glosses != null) {
          flushUnknown(' ');
          emit(glosses);
          i += len;
        } else if (_negVi.contains(w) && i == words.length - 1) {
          // Vietnamese "... được không?" / "dc ko" — question particle.
          flushUnknown(' ');
          i++;
        } else if (_negEn.contains(w) || _negVi.contains(w)) {
          flushUnknown(' ');
          if (w == "can't" || w == 'cannot') {
            emit(['CAN', 'NO']);
          } else {
            negatePending = true;
          }
          i++;
        } else if (_fillerEn.contains(w) || _fillerVi.contains(w)) {
          flushUnknown(' ');
          i++;
        } else {
          unknown.add(w);
          i++;
        }
      }
      flushUnknown(' ');
    }
    if (negatePending) out.add(_tok('NO', lang));

    // Question words go last (wh-question order); drop exact repeats.
    final body = <SignToken>[];
    final wh = <SignToken>[];
    for (final t in out) {
      final list = _questionGlosses.contains(t.gloss) ? wh : body;
      if (list.isNotEmpty &&
          list.last.gloss == t.gloss &&
          t.gloss != 'WRITE' &&
          !t.gloss.startsWith('D')) {
        continue;
      }
      list.add(t);
    }
    var text = normalized;
    if (!_cjkRe.hasMatch(text) && text.isNotEmpty) {
      text = text[0].toUpperCase() + text.substring(1);
    }
    return PhraseMatch(text, [...body, ...wh], literal: true);
  }
}
