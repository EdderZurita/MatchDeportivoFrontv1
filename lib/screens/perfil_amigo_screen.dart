import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/perfil_opciones.dart';
import '../services/api_service.dart';
import '../utils/deporte_icono.dart';
import 'chat_screen.dart';

class PerfilAmigoScreen extends StatefulWidget {
  final int usuarioId;
  final String username;
  final String miUsername;

  const PerfilAmigoScreen({
    super.key,
    required this.usuarioId,
    required this.username,
    required this.miUsername,
  });

  @override
  State<PerfilAmigoScreen> createState() => _PerfilAmigoScreenState();
}

class _PerfilAmigoScreenState extends State<PerfilAmigoScreen> {
  Map<String, dynamic>? _perfil;
  List<dynamic> _historial = [];
  bool _cargando = true;

  final Map<String, String> _niveles = {
    'PRINCIPIANTE': 'Principiante',
    'INTERMEDIO': 'Intermedio',
    'AVANZADO': 'Avanzado',
  };

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    setState(() => _cargando = true);
    final resultados = await Future.wait([
      ApiService.getPerfilUsuario(widget.usuarioId),
      ApiService.getHistorialUsuario(widget.usuarioId),
    ]);

    if (!mounted) return;
    setState(() {
      _perfil = resultados[0] as Map<String, dynamic>?;
      _historial = (resultados[1] as List<dynamic>?) ?? [];
      _cargando = false;
    });
  }

  String _formatearFecha(String? fechaStr) {
    if (fechaStr == null) return '';
    final f = DateTime.tryParse(fechaStr)?.toLocal();
    if (f == null) return '';
    return '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year} a las ${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';
  }

  Widget _pildora(Widget hijo, Color fondo) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: hijo,
    );
  }

  Widget _tarjetaHistorial(dynamic act) {
    final bool esOrganizador = act['rol'] == 'ORGANIZADOR';
    final String deporte = (act['deporte'] ?? '').toString();
    final String comuna = (act['comuna'] ?? '').toString();
    final String fecha = _formatearFecha(act['fecha_hora']);
    final String detalle = [deporte, comuna].where((t) => t.isNotEmpty).join(' · ');

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: IconoDeporte(deporte: deporte, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  act['titulo'] ?? 'Sin título',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
                if (detalle.isNotEmpty)
                  Text(detalle, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                if (fecha.isNotEmpty)
                  Text(fecha, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _pildora(
            Text(
              esOrganizador ? 'Organizó' : 'Jugó',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: esOrganizador ? AppColors.primaryDark : AppColors.ink,
              ),
            ),
            esOrganizador ? AppColors.primarySoft : const Color(0xFFF0F2EE),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repNum = double.tryParse('${_perfil?['reputacion_promedio'] ?? ''}');
    final reputacion = repNum != null ? repNum.toStringAsFixed(1) : '5.0';
    final esPremium = _perfil?['es_premium'] ?? false;
    final comuna = (_perfil?['comuna'] ?? '').toString().trim();
    final deporte = (_perfil?['deporte_favorito'] ?? '').toString().trim();
    final nivelDisplay = _niveles[_perfil?['nivel_habilidad']] ?? 'Principiante';
    final bio = (_perfil?['biografia'] ?? '').toString().trim();
    final edadAmigo = _perfil?['edad'];
    final generoAmigo = generos[_perfil?['genero']];
    final orientacionAmigo = orientaciones[_perfil?['orientacion']];

    final organizadosCount = _historial.where((h) => h['rol'] == 'ORGANIZADOR').length;
    final participadosCount = _historial.where((h) => h['rol'] == 'PARTICIPANTE').length;

    return Scaffold(
      appBar: AppBar(title: Text('Perfil de ${widget.username}')),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargarDatos,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  // 1. Identidad y reputación
                  Center(
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                          child: CircleAvatar(
                            radius: 42,
                            backgroundColor: AppColors.primary,
                            child: Text(
                              widget.username.isNotEmpty ? widget.username[0].toUpperCase() : 'U',
                              style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          widget.username,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: AppColors.line),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.star, size: 16, color: AppColors.premium),
                                  const SizedBox(width: 4),
                                  Text(
                                    reputacion,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (esPremium) ...[
                              const SizedBox(width: 8),
                              _pildora(
                                const Text(
                                  'Premium',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    color: AppColors.ink,
                                  ),
                                ),
                                AppColors.premium,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 2. Ficha deportiva
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ficha deportiva',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (deporte.isNotEmpty)
                              _pildora(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconoDeporte(deporte: deporte, size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      deporte,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                                const Color(0xFFF0F2EE),
                              ),
                            _pildora(
                              Text(
                                nivelDisplay,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              AppColors.primarySoft,
                            ),
                            if (comuna.isNotEmpty)
                              _pildora(
                                Text(
                                  comuna,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const Color(0xFFF0F2EE),
                              ),
                            if (edadAmigo != null)
                              _pildora(
                                Text(
                                  '$edadAmigo años',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const Color(0xFFF0F2EE),
                              ),
                            if (generoAmigo != null)
                              _pildora(
                                Text(
                                  generoAmigo,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const Color(0xFFF0F2EE),
                              ),
                            if (orientacionAmigo != null)
                              _pildora(
                                Text(
                                  orientacionAmigo,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const Color(0xFFF0F2EE),
                              ),
                          ],
                        ),
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Text(
                            'Biografía',
                            style: TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                          const SizedBox(height: 2),
                          Text(bio, style: const TextStyle(fontSize: 14, height: 1.4)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Resumen
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$participadosCount',
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                              ),
                              const Text(
                                'Jugados',
                                style: TextStyle(fontSize: 12, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.primaryBorder),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$organizadosCount',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              const Text(
                                'Organizados',
                                style: TextStyle(fontSize: 12, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 4. Historial
                  Text(
                    'Historial de partidos (${_historial.length})',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  if (_historial.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'Aún no registra participación en actividades deportivas.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    )
                  else
                    ..._historial.map(_tarjetaHistorial),
                ],
              ),
            ),
      bottomNavigationBar: _cargando
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: FilledButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            titulo: 'Chat con ${widget.username}',
                            miUsername: widget.miUsername,
                            amigoId: widget.usuarioId,
                          ),
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('Enviar mensaje'),
                  ),
                ),
              ),
            ),
    );
  }
}
