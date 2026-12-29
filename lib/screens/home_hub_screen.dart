import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/claims_service.dart';
import '../services/push_notifications_service.dart';
import '../theme/claims_theme.dart';
import '../widgets/app_bottom_navigation.dart';
import 'category_screen.dart';
import 'claims/claims_list_screen.dart';
import 'client_portal_screen.dart';
import 'search_screen.dart';

class HomeHubScreen extends StatefulWidget {
  final String userName;

  const HomeHubScreen({super.key, this.userName = 'User'});

  @override
  State<HomeHubScreen> createState() => _HomeHubScreenState();
}

class _HomeHubScreenState extends State<HomeHubScreen> {
  static const _navy = Color(0xFF123157);
  final AuthService _authService = AuthService();
  String _userName = 'User';
  String? _selectedQuick;
  bool _claimsEnabled = false;
  bool _flagLoaded = false;

  @override
  void initState() {
    super.initState();
    _userName = widget.userName;
    _loadName();
    _loadClaimsFlag();
    // After login: opens a waiting notice and asks for permission.
    PushNotificationsService.instance.onHome(Navigator.of(context));
  }

  Future<void> _loadClaimsFlag() async {
    final result = await ClaimsService.instance.isModuleEnabled();
    if (!mounted) return;
    setState(() {
      _claimsEnabled = result.success && result.data == true;
      _flagLoaded = true;
    });
  }

  Future<void> _loadName() async {
    final name = await _authService.getUserName();
    if (!mounted) return;
    if (name.isNotEmpty) setState(() => _userName = name);
  }

  @override
  Widget build(BuildContext context) {
    final first = _userName.split(' ').first;
    return Scaffold(
      backgroundColor: ClaimsTheme.page,
      body: Container(
        color: ClaimsTheme.navy,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hi $first!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Inter',
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
                ),
              ),
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: Color(0xFFeeeff0),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                    ),
                  ),
                  // Wait for the Claims flag so all cards appear together.
                  child: !_flagLoaded
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                    padding: EdgeInsets.fromLTRB(
                        16, MediaQuery.of(context).size.height < 640 ? 14 : 22, 16, 24),
                    children: [
                      _hubCard(
                        title: 'CLAIMS MANUAL',
                        subtitle: 'Loss prevention manual, key steps and contacts',
                        iconAsset: 'assets/p2/p2_claims_manual.png',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  CategoryScreen(userName: _userName),
                            ),
                          );
                        },
                      ),
                      _hubCard(
                        title: 'TRAINING',
                        subtitle: 'Aviation courses',
                        iconAsset: 'assets/p2/p2_training.png',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ClientPortalScreen(),
                            ),
                          );
                        },
                      ),
                      if (_claimsEnabled)
                        _hubCard(
                          title: 'CLAIMS',
                          subtitle: 'Report an incident and track your claims',
                          iconAsset: 'assets/p2/p2_claims.png',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ClaimsListScreen(),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomNavigation(selectedIndex: 0),
    );
  }

  void _openSearch(String term) {
    setState(() => _selectedQuick = term);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SearchScreen(initialSearchTerm: term)),
    );
  }

  Widget _quick(String label) {
    final selected = _selectedQuick == label;
    return GestureDetector(
      onTap: () => _openSearch(label),
      child: Column(
        children: [
          Icon(
            selected ? Icons.star : Icons.star_border,
            color: selected ? ClaimsTheme.gold : Colors.grey,
            size: 30,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 12,
              fontFamily: 'Inter',
            ),
          ),
        ],
      ),
    );
  }

  Widget _hubCard({
    required String title,
    required String subtitle,
    required String iconAsset,
    required VoidCallback onTap,
  }) {
    // Adaptación por alto: en 320x568 caben las 3 tarjetas sobre la barra
    // inferior; en 430x932 se escalan para no dejar tanto espacio vacío.
    final h = MediaQuery.of(context).size.height;
    final compact = h < 640;
    final tall = h >= 880;
    final vPad = compact ? 16.0 : (tall ? 38.0 : 30.0);
    final gap = compact ? 10.0 : (tall ? 18.0 : 14.0);
    final iconW = compact ? 40.0 : (tall ? 54.0 : 46.0);
    return Container(
      margin: EdgeInsets.only(bottom: gap),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(22, vPad, 18, vPad),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Inter',
                          letterSpacing: 0.4,
                          color: _navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontFamily: 'Inter',
                          color: Colors.grey[600],
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                Image.asset(iconAsset, width: iconW, fit: BoxFit.contain),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
