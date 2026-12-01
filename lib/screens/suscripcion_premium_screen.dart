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
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['detail'] ?? 'No pudimos conectar con el pago. Inténtalo de nuevo.'),
          backgroundColor: AppColors.danger,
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('¿Cancelar suscripción Premium?'),
        content: Text('No se te volverá a cobrar. $detalle'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Mantener Plan'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: const StadiumBorder(),
            ),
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
        backgroundColor: res['exito'] ? AppColors.primary : AppColors.danger,
      ),
    );

    if (res['exito']) {
      _cargarEstado();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool esPremium = _infoSuscripcion?['es_premium'] == true;
    final Widget? barraInferior = _cargando ? null : _construirBarraInferior(esPremium);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Premium'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
            onPressed: _cargarEstado,
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                barraInferior == null ? 24 + MediaQuery.of(context).viewPadding.bottom : 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _construirCabecera(esPremium),
                  const SizedBox(height: 24),
                  const Text(
                    'Qué incluye',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  const _ItemBeneficio(
                    titulo: 'Partidos ilimitados',
                    subtitulo: 'Crea todos los partidos que quieras, sin tope mensual.',
                  ),
                  const _ItemBeneficio(
                    titulo: 'Filtro por reputación',
                    subtitulo: 'Encuentra partidos con anfitriones y compañeros bien calificados.',
                  ),
                  const _ItemBeneficio(
                    titulo: 'Insignia Premium',
                    subtitulo: 'Se muestra en tu perfil y en tus partidos.',
                  ),
                  if (_cancelada) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F2EE),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline, color: Color(0xFF37474F)),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Ya cancelaste tu suscripción: no se te volverá a cobrar. '
                              'Cuando termine tu período podrás suscribirte de nuevo.',
                              style: TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: barraInferior,
    );
  }

  Widget _construirCabecera(bool esPremium) {
    final String etiqueta = _cancelada
        ? 'PREMIUM CANCELADO'
        : esPremium ? 'PREMIUM ACTIVO' : 'PLAN GRATUITO';
    final String titulo = _cancelada && _diasRestantes != null
        ? 'Te quedan ${_textoDias(_diasRestantes!)}'
        : esPremium ? 'Acceso ilimitado' : 'Organiza sin límites';
    final String detalle = _cancelada && _vencimiento != null
        ? 'Tu suscripción no se renovará. Mantienes todos los beneficios hasta el ${_fechaLarga(_vencimiento!)}.'
        : esPremium
            ? 'Tu suscripción se encuentra al día mediante Flow.'
            : 'Tu plan actual: Gratuito';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _cancelada ? const Color(0xFF37474F) : AppColors.primaryDark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.premium,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.workspace_premium, color: AppColors.ink),
              ),
              const SizedBox(width: 10),
              Text(
                etiqueta,
                style: const TextStyle(
                  color: AppColors.lime,
                  fontSize: 12,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            titulo,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detalle,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  /// Barra fija inferior: suscribirse (plan gratuito) o cancelar (plan activo).
  /// Si la suscripción ya fue cancelada no se muestra nada.
  Widget? _construirBarraInferior(bool esPremium) {
    if (_cancelada) return null;

    final Widget contenido;
    if (!esPremium) {
      contenido = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mensual',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Cancelas cuando quieras',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Text.rich(
                TextSpan(
                  text: '\$4.990',
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  children: const [
                    TextSpan(
                      text: ' /mes',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _procesando ? null : _iniciarPagoFlow,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder(),
            ),
            child: _procesando
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      ),
                      SizedBox(width: 12),
                      Text('Conectando con Flow...', style: TextStyle(fontSize: 16)),
                    ],
                  )
                : const Text('Suscribirme por \$4.990', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pago seguro con Flow. No guardamos tu tarjeta.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
    } else {
      contenido = OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.danger,
          side: const BorderSide(color: AppColors.danger),
          minimumSize: const Size.fromHeight(48),
          shape: const StadiumBorder(),
        ),
        onPressed: _procesando ? null : _confirmarCancelacion,
        child: const Text(
          'Cancelar suscripción Premium',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
          child: contenido,
        ),
      ),
    );
  }
}

class _ItemBeneficio extends StatelessWidget {
  final String titulo;
  final String subtitulo;

  const _ItemBeneficio({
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
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check, color: AppColors.primary, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text(subtitulo, style: const TextStyle(color: AppColors.muted, fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
