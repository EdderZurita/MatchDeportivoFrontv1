import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/horario_actividad.dart';

/// Línea compacta con Inicio, Término y Duración de un partido: tres
/// cuadritos pequeños del mismo color, en una sola fila.
/// Si el partido no tiene término guardado, Término dice "Sin definir" y
/// Duración "—".
class HorarioCuadros extends StatelessWidget {
  const HorarioCuadros({super.key, required this.actividad, this.apagado = false});

  final dynamic actividad;

  /// Partidos pasados: valores en gris.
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
        Expanded(child: _cuadro('Inicio', inicio)),
        const SizedBox(width: 6),
        Expanded(child: _cuadro('Término', sinTermino ? 'Sin definir' : termino, tenue: sinTermino)),
        const SizedBox(width: 6),
        Expanded(child: _cuadro('Duración', sinTermino || duracion.isEmpty ? '—' : duracion, tenue: sinTermino)),
      ],
    );
  }

  Widget _cuadro(String etiqueta, String valor, {bool tenue = false}) {
    final colorValor = (apagado || tenue) ? AppColors.muted : AppColors.ink;
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: const Color(0xFFECEFE8), borderRadius: BorderRadius.circular(8)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              etiqueta.toUpperCase(),
              maxLines: 1,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: .3, color: AppColors.muted),
            ),
            const SizedBox(width: 5),
            Text(
              valor,
              maxLines: 1,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: colorValor),
            ),
          ],
        ),
      ),
    );
  }
}
