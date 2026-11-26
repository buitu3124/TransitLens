// AiClient — one place that talks to the AI provider, shared by the AI chat
// assistant and the sign-language translator. Raw HTTP (no official Dart SDK).
//
// Provider (first one configured wins), read at build time from
// sign_ai.local.json via  flutter run --dart-define-from-file=sign_ai.local.json
//   OPENAI_API_KEY     → OpenAI Chat Completions (model: OPENAI_MODEL)
//   ANTHROPIC_API_KEY  → Claude Messages API
//   SIGN_AI_ENDPOINT   → your own proxy speaking the Claude Messages format
// A key compiled into an app can be extracted from the APK — for a release,
// use SIGN_AI_ENDPOINT with a server that adds the key.

import 'dart:convert';
import 'package:http/http.dart' as http;

class AiMessage {
  final bool fromUser;
  final String text;
  const AiMessage(this.fromUser, this.text);
}

/// An AI failure with a message that can be shown to the user.
class AiException implements Exception {
  final String message;
  const AiException(this.message);
  @override
  String toString() => message;
}

class AiClient {
  AiClient._();

  static const _openAiKey = String.fromEnvironment('OPENAI_API_KEY');
  static const _openAiModel =
      String.fromEnvironment('OPENAI_MODEL', defaultValue: 'gpt-4o-mini');
  static const _claudeKey = String.fromEnvironment('ANTHROPIC_API_KEY');
  static const _proxy = String.fromEnvironment('SIGN_AI_ENDPOINT');
  static const _claudeModel = 'claude-opus-5-5';

  static bool get available =>
      _openAiKey.isNotEmpty || _claudeKey.isNotEmpty || _proxy.isNotEmpty;

  /// Sends [messages] and returns the reply text. With [jsonSchema] the reply
  /// is constrained to JSON matching it. Throws [AiException].
  static Future<String> complete({
    required String system,
    required List<AiMessage> messages,
    Map<String, dynamic>? jsonSchema,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (!available) throw const AiException('AI is not set up (no API key).');
    try {
      final call = _openAiKey.isNotEmpty
          ? _openAI(system, messages, jsonSchema)
          : _claude(system, messages, jsonSchema);
      return await call.timeout(timeout);
    } on AiException {
      rethrow;
    } catch (e) {
      throw AiException(e.toString().contains('Timeout')
          ? 'The AI took too long to answer.'
          : 'Could not reach the AI. Check the internet connection.');
    }
  }

  // ─── OpenAI ───────────────────────────────────────────────────────────────

  static Future<String> _openAI(String system, List<AiMessage> messages,
      Map<String, dynamic>? schema) async {
    final res = await http.post(
      Uri.parse('https://api.openai.com/v1/chat/completions'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $_openAiKey',
      },
      body: jsonEncode({
        'model': _openAiModel,
        'messages': [
          {'role': 'system', 'content': system},
          for (final m in messages)
            {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text},
        ],
        if (schema != null)
          'response_format': {
            'type': 'json_schema',
            'json_schema': {'name': 'reply', 'strict': true, 'schema': schema},
          },
      }),
    );
    final json = _decode(res);
    final msg = (json['choices'] as List).first['message'] as Map<String, dynamic>;
    if (msg['refusal'] != null) {
      throw const AiException('The AI declined to answer that.');
    }
    return (msg['content'] as String? ?? '').trim();
  }

  // ─── Claude ───────────────────────────────────────────────────────────────

  static Future<String> _claude(String system, List<AiMessage> messages,
      Map<String, dynamic>? schema) async {
    Map<String, dynamic> body(bool withFallbacks) => {
          'model': _claudeModel,
          'max_tokens': 4000,
          'output_config': {
            // Short chat / translation turns — low effort keeps it quick.
            'effort': 'low',
            if (schema != null) 'format': {'type': 'json_schema', 'schema': schema},
          },
          if (withFallbacks) 'fallbacks': 'default',
          'system': system,
          'messages': [
            for (final m in messages)
              {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text},
          ],
        };

    Future<http.Response> send(bool withFallbacks) => http.post(
          Uri.parse(_proxy.isNotEmpty
              ? _proxy
              : 'https://api.anthropic.com/v1/messages'),
          headers: {
            'content-type': 'application/json',
            'anthropic-version': '2026-10-21',
            if (withFallbacks) 'anthropic-beta': 'server-side-fallback-2026-07-01',
            if (_claudeKey.isNotEmpty) 'x-api-key': _claudeKey,
          },
          body: jsonEncode(body(withFallbacks)),
        );

    var res = await send(true);
    // Some proxies / platforms reject the fallback beta — retry plainly.
    if (res.statusCode == 400 && res.body.contains('fallback')) {
      res = await send(false);
    }
    final json = _decode(res);
    if (json['stop_reason'] == 'refusal') {
      throw const AiException('The AI declined to answer that.');
    }
    final texts = (json['content'] as List)
        .cast<Map<String, dynamic>>()
        .where((b) => b['type'] == 'text')
        .map((b) => b['text'] as String);
    return texts.isEmpty ? '' : texts.last.trim();
  }

  // ─── Errors ───────────────────────────────────────────────────────────────

  static Map<String, dynamic> _decode(http.Response res) {
    if (res.statusCode == 200) {
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    }
    final body = res.body;
    if (body.contains('insufficient_quota') ||
        body.contains('credit_balance') ||
        body.contains('credit balance')) {
      throw const AiException(
          'The AI account has no credits left. Add credits to the API account.');
    }
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const AiException('The AI key is invalid or has been revoked.');
    }
    if (res.statusCode == 429) {
      throw const AiException('Too many AI requests — wait a moment and retry.');
    }
    throw AiException('The AI service returned an error (${res.statusCode}).');
  }
}
