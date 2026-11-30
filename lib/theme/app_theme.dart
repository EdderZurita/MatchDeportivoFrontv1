import 'package:flutter/material.dart';

/// Paleta de MatchDeportivo. Un solo color principal (verde); el ámbar es
/// solo para Premium y el rojo solo para errores y acciones destructivas.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF1F7A3E); // verde de marca
  static const Color primaryDark = Color(0xFF0E4A2A); // verde profundo
  static const Color primarySoft = Color(0xFFE4F3E4); // fondos suaves (antes naranja claro)
  static const Color primaryBorder = Color(0xFFB7D9C0); // bordes suaves
  static const Color warning = Color(0xFF8A5A00); // aviso (texto blanco encima: 6 a 1)
  static const Color lime = Color(0xFFC6F04A); // acento (indicadores, chips activos)
  static const Color premium = Color(0xFFFFC107); // ámbar Premium (texto oscuro encima)
  static const Color ink = Color(0xFF14201A); // texto principal
  static const Color muted = Color(0xFF5B6A60); // texto secundario (5,6 a 1 sobre blanco)
  static const Color line = Color(0xFFE3E6E1); // bordes y separadores
  static const Color fieldBorder = Color(0xFF7D8F83); // borde de campos y controles (3,4 a 1 sobre blanco)
  static const Color premiumDark = Color(0xFFBF360C); // naranja Premium para texto, iconos y botones (5,6 a 1 sobre blanco)
  static const Color surface = Color(0xFFF8FAF2); // fondo de pantallas
  static const Color danger = Color(0xFFB3261E); // errores y acciones destructivas
}

/// Escala de tamaños de letra de la app. Usar estos valores en vez de números sueltos.
class AppText {
  AppText._();

  static const double etiqueta = 12; // chips, hora, cupos
  static const double cuerpo = 14; // descripciones y campos
  static const double cuerpoGrande = 16; // texto principal y títulos de sección
  static const double subtitulo = 18; // encabezados de tarjeta
  static const double tituloPantalla = 20; // barra superior
  static const double titulo = 24; // títulos grandes y cifras
  static const double cifra = 30; // cifras destacadas
}

class AppTheme {
  AppTheme._();

  static final RoundedRectangleBorder _forma12 =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.primaryDark,
      onSecondary: Colors.white,
      tertiary: AppColors.premium,
      onTertiary: AppColors.ink,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      error: AppColors.danger,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.surface,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: _forma12,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(0, 48),
          shape: _forma12,
          side: const BorderSide(color: AppColors.primary, width: 1.5),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: const BorderSide(color: AppColors.line),
        selectedColor: AppColors.lime,
        labelStyle: const TextStyle(
          color: AppColors.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.lime,
        iconTheme: WidgetStateProperty.resolveWith((estados) {
          final activo = estados.contains(WidgetState.selected);
          return IconThemeData(color: activo ? AppColors.ink : AppColors.muted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((estados) {
          final activo = estados.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
            color: activo ? AppColors.ink : AppColors.muted,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: _forma12,
      ),
    );
  }
}
