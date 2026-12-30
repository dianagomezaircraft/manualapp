import 'package:flutter/material.dart';
import '../../widgets/claims/p2_svg.dart';
import 'package:intl/intl.dart';

import '../../models/claim.dart';
import '../../screens/login_screen.dart';
import '../../models/claim_message.dart';
import '../../services/claim_reads.dart';
import '../../services/claims_service.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/app_bottom_navigation.dart';
import '../../widgets/claims/claims_widgets.dart';
import 'claim_detail_screen.dart';
import 'claim_type_screen.dart';

class ClaimsListScreen extends StatefulWidget {
  const ClaimsListScreen({super.key});

  @override
  State<ClaimsListScreen> createState() => _ClaimsListScreenState();
}

class _ClaimsListScreenState extends State<ClaimsListScreen> {
  String _filter = 'All claims';
  bool _loading = true;
  String? _error;
  List<Claim> _all = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Claim> get _visible {
    if (_filter == 'Received') {
      return _all.where((c) => c.status == ClaimStatus.open).toList();
    }
    return _all;
  }

  int get _openCount =>
      _all.where((c) => c.status == ClaimStatus.open).length;

  /// [quiet] keeps the rows on screen while reloading, and if that fails.
  Future<void> _load({bool quiet = false}) async {
    final keep = quiet && _all.isNotEmpty;
    if (!keep) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final checkpoint = ClaimReads.instance.checkpoint();
    final result = await ClaimsService.instance.list();
    if (!mounted) return;
    if (!result.success) {
      if (keep && !result.needsLogin) return;
      setState(() {
        _loading = false;
        _error = result.error;
      });
      if (result.needsLogin) _goLogin();
      return;
    }
    ClaimReads.instance.refreshed(result.data ?? [], checkpoint);
    setState(() {
      _error = null;
      _all = result.data ?? [];
      _loading = false;
    });
  }

  void _goLogin() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _report() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ClaimTypeScreen()),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      body: Column(
        children: [
          const ClaimsP2Header(
            selected: ClaimsP2Tab.mine,
            subtitle: ClaimsTheme.p2Subtitle,
          ),
          Expanded(
            child: RefreshIndicator(
              color: ClaimsTheme.navy,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                children: [
                const Text(
                  'CLAIM TRACKING',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    letterSpacing: 0.8,
                    color: ClaimsTheme.gold,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'My claims',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 28,
                          color: ClaimsTheme.navy,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 14, right: 8),
                      child: Image.asset('assets/p2/p2_header_shield.png',
                          width: 28),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _chip('All claims', 'All claims (${_all.length})'),
                    const SizedBox(width: 8),
                    _chip('Received', 'Received ($_openCount)'),
                  ],
                ),
                const SizedBox(height: 12),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(
                      child: CircularProgressIndicator(color: ClaimsTheme.navy),
                    ),
                  )
                else if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Column(
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontFamily: 'Inter', color: Colors.grey[700]),
                        ),
                        const SizedBox(height: 12),
                        TextButton(onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
                  )
                else if (_visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Center(
                      child: Text(
                        'No claims match this filter',
                        style: TextStyle(
                            fontFamily: 'Inter', color: Colors.grey[600]),
                      ),
                    ),
                  )
                else
                  ..._visible.map((c) => _ClaimRow(
                        claim: c,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ClaimDetailScreen(claimId: c.id),
                            ),
                          );
                          if (mounted) _load(quiet: true);
                        },
                      )),
              ],
              ),
            ),
          ),
          // Fixed above the bottom menu so it stays visible however many
          // claims there are; the list scrolls above it and never under it.
          if (!_loading)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _report,
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text(
                    'Report a claim',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ClaimsTheme.gold,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: const AppBottomNavigation(
        selectedIndex: -1,
        showIndicator: true,
      ),
    );
  }

  Widget _chip(String key, String label) {
    final on = _filter == key;
    return ChoiceChip(
      label: Text(label),
      selected: on,
      onSelected: (_) => setState(() => _filter = key),
      selectedColor: ClaimsTheme.navy,
      labelStyle: TextStyle(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w600,
        fontSize: 13,
        color: on ? Colors.white : ClaimsTheme.navy,
      ),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      showCheckmark: false,
    );
  }
}

class _ClaimRow extends StatelessWidget {
  const _ClaimRow({required this.claim, required this.onTap});
  final Claim claim;
  final VoidCallback onTap;

  Color get _statusColor => p2StatusColor(claim.status);

  IconData get _icon {
    switch (claim.type) {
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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              children: [
                Icon(_icon, color: ClaimsTheme.gold, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        claim.type.label,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: ClaimsTheme.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Claim reference ${claim.number}',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                      Text(
                        'AC registry ${claim.registration ?? '—'} · Date of loss ${DateFormat('MMM d, yyyy').format(claim.lossDate ?? claim.reportedAt)}',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
                _UnreadBadge(claim),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    claim.status.p2Label,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: _statusColor,
                    ),
                  ),
                ),
                const P2Svg('assets/p2/logos/L08_flecha_fila_claim.svg',
                    size: 18, zoom: 2.0),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Replies not read yet, only when there are some.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge(this.claim);
  final Claim claim;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ClaimReads.instance,
      builder: (context, child) {
        final count = ClaimReads.instance.unread(claim);
        final text = formatUnreadBadge(count);
        if (text == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Semantics(
            label: '$count unread ${count == 1 ? 'reply' : 'replies'}',
            excludeSemantics: true,
            child: Badge(
              backgroundColor: ClaimsTheme.error,
              label: Text(text),
            ),
          ),
        );
      },
    );
  }
}
