import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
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

  @override
  Widget build(BuildContext context) {
    final reputacion = _perfil?['reputacion_promedio'] ?? '5.00';
    final esPremium = _perfil?['es_premium'] ?? false;
    final comuna = _perfil?['comuna'] ?? 'Sin comuna especificada';
    final deporte = _perfil?['deporte_favorito'] ?? 'No especificado';
    final nivelDisplay = _niveles[_perfil?['nivel_habilidad']] ?? 'Principiante';
    final bio = (_perfil?['biografia'] ?? '').toString().trim();

    final organizadosCount = _historial.where((h) => h['rol'] == 'ORGANIZADOR').length;
    final participadosCount = _historial.where((h) => h['rol'] == 'PARTICIPANTE').length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Perfil de ${widget.username}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline),
            tooltip: 'Mensaje directo',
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
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _cargarDatos,
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Tarjeta de Identidad y Reputación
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
                      style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.username,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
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
                            '$reputacion',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (esPremium)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.premium,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Premium',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 2. Ficha Deportiva (RF-3)
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Detalles Deportivos',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const Divider(height: 18),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Comuna: $comuna')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.sports_soccer, size: 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(child: Text('Deporte: $deporte')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.fitness_center, size: 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text('Nivel: '),
                      Chip(
                        label: Text(nivelDisplay),
                        backgroundColor: AppColors.primarySoft,
                        padding: EdgeInsets.zero,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelStyle: TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  if (bio.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text('Biografía:', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    const SizedBox(height: 2),
                    Text(bio, style: const TextStyle(fontSize: 14)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 3. Resumen de Actividad
          Row(
            children: [
              Expanded(
                child: Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: AppColors.line),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        Text(
                          '$participadosCount',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.ink),
                        ),
                        const Text('Jugados', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Card(
                  elevation: 0,
                  color: AppColors.primarySoft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: AppColors.primaryBorder),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        Text(
                          '$organizadosCount',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primaryDark),
                        ),
                        const Text('Organizados', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 4. Historial de Participación Deportiva (RF-7)
          Text(
            'Historial de Partidos (${_historial.length})',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          if (_historial.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Aún no registra participación en actividades deportivas.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            )
          else
            ..._historial.map((act) {
              final bool esOrganizador = act['rol'] == 'ORGANIZADOR';

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 5),
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.line),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(
                      esOrganizador ? Icons.campaign : Icons.sports,
                      color: esOrganizador ? AppColors.primary : AppColors.muted,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    act['titulo'] ?? 'Sin título',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${act['deporte']} • ${act['comuna']}'),
                      Text(
                        _formatearFecha(act['fecha_hora']),
                        style: TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ],
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: esOrganizador ? AppColors.primarySoft : AppColors.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: esOrganizador ? AppColors.primaryBorder : AppColors.line,
                      ),
                    ),
                    child: Text(
                      act['rol'],
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: esOrganizador ? AppColors.primaryDark : AppColors.muted,
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}