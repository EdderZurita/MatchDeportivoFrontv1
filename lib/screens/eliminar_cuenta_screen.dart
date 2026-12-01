import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';

/// Eliminar la propia cuenta (exigido por Google Play y la App Store).
/// Al terminar con éxito vuelve con `true`; el que la abrió debe cerrar la sesión en pantalla.
class EliminarCuentaScreen extends StatefulWidget {
  const EliminarCuentaScreen({super.key});

  @override
  State<EliminarCuentaScreen> createState() => _EliminarCuentaScreenState();
}

class _EliminarCuentaScreenState extends State<EliminarCuentaScreen> {
  final _passwordCtrl = TextEditingController();
  bool _ocultar = true;
  bool _cargando = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<bool> _confirmar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar tu cuenta?'),
        content: const Text('Esta acción es permanente y no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _eliminar() async {
    if (_passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Escribe tu contraseña para confirmar.');
      return;
    }
    if (!await _confirmar()) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final res = await ApiService.eliminarCuenta(_passwordCtrl.text);
    if (!mounted) return;
    if (res['exito'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _cargando = false;
      _error = res['error']?.toString() ?? 'No se pudo eliminar la cuenta.';
    });
  }

  Widget _punto(String texto) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('•  '),
            Expanded(child: Text(texto)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Eliminar cuenta')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Al eliminar tu cuenta:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            _punto('Se borran tu perfil, tu foto, tus datos de contacto, tus amistades, tus bloqueos y tus mensajes privados.'),
            _punto('Se cancelan los partidos que organizas y se avisa a los inscritos.'),
            _punto('Se liberan tus cupos en los partidos a los que ibas.'),
            _punto('Si tienes Premium, se cancela la suscripción y no se te volverá a cobrar.'),
            _punto('Tus mensajes en chats de partidos y tus calificaciones y reportes se conservan sin tu nombre, para no afectar a los demás jugadores.'),
            _punto('Puedes volver a registrarte con el mismo correo, pero como una cuenta nueva.'),
            const SizedBox(height: 20),
            TextField(
              controller: _passwordCtrl,
              obscureText: _ocultar,
              enabled: !_cargando,
              decoration: InputDecoration(
                labelText: 'Tu contraseña',
                suffixIcon: IconButton(
                  tooltip: _ocultar ? 'Mostrar contraseña' : 'Ocultar contraseña',
                  icon: Icon(_ocultar ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _ocultar = !_ocultar),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _cargando ? null : _eliminar,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                minimumSize: const Size.fromHeight(48),
              ),
              child: _cargando
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Eliminar mi cuenta definitivamente'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _cargando ? null : () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}
