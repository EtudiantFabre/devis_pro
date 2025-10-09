import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/settings_service.dart';
import '../theme/app_theme.dart';
import 'subscription_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>();
    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            const ListTile(
              title: Text('Devise'),
              subtitle:
                  Text('Choisissez la devise utilisée dans l\'application'),
            ),
            RadioListTile<String>(
              value: 'XOF',
              groupValue: settings.currencyCode,
              onChanged: (v) => settings.setCurrency(v!),
              title: const Text('Franc CFA (FCFA)'),
            ),
            RadioListTile<String>(
              value: 'EUR',
              groupValue: settings.currencyCode,
              onChanged: (v) => settings.setCurrency(v!),
              title: const Text('Euro (€)'),
            ),
            RadioListTile<String>(
              value: 'USD',
              groupValue: settings.currencyCode,
              onChanged: (v) => settings.setCurrency(v!),
              title: const Text('Dollar (\$)'),
            ),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                    color: Colors.black.withOpacity(0.1), width: 1.0),
              ),
              elevation: 5,
              color: AppTheme.primaryColor.withOpacity(0.05),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.star, color: AppTheme.primaryColor),
                        const SizedBox(width: 8),
                        Text(
                          'DevisPro Premium',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryColor,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Débloquez les fonctionnalités avancées pour optimiser votre gestion de devis.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                    ),
                    const SizedBox(height: 12),
                    _PremiumFeatureRow(
                      icon: Icons.cloud_sync,
                      title: 'Synchronisation Cloud',
                      description:
                          'Sauvegardez et synchronisez vos devis sur tous vos appareils',
                    ),
                    _PremiumFeatureRow(
                      icon: Icons.analytics,
                      title: 'Analytics Avancées',
                      description:
                          'Tableaux de bord détaillés et statistiques de performance',
                    ),
                    _PremiumFeatureRow(
                      icon: Icons.palette,
                      title: 'Personnalisation',
                      description:
                          'Logos, couleurs et templates de devis personnalisés',
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const SubscriptionScreen()),
                          );
                        },
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Voir les plans et avantages'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PremiumFeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _PremiumFeatureRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppTheme.primaryColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
