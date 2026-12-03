import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/horario_actividad.dart';

/// Inicio, Término y Duración de un partido como tres píldoras del mismo
/// tamaño y color que las de deporte, nivel y cupos de la tarjeta.
/// Sin hora de término guardada: "Término sin definir" y no muestra duración.
class HorarioCuadros extends StatelessWidget {
  const HorarioCuadros({super.key, required this.actividad, this.apagado = false});

  final dynamic actividad;

  /// Partidos pasados: texto en gris.
  final bool apagado;

  @override
  Widget build(BuildContext context) {
    final inicio = horaInicioActividad(actividad);
    if (inicio.isEmpty) return const SizedBox.shrink();
    final termino = horaTerminoActividad(actividad);
    final duracion = duracionActividad(actividad);
    final sinTermino = termino.isEmpty;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _pildora('Inicio $inicio'),
        _pildora(sinTermino ? 'Término sin definir' : 'Término $termino', tenue: sinTermino),
        if (!sinTermino && duracion.isNotEmpty) _pildora(duracion, icono: Icons.timer_outlined),
      ],
    );
  }

  Widget _pildora(String texto, {bool tenue = false, IconData? icono}) {
    final color = (apagado || tenue) ? AppColors.muted : AppColors.ink;
    return Container(
      padding: EdgeInsets.fromLTRB(icono != null ? 6 : 9, 3, 9, 3),
      decoration: BoxDecoration(color: const Color(0xFFF0F2EE), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[Icon(icono, size: 14, color: color), const SizedBox(width: 3)],
          Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}
