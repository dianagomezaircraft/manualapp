import 'package:flutter/material.dart';

import '../../models/claim.dart';
import '../../services/auth_service.dart';
import '../../theme/claims_theme.dart';
import 'claims_p2_nav.dart';

enum ClaimsP2Tab { report, mine, contact }

class ClaimsP2Header extends StatefulWidget {
  const ClaimsP2Header({
    super.key,
    required this.selected,
    this.showBack = false,
    this.subtitle,
  });

  final ClaimsP2Tab selected;
  final bool showBack;
  final String? subtitle;

  @override
  State<ClaimsP2Header> createState() => _ClaimsP2HeaderState();
}

class _ClaimsP2HeaderState extends State<ClaimsP2Header> {
  String _name = 'there';

  @override
  void initState() {
    super.initState();
    AuthService().getUserName().then((n) {
      if (!mounted) return;
      final first = n.trim().split(' ').first;
      if (first.isNotEmpty) setState(() => _name = first);
    });
  }

  void _go(ClaimsP2Tab tab) {
    claimsP2Go(context, widget.selected, tab);
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ClaimsTheme.navy,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (widget.showBack)
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    )
                  else
                    const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Hi $_name!',
                      style: ClaimsTheme.title.copyWith(fontSize: 26),
                    ),
                  ),
                  if (!widget.showBack)
                    Image.asset(
                      'assets/logoWhite.png',
                      height: 28,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                ],
              ),
              if (widget.subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(left: 16, bottom: 10, right: 8),
                  child: Text(
                    widget.subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontFamily: 'Inter',
                      fontSize: 13,
                    ),
                  ),
                )
              else
                const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: [
                      _tab('Report claim', ClaimsP2Tab.report),
                      _tab('My claims', ClaimsP2Tab.mine),
                      _tab('Contact', ClaimsP2Tab.contact, icon: Icons.phone_outlined),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(String label, ClaimsP2Tab tab, {IconData? icon}) {
    final on = widget.selected == tab;
    return Expanded(
      child: GestureDetector(
        onTap: () => _go(tab),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: on ? ClaimsTheme.navy : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: on ? Colors.white : ClaimsTheme.navy),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: on ? Colors.white : ClaimsTheme.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ClaimsAppBar extends StatelessWidget {
  const ClaimsAppBar({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ClaimsTheme.navy,
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: onBack ?? () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(title, style: ClaimsTheme.title.copyWith(fontSize: 20)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class StepProgressBar extends StatelessWidget {
  const StepProgressBar({
    super.key,
    required this.step,
    required this.total,
    required this.caption,
    this.title,
  });

  final int step;
  final int total;
  final String caption;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final pct = ((step / total) * 100).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption.toUpperCase(),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 11,
              letterSpacing: 0.8,
              color: ClaimsTheme.gold,
            ),
          ),
          if (title != null) ...[
            const SizedBox(height: 4),
            Text(
              title!,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w800,
                fontSize: 28,
                color: ClaimsTheme.navy,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'STEP $step OF $total',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  letterSpacing: 0.4,
                  color: Colors.grey[600],
                ),
              ),
              const Spacer(),
              Text(
                '$pct%',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: step / total,
              minHeight: 4,
              color: ClaimsTheme.gold,
              backgroundColor: ClaimsTheme.goldTrack,
            ),
          ),
        ],
      ),
    );
  }
}

class WhiteCard extends StatelessWidget {
  const WhiteCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(ClaimsTheme.cardRadius),
      ),
      child: child,
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 12),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: ClaimsTheme.navy,
          ),
          children: [
            TextSpan(text: text),
            if (required)
              const TextSpan(
                text: '*',
                style: TextStyle(color: Color(0xFFE24C4B)),
              ),
          ],
        ),
      ),
    );
  }
}

class YesNoToggle extends StatelessWidget {
  const YesNoToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.error = false,
  });

  final bool? value;
  final ValueChanged<bool> onChanged;
  final bool error;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _chip('Yes', value == true, () => onChanged(true))),
        const SizedBox(width: 10),
        Expanded(child: _chip('No', value == false, () => onChanged(false))),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? ClaimsTheme.navy : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: error && !selected
                ? const Color(0xFFE24C4B)
                : (selected ? ClaimsTheme.navy : Colors.grey.shade300),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
            color: selected
                ? Colors.white
                : (error ? const Color(0xFFE24C4B) : ClaimsTheme.navy),
          ),
        ),
      ),
    );
  }
}

class GoldButton extends StatelessWidget {
  const GoldButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward,
    this.color = ClaimsTheme.gold,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label),
            if (icon != null) ...[
              const SizedBox(width: 8),
              Icon(icon, size: 18),
            ],
          ],
        ),
      ),
    );
  }
}

class NavyButton extends StatelessWidget {
  const NavyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GoldButton(
      label: label,
      onPressed: onPressed,
      icon: icon,
      color: ClaimsTheme.navy,
    );
  }
}

class OutlineNavButton extends StatelessWidget {
  const OutlineNavButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: ClaimsTheme.navy,
          side: const BorderSide(color: ClaimsTheme.navy),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

class FormNavBar extends StatelessWidget {
  const FormNavBar({
    super.key,
    required this.onContinue,
    this.onBack,
    this.continueLabel = 'Continue',
    this.showArrow = true,
  });

  final VoidCallback onContinue;
  final VoidCallback? onBack;
  final String continueLabel;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final continueBtn = NavyButton(
      label: continueLabel,
      onPressed: onContinue,
      icon: showArrow ? Icons.arrow_forward : null,
    );
    if (onBack == null) {
      return continueBtn;
    }
    return Row(
      children: [
        Expanded(
          child: OutlineNavButton(label: 'Back', onPressed: onBack!),
        ),
        const SizedBox(width: 12),
        Expanded(flex: 2, child: continueBtn),
      ],
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFE24C4B), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "We can't continue yet",
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9B2C2C),
                  ),
                ),
                Text(
                  text,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: Color(0xFF9B2C2C),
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

class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.text,
    this.color = const Color(0xFFFFF6E5),
    this.iconColor = ClaimsTheme.gold,
    this.icon = Icons.info_outline,
  });

  final String text;
  final Color color;
  final Color iconColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                height: 1.35,
                color: ClaimsTheme.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color p2StatusColor(ClaimStatus status) {
  switch (status) {
    case ClaimStatus.open:
      return ClaimsTheme.navy;
    case ClaimStatus.inReview:
    case ClaimStatus.awaitingYou:
      return const Color(0xFFC5A04A);
    case ClaimStatus.settled:
    case ClaimStatus.closed:
      return const Color(0xFF2E9B6C);
  }
}

class P2StageBar extends StatelessWidget {
  const P2StageBar({super.key, required this.stage});

  /// 0 received, 1 under review, 2 resolved
  final int stage;

  @override
  Widget build(BuildContext context) {
    const labels = ['Received', 'Under review', 'Resolved'];
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              _dot(i <= stage),
              if (i < 2)
                Expanded(
                  child: Container(
                    height: 2,
                    color: i < stage ? ClaimsTheme.navy : const Color(0xFFD8DDE3),
                  ),
                ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: i == 0
                      ? TextAlign.left
                      : i == 2
                          ? TextAlign.right
                          : TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: i == stage ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 12,
                    color: i <= stage ? ClaimsTheme.navy : Colors.grey[500],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _dot(bool on) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? ClaimsTheme.navy : Colors.white,
        border: Border.all(
          color: on ? ClaimsTheme.navy : const Color(0xFFD8DDE3),
          width: 2,
        ),
      ),
    );
  }
}
