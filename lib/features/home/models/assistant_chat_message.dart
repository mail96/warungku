enum AssistantChatRole { user, assistant }

class AssistantChatMessage {
  const AssistantChatMessage({
    required this.role,
    required this.text,
  });

  final AssistantChatRole role;
  final String text;
}
