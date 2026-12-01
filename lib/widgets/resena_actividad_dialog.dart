import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';

class ResenaActividadDialog extends StatefulWidget {
  final int actividadId;
  final String tituloActividad;

  const ResenaActividadDialog({
    super.key,
    required this.actividadId,
    required this.tituloActividad,
  });

  @override
  State<ResenaActividadDialog> createState() => _ResenaActividadDialogState();
}

class _ResenaActividadDialogState extends State<ResenaActividadDialog> {
  int _puntuacion = 5;
  final TextEditingController _comentarioCtrl = TextEditingController();
  bool _enviando = false;

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final comentario = _comentarioCtrl.text.trim();
    if (comentario.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor, escribe un comentario sobre el partido o recinto.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _enviando = true);

    final res = await ApiService.crearResenaActividad(
      actividadId: widget.actividadId,
      puntuacion: _puntuacion,
      comentario: comentario,
    );

    if (!mounted) return;
    setState(() => _enviando = false);

    final bool exito = res['exito'] == true;
    final String mensaje = res['data']?['detail'] ??
        res['error']?.toString() ??
        (exito ? '¡Reseña registrada con éxito!' : 'No se pudo enviar la reseña. Inténtalo de nuevo.');

    Navigator.pop(context, exito);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: exito ? AppColors.primary : AppColors.danger,
      ),
    );
  }

  static const List<String> _etiquetasEstrellas = [
    'Mala experiencia',
    'Regular',
    'Bien',
    'Muy bien',
    'Excelente',
  ];

  Widget _estrellasSelector(int valorActual, ValueChanged<int> alElegir) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) {
              final valor = i + 1;
              return IconButton(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                isSelected: valor <= valorActual,
                tooltip: '$valor de 5 estrellas',
                icon: Icon(
                  Icons.star_rounded,
                  color: valor <= valorActual ? AppColors.premium : AppColors.fieldBorder,
                  size: 38,
                ),
                onPressed: () => alElegir(valor),
              );
            }),
          ),
        ),
        Text(
          _etiquetasEstrellas[valorActual - 1],
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.primaryDark,
          ),
        ),
      ],
    );
  }

  InputDecoration _decoracionCampo({String? etiqueta, required String sugerencia}) {
    OutlineInputBorder borde(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: etiqueta,
      hintText: sugerencia,
      filled: true,
      fillColor: AppColors.surface,
      border: borde(AppColors.line),
      enabledBorder: borde(AppColors.line),
      focusedBorder: borde(AppColors.primary, 2),
    );
  }

  Widget _boton({required String texto, required VoidCallback? onPressed, bool lleno = false, bool cargando = false}) {
    const forma = StadiumBorder();
    final contenido = cargando
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
          )
        : Text(texto);
    const estiloTexto = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    if (lleno) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: forma,
          textStyle: estiloTexto,
        ),
        child: contenido,
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.line),
        minimumSize: const Size(0, 48),
        shape: forma,
        textStyle: estiloTexto,
      ),
      child: contenido,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      contentPadding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Evaluar partido',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(height: 4),
            Text(
              widget.tituloActividad,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            const Text(
              '¿Cómo estuvo el partido, la organización y el recinto?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            _estrellasSelector(_puntuacion, (v) => setState(() => _puntuacion = v)),
            const SizedBox(height: 12),
            TextField(
              controller: _comentarioCtrl,
              maxLines: 3,
              maxLength: 500,
              decoration: _decoracionCampo(
                etiqueta: 'Comentario general',
                sugerencia: 'Ej: Buena cancha, puntualidad, buen ambiente...',
              ),
            ),
          ],
        ),
      ),
      actions: [
        Row(
          children: [
            Expanded(
              child: _boton(
                texto: 'Cancelar',
                onPressed: _enviando ? null : () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _boton(
                texto: 'Publicar',
                lleno: true,
                cargando: _enviando,
                onPressed: _enviando ? null : _enviar,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
