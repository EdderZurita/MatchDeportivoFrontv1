import 'package:flutter/material.dart';

import '../services/actividades_api.dart';
import '../theme/app_theme.dart';

/// Opiniones que dejaron los jugadores de un partido ya terminado: promedio, cantidad y
/// las reseñas (primero las 3 más recientes; el resto con "Ver las N opiniones").
///
/// Los números vienen del servidor (`resenas_total`, `resenas_promedio`); si el servidor
/// aún no los entrega, se calculan con las reseñas descargadas.
class OpinionesPartido extends StatefulWidget {
  const OpinionesPartido({
    super.key,
    required this.actividadId,
    this.total,
    this.promedio,
    this.cargar,
  });

  final int actividadId;
  final int? total;
  final double? promedio;

  /// Cómo se descargan las reseñas. Por defecto, la API; las pruebas pasan la suya.
  final Future<List<dynamic>> Function(int actividadId)? cargar;

  @override
  State<OpinionesPartido> createState() => _OpinionesPartidoState();
}

class _OpinionesPartidoState extends State<OpinionesPartido> {
  static const int _visiblesAlInicio = 3;

  List<dynamic>? _resenas; // null mientras carga
  bool _verTodas = false;

  @override
  void initState() {
    super.initState();
    _descargar();
  }

  @override
  void didUpdateWidget(OpinionesPartido anterior) {
    super.didUpdateWidget(anterior);
    // Si cambió la cantidad (alguien opinó), se vuelve a descargar.
    if (anterior.total != widget.total || anterior.actividadId != widget.actividadId) {
      _descargar();
    }
  }

  Future<void> _descargar() async {
    final cargar = widget.cargar ?? ActividadesApi.getResenasActividad;
    final lista = await cargar(widget.actividadId);
    if (!mounted) return;
    setState(() => _resenas = lista);
  }

  static String _decimal(double valor) => valor.toStringAsFixed(1).replaceAll('.', ',');

  static String _fechaCorta(dynamic iso) {
    final fecha = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (fecha == null) return '';
    return '${fecha.day}/${fecha.month}/${fecha.year}';
  }

  Widget _estrellas(double valor, double tamano) {
    final llenas = valor.round().clamp(0, 5);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          5,
          (i) => Icon(
            Icons.star_rounded,
            size: tamano,
            color: i < llenas ? AppColors.premium : AppColors.fieldBorder.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }

  Widget _resumen(int total, double promedio) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: 'Promedio ${_decimal(promedio)} de 5, $total ${total == 1 ? 'opinión' : 'opiniones'}',
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Text(
              _decimal(promedio),
              style: const TextStyle(
                fontSize: AppText.cifra,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
                height: 1,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _estrellas(promedio, 20),
                  const SizedBox(height: 4),
                  Text(
                    '$total ${total == 1 ? 'opinión' : 'opiniones'} de este partido',
                    style: const TextStyle(fontSize: AppText.cuerpo, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(Map<String, dynamic> resena) {
    final nombre = '${resena['usuario_nombre'] ?? 'Jugador'}';
    final puntos = (int.tryParse('${resena['puntuacion']}') ?? 0).clamp(0, 5);
    final comentario = '${resena['comentario'] ?? ''}'.trim();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primarySoft,
                child: Text(
                  nombre.isNotEmpty ? nombre[0].toUpperCase() : 'J',
                  style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nombre, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                    Text(
                      _fechaCorta(resena['creado_en']),
                      style: const TextStyle(fontSize: AppText.etiqueta, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Semantics(
                label: '$puntos de 5 estrellas',
                child: _estrellas(puntos.toDouble(), 16),
              ),
            ],
          ),
          if (comentario.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(comentario, style: const TextStyle(fontSize: AppText.cuerpo, height: 1.4)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resenas = _resenas;
    final cuerpo = <Widget>[];

    if (resenas == null) {
      cuerpo.add(const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
      ));
    } else if (resenas.isEmpty && (widget.total ?? 0) == 0) {
      cuerpo.add(const Text(
        'Todavía no hay opiniones de este partido.',
        style: TextStyle(fontSize: AppText.cuerpo, color: AppColors.muted),
      ));
    } else {
      final puntajes = resenas.map((r) => int.tryParse('${r['puntuacion']}') ?? 0).toList();
      final calculado = puntajes.isEmpty ? 0.0 : puntajes.reduce((a, b) => a + b) / puntajes.length;
      final total = widget.total ?? resenas.length;
      final promedio = widget.promedio ?? calculado;
      final visibles = _verTodas ? resenas : resenas.take(_visiblesAlInicio).toList();

      cuerpo.add(_resumen(total, promedio));
      for (final r in visibles) {
        if (r is Map<String, dynamic>) cuerpo.add(_tarjeta(r));
      }
      if (resenas.length > _visiblesAlInicio) {
        cuerpo.add(Align(
          alignment: Alignment.center,
          child: TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => setState(() => _verTodas = !_verTodas),
            child: Text(_verTodas ? 'Ver menos' : 'Ver las ${resenas.length} opiniones'),
          ),
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Opiniones', style: TextStyle(fontSize: AppText.cuerpoGrande, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ...cuerpo,
      ],
    );
  }
}
