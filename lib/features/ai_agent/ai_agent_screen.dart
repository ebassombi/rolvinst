import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/ai_agent_service.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import 'notifiers/ai_agent_notifier.dart';

class AiAgentScreen extends ConsumerStatefulWidget {
  const AiAgentScreen({super.key});

  @override
  ConsumerState<AiAgentScreen> createState() => _AiAgentScreenState();
}

class _AiAgentScreenState extends ConsumerState<AiAgentScreen> {
  final input = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(aiAgentNotifierProvider.notifier).bootstrap());
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final question = input.text.trim();
    if (question.isEmpty) return;
    input.clear();
    await ref.read(aiAgentNotifierProvider.notifier).envoyer(question);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAgentNotifierProvider);
    final service = ref.watch(aiAgentProvider);
    final modele = service.modeleActif;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.smart_toy),
            SizedBox(width: 8),
            Text('Agent IA'),
          ],
        ),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppTheme.primaryDark),
            onPressed: () => ref.read(aiAgentNotifierProvider.notifier).lancerAutomatisations(),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Lancer les automatisations'),
          ),
        ],
      ),
      drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                label: Text(
                  service.isOnline
                      ? '🟢 Ollama • $modele'
                      : '⚪ Mode hors-ligne • $modele',
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: state.messages.length,
              itemBuilder: (context, index) {
                final message = state.messages[index];
                return Align(
                  alignment: message.user ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 340),
                    decoration: BoxDecoration(
                      color: message.user ? AppTheme.primaryDark : const Color(0xFFE7EAF0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      message.text,
                      style: TextStyle(color: message.user ? Colors.white : AppTheme.textPrimaryLight),
                    ),
                  ),
                );
              },
            ),
          ),
          if (state.busy) const LinearProgressIndicator(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      decoration: const InputDecoration(
                        hintText: 'Ex: comment augmenter mon bénéfice ?',
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.send),
                    label: const Text('Envoyer'),
                    onPressed: state.busy ? null : _send,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
