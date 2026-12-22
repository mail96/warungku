import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../models/assistant_chat_message.dart';
import '../widgets/agent_restock_card.dart';

class AssistantScreen extends StatelessWidget {
  const AssistantScreen({
    super.key,
    required this.messages,
    this.onOrderExecuted,
  });

  final List<AssistantChatMessage> messages;
  final VoidCallback? onOrderExecuted;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ASISTEN KULAKAN AI'),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
      ),
      body: SafeArea(
        child: AgentRestockCard(
          messages: messages,
          onOrderExecuted: onOrderExecuted,
        ),
      ),
    );
  }
}
