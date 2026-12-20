import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/prediction_result.dart';
import '../utils/formatters.dart';
import 'error_banner.dart';

/// Classification result: label, summary, confidence meter, expandable
/// detailed findings and model metadata.
class OutcomeCard extends StatelessWidget {
  const OutcomeCard({super.key, required this.result, this.showModelMeta = true});

  final PredictionResult result;
  final bool showModelMeta;

  @override
  Widget build(BuildContext context) {
    final isFinding = result.hasTumor;
    final accent = isFinding ? AppColors.finding : AppColors.routine;
    final background = isFinding ? AppColors.findingBg : AppColors.routineBg;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isFinding
                    ? Icons.warning_amber_rounded
                    : Icons.verified_rounded,
                color: accent,
                size: 18,
              ),
              const SizedBox(width: 6),
              const Text(
                'CLASSIFICATION',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: AppColors.muted,
                ),
              ),
              const Spacer(),
              StatusPill(
                label: isFinding ? 'Finding' : 'Routine',
                color: accent,
                background: Colors.white.withValues(alpha: 0.65),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.label,
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            result.summary.isNotEmpty
                ? result.summary
                : outcomeOneLiner(result.hasTumor),
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: AppColors.ink.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text(
                'Model confidence',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const Spacer(),
              Text(
                formatConfidence(result.confidence),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (result.confidence / 100).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.75),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          if (result.findings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 4),
                title: const Text(
                  'Detailed findings',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Text(
                      result.findings,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (showModelMeta) ...[
            const SizedBox(height: 8),
            Text(
              'Model: ${result.model}'
              '${result.latencyMs > 0 ? ' · ${formatLatency(result.latencyMs)}' : ''}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}
