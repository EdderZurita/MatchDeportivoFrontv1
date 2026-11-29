import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Ruta del ícono pixel art de cada deporte (versión recortada de los del mapa, sin margen transparente).
String rutaIconoDeporte(String? deporte) {
  final dep = (deporte ?? '').toLowerCase().trim();
  if (dep.contains('fútbol') || dep.contains('futbol') || dep.contains('soccer')) {
    return 'assets/icons/icono_futbol.png';
  } else if (dep.contains('básquet') || dep.contains('basquet') || dep.contains('basket')) {
    return 'assets/icons/icono_basquet.png';
  } else if (dep.contains('tenis') || dep.contains('tennis')) {
    return 'assets/icons/icono_tenis.png';
  } else if (dep.contains('pádel') || dep.contains('padel')) {
    return 'assets/icons/icono_padel.png';
  } else if (dep.contains('voleibol') || dep.contains('voley') || dep.contains('vóley') || dep.contains('volleyball')) {
    return 'assets/icons/icono_voleibol.png';
  } else if (dep.contains('running') || dep.contains('correr') || dep.contains('trote')) {
    return 'assets/icons/icono_running.png';
  }
  return '';
}

/// Ícono pixel art del deporte. Si el deporte no tiene ícono, muestra un genérico.
class IconoDeporte extends StatelessWidget {
  final String? deporte;
  final double size;

  const IconoDeporte({super.key, required this.deporte, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final ruta = rutaIconoDeporte(deporte);
    final generico = Icon(Icons.sports, size: size * 0.8, color: AppColors.primary);
    if (ruta.isEmpty) return SizedBox(width: size, height: size, child: generico);
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        ruta,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (context, error, stackTrace) => generico,
      ),
    );
  }
}
