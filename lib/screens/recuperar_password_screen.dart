import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';

class RecuperarPasswordScreen extends StatefulWidget {
  const RecuperarPasswordScreen({super.key});

  @override
  State<RecuperarPasswordScreen> createState() => _RecuperarPasswordScreenState();
}

class _RecuperarPasswordScreenState extends State<RecuperarPasswordScreen> {
  final _emailCtrl = TextEditingController();
  final _codigoCtrl = TextEditingController();
  final _nuevaPasswordCtrl = TextEditingController();

  bool _codigoEnviado = false;
  bool _cargando = false;
  String? _mensaje;
  bool _esError = false;

  Future<void> _solicitarCodigo() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() {
        _mensaje = 'Por favor ingresa tu correo electrónico.';
        _esError = true;
      });
      return;
    }

    setState(() {
      _cargando = true;
      _mensaje = null;
    });

    final res = await ApiService.solicitarCodigoRecuperacion(email);

    setState(() {
      _cargando = false;
      _mensaje = res['detail'];
      _esError = !res['exito'];
      if (res['exito'] == true) {
        _codigoEnviado = true;
      }
    });
  }

  Future<void> _restablecerPassword() async {
    final codigo = _codigoCtrl.text.trim();
    final nuevaClave = _nuevaPasswordCtrl.text;

    if (codigo.length != 6) {
      setState(() {
        _mensaje = 'El código debe tener exactamente 6 dígitos.';
        _esError = true;
      });
      return;
    }

    if (nuevaClave.length < 8) {
      setState(() {
        _mensaje = 'La nueva contraseña debe tener al menos 8 caracteres.';
        _esError = true;
      });
      return;
    }

    setState(() {
      _cargando = true;
      _mensaje = null;
    });

    final res = await ApiService.restablecerPassword(
      email: _emailCtrl.text.trim(),
      codigo: codigo,
      nuevaPassword: nuevaClave,
    );

    setState(() {
      _cargando = false;
      _mensaje = res['detail'];
      _esError = !res['exito'];
    });

    if (res['exito'] == true) {
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) Navigator.pop(context); // Vuelve al Login
    }
  }

  InputDecoration _decoracion(String etiqueta, IconData icono, {String? contador}) {
    OutlineInputBorder borde(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: etiqueta,
      prefixIcon: Icon(icono),
      counterText: contador,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: borde(AppColors.fieldBorder),
      enabledBorder: borde(AppColors.fieldBorder),
      disabledBorder: borde(AppColors.line),
      focusedBorder: borde(AppColors.primary, 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar contraseña')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Image.asset(
                  'assets/icons/logo_app.png',
                  width: 56,
                  height: 56,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.lock_reset,
                    size: 48,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Te ayudamos a volver a jugar',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              !_codigoEnviado
                  ? 'Ingresa tu correo asociado para recibir un código de recuperación.'
                  : 'Ingresa el código de 6 dígitos enviado a tu correo y tu nueva contraseña.',
              style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 20),

            // Paso 1: correo
            TextFormField(
              controller: _emailCtrl,
              enabled: !_codigoEnviado,
              keyboardType: TextInputType.emailAddress,
              decoration: _decoracion('Correo electrónico', Icons.email_outlined),
            ),
            const SizedBox(height: 14),

            // Paso 2: código y nueva contraseña
            if (_codigoEnviado) ...[
              TextFormField(
                controller: _codigoCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: _decoracion('Código de 6 dígitos', Icons.pin_outlined, contador: ''),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nuevaPasswordCtrl,
                obscureText: true,
                decoration: _decoracion('Nueva contraseña (mínimo 8 caracteres)', Icons.lock_outline),
              ),
              const SizedBox(height: 20),
            ],

            FilledButton(
              onPressed: _cargando
                  ? null
                  : (!_codigoEnviado ? _solicitarCodigo : _restablecerPassword),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              child: _cargando
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : Text(!_codigoEnviado ? 'Enviar código' : 'Restablecer contraseña'),
            ),

            if (_mensaje != null) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _esError ? const Color(0xFFFBE4E2) : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _esError ? const Color(0xFFF0B8B3) : AppColors.primaryBorder,
                  ),
                ),
                child: Text(
                  _mensaje!,
                  style: TextStyle(
                    color: _esError ? AppColors.danger : AppColors.primaryDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
