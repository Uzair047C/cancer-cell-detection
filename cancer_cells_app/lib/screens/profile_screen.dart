import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../services/auth_service.dart';
import '../widgets/error_banner.dart';

/// Profile & settings: account info, on-device model info, Firebase setup
/// status, and sign out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _buildUserCard(auth),
            const SizedBox(height: 12),
            _buildModelCard(),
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

  Widget _buildModelCard() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Prediction model',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                StatusPill(
                  label: 'On-device',
                  color: AppColors.teal,
                  background: AppColors.routineBg,
                  icon: Icons.memory_rounded,
                ),
              ],
            ),
            SizedBox(height: 10),
            _InfoRow(
              label: 'Model',
              value: 'brain_tumor_classifier.tflite',
            ),
            _InfoRow(
              label: 'Architecture',
              value: 'CNN · 4 conv blocks · dense 256 · sigmoid',
            ),
            _InfoRow(
              label: 'Input',
              value: '128 × 128 RGB, pixel values 0–1',
            ),
            _InfoRow(
              label: 'Decision rule',
              value: 'Tumor probability > 0.5 → Tumor Present',
            ),
            SizedBox(height: 10),
            Text(
              'The Keras brain-tumor classifier from the original project is '
              'bundled as a TensorFlow Lite (LiteRT) model and runs entirely '
              'on this device — no image or API key leaves the phone.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.muted,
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
              'Predictions are produced on-device by the bundled brain-tumor '
              'classifier (the Keras model from the original project, '
              'converted to TensorFlow Lite). The processed views (CLAHE, '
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
