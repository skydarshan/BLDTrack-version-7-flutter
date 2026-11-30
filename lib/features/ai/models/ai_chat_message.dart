enum AiChatRole { user, assistant }

class AiChatMessage {
  const AiChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.isError = false,
  });

  final String id;
  final AiChatRole role;
  final String text;
  final DateTime createdAt;
  final bool isError;

  bool get isUser => role == AiChatRole.user;

  AiChatMessage copyWith({String? text, bool? isError}) => AiChatMessage(
        id: id,
        role: role,
        text: text ?? this.text,
        createdAt: createdAt,
        isError: isError ?? this.isError,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role.name,
        'text': text,
        'at': createdAt.toIso8601String(),
        if (isError) 'error': true,
      };

  static AiChatMessage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final text = raw['text'];
    if (text is! String) return null;
    return AiChatMessage(
      id: '${raw['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      role: raw['role'] == 'user' ? AiChatRole.user : AiChatRole.assistant,
      text: text,
      createdAt: DateTime.tryParse('${raw['at']}') ?? DateTime.now(),
      isError: raw['error'] == true,
    );
  }
}
