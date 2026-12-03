import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Carga con tarjetas fantasma en vez de una rueda: muestra la forma de lo que viene.
/// Si tarda más de 5 segundos explica que el servidor puede estar despertando.
class EsqueletoLista extends StatefulWidget {
  final int cantidad;
  const EsqueletoLista({super.key, this.cantidad = 5});

  @override
  State<EsqueletoLista> createState() => _EsqueletoListaState();
}

class _EsqueletoListaState extends State<EsqueletoLista> with SingleTickerProviderStateMixin {
  late final AnimationController _pulso = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  Timer? _aviso;
  bool _mostrarAviso = false;

  @override
  void initState() {
    super.initState();
    _aviso = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _mostrarAviso = true);
    });
  }

  @override
  void dispose() {
    _aviso?.cancel();
    _pulso.dispose();
    super.dispose();
  }

  Widget _barra(double ancho, double alto) => Container(
        width: ancho,
        height: alto,
        decoration: BoxDecoration(
          color: const Color(0xFFE3E8E1),
          borderRadius: BorderRadius.circular(6),
        ),
      );

  Widget _tarjeta() => Container(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFE3E8E1),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _barra(160, 14),
                  const SizedBox(height: 8),
                  _barra(double.infinity, 12),
                  const SizedBox(height: 6),
                  _barra(110, 12),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Cargando',
      child: Column(
        children: [
          if (_mostrarAviso)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: Column(
                children: [
                  const Text(
                    'Conectando…',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.ink, fontSize: AppText.cuerpo, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Espera un momento, ya casi estamos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: AppText.cuerpo),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: const LinearProgressIndicator(
                      minHeight: 4,
                      color: AppColors.primary,
                      backgroundColor: AppColors.primarySoft,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ExcludeSemantics(
              child: FadeTransition(
                opacity: Tween<double>(begin: 0.45, end: 1).animate(_pulso),
                child: ListView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(top: 8),
                  children: List.generate(widget.cantidad, (_) => _tarjeta()),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pantalla sin datos: dice qué pasa, para qué sirve la zona y ofrece un camino.
class EstadoVacio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String? mensaje;
  final String? textoAccion;
  final VoidCallback? onAccion;

  const EstadoVacio({
    super.key,
    required this.icono,
    required this.titulo,
    this.mensaje,
    this.textoAccion,
    this.onAccion,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 56, color: AppColors.primaryBorder),
            const SizedBox(height: 12),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.cuerpoGrande),
            ),
            if (mensaje != null) ...[
              const SizedBox(height: 6),
              Text(
                mensaje!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: AppText.cuerpo),
              ),
            ],
            if (textoAccion != null && onAccion != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(onPressed: onAccion, child: Text(textoAccion!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Fallo al cargar (sin conexión, servidor caído): lo dice en pantalla y deja reintentar.
/// No se confunde con un vacío: aquí no sabemos si hay datos o no.
class EstadoError extends StatelessWidget {
  final String titulo;
  final String mensaje;
  final VoidCallback onReintentar;

  const EstadoError({
    super.key,
    this.titulo = 'No pudimos cargar esto',
    this.mensaje = 'Revisa tu conexión. Si el servidor estaba dormido, puede tardar hasta un minuto en despertar.',
    required this.onReintentar,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 56, color: AppColors.primaryBorder),
            const SizedBox(height: 12),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.cuerpoGrande),
            ),
            const SizedBox(height: 6),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: AppText.cuerpo),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
