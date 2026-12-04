import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/org/org_modules.dart';
import '../../app/app_services.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../models/ai_chat_message.dart';
import '../tools/ai_direct_reply.dart';
import '../tools/ai_intent.dart';
import '../tools/ai_toolbox.dart';
import 'ai_chat_history_store.dart';
import 'ai_model_manager.dart';

/// Runs the assistant conversation: user turn → model → (tool calls against
/// live app data) → streamed answer. Keeps the transcript per user on device.
class AiChatController extends ChangeNotifier {
  AiChatController({
    required this._models,
    required this._services,
    required this._org,
    required this._auth,
    AiChatHistoryStore? store,
  }) : _store = store ?? AiChatHistoryStore() {
    _auth.addListener(_onAuthChanged);
  }

  final AiModelManager _models;
  final AppServices _services;
  final OrgSession _org;
  final AuthProvider _auth;
  final AiChatHistoryStore _store;

  static const _maxToolTurns = 6;
  static const _maxToolTurnsWithPrefetch = 1;
  static const _maxOutputTokens = 480;
  static const _maxOutputTokensEnriched = 320;
  static const _replyTimeout = Duration(seconds: 120);
  static const _streamUiInterval = Duration(milliseconds: 120);

  final List<AiChatMessage> _messages = [];
  String? _userId;
  InferenceChat? _chat;
  AiToolbox? _toolbox;
  String _toolSignature = '';
  bool _busy = false;
  bool _stopRequested = false;
  String? _activity;
  Timer? _streamUiTimer;
  String? _streamReplyId;
  String _streamPendingText = '';

  List<AiChatMessage> get messages => List.unmodifiable(_messages);
  bool get busy => _busy;

  /// Short "Checking your tasks…" line while a tool runs.
  String? get activity => _activity;

  /// Binds the signed-in user for send/persist (does not load old messages).
  Future<void> bindUser() async {
    final id = _auth.user?.id;
    if (id == null || id.isEmpty) return;
    _userId = id;
  }

  /// Fresh AI home each time the chat screen opens.
  Future<void> beginScreenSession() async {
    final id = _auth.user?.id;
    if (id == null || id.isEmpty) return;
    _userId = id;
    if (_busy) {
      _stopRequested = true;
      try {
        await _chat?.stopGeneration();
      } catch (_) {}
      _busy = false;
    }
    _activity = null;
    _messages.clear();
    notifyListeners();
  }

  /// Brings back the last saved on-device transcript (menu action).
  Future<void> restoreSavedConversation() async {
    await bindUser();
    final id = _userId;
    if (id == null) return;
    _messages
      ..clear()
      ..addAll(await _store.load(id));
    notifyListeners();
  }

  Future<bool> hasSavedConversation() async {
    final id = _auth.user?.id;
    if (id == null || id.isEmpty) return false;
    final saved = await _store.load(id);
    return saved.isNotEmpty;
  }

  Future<void> send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _busy) return;
    await bindUser();

    _busy = true;
    _stopRequested = false;
    _activity = 'Thinking…';
    final now = DateTime.now();
    _messages.add(AiChatMessage(
      id: 'u${now.microsecondsSinceEpoch}',
      role: AiChatRole.user,
      text: text,
      createdAt: now,
    ));
    final replyId = 'a${now.microsecondsSinceEpoch}';
    _messages.add(AiChatMessage(
      id: replyId,
      role: AiChatRole.assistant,
      text: '',
      createdAt: now,
    ));
    notifyListeners();

    final reply = StringBuffer();
    try {
      _toolbox = AiToolbox(services: _services, org: _org, user: _auth.user);
      final prefetch = await _withAppData(text);

      if (prefetch.instant != null) {
        _activity = null;
        _replace(replyId, prefetch.instant!);
      } else {
        final chat = await _ensureChat(prefetch.enriched);
        if (chat == null) {
          throw StateError(_models.error ?? 'The assistant model is not ready.');
        }
        await _trimContextIfNeeded(chat);
        await chat.addQueryChunk(Message.text(text: prefetch.prompt, isUser: true));

        var hitCap = false;
        await _streamReply(
          chat: chat,
          replyId: replyId,
          reply: reply,
          maxToolTurns: prefetch.enriched ? _maxToolTurnsWithPrefetch : _maxToolTurns,
          onMaxToolTurns: () => hitCap = true,
        ).timeout(_replyTimeout);
        _flushStreamUi(force: true);
        if (_clean(reply.toString()).isEmpty) {
          _replace(
            replyId,
            hitCap
                ? 'I could not finish looking that up. Please ask in a simpler way.'
                : _stopRequested
                    ? 'Stopped.'
                    : 'I don\'t have an answer for that.',
          );
        }
      }
    } on TimeoutException {
      _stopRequested = true;
      try {
        await _chat?.stopGeneration();
      } catch (_) {}
      final partial = _clean(reply.toString());
      _replace(
        replyId,
        partial.isNotEmpty
            ? '$partial\n\n_(Reply timed out on this phone — try a shorter question.)_'
            : 'This answer is taking too long on your phone (over 2 minutes). '
                'Close other apps and try again, or tap **Give me my overview**.',
        isError: partial.isEmpty,
      );
      await _dropChat();
    } catch (e) {
      final partial = _clean(reply.toString());
      _replace(
        replyId,
        partial.isNotEmpty ? '$partial\n\n_(Answer interrupted)_' : _friendlyError(e),
        isError: partial.isEmpty,
      );
      // A failed native session can be left in a bad state; start clean next time.
      await _dropChat();
    } finally {
      _busy = false;
      _activity = null;
      notifyListeners();
      await _persist();
    }
  }

  Future<void> stop() async {
    if (!_busy) return;
    _stopRequested = true;
    try {
      await _chat?.stopGeneration();
    } catch (_) {}
  }

  Future<void> clearConversation() async {
    if (_busy) await stop();
    _messages.clear();
    notifyListeners();
    final id = _userId;
    if (id != null) await _store.clear(id);
    try {
      await _chat?.clearHistory();
    } catch (_) {
      await _dropChat();
    }
  }

  /// Logout: wipe every saved transcript and free the model's memory.
  Future<void> _onAuthChanged() async {
    if (_auth.status != AuthStatus.unauthenticated) return;
    if (_userId == null && _chat == null) return;
    _userId = null;
    _messages.clear();
    await _dropChat();
    await _store.clearAll();
    await _models.unload();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------

  Future<InferenceChat?> _ensureChat([bool enrichedPrompt = false]) async {
    final toolbox = _toolbox ?? AiToolbox(services: _services, org: _org, user: _auth.user);
    _toolbox = toolbox;
    final signature = '${_auth.user?.id}|${_org.workspace}|'
        '${toolbox.tools.map((t) => t.name).join(',')}';
    if (_chat != null && signature == _toolSignature) return _chat;
    await _dropChat();

    _activity = 'Starting the assistant…';
    notifyListeners();
    await _models.ensureInitialized();
    final runtime = await _models.load();
    final model = _models.choice;
    if (runtime == null || model == null) return null;

    final chat = await runtime.createChat(
      modelType: model.modelType,
      tools: toolbox.tools,
      supportsFunctionCalls: true,
      temperature: 0.25,
      topK: 32,
      maxOutputTokens:
          enrichedPrompt ? _maxOutputTokensEnriched : _maxOutputTokens,
      systemInstruction: _systemPrompt(),
    );
    _chat = chat;
    _toolbox = toolbox;
    _toolSignature = signature;
    _activity = 'Thinking…';
    notifyListeners();
    return chat;
  }

  Future<void> _streamReply({
    required InferenceChat chat,
    required String replyId,
    required StringBuffer reply,
    required int maxToolTurns,
    required void Function() onMaxToolTurns,
  }) async {
    await for (final chunk in chat.generateChatResponseWithTools(
      onToolCall: _runTool,
      maxToolTurns: maxToolTurns,
      isCancelled: () => _stopRequested,
      onMaxToolTurns: onMaxToolTurns,
    )) {
      if (chunk is TextResponse) {
        reply.write(chunk.token);
        _activity = null;
        _replaceStreaming(replyId, _clean(reply.toString()));
      }
    }
  }

  /// Attaches the data a plain data question needs, fetched by the app, so
  /// the answer doesn't depend on the model choosing to call a tool.
  Future<({String prompt, bool enriched, String? instant})> _withAppData(
    String question,
  ) async {
    final intent = AiIntent.detect(question);
    final toolbox = _toolbox;
    if (intent == null || toolbox == null) {
      return (prompt: question, enriched: false, instant: null);
    }
    _activity = switch (intent.area) {
      AiIntent.personalPending => 'Checking pending approvals…',
      _ when intent.team => 'Finding the project team…',
      _ => 'Checking ${intent.area.replaceAll('_', ' ')}…',
    };
    notifyListeners();
    final lookups = await toolbox.prefetch(intent, question);
    if (lookups.isEmpty) {
      return (prompt: question, enriched: false, instant: null);
    }
    final instant = AiDirectReply.fromPrefetch(intent, lookups);
    if (instant != null) {
      return (prompt: question, enriched: true, instant: instant);
    }
    final data = [
      for (final (call, result) in lookups) '$call => ${jsonEncode(result)}',
    ].join('\n');
    _activity = 'Thinking…';
    notifyListeners();
    final prompt = '$question\n\n'
        '[BldTrack data fetched for this question. Answer from it directly; '
        'call a tool only if something else is needed.]\n$data';
    return (prompt: prompt, enriched: true, instant: null);
  }

  void _replaceStreaming(String id, String text) {
    _streamReplyId = id;
    _streamPendingText = text;
    if (_streamUiTimer != null) return;
    _streamUiTimer = Timer(_streamUiInterval, () {
      _streamUiTimer = null;
      final pendingId = _streamReplyId;
      if (pendingId == null) return;
      _replace(pendingId, _streamPendingText);
    });
  }

  void _flushStreamUi({bool force = false}) {
    if (!force && _streamUiTimer != null) return;
    _streamUiTimer?.cancel();
    _streamUiTimer = null;
    final pendingId = _streamReplyId;
    if (pendingId != null) {
      _replace(pendingId, _streamPendingText);
    }
    _streamReplyId = null;
  }

  Future<Map<String, dynamic>> _runTool(FunctionCallResponse call) async {
    _activity = _toolLabel(call);
    notifyListeners();
    final toolbox = _toolbox;
    if (toolbox == null) return {'error': 'Tools are not available.'};
    return toolbox.run(call);
  }

  /// Tool results stay in the model's context; reset it before it overflows
  /// rather than letting the native session fail mid-answer.
  Future<void> _trimContextIfNeeded(InferenceChat chat) async {
    final limit = _models.choice?.contextTokens ?? 4096;
    if (chat.currentTokens < limit * 0.55) return;
    try {
      await chat.clearHistory();
    } catch (_) {
      await _dropChat();
    }
  }

  Future<void> _dropChat() async {
    final chat = _chat;
    _chat = null;
    _toolbox = null;
    _toolSignature = '';
    if (chat != null) {
      try {
        await chat.close();
      } catch (_) {}
    }
  }

  String _systemPrompt() {
    final user = _auth.user;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final today = '${now.year}-${two(now.month)}-${two(now.day)}';
    final org = _organisationName(user?.organisation);
    return '''
You are BldTrack AI, the assistant inside the BldTrack construction management app (procurement, project management, inventory).
User: ${user?.name ?? 'Unknown'}, role: ${user?.displayRole ?? 'User'}${org == null ? '' : ', organisation: $org'}.
Current workspace: ${workspaceLabels[_org.workspace] ?? _org.workspace}. Today is $today.
You can read ALL data in the app through your tools: users, roles, sites, site staff, contractors, projects, tasks, daily reports, requisitions, rate comparatives, purchase orders, deliveries, vendors, items, stock, transfers, scrap, notifications, audit logs and more.
Rules:
- For any question about the app's data, call a tool first and answer only from its result. Never invent numbers, names or dates.
- Never say you lack a tool or data before trying. search_app_data covers every area: use it to list, count ("how many"), filter by project/site, and group_by a field ("per role", "by status"). Use get_record_details for one specific record, get_project_team for people in a project.
- If a question needs several steps, call several tools, then combine the results.
- Report the exact "total" from the tool for counts. If a tool returns an error or nothing, say so plainly.
- You are read-only. You cannot create, edit, approve or delete anything; tell the user which screen in the app to use instead.
- For general questions not about the app, answer from your own knowledge.
- Be concise and friendly. Prefer short bullet lists. Use a markdown table only for 3+ similar rows: at most 4 short columns, the separator row must have the same number of columns as the header, and each fact goes in its correct column. Use **bold** only as a pair around words. Amounts are in Indian Rupees (₹).''';
  }

  static String? _organisationName(dynamic organisation) {
    if (organisation is Map) {
      final name = organisation['organizationName'] ??
          organisation['organisationName'] ??
          organisation['name'];
      final text = name?.toString().trim() ?? '';
      return text.isEmpty || looksLikeObjectId(text) ? null : text;
    }
    final text = organisation?.toString().trim() ?? '';
    return text.isEmpty || looksLikeObjectId(text) ? null : text;
  }

  static const _toolActivity = {
    'get_my_overview': 'Looking at your overview…',
    'search_app_data': 'Searching your data…',
    'get_record_details': 'Opening the details…',
    'get_project_team': 'Finding the project team…',
    'get_project_progress': 'Checking project progress…',
    'list_tasks': 'Checking tasks…',
    'list_pending_approvals': 'Checking pending approvals…',
    'list_missing_daily_reports': 'Checking daily reports…',
  };

  static String _toolLabel(FunctionCallResponse call) {
    final area = call.args['area']?.toString().replaceAll('_', ' ');
    if (call.name == 'search_app_data' && area != null && area.isNotEmpty) {
      return 'Checking $area…';
    }
    return _toolActivity[call.name] ?? 'Checking your data…';
  }

  /// Some small models leak control tokens or empty think blocks.
  static String _clean(String text) => text
      .replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '')
      .replaceAll(RegExp(r'<\|?(end_of_turn|eot_id|im_end|end)\|?>'), '')
      .trimLeft();

  static String _friendlyError(Object e) {
    final text = e.toString();
    if (text.contains('memory')) {
      return 'Your phone ran low on memory. Close other apps and try again.';
    }
    if (e is StateError) return e.message;
    return 'Something went wrong while answering. Please try again.';
  }

  void _replace(String id, String text, {bool isError = false}) {
    final i = _messages.indexWhere((m) => m.id == id);
    if (i < 0) return;
    _messages[i] = _messages[i].copyWith(text: text, isError: isError);
    notifyListeners();
  }

  Future<void> _persist() async {
    final id = _userId;
    if (id == null) return;
    await _store.save(id, _messages.where((m) => m.text.isNotEmpty).toList());
  }

  @override
  void dispose() {
    _streamUiTimer?.cancel();
    _auth.removeListener(_onAuthChanged);
    _chat?.close().catchError((Object _) {});
    super.dispose();
  }
}
