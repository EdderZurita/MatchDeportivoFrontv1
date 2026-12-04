import 'package:flutter/material.dart';
import '../services/ajustes_app.dart';
import '../theme/app_theme.dart';

/// Ajustes de accesibilidad (la «tuerca» del perfil).
class AjustesScreen extends StatelessWidget {
  const AjustesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ValueListenableBuilder<double>(
        valueListenable: AjustesApp.escalaTexto,
        builder: (context, escala, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              const Text(
                'Tamaño de letra',
                style: TextStyle(fontSize: AppText.cuerpoGrande, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in AjustesApp.opcionesTamano)
                    _OpcionTamano(
                      opcion: o,
                      seleccionada: (o.escala - escala).abs() < 0.001,
                    ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                'Vista previa',
                style: TextStyle(fontSize: AppText.cuerpoGrande, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pichanga en el parque',
                      style: TextStyle(fontSize: AppText.subtitulo, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Sábado 19:00 · Providencia · 4 cupos libres',
                      style: TextStyle(fontSize: AppText.cuerpo, color: AppColors.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'El cambio se aplica al instante y se guarda en este teléfono.',
                style: TextStyle(fontSize: AppText.etiqueta, color: AppColors.muted, height: 1.4),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OpcionTamano extends StatelessWidget {
  final OpcionTamanoLetra opcion;
  final bool seleccionada;
  const _OpcionTamano({required this.opcion, required this.seleccionada});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: seleccionada,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => AjustesApp.cambiarEscala(opcion.escala),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 140),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: seleccionada ? AppColors.primarySoft : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: seleccionada ? AppColors.primary : AppColors.fieldBorder,
              width: 2,
            ),
          ),
          child: Text(
            opcion.nombre,
            style: const TextStyle(
              fontSize: AppText.cuerpo,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}
