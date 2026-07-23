import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/ai_agent_service.dart';

/// Message de session du chat IA.
class AiChatMessage {
  final bool user;
  final String text;
  const AiChatMessage({required this.user, required this.text});
}

/// État conversationnel de l'agent IA.
class AiAgentState {
  final List<AiChatMessage> messages;
  final bool busy;
  final bool online;

  const AiAgentState({
    this.messages = const [],
    this.busy = false,
    this.online = false,
  });

  AiAgentState copyWith({
    List<AiChatMessage>? messages,
    bool? busy,
    bool? online,
  }) =>
      AiAgentState(
        messages: messages ?? this.messages,
        busy: busy ?? this.busy,
        online: online ?? this.online,
      );
}

/// Notifier conservant l'historique de session IA.
class AiAgentNotifier extends StateNotifier<AiAgentState> {
  final AiAgentService _service;
  AiAgentNotifier(this._service) : super(const AiAgentState());

  Future<void> bootstrap() async {
    if (state.messages.isNotEmpty) return;
    await _service.chargerConfiguration();
    final conseils = await _service.conseilsOffline();
    state = state.copyWith(
      messages: [
        AiChatMessage(
          user: false,
          text: '👋 Bonjour !\n• ${conseils.join("\n• ")}',
        ),
      ],
      online: _service.isOnline,
    );
  }

  Future<void> envoyer(String question) async {
    if (question.trim().isEmpty) return;
    state = state.copyWith(
      messages: [...state.messages, AiChatMessage(user: true, text: question)],
      busy: true,
      online: _service.isOnline,
    );
    final reponse = await _service.demander(question);
    state = state.copyWith(
      messages: [...state.messages, AiChatMessage(user: false, text: reponse)],
      busy: false,
      online: _service.isOnline,
    );
  }

  Future<void> lancerAutomatisations() async {
    final actions = await _service.executerAutomatisations();
    state = state.copyWith(
      messages: [
        ...state.messages,
        AiChatMessage(
          user: false,
          text: '🔧 Automatisations:\n• ${actions.join("\n• ")}',
        ),
      ],
    );
  }
}

final aiAgentNotifierProvider = StateNotifierProvider<AiAgentNotifier, AiAgentState>(
  (ref) => AiAgentNotifier(ref.watch(aiAgentProvider)),
);
