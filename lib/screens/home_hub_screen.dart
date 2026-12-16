import 'package:flutter/material.dart';

import '../services/auth_service.dart';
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

  @override
  void initState() {
    super.initState();
    _userName = widget.userName;
    _loadName();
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _quick('Incident'),
                          _quick('Major Loss'),
                          _quick('Injuries'),
                          _quick('Liability'),
                        ],
                      ),
                    ),
                  ],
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
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
                    children: [
                      _hubCard(
                        title: 'PROCEDURES',
                        subtitle: 'Loss prevention manual, key steps and contacts',
                        icon: Icons.menu_book_outlined,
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
                        icon: Icons.flight_takeoff,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ClientPortalScreen(),
                            ),
                          );
                        },
                      ),
                      _hubCard(
                        title: 'CLAIMS',
                        subtitle: 'Report an incident and track your claims',
                        icon: Icons.assignment_outlined,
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
            size: 26,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 10,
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
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
            padding: const EdgeInsets.fromLTRB(22, 22, 16, 22),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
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
                          fontSize: 13,
                          fontFamily: 'Inter',
                          color: Colors.grey[600],
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(icon, color: ClaimsTheme.gold, size: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
