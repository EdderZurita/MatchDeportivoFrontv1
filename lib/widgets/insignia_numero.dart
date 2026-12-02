import 'package:flutter/material.dart';
import '../services/mensajes_sin_leer.dart';
import '../theme/app_theme.dart';

/// Círculo con el número de mensajes nuevos. No ocupa espacio si no hay ninguno.
class InsigniaNumero extends StatelessWidget {
  final int cantidad;
  final double tamano;

  const InsigniaNumero({super.key, required this.cantidad, this.tamano = 22});

  @override
  Widget build(BuildContext context) {
    if (cantidad <= 0) return const SizedBox.shrink();
    return Semantics(
      label: cantidad == 1 ? '1 mensaje nuevo' : '$cantidad mensajes nuevos',
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minWidth: tamano, minHeight: tamano),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: AppColors.danger,
          borderRadius: BorderRadius.circular(tamano / 2),
        ),
        alignment: Alignment.center,
        child: Text(
          cantidad > 99 ? '99+' : '$cantidad',
          style: TextStyle(
            color: Colors.white,
            fontSize: tamano * 0.55,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Pone sobre [child] la insignia con los mensajes sin leer del chat de un partido.
class InsigniaChatPartido extends StatelessWidget {
  final int actividadId;
  final Widget child;
  final double tamano;

  const InsigniaChatPartido({super.key, required this.actividadId, required this.child, this.tamano = 20});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<int, int>>(
      valueListenable: MensajesSinLeer.porActividad,
      builder: (context, _, hijo) {
        return Stack(
          clipBehavior: Clip.none,
          // passthrough: el botón conserva el tamaño que le da su contenedor.
          fit: StackFit.passthrough,
          children: [
            child,
            Positioned(top: -8, right: -8, child: InsigniaNumero(cantidad: MensajesSinLeer.deActividad(actividadId), tamano: tamano)),
          ],
        );
      },
    );
  }
}
