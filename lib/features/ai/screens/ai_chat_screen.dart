import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../org/org_session.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../models/ai_suggestions.dart';
import '../services/ai_chat_controller.dart';
import '../services/ai_model_manager.dart';
import '../widgets/ai_brand_mark.dart';
import '../widgets/ai_message_bubble.dart';

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _speech = SpeechToText();
  bool _speechReady = false;
  bool _listening = false;
  String _textBeforeVoice = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AiModelManager>().ensureInitialized();
      context.read<AiChatController>().beginScreenSession();
    });
  }

  @override
  void dispose() {
    _speech.cancel();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty) return;
    if (_listening) await _stopListening();
    _hideKeyboard();
    _input.clear();
    if (!mounted) return;
    final chat = context.read<AiChatController>();
    final future = chat.send(text);
    _jumpToEnd();
    await future;
    _jumpToEnd();
  }

  void _hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _close() {
    _hideKeyboard();
    context.canPop() ? context.pop() : context.go('/dashboard');
  }

  void _jumpToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _toggleVoice() async {
    if (_listening) {
      await _stopListening();
      return;
    }
    if (!_speechReady) {
      _speechReady = await _speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
      );
    }
    if (!mounted) return;
    if (!_speechReady) {
      _snack(
        'Voice input is unavailable. Allow microphone and speech '
        'recognition for BldTrack in Settings.',
      );
      return;
    }
    _textBeforeVoice = _input.text.trim();
    setState(() => _listening = true);
    await _speech.listen(
      onResult: _onSpeech,
      listenOptions: SpeechListenOptions(
        listenFor: const Duration(seconds: 45),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        listenMode: ListenMode.dictation,
        cancelOnError: true,
      ),
    );
  }

  void _onSpeech(SpeechRecognitionResult result) {
    final spoken = result.recognizedWords.trim();
    final text = [
      _textBeforeVoice,
      spoken,
    ].where((s) => s.isNotEmpty).join(' ');
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _stopListening() async {
    await _speech.stop();
    if (mounted) setState(() => _listening = false);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onMenu(String value) async {
    final chat = context.read<AiChatController>();
    final models = context.read<AiModelManager>();
    switch (value) {
      case 'resume':
        await chat.restoreSavedConversation();
        _jumpToEnd();
      case 'clear':
        final ok = await confirmAction(
          context,
          title: 'Clear chat?',
          message:
              'All messages in this chat will be deleted from your phone. '
              'This cannot be undone.',
          confirmLabel: 'Clear',
        );
        if (ok) await chat.clearConversation();
      case 'delete_model':
        final ok = await confirmAction(
          context,
          title: 'Remove AI model?',
          message:
              'This frees ${models.choice?.sizeLabel ?? 'storage'} on your phone. '
              'You can download it again any time.',
          confirmLabel: 'Remove',
        );
        if (ok) {
          await chat.clearConversation();
          await models.deleteModel();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final models = context.watch<AiModelManager>();
    final chatReady = switch (models.status) {
      AiModelStatus.installed ||
      AiModelStatus.loading ||
      AiModelStatus.ready => true,
      _ => false,
    };

    return PopScope(
      onPopInvokedWithResult: (_, _) => _hideKeyboard(),
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: AppTheme.primary,
          iconTheme: const IconThemeData(color: AppTheme.primary),
          actionsIconTheme: const IconThemeData(color: AppTheme.primary),
          elevation: 0,
          scrolledUnderElevation: 0.5,
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: _close,
          ),
          titleSpacing: 0,
          title: Row(
            children: [
              const AiBrandMark(size: 34),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BldTrack AI', style: AppTheme.titleMedium),
                  Text(
                    'Private · runs on your phone',
                    style: AppTheme.bodySmall.copyWith(
                      color: AppTheme.muted,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            if (chatReady)
              FutureBuilder<bool>(
                future: context.read<AiChatController>().hasSavedConversation(),
                builder: (context, snap) {
                  final canResume = snap.data == true;
                  return PopupMenuButton<String>(
                    tooltip: 'More',
                    onSelected: _onMenu,
                    itemBuilder: (_) => [
                      if (canResume)
                        const PopupMenuItem(
                          value: 'resume',
                          child: ListTile(
                            leading: Icon(Icons.history_rounded),
                            title: Text('Resume last chat'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'clear',
                        child: ListTile(
                          leading: Icon(Icons.delete_sweep_rounded),
                          title: Text('Clear chat'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete_model',
                        child: ListTile(
                          leading: Icon(Icons.sd_card_alert_rounded),
                          title: Text('Remove AI model'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: chatReady ? _chatBody() : _SetupView(models: models),
        ),
      ),
    );
  }

  Widget _chatBody() {
    final chat = context.watch<AiChatController>();
    final messages = chat.messages;
    final workspace = context.select<OrgSession, String>((o) => o.workspace);
    final suggestions = AiSuggestions.forWorkspace(workspace);

    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _hideKeyboard,
            child: messages.isEmpty
                ? _Welcome(suggestions: suggestions, onPick: _send)
                : ListView.builder(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
                    itemCount: messages.length,
                    itemBuilder: (_, i) => AiMessageBubble(
                      message: messages[i],
                      activity: i == messages.length - 1 ? chat.activity : null,
                    ),
                  ),
          ),
        ),
        _Composer(
          controller: _input,
          focusNode: _focus,
          busy: chat.busy,
          listening: _listening,
          onSend: () => _send(),
          onStop: chat.stop,
          onMic: _toggleVoice,
          onPrompts: () => _showPrompts(suggestions),
        ),
      ],
    );
  }

  Future<void> _showPrompts(List<AiSuggestion> suggestions) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Text('Try asking', style: AppTheme.titleSmall),
            ),
            for (final s in suggestions)
              ListTile(
                leading: Icon(s.icon, color: AppTheme.brand),
                title: Text(s.label),
                onTap: () => Navigator.pop(sheetContext, s.label),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await _send(picked);
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.suggestions, required this.onPick});

  final List<AiSuggestion> suggestions;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final name = context
        .select<AuthProvider, String>((a) => a.user?.name ?? '')
        .trim();
    final first = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
      children: [
        const Center(child: AiBrandMark(size: 72, elevated: true)),
        const SizedBox(height: 18),
        Text(
          first.isEmpty ? 'Hello!' : 'Hi $first!',
          textAlign: TextAlign.center,
          style: AppTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        Text(
          'Ask about your projects, tasks, approvals, orders or stock, '
          'or anything else on your mind.',
          textAlign: TextAlign.center,
          style: AppTheme.bodySmall.copyWith(
            color: AppTheme.muted,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final s in suggestions)
              ActionChip(
                avatar: Icon(s.icon, size: 18, color: AppTheme.brand),
                label: Text(s.label),
                labelStyle: AppTheme.bodySmall.copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppTheme.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onPressed: () => onPick(s.label),
              ),
          ],
        ),
      ],
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.busy,
    required this.listening,
    required this.onSend,
    required this.onStop,
    required this.onMic,
    required this.onPrompts,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool busy;
  final bool listening;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final VoidCallback onMic;
  final VoidCallback onPrompts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Suggested questions',
                onPressed: busy ? null : onPrompts,
                icon: const Icon(Icons.tips_and_updates_outlined),
                color: AppTheme.brand,
              ),
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => busy ? null : onSend(),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: listening ? 'Listening…' : 'Ask anything…',
                    filled: true,
                    fillColor: AppTheme.surface,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(
                        color: AppTheme.brand,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: listening ? 'Stop listening' : 'Speak',
                onPressed: busy ? null : onMic,
                icon: Icon(
                  listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                ),
                color: listening ? AppTheme.danger : AppTheme.brand,
              ),
              _SendButton(busy: busy, onSend: onSend, onStop: onStop),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'AI can make mistakes. Check important details in the app.',
              style: AppTheme.bodySmall.copyWith(
                color: AppTheme.muted,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.busy,
    required this.onSend,
    required this.onStop,
  });

  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: busy ? onStop : onSend,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: busy ? null : AppTheme.brandGradient,
            color: busy ? AppTheme.primary : null,
          ),
          child: Icon(
            busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
            color: Colors.white,
            semanticLabel: busy ? 'Stop answer' : 'Send',
          ),
        ),
      ),
    );
  }
}

/// Everything before the chat: device check, one-time download, errors.
class _SetupView extends StatelessWidget {
  const _SetupView({required this.models});

  final AiModelManager models;

  @override
  Widget build(BuildContext context) {
    final choice = models.choice;
    final (icon, title, body) = switch (models.status) {
      AiModelStatus.unsupported => (
        Icons.phonelink_erase_rounded,
        'Not available on this phone',
        models.error ?? 'This phone cannot run the assistant on-device.',
      ),
      AiModelStatus.error => (
        Icons.error_outline_rounded,
        'Something went wrong',
        models.error ?? 'Please try again.',
      ),
      AiModelStatus.downloading => (
        Icons.downloading_rounded,
        'Setting up BldTrack AI',
        'Keep the app open. This happens only once.',
      ),
      AiModelStatus.notInstalled => (
        Icons.auto_awesome,
        'Set up BldTrack AI',
        'The assistant runs fully on your phone, so your data never leaves '
            'it. A one-time download of ${choice?.sizeLabel ?? 'the AI model'} '
            'is needed. Wi-Fi is recommended.',
      ),
      _ => (Icons.hourglass_top_rounded, 'Checking your phone…', ''),
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      children: [
        const Center(child: AiBrandMark(size: 76, elevated: true)),
        const SizedBox(height: 22),
        Icon(icon, color: AppTheme.brand, size: 26),
        const SizedBox(height: 8),
        Text(title, textAlign: TextAlign.center, style: AppTheme.headlineSmall),
        if (body.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: AppTheme.bodySmall.copyWith(
              color: AppTheme.muted,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ],
        const SizedBox(height: 28),
        ..._actions(context),
      ],
    );
  }

  List<Widget> _actions(BuildContext context) {
    switch (models.status) {
      case AiModelStatus.checking:
        return const [Center(child: CircularProgressIndicator())];
      case AiModelStatus.downloading:
        final p = models.progress.clamp(0, 100);
        return [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: p == 0 ? null : p / 100,
              minHeight: 10,
              backgroundColor: AppTheme.brandLight,
              color: AppTheme.brand,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$p% of ${models.choice?.sizeLabel ?? ''}',
            textAlign: TextAlign.center,
            style: AppTheme.labelMedium,
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: models.cancelDownload,
              child: const Text('Cancel'),
            ),
          ),
        ];
      case AiModelStatus.notInstalled:
        return [
          FilledButton.icon(
            onPressed: models.download,
            icon: const Icon(Icons.download_rounded),
            label: Text('Download (${models.choice?.sizeLabel ?? ''})'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
          const SizedBox(height: 14),
          const _Bullet(
            Icons.lock_rounded,
            'Questions and answers stay on this phone.',
          ),
          const _Bullet(
            Icons.visibility_rounded,
            'Read-only: it can look up your data but never change it.',
          ),
          const _Bullet(
            Icons.wifi_rounded,
            'Needs internet only to read live app data.',
          ),
        ];
      case AiModelStatus.error:
        return [
          FilledButton.icon(
            onPressed: models.choice == null
                ? models.ensureInitialized
                : models.download,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
          ),
        ];
      default:
        return const [];
    }
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTheme.bodySmall.copyWith(fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
