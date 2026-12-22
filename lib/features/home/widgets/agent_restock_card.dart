import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/assistant_chat_message.dart';

typedef JsonMap = Map<String, dynamic>;

class AgentRestockCard extends StatefulWidget {
  const AgentRestockCard({
    super.key,
    required this.messages,
    this.onOrderExecuted,
  });

  final List<AssistantChatMessage> messages;
  final VoidCallback? onOrderExecuted;

  @override
  State<AgentRestockCard> createState() => _AgentRestockCardState();
}

class _AgentRestockCardState extends State<AgentRestockCard> {
  final SupabaseClient _supabase = Supabase.instance.client;
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _messagesController = ScrollController();

  bool _isAnalyzing = false;
  bool _isExecuting = false;
  String? _currentRunId;
  String? _statusMessage;
  JsonMap? _pendingRec;
  List<JsonMap> _logs = <JsonMap>[];

  @override
  void initState() {
    super.initState();
    _fetchLatestPending();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_messagesController.hasClients) {
        _messagesController.jumpTo(
          _messagesController.position.maxScrollExtent,
        );
      }
    });
  }

  @override
  void dispose() {
    _promptController.dispose();
    _messagesController.dispose();
    super.dispose();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_messagesController.hasClients) return;
      _messagesController.animateTo(
        _messagesController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _appendAssistantMessage(String text) {
    widget.messages.add(
      AssistantChatMessage(role: AssistantChatRole.assistant, text: text),
    );
    if (!mounted) return;
    setState(() {});
    _scrollToLatest();
  }

  Future<void> _fetchLatestPending() async {
    try {
      final JsonMap? res = await _supabase
          .from('agent_recommendations')
          .select()
          .eq('status', 'pending_approval')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _pendingRec = res;
        _currentRunId = res?['run_id'] as String?;
        if (_currentRunId == null) _logs = <JsonMap>[];
      });
      if (_currentRunId != null) {
        await _fetchLogs(_currentRunId!);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Gagal memuat data agen: $e');
      }
    }
  }

  Future<void> _fetchLogs(String runId) async {
    try {
      final List<dynamic> res = await _supabase
          .from('agent_execution_logs')
          .select()
          .eq('run_id', runId)
          .order('step_order', ascending: true);

      if (mounted) {
        setState(() {
          _logs = res
              .map((dynamic e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Gagal memuat jejak agen: $e');
      }
    }
  }

  Future<void> _triggerAgentAnalysis({String? customPrompt}) async {
    final String promptText = (customPrompt ?? _promptController.text).trim();
    if (customPrompt == null && promptText.isEmpty) return;

    final String? userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _appendAssistantMessage(
        'Sesi login tidak ditemukan. Silakan masuk kembali.',
      );
      return;
    }

    final String displayPrompt =
        promptText.isEmpty ? 'Cek stok dan kas' : promptText;

    setState(() {
      _isAnalyzing = true;
      _statusMessage = null;
      _logs = <JsonMap>[];
      widget.messages.add(
        AssistantChatMessage(
          role: AssistantChatRole.user,
          text: displayPrompt,
        ),
      );
    });
    _promptController.clear();
    _scrollToLatest();

    try {
      final FunctionResponse response = await _supabase.functions.invoke(
        'analyze-and-draft-restock',
        body: <String, dynamic>{
          'user_id': userId,
          if (promptText.isNotEmpty) 'user_prompt': promptText,
        },
      );

      if (response.data is! Map) {
        throw const FormatException('Respons agen tidak valid.');
      }
      final JsonMap data = Map<String, dynamic>.from(response.data as Map);

      if (data['success'] == false && data['error'] != null) {
        _appendAssistantMessage(data['error'].toString());
        return;
      }

      if (data['run_id'] != null) {
        await _fetchLogs(data['run_id'].toString());
      }
      await _fetchLatestPending();

      final String reply = (data['assistant_reply'] ?? '').toString().trim();
      if (reply.isNotEmpty) {
        _appendAssistantMessage(reply);
      } else if (_pendingRec != null) {
        _appendAssistantMessage(
          'Saya menyiapkan rekomendasi kulakan untuk ditinjau di bawah.',
        );
      } else if (_statusMessage != null) {
        _appendAssistantMessage(
          'Analisis selesai, tetapi sebagian data rekomendasi gagal dimuat. Lihat pesan di atas.',
        );
      } else {
        _appendAssistantMessage(
          'Analisis selesai: Semua stok aman atau kas laci hari ini belum mencukupi untuk kulakan.',
        );
      }
    } catch (e) {
      _appendAssistantMessage('Gagal menjalankan agen: $e');
    } finally {
      if (mounted) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  Future<void> _handleDecision({required bool approve}) async {
    if (_pendingRec == null) return;
    setState(() => _isExecuting = true);

    try {
      if (!approve) {
        await _supabase
            .from('agent_recommendations')
            .update(<String, dynamic>{'status': 'rejected'}).eq(
                'id', _pendingRec!['id']);
      } else {
        await _supabase.functions.invoke(
          'execute-approved-order',
          body: <String, dynamic>{'recommendation_id': _pendingRec!['id']},
        );
      }

      await _fetchLatestPending();
      if (_currentRunId != null) {
        await _fetchLogs(_currentRunId!);
      }

      if (approve) {
        widget.onOrderExecuted?.call();
      }

      _appendAssistantMessage(
        approve
            ? 'Persetujuan diproses. Stok diperbarui dan biaya kulakan dicatat. Pemasok belum dihubungi otomatis; gunakan kontak WhatsApp pada Data Supplier.'
            : 'Draf rekomendasi kulakan ditolak.',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memproses keputusan: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExecuting = false);
      }
    }
  }

  List<InlineSpan> _markdownSpans(String text) {
    final spans = <InlineSpan>[];
    final boldPattern = RegExp(r'\*\*(.+?)\*\*', dotAll: true);
    var cursor = 0;

    for (final match in boldPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
      cursor = match.end;
    }

    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return spans;
  }

  Widget _buildMessage(AssistantChatMessage message) {
    const Color inkBlack = Color(0xFF111111);
    final isUser = message.role == AssistantChatRole.user;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isUser ? inkBlack : Colors.white,
          border: Border.all(color: inkBlack),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isUser ? 'ANDA' : 'ASISTEN',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isUser ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 5),
            Text.rich(
              TextSpan(children: _markdownSpans(message.text)),
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: isUser ? Colors.white : inkBlack,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingRecommendation(
    JsonMap recommendation,
    List<JsonMap> items,
  ) {
    const Color inkBlack = Color(0xFF111111);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.shade100,
        border: Border.all(color: inkBlack),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 18, color: inkBlack),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MENUNGGU PERSETUJUAN PEMILIK',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: inkBlack,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            (recommendation['reasoning_summary'] ?? '').toString(),
            style: const TextStyle(fontSize: 13, height: 1.4, color: inkBlack),
          ),
          const SizedBox(height: 8),
          ...items.map(
            (JsonMap item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '• ${item['name']} (Sisa: ${item['current_stock']})',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '+${item['suggested_qty']} pcs',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Estimasi Total: Rp ${recommendation['total_cost']} (Kas Tersedia: Rp ${recommendation['cash_snapshot']})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isExecuting
                      ? null
                      : () => _handleDecision(approve: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: inkBlack,
                    minimumSize: const Size(0, 44),
                    side: const BorderSide(color: inkBlack),
                    shape: const RoundedRectangleBorder(),
                  ),
                  child: const Text('TOLAK'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isExecuting
                      ? null
                      : () => _handleDecision(approve: true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: inkBlack,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    shape: const RoundedRectangleBorder(),
                  ),
                  child: Text(
                    _isExecuting ? 'MEMPROSES...' : 'SETUJUI & KIRIM',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const Color inkBlack = Color(0xFF111111);
    const Color paperBg = Color(0xFFF7F7F5);

    final List<dynamic> rawItems =
        (_pendingRec?['items_payload'] as List<dynamic>?) ?? <dynamic>[];
    final List<JsonMap> payloadItems = rawItems
        .map((dynamic item) => Map<String, dynamic>.from(item as Map))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'TANYAKAN STOK, HARGA, ATAU KULAKAN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: inkBlack,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _isAnalyzing
                    ? null
                    : () => _triggerAgentAnalysis(customPrompt: ''),
                style: OutlinedButton.styleFrom(
                  foregroundColor: inkBlack,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  side: const BorderSide(color: inkBlack),
                  shape: const RoundedRectangleBorder(),
                ),
                icon: _isAnalyzing
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: inkBlack,
                        ),
                      )
                    : const Icon(Icons.auto_awesome, size: 14),
                label: Text(
                  _isAnalyzing ? 'PROSES' : 'CEK STOK & KAS',
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ],
          ),
        ),
        if (_statusMessage != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            padding: const EdgeInsets.all(8),
            color: Colors.red.shade50,
            child: Text(
              _statusMessage!,
              style: const TextStyle(fontSize: 11, color: Colors.red),
            ),
          ),
        Expanded(
          child: ListView(
            controller: _messagesController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            children: [
              if (widget.messages.isEmpty)
                const SizedBox(
                  height: 220,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome, size: 32, color: inkBlack),
                        SizedBox(height: 10),
                        Text(
                          'Mulai percakapan dengan Asisten Warungku',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: inkBlack,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Tanyakan stok, modal, atau tren harga sembako.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ),
              ...widget.messages.map(_buildMessage),
              if (_isAnalyzing)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('Asisten sedang menganalisis...'),
                      ],
                    ),
                  ),
                ),
              if (_logs.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Jejak eksekusi agen (${_logs.length})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: _logs
                      .map(
                        (JsonMap log) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_box_sharp,
                                size: 14,
                                color: inkBlack,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Step ${log['step_order']}: ${log['tool_name']}()',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              if (_pendingRec != null)
                _buildPendingRecommendation(_pendingRec!, payloadItems),
            ],
          ),
        ),
        SizedBox(
          height: 42,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _QuickPromptChip(
                  label: 'Harga sembako naik/turun',
                  enabled: !_isAnalyzing,
                  onTap: () => _triggerAgentAnalysis(
                    customPrompt:
                        'Cek harga bahan pokok/sembako apa saja yang sedang naik dan turun terbaru hari ini, lalu bandingkan dengan stok warung saya.',
                  ),
                ),
                const SizedBox(width: 8),
                _QuickPromptChip(
                  label: 'Ringkasan stok kritis',
                  enabled: !_isAnalyzing,
                  onTap: () => _triggerAgentAnalysis(
                    customPrompt:
                        'Sebutkan semua barang di warung saya yang stoknya menipis beserta harga modal dan harga jualnya.',
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 10),
          decoration: const BoxDecoration(
            color: paperBg,
            border: Border(top: BorderSide(color: inkBlack)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _promptController,
                  enabled: !_isAnalyzing,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _triggerAgentAnalysis(),
                  style: const TextStyle(fontSize: 14, color: inkBlack),
                  decoration: const InputDecoration(
                    hintText: 'Tulis pesan...',
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: inkBlack),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: inkBlack, width: 1.5),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                      borderSide: BorderSide(color: Colors.black26),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                width: 46,
                child: ElevatedButton(
                  onPressed:
                      _isAnalyzing ? null : () => _triggerAgentAnalysis(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: inkBlack,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.zero,
                    shape: const RoundedRectangleBorder(),
                  ),
                  child: _isAnalyzing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send, size: 18),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickPromptChip extends StatelessWidget {
  const _QuickPromptChip({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const Color inkBlack = Color(0xFF111111);

    return InkWell(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: enabled ? inkBlack : Colors.black26),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: enabled ? inkBlack : Colors.black38,
          ),
        ),
      ),
    );
  }
}
