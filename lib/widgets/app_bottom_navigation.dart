import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'claims/p2_svg.dart';

// Screens
import '../screens/home_hub_screen.dart';
import '../screens/search_screen.dart';
import '../screens/contact_details_screen.dart';
import '../screens/about_us_screen.dart';
import '../screens/settings_screen.dart';

class AppBottomNavigation extends StatelessWidget {
  final int selectedIndex;

  /// Línea azul bajo el logo ARTS (pantallas de Claims en Propuesta 2).
  final bool showIndicator;

  const AppBottomNavigation({
    super.key,
    required this.selectedIndex,
    this.showIndicator = false,
  });

  void _onTap(BuildContext context, int index) {
    // Home: si esta pantalla fue abierta encima de Start (p. ej. Claims
    // manual), el toque debe volver a Start; solo se ignora en Start mismo.
    final isStart = index == 0 && !Navigator.canPop(context);
    if (index == selectedIndex && (index != 0 || isStart)) return;

    switch (index) {
      case 0:
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeHubScreen()),
          (route) => false,
        );
        break;

      case 1:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SearchScreen()),
        );
        break;

      case 2:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AboutUsScreen()),
        );
        break;

      case 3:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ContactDetailsScreen()),
        );
        break;

      case 4:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _navIcon(context, 'assets/p2/logos/L03_tab_home.svg', 0),
                  _navIcon(context, 'assets/p2/logos/L04_tab_search.svg', 1),
                  _artsLogo(context, 2),
                  _navIcon(context, 'assets/p2/logos/L05_tab_contact_phone.svg', 3),
                  _navIcon(context, 'assets/p2/logos/L06_tab_settings.svg', 4),
                ],
              ),
              if (showIndicator)
                Container(
                  width: 110,
                  height: 4,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF123157),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navIcon(BuildContext context, String asset, int index) {
    final isSelected = selectedIndex == index;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _onTap(context, index),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: P2Svg(
          asset,
          size: 28,
          zoom: 2.0,
          color: isSelected ? const Color(0xFF123157) : Colors.grey,
        ),
      ),
    );
  }

  Widget _artsLogo(BuildContext context, int index) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _onTap(context, index),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: SvgPicture.asset(
          'assets/p2/logos/L02_ARTS_logo_barra_inferior.svg',
          height: 84,
        ),
      ),
    );
  }
}
