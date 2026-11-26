// AiChatScreen — chat with the AI assistant. Understands teencode / slang /
// typos in any language and answers in plain, short sentences. Each answer can
// be read aloud or sent to the signing avatar.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../design/tokens.dart';
import '../providers/bus_providers.dart';
import '../services/ai_client.dart';
import '../utils/app_strings.dart';
import 'sign_language_screen.dart';

class _ChatItem {
  final AiMessage message;
  final bool isError;
  const _ChatItem(this.message, {this.isError = false});
}

class AiChatScreen extends ConsumerStatefulWidget {
  const AiChatScreen({super.key});

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _tts = FlutterTts();
  final _speech = SpeechToText();
  final _items = <_ChatItem>[];

  bool _waiting = false;
  bool _speechReady = false;
  bool _listening = false;
  AppLanguage _lang = AppLanguage.zh;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _tts.stop();
    _speech.stop();
    super.dispose();
  }

  String _system() => '''
You are the friendly AI assistant inside "Taiwan Bus Tracker", a bus app for
Taichung, Taiwan. Many users are Deaf or hard of hearing, and they often type
in teencode, chat-speak, internet slang, Zhuyin shortcuts or with typos, in any
language (English, Traditional Chinese, Vietnamese …). Work out what they mean
without commenting on their spelling.

Reply in the language the user writes in; if unclear, use
${_lang == AppLanguage.zh ? 'Traditional Chinese (Taiwan)' : 'English'}.
Use short, plain, clear sentences (usually 1–4) — no long paragraphs, no
markdown tables. You can help with buses and travel in Taiwan, the app, Deaf
communication, and general questions. You have no live bus data: for
real-time arrivals, tell the user to search the route on the app's Map tab.''';

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _waiting) return;
    setState(() {
      _items.add(_ChatItem(AiMessage(true, text)));
      _input.clear();
      _waiting = true;
    });
    _scrollToEnd();

    final history = [
      for (final i in _items)
        if (!i.isError) i.message,
    ];
    try {
      final reply = await AiClient.complete(system: _system(), messages: history);
      if (!mounted) return;
      setState(() => _items.add(_ChatItem(AiMessage(false,
          reply.isEmpty ? '…' : reply))));
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() => _items.add(_ChatItem(AiMessage(false, e.message),
          isError: true)));
    } finally {
      if (mounted) setState(() => _waiting = false);
      _scrollToEnd();
    }
  }

  void _retry() {
    // Drop the error and the question, then ask again.
    final lastUser = _items.lastIndexWhere((i) => i.message.fromUser);
    if (lastUser < 0) return;
    final q = _items[lastUser].message.text;
    setState(() => _items.removeRange(lastUser, _items.length));
    _send(q);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 120,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _speak(String text) async {
    final hasCjk = RegExp(r'[一-鿿]').hasMatch(text);
    await _tts.setLanguage(hasCjk ? 'zh-TW' : 'en-US');
    await _tts.speak(text);
  }

  void _signIt(String text) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SignLanguageScreen(initialText: text)),
    );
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
      if (!_speechReady) return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (r) {
        if (!mounted) return;
        _input.text = r.recognizedWords;
        _input.selection = TextSelection.collapsed(offset: _input.text.length);
      },
      listenOptions: SpeechListenOptions(
        localeId: _lang == AppLanguage.zh ? 'zh_TW' : 'en_US',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _lang = ref.watch(languageProvider);
    return Scaffold(
      backgroundColor: AppPalette.canvas,
      appBar: AppBar(
        backgroundColor: AppPalette.surface,
        title: Text(AppStrings.t(_lang, 'aiChatTitle'), style: AppText.title),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: AppStrings.t(_lang, 'aiNewChat'),
              onPressed: _waiting ? null : () => setState(_items.clear),
              icon: const Icon(Icons.add_comment_outlined,
                  color: AppPalette.textSecondary),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (!AiClient.available) _notice(),
            Expanded(child: _items.isEmpty ? _empty() : _list()),
            _inputBar(),
          ],
        ),
      ),
    );
  }

  Widget _notice() => Container(
        width: double.infinity,
        color: AppPalette.warning.withValues(alpha: 0.15),
        padding: const EdgeInsets.all(AppSpace.md),
        child: Text(AppStrings.t(_lang, 'aiNotSetUp'),
            style: AppText.caption.copyWith(color: AppPalette.warning)),
      );

  Widget _empty() {
    final ideas = _lang == AppLanguage.zh
        ? ['到台中車站要搭哪班公車？', '3Q 是什麼意思？', '怎麼跟聽障朋友溝通？']
        : ['wch bus goes 2 taichung station?', 'how do i pay on the bus', 'tips to talk with a deaf person'];
    return ListView(
      padding: const EdgeInsets.all(AppSpace.xl),
      children: [
        const SizedBox(height: AppSpace.xl),
        const Icon(Icons.auto_awesome_rounded, size: 40, color: AppPalette.accent),
        const SizedBox(height: AppSpace.md),
        Text(AppStrings.t(_lang, 'aiChatWelcome'),
            textAlign: TextAlign.center, style: AppText.heading),
        const SizedBox(height: AppSpace.xs),
        Text(AppStrings.t(_lang, 'aiChatWelcomeSub'),
            textAlign: TextAlign.center, style: AppText.caption),
        const SizedBox(height: AppSpace.xl),
        for (final q in ideas)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: OutlinedButton(
              onPressed: () => _send(q),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppPalette.textPrimary,
                side: const BorderSide(color: AppPalette.outline),
                padding: const EdgeInsets.all(AppSpace.md),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md)),
              ),
              child: Text(q, style: AppText.body),
            ),
          ),
      ],
    );
  }

  Widget _list() {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(AppSpace.md),
      itemCount: _items.length + (_waiting ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == _items.length) return _typing();
        final item = _items[i];
        final mine = item.message.fromUser;
        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 320),
            margin: const EdgeInsets.only(bottom: AppSpace.sm),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.md, AppSpace.sm + 2, AppSpace.md, AppSpace.xs),
            decoration: BoxDecoration(
              color: item.isError
                  ? AppPalette.danger.withValues(alpha: 0.15)
                  : mine
                      ? AppPalette.accentSoft
                      : AppPalette.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(item.message.text,
                    style: AppText.body.copyWith(
                        color: item.isError ? AppPalette.danger : null)),
                if (mine)
                  const SizedBox(height: AppSpace.xs)
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: item.isError
                        ? [
                            TextButton.icon(
                              onPressed: _retry,
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: Text(AppStrings.t(_lang, 'retry')),
                            ),
                          ]
                        : [
                            IconButton(
                              tooltip: AppStrings.t(_lang, 'aiReadAloud'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _speak(item.message.text),
                              icon: const Icon(Icons.volume_up_rounded,
                                  size: 18, color: AppPalette.textSecondary),
                            ),
                            TextButton.icon(
                              onPressed: () => _signIt(item.message.text),
                              icon: const Icon(Icons.sign_language_rounded,
                                  size: 16),
                              label: Text(AppStrings.t(_lang, 'aiSignThis')),
                            ),
                          ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _typing() => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: AppPalette.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: AppPalette.accent),
          ),
        ),
      );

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
              style: AppText.body,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: AppStrings.t(
                    _lang, _listening ? 'signListening' : 'aiChatHint'),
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
                _input.text.trim().isEmpty || _waiting ? null : () => _send(),
            style: IconButton.styleFrom(
              backgroundColor: AppPalette.accent,
              foregroundColor: AppPalette.onAccent,
              disabledBackgroundColor: AppPalette.surfaceRaised,
            ),
            icon: const Icon(Icons.send_rounded),
          ),
        ],
      ),
    );
  }
}
