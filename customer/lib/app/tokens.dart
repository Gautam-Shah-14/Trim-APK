// Trim design tokens - copied from brand-kit/tokens.dart (TrimTheme removed; see theme.dart).
// Fonts: add Plus Jakarta Sans (family 'PlusJakartaSans') and Inter to pubspec.yaml, or swap TrimFonts for google_fonts.
import 'package:flutter/material.dart';

class TrimPalette {
  const TrimPalette({required this.amber, required this.amberDeep, required this.amberSoft, required this.onAmber, required this.onSolid, required this.ink, required this.inkMuted, required this.surface, required this.surfaceWarm, required this.surfaceRaised, required this.line, required this.lineStrong, required this.success, required this.successSoft, required this.danger, required this.dangerSoft, required this.info, required this.infoSoft, required this.focus});
  final Color amber;
  final Color amberDeep;
  final Color amberSoft;
  final Color onAmber;
  final Color onSolid;
  final Color ink;
  final Color inkMuted;
  final Color surface;
  final Color surfaceWarm;
  final Color surfaceRaised;
  final Color line;
  final Color lineStrong;
  final Color success;
  final Color successSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;
  final Color focus;

  static const light = TrimPalette(
    amber: Color(0xFFFFB808),
    amberDeep: Color(0xFF8A5F00),
    amberSoft: Color(0xFFFFF1C7),
    onAmber: Color(0xFF1A1608),
    onSolid: Color(0xFFFFFFFF),
    ink: Color(0xFF1A1608),
    inkMuted: Color(0xFF5E5640),
    surface: Color(0xFFFFFFFF),
    surfaceWarm: Color(0xFFFFF8E6),
    surfaceRaised: Color(0xFFFFFFFF),
    line: Color(0xFFE7DEC4),
    lineStrong: Color(0xFF8C8266),
    success: Color(0xFF1F7A3E),
    successSoft: Color(0xFFE6F4EA),
    danger: Color(0xFFB3261E),
    dangerSoft: Color(0xFFFCE8E6),
    info: Color(0xFF1D5FA8),
    infoSoft: Color(0xFFE4EEF9),
    focus: Color(0xFF8A5F00),
  );
  static const dark = TrimPalette(
    amber: Color(0xFFFFB808),
    amberDeep: Color(0xFFFFC93D),
    amberSoft: Color(0xFF3A2C05),
    onAmber: Color(0xFF1A1608),
    onSolid: Color(0xFF14110A),
    ink: Color(0xFFF7F1E1),
    inkMuted: Color(0xFFBDB398),
    surface: Color(0xFF14110A),
    surfaceWarm: Color(0xFF1A160C),
    surfaceRaised: Color(0xFF1F1A0F),
    line: Color(0xFF3A3322),
    lineStrong: Color(0xFF8F8566),
    success: Color(0xFF5CC783),
    successSoft: Color(0xFF12301E),
    danger: Color(0xFFFF8A80),
    dangerSoft: Color(0xFF3A1512),
    info: Color(0xFF7DB5F0),
    infoSoft: Color(0xFF102A47),
    focus: Color(0xFFFFB808),
  );
}

/// 8px grid: s1=4, s2=8, s3=12, s4=16, s5=24, s6=32, s7=48, s8=64.
class TrimSpace {
  static const double s0 = 0;
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 24;
  static const double s6 = 32;
  static const double s7 = 48;
  static const double s8 = 64;
}

class TrimRadius {
  static const double sm = 8, md = 12, lg = 16, pill = 999;
  static final BorderRadius lgAll = BorderRadius.circular(lg);
  static final BorderRadius smAll = BorderRadius.circular(sm);
  static final BorderRadius mdAll = BorderRadius.circular(md);
  static final BorderRadius pillAll = BorderRadius.circular(pill);
}

class TrimMotion {
  static const fast = Duration(milliseconds: 120);
  static const base = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 320);
  static const ease = Cubic(0.2, 0.7, 0.2, 1);
}

class TrimFonts {
  static const heading = 'PlusJakartaSans';
  static const body = 'Inter';
}

class TrimText {
  static const display = TextStyle(fontFamily: TrimFonts.heading, fontSize: 40, height: 1.200, fontWeight: FontWeight.w800);
  static const h1 = TextStyle(fontFamily: TrimFonts.heading, fontSize: 32, height: 1.250, fontWeight: FontWeight.w800);
  static const h2 = TextStyle(fontFamily: TrimFonts.heading, fontSize: 24, height: 1.333, fontWeight: FontWeight.w700);
  static const h3 = TextStyle(fontFamily: TrimFonts.heading, fontSize: 20, height: 1.400, fontWeight: FontWeight.w700);
  static const title = TextStyle(fontFamily: TrimFonts.heading, fontSize: 16, height: 1.500, fontWeight: FontWeight.w600);
  static const body = TextStyle(fontFamily: TrimFonts.body, fontSize: 16, height: 1.500, fontWeight: FontWeight.w400);
  static const bodySmall = TextStyle(fontFamily: TrimFonts.body, fontSize: 14, height: 1.429, fontWeight: FontWeight.w400);
  static const caption = TextStyle(fontFamily: TrimFonts.body, fontSize: 12, height: 1.333, fontWeight: FontWeight.w500);
  static const button = TextStyle(fontFamily: TrimFonts.heading, fontSize: 15, height: 1.333, fontWeight: FontWeight.w700);
}

