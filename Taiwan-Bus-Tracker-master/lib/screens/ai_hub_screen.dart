// AiHubScreen — the "AI" tab: choose the AI chat assistant or sign language.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../design/tokens.dart';
import '../providers/bus_providers.dart';
import '../services/ai_client.dart';
import '../utils/app_strings.dart';

class AiHubScreen extends ConsumerWidget {
  const AiHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(languageProvider);
    return Scaffold(
      backgroundColor: AppPalette.canvas,
      // Opened from the AI button beside "scan" on the map: needs a back arrow.
      appBar: AppBar(
        backgroundColor: AppPalette.canvas,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppPalette.textPrimary),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.lg),
          children: [
            const SizedBox(height: AppSpace.md),
            Row(
              children: [
                const Icon(Icons.auto_awesome_rounded,
                    color: AppPalette.accent, size: 26),
                const SizedBox(width: AppSpace.sm),
                Text(AppStrings.t(lang, 'aiHubTitle'),
                    style: AppText.title.copyWith(fontSize: 22)),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text(AppStrings.t(lang, 'aiHubSub'), style: AppText.caption),
            const SizedBox(height: AppSpace.xl),
            _OptionCard(
              number: 1,
              icon: Icons.chat_bubble_outline_rounded,
              title: AppStrings.t(lang, 'aiChatTitle'),
              description: AppStrings.t(lang, 'aiChatDesc'),
              onTap: () => Navigator.pushNamed(context, '/ai_chat'),
            ),
            const SizedBox(height: AppSpace.md),
            _OptionCard(
              number: 2,
              icon: Icons.sign_language_rounded,
              title: AppStrings.t(lang, 'signTitle'),
              description: AppStrings.t(lang, 'signDesc'),
              onTap: () => Navigator.pushNamed(context, '/sign'),
            ),
            const SizedBox(height: AppSpace.xl),
            Row(
              children: [
                Icon(
                  AiClient.available
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                  size: 16,
                  color: AiClient.available
                      ? AppPalette.accent
                      : AppPalette.textTertiary,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    AppStrings.t(lang,
                        AiClient.available ? 'aiStatusOn' : 'aiStatusOff'),
                    style: AppText.caption,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final int number;
  final IconData icon;
  final String title, description;
  final VoidCallback onTap;
  const _OptionCard({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppPalette.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpace.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppPalette.divider),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppPalette.accentSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: AppPalette.accent, size: 28),
              ),
              const SizedBox(width: AppSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$number · $title', style: AppText.heading),
                    const SizedBox(height: AppSpace.xs),
                    Text(description, style: AppText.caption),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppPalette.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
