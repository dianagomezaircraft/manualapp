import 'package:flutter/material.dart';

import '../../models/claim.dart';
import '../../services/claims_service.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claims_widgets.dart';
import 'claim_report_screen.dart';

class ClaimTypeScreen extends StatefulWidget {
  const ClaimTypeScreen({super.key});

  @override
  State<ClaimTypeScreen> createState() => _ClaimTypeScreenState();
}

class _ClaimTypeScreenState extends State<ClaimTypeScreen> {
  ClaimType? _selected;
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
      // Same order as Propuesta 2: Major Loss, Incident, Injuries, Liability.
      _types = [...result.data!]..sort((a, b) => a.index.compareTo(b.index));
      if (_selected != null && !_types.contains(_selected)) _selected = null;
    });
  }

  Widget _continueBar() {
    return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Opacity(
                opacity: _selected == null ? 0.5 : 1,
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
          );
  }

  @override
  Widget build(BuildContext context) {
    // On very short screens (e.g. 320x568) the button scrolls with the list.
    final compact = MediaQuery.of(context).size.height < 640;
    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      bottomNavigationBar: const AppBottomNavigation(
        selectedIndex: -1,
        showIndicator: true,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                ClaimsP2Header(
                  selected: ClaimsP2Tab.report,
                  subtitle: compact ? null : ClaimsTheme.p2Subtitle,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'START A REPORT',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              letterSpacing: 0.8,
                              color: Color(0xFF8A5A1E),
                            ),
                          ),
                          SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Choose claim type',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w800,
                                fontSize: 28,
                                color: ClaimsTheme.navy,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 14, right: 8),
                      child: Image.asset('assets/p2/p2_header_shield.png',
                          width: 28),
                    ),
                  ],
                ),
                if (!compact) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Choose the type of claim you need to report.',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
                SizedBox(height: compact ? 10 : 16),
                for (final type in _types)
                  _TypeRow(
                    compact: compact,
                    type: type,
                    selected: _selected == type,
                    onTap: () => setState(() => _selected = type),
                  ),
                if (compact) _continueBar(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!compact) _continueBar(),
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
    this.compact = false,
  });

  /// Pantallas cortas (320x568): textos y espacios más ajustados.
  final bool compact;
  final ClaimType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 8 : 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? ClaimsTheme.navy : Colors.transparent,
              width: 1.6,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.pickerTitle,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w700,
                        fontSize: compact ? 16 : 18,
                        color: const Color(0xFF1B1B1B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      type == ClaimType.majorLoss
                          ? 'Serious aircraft damage and/or multiple deaths or serious injuries (accident).'
                          : type.pickerBody,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: compact ? 12.5 : 14,
                        height: 1.3,
                        color: Colors.grey[600],
                      ),
                    ),
                    if (type == ClaimType.majorLoss) ...[
                      SizedBox(height: compact ? 2 : 4),
                      Text(
                        'Call ARTS / Howden by phone first',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: compact ? 12.5 : 14,
                          color: ClaimsTheme.gold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Image.asset(_iconAsset, width: _iconWidth, fit: BoxFit.contain),
            ],
          ),
        ),
      ),
    );
  }

  String get _iconAsset {
    switch (type) {
      case ClaimType.majorLoss:
        return 'assets/p2/p2_claims.png';
      case ClaimType.incident:
        return 'assets/p2/p2_incident.png';
      case ClaimType.injuries:
        return 'assets/p2/p2_injuries.png';
      case ClaimType.liability:
        return 'assets/p2/p2_liability.png';
    }
  }

  double get _iconWidth => type == ClaimType.majorLoss ? 40 : 30;
}
