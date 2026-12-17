import 'package:flutter/material.dart';

class ClaimsTheme {
  static const navy = Color(0xFF123157);
  /// Approved confirmation palette (left → right).
  static const gold = Color(0xFFB07A45);
  static const goldMid = Color(0xFF8A5A34);
  static const goldDeep = Color(0xFF5E3D24);
  static const goldTrack = Color(0xFFE8D4C6);
  static const page = Color(0xFFF4F5F7);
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

  static InputDecoration field(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey[400], fontFamily: 'Inter', fontSize: 15),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: navy, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE24C4B)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE24C4B), width: 1.4),
      ),
    );
  }
}
