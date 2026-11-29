import 'dart:async';
import '../theme/app_theme.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';

class SuscripcionPremiumScreen extends StatefulWidget {
  const SuscripcionPremiumScreen({super.key});

  @override
  State<SuscripcionPremiumScreen> createState() => _SuscripcionPremiumScreenState();
}

class _SuscripcionPremiumScreenState extends State<SuscripcionPremiumScreen>
    with WidgetsBindingObserver {
  bool _cargando = true;
  bool _procesando = false;
  Map<String, dynamic>? _infoSuscripcion;
  Timer? _temporizadorVencimiento;

  static const _meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  // Cancelada = ya no se cobra, pero conserva Premium hasta el final del período pagado.
  bool get _cancelada => _infoSuscripcion?['estado'] == 'CANCELADA';

  DateTime? get _vencimiento {
    final texto = _infoSuscripcion?['fecha_vencimiento'];
    if (texto is! String) return null;
    return DateTime.tryParse(texto)?.toLocal();
  }

  int? get _diasRestantes {
    final v = _vencimiento;
    if (v == null) return null;
    final falta = v.difference(DateTime.now());
    if (falta.isNegative || falta == Duration.zero) return 0;
    return (falta.inMinutes / 1440).ceil();
  }

  String _fechaLarga(DateTime d) => '${d.day} de ${_meses[d.month - 1]} de ${d.year}';

  String _textoDias(int d) => d == 1 ? '1 día' : '$d días';

  // Si el período termina con la pantalla abierta, refresca sola para mostrar el plan gratuito.
  // (Si la app estaba en segundo plano, ya se refresca al volver: didChangeAppLifecycleState.)
  void _programarRefrescoAlVencer() {
    _temporizadorVencimiento?.cancel();
    if (!_cancelada) return;
    final v = _vencimiento;
    if (v == null) return;
    final falta = v.difference(DateTime.now());
    if (falta.isNegative || falta > const Duration(hours: 24)) return;
    _temporizadorVencimiento = Timer(falta + const Duration(seconds: 3), () {
      if (mounted) _cargarEstado();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cargarEstado();
  }

  @override
  void dispose() {
    _temporizadorVencimiento?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Al volver del navegador tras pagar en Flow, refresca automáticamente el estado
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _cargarEstado();
    }
  }

  Future<void> _cargarEstado() async {
    setState(() => _cargando = true);
    final data = await ApiService.getEstadoSuscripcion();
    if (!mounted) return;
    setState(() {
      _infoSuscripcion = data;
      _cargando = false;
    });
    _programarRefrescoAlVencer();
  }

  Future<void> _iniciarPagoFlow() async {
    setState(() => _procesando = true);
    final res = await ApiService.iniciarSuscripcionPremium();
    setState(() => _procesando = false);

    if (!mounted) return;

    if (res['exito'] == true && res['url'] != null) {
      final uri = Uri.parse(res['url']);
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo abrir el navegador para completar el pago.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['detail'] ?? 'Error al conectar con Flow.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _confirmarCancelacion() async {
    final v = _vencimiento;
    final dias = _diasRestantes;
    final detalle = (v != null && dias != null && dias > 0)
        ? 'Mantendrás Premium hasta el ${_fechaLarga(v)} (${_textoDias(dias)}).'
        : 'Mantendrás Premium hasta el final del período que ya pagaste.';
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar Suscripción Premium?'),
        content: Text('No se te volverá a cobrar. $detalle'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Mantener Plan'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar Cancelación', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    setState(() => _procesando = true);
    final res = await ApiService.cancelarSuscripcion();
    setState(() => _procesando = false);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['detail']),
        backgroundColor: res['exito'] ? Colors.green : Colors.red,
      ),
    );

    if (res['exito']) {
      _cargarEstado();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool esPremium = _infoSuscripcion?['es_premium'] == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('MatchDeportivo Premium'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _cargarEstado,
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).viewPadding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tarjeta Estado Actual
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _cancelada
                      ? [Colors.blueGrey.shade600, Colors.blueGrey.shade800]
                      : esPremium
                          ? [Colors.deepOrange.shade600, Colors.amber.shade700]
                          : [Colors.grey.shade800, Colors.grey.shade900],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: (esPremium ? Colors.deepOrange : Colors.black)
                        .withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _cancelada
                            ? 'PREMIUM CANCELADO'
                            : esPremium ? 'PLAN PREMIUM ACTIVO' : 'PLAN ESTÁNDAR (GRATUITO)',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Icon(
                        esPremium ? Icons.workspace_premium : Icons.person_outline,
                        color: Colors.amberAccent,
                        size: 28,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _cancelada && _diasRestantes != null
                        ? 'Te quedan ${_textoDias(_diasRestantes!)}'
                        : esPremium ? 'Acceso Ilimitado' : 'Mejora tu Experiencia',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _cancelada && _vencimiento != null
                        ? 'Tu suscripción no se renovará. Mantienes todos los beneficios hasta el ${_fechaLarga(_vencimiento!)}.'
                        : esPremium
                            ? 'Tu suscripción se encuentra al día mediante Flow.'
                            : 'Conéctate con más jugadores y organiza sin restricciones.',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            const Text(
              'Beneficios del Plan Premium',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),

            _ItemBeneficio(
              icono: Icons.all_inclusive,
              titulo: 'Partidos Ilimitados',
              subtitulo: 'Crea tantos partidos simultáneos como desees sin topes mensuales.',
            ),
            _ItemBeneficio(
              icono: Icons.star_half,
              titulo: 'Filtro por Reputación',
              subtitulo: 'Encuentra partidos con anfitriones y compañeros de alta calificación.',
            ),
            _ItemBeneficio(
              icono: Icons.verified,
              titulo: 'Insignia Deportiva Destacada',
              subtitulo: 'Distintivo Premium visible en tu perfil y listados de convocatorias.',
            ),
            _ItemBeneficio(
              icono: Icons.security,
              titulo: 'Pagos Seguros con Flow',
              subtitulo: 'Cobro automatizado mensual sin almacenar tarjetas en la aplicación.',
            ),

            const SizedBox(height: 28),

            if (!esPremium) ...[
              Card(
                elevation: 0,
                color: Colors.deepOrange.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.deepOrange.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Suscripción Mensual',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Renovación automática cancelable cuando quieras',
                              style: TextStyle(fontSize: 11, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        '\$4.990\nCLP/mes',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.deepOrange,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _procesando ? null : _iniciarPagoFlow,
                icon: _procesando
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
                    : const Icon(Icons.payment),
                label: Text(
                  _procesando ? 'Conectando con Flow...' : 'Suscribirme con Flow',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ] else if (_cancelada) ...[
              Card(
                elevation: 0,
                color: Colors.blueGrey.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.blueGrey.shade200),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blueGrey),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Ya cancelaste tu suscripción: no se te volverá a cobrar. '
                          'Cuando termine tu período podrás suscribirte de nuevo.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _procesando ? null : _confirmarCancelacion,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text(
                  'Cancelar Suscripción Premium',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ItemBeneficio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String subtitulo;

  const _ItemBeneficio({
    required this.icono,
    required this.titulo,
    required this.subtitulo,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Colors.deepOrange.shade100,
            child: Icon(icono, color: Colors.deepOrange, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 2),
                Text(subtitulo, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}