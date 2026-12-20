import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../services/settings_store.dart';
import '../widgets/error_banner.dart';

/// Profile & settings: account info, NVIDIA VLM API configuration, Firebase
/// setup status, and sign out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _baseUrlController = TextEditingController();

  bool _initialized = false;
  bool _obscureKey = true;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final settings = AppScope.of(context).settings;
      _apiKeyController.text = settings.apiKey;
      _modelController.text = settings.model;
      _baseUrlController.text = settings.baseUrl;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    if (_saving) return;
    final settings = AppScope.of(context).settings;
    setState(() => _saving = true);
    try {
      await settings.save(
        apiKey: _apiKeyController.text,
        model: _modelController.text,
        baseUrl: _baseUrlController.text,
      );
      _apiKeyController.text = settings.apiKey;
      _modelController.text = settings.model;
      _baseUrlController.text = settings.baseUrl;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('NVIDIA VLM settings saved.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save settings: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final auth = scope.auth;
    final settings = scope.settings;

    return ListenableBuilder(
      listenable: Listenable.merge([auth, settings]),
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _buildUserCard(auth),
            const SizedBox(height: 12),
            _buildVlmSettingsCard(settings),
            const SizedBox(height: 12),
            _buildSetupStatusCard(auth),
            const SizedBox(height: 12),
            _buildAboutCard(),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => auth.signOut(),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: Text(
                  auth.isOffline ? 'Exit offline mode' : 'Sign out',
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildUserCard(AuthService auth) {
    final name = auth.displayName;
    final email = auth.email;
    final photoUrl = auth.photoUrl;
    final initials = name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: AppColors.routineBg,
              backgroundImage:
                  photoUrl != null && photoUrl.isNotEmpty
                      ? NetworkImage(photoUrl)
                      : null,
              child: photoUrl != null && photoUrl.isNotEmpty
                  ? null
                  : Text(
                      initials.isEmpty ? '?' : initials,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.teal,
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      email,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  StatusPill(
                    label: auth.providerLabel,
                    color: AppColors.teal,
                    background: AppColors.routineBg,
                    icon: auth.isOffline
                        ? Icons.cloud_off_rounded
                        : Icons.verified_user_outlined,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVlmSettingsCard(SettingsStore settings) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'NVIDIA VLM API',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                StatusPill(
                  label: settings.hasApiKey ? 'Configured' : 'Not configured',
                  color:
                      settings.hasApiKey ? AppColors.teal : AppColors.finding,
                  background: settings.hasApiKey
                      ? AppColors.routineBg
                      : AppColors.findingBg,
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Scans are sent to the NVIDIA API catalog for analysis. Get an '
              'API key from build.nvidia.com.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'API key',
                hintText: 'nvapi-…',
                helperText:
                    'Stored on this device only. You can also set NVIDIA_API_KEY '
                    'in the .env file (see README).',
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.key_outlined),
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? 'Show key' : 'Hide key',
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _modelController,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Vision model',
                prefixIcon: Icon(Icons.memory_rounded),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: AppConfig.nvidiaSuggestedModels
                  .map(
                    (model) => ActionChip(
                      label: Text(
                        model,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() => _modelController.text = model);
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _baseUrlController,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'API base URL',
                prefixIcon: Icon(Icons.link_rounded),
                helperText:
                    'Must include /v1 — e.g. https://integrate.api.nvidia.com/v1',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveSettings,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined, size: 20),
                label: Text(_saving ? 'Saving…' : 'Save API settings'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSetupStatusCard(AuthService auth) {
    final firebaseConfigured = AppConfig.isFirebaseConfigured;
    final oauthConfigured = AppConfig.isGoogleOAuthConfigured;
    final allGood = firebaseConfigured && oauthConfigured;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Firebase & Google Sign-In',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 12),
            _ChecklistRow(
              label: 'Firebase project options',
              ok: firebaseConfigured,
            ),
            _ChecklistRow(
              label: 'Google OAuth client ID',
              ok: oauthConfigured,
            ),
            const SizedBox(height: 8),
            const _InfoRow(
              label: 'Android package',
              value: AppConfig.androidPackageName,
            ),
            const _InfoRow(label: 'iOS bundle ID', value: AppConfig.iosBundleId),
            if (!allGood) ...[
              const SizedBox(height: 10),
              const ErrorBanner(
                'Add your Firebase options, OAuth client IDs and SHA-1 '
                'fingerprint to enable Google Sign-In. Fill the values in '
                '.env (copy .env.example) — see README.md for the steps. '
                'Until then the app runs in offline mode.',
              ),
            ] else if (auth.isOffline) ...[
              const SizedBox(height: 10),
              const Text(
                'Firebase is configured — sign out and sign in again to use '
                'your account.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAboutCard() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'About',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Predictions are produced by an NVIDIA-hosted vision-language '
              'model from the uploaded scan. The processed views (CLAHE, '
              'heatmap, Canny edges, morphology, contours) are generated '
              'on-device for visual reference.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.muted,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Automated outputs support clinical review and are not a sole '
              'basis for diagnosis. Authorized personnel only.',
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            ok
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 18,
            color: ok ? AppColors.teal : AppColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
            ),
          ),
          Text(
            ok ? 'Configured' : 'Placeholder',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ok ? AppColors.teal : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
