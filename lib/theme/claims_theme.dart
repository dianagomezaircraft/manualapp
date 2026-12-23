import 'package:flutter/material.dart';

class ClaimsTheme {
  static const navy = Color(0xFF123157);
  /// Approved confirmation palette (left → right).
  static const gold = Color(0xFFB07A45);
  static const goldMid = Color(0xFF8A5A34);
  static const goldDeep = Color(0xFF5E3D24);
  static const goldTrack = Color(0xFFE8D4C6);
  static const page = Color(0xFFEEEFF1);
  /// Fondo de las pantallas de formulario en Propuesta 2.
  static const formPage = Color(0xFFE8EDF1);
  /// Texto oscuro de títulos y etiquetas en Propuesta 2.
  static const ink = Color(0xFF1D2B42);
  static const error = Color(0xFFE24C4B);
  static const cardRadius = 16.0;
  static const p2Subtitle =
      'Access the loss prevention measures and the key steps and contacts you would need in the event of a loss.';

  static const confirmationGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [gold, goldMid, goldDeep],
    stops: [0.0, 0.55, 1.0],
  );

  static const title = TextStyle(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w700,
    fontSize: 22,
    color: Colors.white,
  );

  /// Campos de Propuesta 2: solo línea inferior, sin caja.
  static InputDecoration field(String hint) {
    const line = Color(0xFF9AA0A8);
    UnderlineInputBorder under(Color c, double w) =>
        UnderlineInputBorder(borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey[400], fontFamily: 'Inter', fontSize: 16),
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 10),
      border: under(line, 1.2),
      enabledBorder: under(line, 1.2),
      focusedBorder: under(navy, 1.8),
      errorBorder: under(const Color(0xFFE24C4B), 1.6),
      focusedErrorBorder: under(const Color(0xFFE24C4B), 1.8),
    );
  }
}
