import 'package:flutter/material.dart';
import '../services/cuenta_api.dart';
import '../theme/app_theme.dart';

typedef EnviarCambioPassword = Future<Map<String, dynamic>> Function({required String actual, required String nueva});

/// Abre el cuadro para cambiar la contraseña. Devuelve `true` si se cambió.
/// [enviar] solo se cambia en las pruebas.
Future<bool?> mostrarCambiarPassword(BuildContext context, {EnviarCambioPassword? enviar}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => CambiarPasswordSheet(enviar: enviar ?? CuentaApi.cambiarPassword),
  );
}

class CambiarPasswordSheet extends StatefulWidget {
  final EnviarCambioPassword enviar;
  const CambiarPasswordSheet({super.key, required this.enviar});

  @override
  State<CambiarPasswordSheet> createState() => _CambiarPasswordSheetState();
}

class _CambiarPasswordSheetState extends State<CambiarPasswordSheet> {
  final _actualCtrl = TextEditingController();
  final _nuevaCtrl = TextEditingController();
  final _repetirCtrl = TextEditingController();
  bool _ocultar = true;
  bool _cargando = false;
  String? _error;

  @override
  void dispose() {
    _actualCtrl.dispose();
    _nuevaCtrl.dispose();
    _repetirCtrl.dispose();
    super.dispose();
  }

  /// Revisa lo que se puede revisar sin ir al servidor. Devuelve el aviso o null si está bien.
  String? _validar() {
    if (_actualCtrl.text.isEmpty) return 'Escribe tu contraseña actual.';
    if (_nuevaCtrl.text.length < 8) return 'La nueva contraseña debe tener al menos 8 caracteres.';
    if (_nuevaCtrl.text == _actualCtrl.text) return 'La nueva contraseña debe ser distinta de la actual.';
    if (_repetirCtrl.text != _nuevaCtrl.text) return 'Las contraseñas nuevas no coinciden.';
    return null;
  }

  Future<void> _guardar() async {
    final aviso = _validar();
    if (aviso != null) {
      setState(() => _error = aviso);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _cargando = true;
      _error = null;
    });
    final res = await widget.enviar(actual: _actualCtrl.text, nueva: _nuevaCtrl.text);
    if (!mounted) return;
    if (res['exito'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _cargando = false;
      _error = res['detail']?.toString() ?? 'No se pudo cambiar la contraseña. Inténtalo de nuevo.';
    });
  }

  Widget _campo(String etiqueta, TextEditingController ctrl, {TextInputAction accion = TextInputAction.next}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: ctrl,
        obscureText: _ocultar,
        enabled: !_cargando,
        textInputAction: accion,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: _ocultar ? 'Mostrar contraseñas' : 'Ocultar contraseñas',
            icon: Icon(_ocultar ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() => _ocultar = !_ocultar),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Cambiar contraseña', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text(
              'Por seguridad, escribe tu contraseña actual y luego la nueva.',
              style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            _campo('Contraseña actual', _actualCtrl),
            _campo('Nueva contraseña', _nuevaCtrl),
            _campo('Repite la nueva contraseña', _repetirCtrl, accion: TextInputAction.done),
            const Text(
              'Mínimo 8 caracteres. Evita claves muy comunes o solo numéricas.',
              style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.4),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  flex: 10,
                  child: OutlinedButton(
                    onPressed: _cargando ? null : () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 14,
                  child: FilledButton(
                    onPressed: _cargando ? null : _guardar,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                    ),
                    child: _cargando
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('Guardar contraseña'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
