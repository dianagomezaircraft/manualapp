import 'package:flutter/material.dart';

import '../../models/claim.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/claims/claims_widgets.dart';
import '../home_hub_screen.dart';
import 'claims_list_screen.dart';

class ClaimConfirmationScreen extends StatelessWidget {
  const ClaimConfirmationScreen({super.key, required this.claim});
  final Claim claim;

  @override
  Widget build(BuildContext context) {
    final first = claim.reporterName.trim().split(' ').first;
    final thanks = first.isEmpty
        ? 'Thank you. We have received your claim.'
        : 'Thank you, $first. We have received your claim.';
    return Scaffold(
      backgroundColor: ClaimsTheme.formPage,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: ClaimsTheme.navy,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SUBMISSION COMPLETE',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        letterSpacing: 0.8,
                        color: Color(0xFFE0B070),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Claim submitted',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 30,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      thanks,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F7FA),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE1E5EB)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Claim reference',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    claim.number,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 22,
                                      color: ClaimsTheme.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'Status',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    color: Colors.grey[600],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3E4D4),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.circle,
                                          size: 8, color: ClaimsTheme.gold),
                                      const SizedBox(width: 6),
                                      Text(
                                        claim.status.p2Label,
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF8A5A1E),
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'What happens next',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                          color: ClaimsTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const _NextRow(
                        done: true,
                        title: 'Claim received',
                        subtitle: 'Your report has been logged.',
                      ),
                      const _NextRow(
                        done: false,
                        title: 'Brokers notified',
                        subtitle: 'ARTS and/or Howden review your report.',
                      ),
                      const _NextRow(
                        done: false,
                        last: true,
                        title: 'More information',
                        subtitle: 'We will request any missing details.',
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.mail_outline,
                              size: 24, color: ClaimsTheme.gold),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Confirmation sent to ${claim.reporterEmail.isEmpty ? 'your email' : claim.reporterEmail}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                color: ClaimsTheme.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                NavyButton(
                  label: 'View my claims',
                  icon: null,
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ClaimsListScreen(),
                      ),
                      (route) => route.isFirst,
                    );
                  },
                ),
                const SizedBox(height: 12),
                OutlineNavButton(
                  label: 'Back to home',
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const HomeHubScreen(),
                      ),
                      (route) => false,
                    );
                  },
                ),
                const SizedBox(height: 20),
                Center(
                  child: Container(
                    width: 110,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ClaimsTheme.navy,
                      borderRadius: BorderRadius.circular(2),
                    ),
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

class _NextRow extends StatelessWidget {
  const _NextRow({
    required this.done,
    required this.title,
    required this.subtitle,
    this.last = false,
  });
  final bool done;
  final bool last;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Icon(
                  done ? Icons.check_circle : Icons.circle_outlined,
                  color:
                      done ? const Color(0xFF2E9B6C) : const Color(0xFFC9CED6),
                  size: 26,
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, color: const Color(0xFFD5D9E0)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: ClaimsTheme.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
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
