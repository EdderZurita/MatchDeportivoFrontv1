import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Cuadrito con la hora del partido ("14:50" o "16:52 a 18:22").
/// Tiene siempre el mismo ancho para que se vean parejos en todas las tarjetas.
class PildoraHora extends StatelessWidget {
  const PildoraHora({super.key, required this.texto, this.apagada = false});

  final String texto;

  /// Partidos pasados: gris en vez de negro.
  final bool apagada;

  static const double ancho = 112;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ancho,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: apagada ? AppColors.muted : AppColors.ink,
        borderRadius: BorderRadius.circular(6),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          texto,
          maxLines: 1,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
        ),
      ),
    );
  }
}
