import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/horario_actividad.dart';

/// Tres cuadros del mismo tamaño con Inicio, Término y Duración de un partido.
/// Si el partido no tiene término guardado, Término dice "Sin definir" y Duración "—".
class HorarioCuadros extends StatelessWidget {
  const HorarioCuadros({super.key, required this.actividad, this.apagado = false});

  final dynamic actividad;

  /// Partidos pasados: gris en vez de negro.
  final bool apagado;

  @override
  Widget build(BuildContext context) {
    final inicio = horaInicioActividad(actividad);
    if (inicio.isEmpty) return const SizedBox.shrink();
    final termino = horaTerminoActividad(actividad);
    final duracion = duracionActividad(actividad);
    final sinTermino = termino.isEmpty;
    return Row(
      children: [
        Expanded(child: _cuadro('Inicio', inicio, oscuro: true)),
        const SizedBox(width: 6),
        Expanded(child: _cuadro('Término', sinTermino ? 'Sin definir' : termino, tenue: sinTermino)),
        const SizedBox(width: 6),
        Expanded(child: _cuadro('Duración', sinTermino || duracion.isEmpty ? '—' : duracion, tenue: sinTermino)),
      ],
    );
  }

  Widget _cuadro(String etiqueta, String valor, {bool oscuro = false, bool tenue = false}) {
    final fondo = oscuro ? (apagado ? AppColors.muted : AppColors.ink) : const Color(0xFFECEFE8);
    final colorEtiqueta = oscuro ? (apagado ? Colors.white70 : AppColors.lime) : AppColors.muted;
    final colorValor = oscuro ? Colors.white : (tenue ? AppColors.muted : AppColors.ink);
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(10)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta.toUpperCase(),
            maxLines: 1,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .4, color: colorEtiqueta, height: 1.1),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              maxLines: 1,
              style: TextStyle(fontSize: 14, fontWeight: tenue ? FontWeight.w600 : FontWeight.w700, color: colorValor, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
