import 'package:flutter/material.dart';

import '../../models/claim.dart';
import '../../services/claims_service.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/claims/claims_widgets.dart';
import 'claim_report_screen.dart';

class ClaimTypeScreen extends StatefulWidget {
  const ClaimTypeScreen({super.key});

  @override
  State<ClaimTypeScreen> createState() => _ClaimTypeScreenState();
}

class _ClaimTypeScreenState extends State<ClaimTypeScreen> {
  ClaimType? _selected = ClaimType.majorLoss;
  List<ClaimType> _types = ClaimType.values;

  @override
  void initState() {
    super.initState();
    _loadTypes();
  }

  Future<void> _loadTypes() async {
    final result = await ClaimsService.instance.listTypes();
    if (!mounted || !result.success || result.data == null || result.data!.isEmpty) {
      return;
    }
    setState(() {
      _types = result.data!;
      if (_selected == null || !_types.contains(_selected)) {
        _selected = _types.first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      body: Column(
        children: [
          const ClaimsP2Header(
            selected: ClaimsP2Tab.report,
            subtitle: ClaimsTheme.p2Subtitle,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              children: [
                const Text(
                  'START A REPORT',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    letterSpacing: 0.8,
                    color: ClaimsTheme.gold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Choose claim type',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 28,
                    color: ClaimsTheme.navy,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose the type of claim you need to report.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 16),
                for (final type in _types)
                  _TypeRow(
                    type: type,
                    selected: _selected == type,
                    onTap: () => setState(() => _selected = type),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: NavyButton(
                label: 'Continue',
                onPressed: () {
                  if (_selected == null) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ClaimReportScreen(type: _selected!),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ClaimType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? ClaimsTheme.navy : Colors.grey.shade300,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_icon, color: ClaimsTheme.gold, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.pickerTitle,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: ClaimsTheme.navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      type == ClaimType.majorLoss
                          ? 'Serious aircraft damage and death or serious injury incident.'
                          : type.pickerBody,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.grey[600],
                      ),
                    ),
                    if (type == ClaimType.majorLoss) ...[
                      const SizedBox(height: 4),
                      const Text(
                        'Call ARTS / Howden by phone first',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: ClaimsTheme.gold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData get _icon {
    switch (type) {
      case ClaimType.majorLoss:
        return Icons.warning_amber_rounded;
      case ClaimType.incident:
        return Icons.flight;
      case ClaimType.injuries:
        return Icons.personal_injury_outlined;
      case ClaimType.liability:
        return Icons.gavel_outlined;
    }
  }
}
