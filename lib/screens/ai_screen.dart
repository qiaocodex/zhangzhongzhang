import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/ai_service.dart';
import '../core/app_store.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/voice_input_service.dart';
import '../widgets/common.dart';
import 'auto_capture_screen.dart';
import 'ocr_screen.dart';

class AiScreen extends StatefulWidget {
  const AiScreen({super.key});

  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _ChatMessage {
  final bool isUser;
  final String text;
  final AiResult? result;
  String? accountId;
  bool recorded;

  _ChatMessage.user(this.text) : isUser = true, result = null, recorded = false;

  _ChatMessage.ai({required this.text, this.result, this.accountId})
    : isUser = false,
      recorded = false;
}

class _AiScreenState extends State<AiScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final VoiceInputService _voice = VoiceInputService();
  final List<_ChatMessage> _messages = [];
  bool _busy = false;
  String? _preferredAccountId;
  int _voiceSession = 0;
  bool _voiceStarting = false;
  bool _voiceListening = false;
  bool _voiceHasDraft = false;
  String _voiceText = '';
  String? _voiceErrorKey;

  @override
  void dispose() {
    _voiceSession++;
    _voice.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final history = [
      for (final message in _messages)
        AiConversationTurn(isUser: message.isUser, text: message.text),
    ];

    setState(() {
      _messages.add(_ChatMessage.user(text));
      _busy = true;
    });
    _input.clear();
    _scrollToEnd();

    try {
      final result = await AiService.interpret(
        text: text,
        store: store,
        l10n: l10n,
        history: history,
      );
      if (!mounted) return;
      final accounts = store.accountsOf(store.activeLedgerId);
      final preferred = _preferredAccountId;
      final accountId = accounts.any((a) => a.id == preferred)
          ? preferred
          : (accounts.isEmpty ? null : accounts.first.id);
      setState(() {
        _messages.add(
          _ChatMessage.ai(
            text: result.reply,
            result: result,
            accountId: accountId,
          ),
        );
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage.ai(text: l10n.t('ai_error')));
        _busy = false;
      });
    }
    _scrollToEnd();
  }

  Future<void> _confirm(_ChatMessage message) async {
    final store = context.read<AppStore>();
    final l10n = L10n.of(context);
    final result = message.result;
    if (result == null || !result.isRecord) return;
    final accountId = message.accountId;
    final account = store.accountById(accountId);
    if (account == null) {
      showSnack(context, l10n.t('txn_accounts_empty'));
      return;
    }
    await store.addTxn(
      Txn(
        id: newId('txn_'),
        ledgerId: store.activeLedgerId,
        accountId: account.id,
        type: result.type,
        amount: result.amount!,
        categoryId: result.categoryId,
        date: result.date ?? DateTime.now(),
        note: result.note,
      ),
    );
    if (!mounted) return;
    setState(() => message.recorded = true);
    _preferredAccountId = account.id;
    showSnack(context, l10n.t('ai_recorded'));
  }

  Future<void> _startVoice(LongPressStartDetails details) async {
    if (_busy || _voiceStarting || _voiceListening) return;
    final session = ++_voiceSession;
    setState(() {
      _voiceStarting = true;
      _voiceListening = false;
      _voiceHasDraft = false;
      _voiceText = '';
      _voiceErrorKey = null;
      _input.clear();
    });
    try {
      final started = await _voice.start(
        localeId: L10n.of(context).intlLocale,
        onText: (text) {
          if (!mounted || session != _voiceSession) return;
          setState(() => _voiceText = text);
        },
        onError: (_) {
          if (!mounted || session != _voiceSession) return;
          setState(() {
            _voiceStarting = false;
            _voiceListening = false;
            _voiceErrorKey = 'voice_error';
            _voiceHasDraft = _voiceText.trim().isNotEmpty;
          });
        },
        onDone: () {
          if (!mounted || session != _voiceSession || !_voiceListening) return;
          _completeVoiceDraft();
        },
      );
      if (!mounted || session != _voiceSession) {
        await _voice.stop();
        return;
      }
      setState(() {
        _voiceStarting = false;
        _voiceListening = started;
        if (!started) _voiceErrorKey = 'voice_unavailable';
      });
    } catch (_) {
      if (!mounted || session != _voiceSession) return;
      setState(() {
        _voiceStarting = false;
        _voiceListening = false;
        _voiceErrorKey = 'voice_unavailable';
      });
    }
  }

  Future<void> _stopVoice() async {
    if (!_voiceStarting && !_voiceListening) return;
    if (_voiceStarting) _voiceSession++;
    setState(() {
      _voiceStarting = false;
      _voiceListening = false;
    });
    await _voice.stop();
    if (!mounted) return;
    if (_voiceText.trim().isEmpty) {
      setState(() => _voiceErrorKey = 'voice_empty');
    } else {
      _completeVoiceDraft();
    }
  }

  void _completeVoiceDraft() {
    if (_voiceText.trim().isEmpty) return;
    setState(() {
      _voiceListening = false;
      _voiceStarting = false;
      _voiceHasDraft = true;
      _voiceErrorKey = null;
      _input.text = _voiceText;
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    });
  }

  Future<void> _resetVoice() async {
    _voiceSession++;
    await _voice.cancel();
    if (!mounted) return;
    setState(() {
      _voiceStarting = false;
      _voiceListening = false;
      _voiceHasDraft = false;
      _voiceText = '';
      _voiceErrorKey = null;
      _input.clear();
    });
  }

  Future<void> _sendVoice() async {
    final text = _input.text.trim();
    if (text.isEmpty) {
      setState(() => _voiceErrorKey = 'voice_empty');
      return;
    }
    setState(() {
      _voiceHasDraft = false;
      _voiceText = '';
      _voiceErrorKey = null;
    });
    await _send(text);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final accounts = store.accountsOf(store.activeLedgerId);
    final cloudOn =
        store.settings.cloudAiEnabled &&
        store.settings.aiApiKey.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(
              Icons.auto_awesome,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(l10n.t('ai_title')),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.t('voice_open_ocr'),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const OcrScreen())),
            icon: const Icon(Icons.document_scanner_outlined),
          ),
          IconButton(
            tooltip: l10n.t('auto_capture_title'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AutoCaptureScreen()),
            ),
            icon: const Icon(Icons.screenshot_monitor_outlined),
          ),
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: l10n.t('ai_clear'),
              onPressed: () => setState(_messages.clear),
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            children: [
              _modeBanner(context, l10n, cloudOn),
              Expanded(
                child: _messages.isEmpty
                    ? _welcome(context, l10n)
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                        itemCount: _messages.length + (_busy ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= _messages.length) {
                            return _thinking(context, l10n);
                          }
                          return _bubble(
                            context,
                            l10n,
                            accounts,
                            _messages[index],
                          );
                        },
                      ),
              ),
              _composer(context, l10n),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  l10n.t('ai_no_history'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeBanner(BuildContext context, L10n l10n, bool cloudOn) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 6, 20, 4),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            cloudOn ? Icons.cloud_done_outlined : Icons.cloud_off_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '${cloudOn ? l10n.t('ai_cloud_on') : l10n.t('ai_cloud_off')} · ${l10n.t('ai_parse_hint')}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _welcome(BuildContext context, L10n l10n) {
    final theme = Theme.of(context);
    final prompts = [
      l10n.t('ai_quick_1'),
      l10n.t('ai_quick_2'),
      l10n.t('ai_quick_3'),
      l10n.t('ai_quick_4'),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SurfaceCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.12,
                        ),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.auto_awesome,
                        size: 21,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.t('ai_title'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.t('ai_welcome'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.7,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.t('ai_suggestion'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final prompt in prompts)
                ActionChip(
                  label: Text(prompt, style: const TextStyle(fontSize: 12)),
                  onPressed: () => _send(prompt),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _thinking(BuildContext context, L10n l10n) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _aiAvatar(context),
          const SizedBox(width: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 9),
                Text(l10n.t('ai_thinking'), style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _aiAvatar(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(
        Icons.auto_awesome,
        size: 15,
        color: theme.colorScheme.primary,
      ),
    );
  }

  Widget _bubble(
    BuildContext context,
    L10n l10n,
    List<Account> accounts,
    _ChatMessage message,
  ) {
    final theme = Theme.of(context);
    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 10, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(15),
              topRight: Radius.circular(15),
              bottomLeft: Radius.circular(15),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            message.text,
            style: TextStyle(
              color: theme.colorScheme.onPrimary,
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
        ),
      );
    }

    final result = message.result;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _aiAvatar(context),
          const SizedBox(width: 9),
          Flexible(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(15),
                  bottomLeft: Radius.circular(15),
                  bottomRight: Radius.circular(15),
                ),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    message.text,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                  ),
                  if (result != null && result.isRecord)
                    _draftCard(context, l10n, accounts, message, result),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _draftCard(
    BuildContext context,
    L10n l10n,
    List<Account> accounts,
    _ChatMessage message,
    AiResult result,
  ) {
    final theme = Theme.of(context);
    final store = context.read<AppStore>();
    final category = store.categoryById(result.categoryId);
    final categoryName = category == null
        ? l10n.t(
            result.type == TxnType.income ? 'cat_other_income' : 'cat_other',
          )
        : l10n.categoryName(category);
    final date = result.date ?? DateTime.now();

    String? selectedId = message.accountId;
    if (selectedId == null || !accounts.any((a) => a.id == selectedId)) {
      selectedId = accounts.isEmpty ? null : accounts.first.id;
    }

    return Container(
      margin: const EdgeInsets.only(top: 11),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryAvatar(category: category, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      categoryName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.fullDate(date),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                l10n.money(
                  result.type == TxnType.income
                      ? result.amount!
                      : -result.amount!,
                  store.currency,
                  signed: true,
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: result.type == TxnType.income
                      ? const Color(0xFF12B76A)
                      : theme.colorScheme.error,
                ),
              ),
            ],
          ),
          if (result.note.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              result.note,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (message.recorded)
            Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  l10n.t('ai_recorded'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            )
          else ...[
            if (accounts.isEmpty)
              Text(
                l10n.t('txn_accounts_empty'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              )
            else ...[
              Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 15,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.t('ai_draft_account'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.55,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedId,
                        isDense: true,
                        isExpanded: true,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface,
                        ),
                        items: [
                          for (final account in accounts)
                            DropdownMenuItem(
                              value: account.id,
                              child: Text(
                                account.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => message.accountId = v),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _confirm(message),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: Text(l10n.t('ai_confirm')),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _composer(BuildContext context, L10n l10n) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_voiceStarting ||
              _voiceListening ||
              _voiceHasDraft ||
              _voiceErrorKey != null)
            _voicePanel(context, l10n),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _voiceHasDraft ? (_) => _sendVoice() : _send,
                  decoration: InputDecoration(
                    hintText: l10n.t('ai_placeholder'),
                    filled: true,
                    fillColor: theme.colorScheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Tooltip(
                message: l10n.t('voice_hold'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPressStart: _startVoice,
                  onLongPressEnd: (_) => _stopVoice(),
                  onLongPressCancel: _stopVoice,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _voiceListening
                          ? theme.colorScheme.error
                          : theme.colorScheme.primaryContainer,
                    ),
                    child: Icon(
                      _voiceListening ? Icons.mic : Icons.mic_none_rounded,
                      size: 21,
                      color: _voiceListening
                          ? theme.colorScheme.onError
                          : theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              IconButton.filled(
                tooltip: _voiceHasDraft
                    ? l10n.t('voice_send')
                    : l10n.t('ai_send'),
                onPressed: _busy
                    ? null
                    : () => _voiceHasDraft ? _sendVoice() : _send(_input.text),
                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _voicePanel(BuildContext context, L10n l10n) {
    final theme = Theme.of(context);
    final status = _voiceStarting
        ? l10n.t('voice_starting')
        : _voiceListening
        ? l10n.t('voice_listening')
        : _voiceHasDraft
        ? l10n.t('voice_review')
        : l10n.t(_voiceErrorKey ?? 'voice_error');
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _voiceListening
            ? theme.colorScheme.error.withValues(alpha: 0.08)
            : theme.colorScheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _voiceListening ? Icons.graphic_eq : Icons.mic_none_rounded,
                size: 18,
                color: _voiceListening
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(status, style: theme.textTheme.bodySmall)),
              if (_voiceHasDraft) ...[
                TextButton(
                  onPressed: _resetVoice,
                  child: Text(l10n.t('voice_rerecord')),
                ),
                TextButton(
                  onPressed: _busy ? null : _sendVoice,
                  child: Text(l10n.t('ai_send')),
                ),
              ] else if (_voiceErrorKey != null) ...[
                TextButton(
                  onPressed: _resetVoice,
                  child: Text(l10n.t('voice_rerecord')),
                ),
              ],
            ],
          ),
          if ((_voiceStarting || _voiceListening) &&
              _voiceText.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _voiceText,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
          ],
        ],
      ),
    );
  }
}
