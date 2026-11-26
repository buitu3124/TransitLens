import 'package:flutter_test/flutter_test.dart';
import 'package:taiwan_bus_tracker/sign/phrase_engine.dart';
import 'package:taiwan_bus_tracker/sign/sign_translator.dart';
import 'package:taiwan_bus_tracker/utils/app_strings.dart';

String top(String input, AppLanguage lang) {
  final s = PhraseEngine.suggest(input, lang, max: 1);
  return s.isEmpty ? '' : s.first.text;
}

void main() {
  detectionTests();
  test('normalizes English chat-speak, stretched letters and typos', () {
    expect(PhraseEngine.normalizeInput('ty sooo much'), 'thank you so much');
    expect(PhraseEngine.normalizeInput('pleaseee help'), 'please help');
    expect(PhraseEngine.normalizeInput('wen does bus 52 arive'),
        'when does bus 52 arrive');
    expect(PhraseEngine.normalizeInput('bus 300'), 'bus 300'); // numbers kept
  });

  test('normalizes Chinese net slang', () {
    expect(PhraseEngine.normalizeInput('3Q啦'), '謝謝啦');
    expect(PhraseEngine.normalizeInput('偶要下車'), '我要下車');
    expect(PhraseEngine.normalizeInput('歹勢'), '對不起');
  });

  test('teencode turns into the right phrase', () {
    expect(top('wen bus 52 plz', AppLanguage.en), 'When does bus 52 arrive?');
    expect(top('thx', AppLanguage.en), 'Thank you!');
    expect(top('sry', AppLanguage.en), 'Sorry.');
    expect(top('idu', AppLanguage.en), "I don't understand.");
    expect(top('wer is da stop', AppLanguage.en), 'Where is the bus stop?');
    expect(top('3Q', AppLanguage.zh), '謝謝！');
    expect(top('偶要下車', AppLanguage.zh), '我要在下一站下車。');
  });

  test('translator falls back offline without an API key', () async {
    final r = await SignTranslator.translate('thx u', AppLanguage.en);
    expect(r.byAI, isFalse);
    expect(r.phrase.text, 'Thank you!');
    expect(r.phrase.tokens.map((t) => t.gloss), ['THANK-YOU']);
  });
}

List<String> signs(String input, [AppLanguage lang = AppLanguage.en]) =>
    PhraseEngine.translate(input, lang).tokens.map((t) => t.gloss).toList();

void detectionTests() {
  test('whole words and expressions are signed, never spelled', () {
    expect(signs('can you help me'), ['YOU', 'HELP', 'ME', 'CAN']);
    expect(signs('C A N'), ['CAN']);
    expect(signs('where is the toilet'), ['TOILET', 'WHERE']);
    expect(signs('good morning'), ['GOOD', 'MORNING']);
    expect(signs('i dont know'), ['ME', 'KNOW', 'NO']);
    expect(signs('how much is the ticket'), ['MONEY', 'HOW-MANY']);
    expect(signs('我不知道', AppLanguage.zh), ['ME', 'KNOW', 'NO']);
    expect(signs('廁所在哪裡', AppLanguage.zh), ['TOILET', 'WHERE']);
    expect(signs('mình không hiểu'), ['ME', 'UNDERSTAND', 'NO']);
    expect(signs('xe buýt ở đâu'), ['BUS', 'WHERE']);
  });

  test('only names use the writing gesture', () {
    final t = PhraseEngine.translate('i want to go to fengjia', AppLanguage.en);
    expect(t.tokens.where((x) => x.gloss == 'WRITE').map((x) => x.caption),
        ['fengjia']);
  });
}
