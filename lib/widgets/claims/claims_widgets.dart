import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/claim.dart';
import '../../services/auth_service.dart';
import '../../theme/claims_theme.dart';
import 'claims_p2_nav.dart';
import 'p2_svg.dart';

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
    if (widget.showBack) return _formHeader();
    return Column(
      children: [
        Stack(
          children: [
            Positioned.fill(
              bottom: 28,
              child: Container(
                decoration: const BoxDecoration(
                  color: ClaimsTheme.navy,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(28),
                    bottomRight: Radius.circular(28),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (widget.showBack)
                                IconButton(
                                  icon: const Icon(Icons.arrow_back,
                                      color: Colors.white),
                                  onPressed: () => Navigator.pop(context),
                                )
                              else
                                const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Hi $_name!',
                                  style: ClaimsTheme.title.copyWith(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (!widget.showBack)
                                SvgPicture.asset(
                                  'assets/p2/logos/L01_ARTS_logo_header_blanco.svg',
                                  height: 56,
                                ),
                            ],
                          ),
                          if (widget.subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(
                                  left: 12, top: 8, right: 4),
                              child: Text(
                                widget.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _tabsCard(),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Cabecera de formularios en Propuesta 2: franja azul plana y una sola
  /// píldora blanca con la pestaña activa resaltada en azul claro.
  Widget _formHeader() {
    return ColoredBox(
      color: ClaimsTheme.navy,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      'Hi $_name!',
                      style: ClaimsTheme.title.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    children: [
                      _pillTab('Report claim', ClaimsP2Tab.report),
                      _pillTab('My claims', ClaimsP2Tab.mine),
                      _pillTab('Contact', ClaimsP2Tab.contact),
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

  Widget _pillTab(String label, ClaimsP2Tab tab) {
    final on = widget.selected == tab;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _go(tab),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: on ? const Color(0xFFE3E9F5) : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Inter',
              fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              fontSize: 14,
              color: ClaimsTheme.ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tabsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _tab('Report claim', ClaimsP2Tab.report),
          _divider(),
          _tab('My claims', ClaimsP2Tab.mine),
          _divider(),
          _tab('Contact', ClaimsP2Tab.contact, phone: true),
        ],
      ),
    );
  }

  Widget _divider() => Container(
        width: 1,
        height: 26,
        color: const Color(0xFFE3E6EB),
      );

  Widget _tab(String label, ClaimsP2Tab tab, {bool phone = false}) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _go(tab),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: ClaimsTheme.navy,
                  ),
                ),
              ),
              if (phone) ...[
                const SizedBox(width: 6),
                const P2Svg('assets/p2/logos/L07_Contact_phone_derecha.svg',
                    size: 18, zoom: 1.9),
              ],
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
                fontSize: 30,
                color: ClaimsTheme.ink,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'STEP $step OF $total',
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  letterSpacing: 0.4,
                  color: ClaimsTheme.gold,
                ),
              ),
              const Spacer(),
              Text(
                '$pct%',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Barra segmentada como en Propuesta 2: un tramo por paso.
          Row(
            children: [
              for (var i = 1; i <= total; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= step
                          ? ClaimsTheme.gold
                          : const Color(0xFFD9DCE1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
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
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: ClaimsTheme.ink,
          ),
          children: [
            TextSpan(text: text.replaceAll('(optional)', '')),
            if (text.contains('(optional)'))
              const TextSpan(
                text: '(optional)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF6B7280),
                ),
              ),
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
  final VoidCallback? onPressed;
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
  final VoidCallback? onPressed;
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
    this.color = const Color(0xFFFDF3E0),
    this.iconColor = ClaimsTheme.gold,
    this.icon = Icons.info_outline,
    this.leftBar = false,
  });

  final String text;
  final Color color;
  final Color iconColor;
  final IconData icon;

  /// Barra de acento lateral (Propuesta 2) en lugar del borde completo.
  final bool leftBar;

  @override
  Widget build(BuildContext context) {
    // Propuesta 2: si el texto trae dos partes, la primera va en negrita.
    final nl = text.indexOf('\n');
    final head = nl > 0 ? text.substring(0, nl) : null;
    final body = nl > 0 ? text.substring(nl + 1) : text;
    final content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: leftBar ? null : BorderRadius.circular(14),
        border: leftBar ? null : Border.all(color: const Color(0xFFE2C98F)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (head != null)
                  Text(
                    head,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: ClaimsTheme.ink,
                    ),
                  ),
                Text(
                  body,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    height: 1.35,
                    color: ClaimsTheme.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (!leftBar) return content;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: iconColor),
            Expanded(child: content),
          ],
        ),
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

/// Caja con borde punteado (Propuesta 2: "Add photo" y "Attach a file").
class DashedBox extends StatelessWidget {
  const DashedBox({
    super.key,
    required this.child,
    this.color = ClaimsTheme.ink,
    this.fill,
    this.radius = 12,
  });

  final Widget child;
  final Color color;
  final Color? fill;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedPainter(color: color, radius: radius),
      child: Container(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      ),
    );
  }
}

class _DashedPainter extends CustomPainter {
  _DashedPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(radius),
      ));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPainter old) =>
      old.color != color || old.radius != radius;
}

/// Nota fuera de la tarjeta, con barra a la izquierda (Propuesta 2, Files).
class NoteBar extends StatelessWidget {
  const NoteBar({
    super.key,
    required this.text,
    this.color = const Color(0xFFFDF3E0),
    this.barColor = ClaimsTheme.gold,
    this.icon = Icons.warning_amber_rounded,
  });

  final String text;
  final Color color;
  final Color barColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: barColor),
              Expanded(
                child: Container(
                  color: color,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: barColor, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          text,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15,
                            height: 1.3,
                            color: ClaimsTheme.ink,
                          ),
                        ),
                      ),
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
}

/// Un solo botón de adjuntos: pregunta el tipo y abre galería o documentos.
/// Devuelve (esMedia, resultado) o null si se cancela.
Future<(bool, FilePickerResult)?> pickClaimAttachments(
    BuildContext context) async {
  final media = await showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Photo or video'),
            onTap: () => Navigator.pop(ctx, true),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Document'),
            onTap: () => Navigator.pop(ctx, false),
          ),
        ],
      ),
    ),
  );
  if (media == null) return null;
  final picked = await FilePicker.platform.pickFiles(
    allowMultiple: true,
    withData: true,
    type: media ? FileType.media : FileType.custom,
    allowedExtensions: media ? null : const ['pdf'],
  );
  return picked == null ? null : (media, picked);
}

/// Count field of the Injuries step: whole numbers only (no letters, signs or
/// decimals), no leading zeros, and never above [max]. The field shows what is
/// really used, so it never keeps a value such as 99999 that was cut down.
class AffectedCountFormatter extends TextInputFormatter {
  const AffectedCountFormatter({this.max = kMaxAffectedPerRole});
  final int max;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '');
    }
    final n = int.parse(digits.length > 9 ? '9' * 9 : digits);
    final text = '${n > max ? max : n}';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
