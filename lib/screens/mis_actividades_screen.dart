import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import 'crear_actividad_screen.dart';
import 'detalle_actividad_screen.dart';

class MisActividadesScreen extends StatefulWidget {
  final String? miUsername;

  const MisActividadesScreen({super.key, this.miUsername});

  @override
  State<MisActividadesScreen> createState() => _MisActividadesScreenState();
}

class _MisActividadesScreenState extends State<MisActividadesScreen> {
  List<dynamic> _organizadas = [];
  List<dynamic> _inscripciones = [];
  bool _cargando = true;
  String? _usuarioActual;

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final user = await ApiService.getUsername();
      _usuarioActual = user ?? widget.miUsername;

      if (_usuarioActual == null || _usuarioActual!.isEmpty) {
        setState(() {
          _organizadas = [];
          _inscripciones = [];
          _cargando = false;
        });
        return;
      }

      final resultados = await Future.wait([
        ApiService.getMisActividades(),
        ApiService.getMisInscripciones(),
      ]);

      List<dynamic> misActividades = resultados[0];
      if (misActividades.isEmpty) {
        final todas = await ApiService.getActividades();
        misActividades = todas.where((a) {
          final orgNombre = a['organizador_nombre'] ?? a['organizador_username'] ?? '';
          return orgNombre.toString().toLowerCase() == _usuarioActual!.toLowerCase();
        }).toList();
      }

      if (mounted) {
        setState(() {
          _organizadas = misActividades;
          _inscripciones = resultados[1];
          _cargando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  bool _esHistorica(dynamic act) {
    if (act['estado'] == 'FINALIZADA' || act['estado'] == 'CANCELADA') {
      return true;
    }
    final fechaStr = act['fecha_hora'];
    if (fechaStr != null) {
      final fecha = DateTime.tryParse(fechaStr);
      if (fecha != null && fecha.isBefore(DateTime.now())) {
        return true;
      }
    }
    return false;
  }

  String _formatearFecha(String? fechaStr) {
    if (fechaStr == null) return '';
    final f = DateTime.tryParse(fechaStr)?.toLocal();
    if (f == null) return '';
    return '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year} a las ${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')} hrs';
  }

  Future<void> _confirmarEliminacion(int id) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar partido?'),
        content: const Text('Esta acción cancelará el partido.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      final exito = await ApiService.eliminarActividad(id);
      if (exito) {
        _cargarTodo();
      }
    }
  }

  Widget _buildTarjetaActividad(dynamic act, {required bool esInscripcion}) {
    final fechaFormateada = _formatearFecha(act['fecha_hora']);
    final bool historica = _esHistorica(act);
    final String deporte = act['deporte_display'] ?? act['deporte'] ?? 'Deporte';
    final String comuna = act['comuna'] ?? '';
    final int cuposDisponibles = act['cupos_disponibles'] ?? 0;
    final int cuposTotales = act['cupos_totales'] ?? 0;
    final String? miEstado = act['mi_estado_inscripcion'];
    final bool mostrarAcciones = !esInscripcion && !historica;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: historica ? AppColors.surface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DetalleActividadScreen(actividad: act),
                ),
              );
              _cargarTodo();
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: historica ? AppColors.line : AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            deporte,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: historica ? AppColors.muted : AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (historica)
                        _pildora('HISTÓRICO', AppColors.line, AppColors.muted)
                      else if (esInscripcion && miEstado != null)
                        miEstado == 'CONFIRMADA'
                            ? _pildora('Confirmado', AppColors.lime, AppColors.primaryDark)
                            : _pildora('Pendiente', const Color(0xFFFFF1CC), AppColors.warning),
                      const Spacer(),
                      if (esInscripcion)
                        const Icon(Icons.chevron_right, color: AppColors.muted),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    act['titulo'] ?? 'Sin título',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: historica ? AppColors.muted : AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.event, size: 16, color: AppColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          fechaFormateada,
                          style: const TextStyle(fontSize: 13, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.place_outlined, size: 16, color: AppColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          comuna,
                          style: const TextStyle(fontSize: 13, color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cupos libres: $cuposDisponibles de $cuposTotales',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: historica
                          ? AppColors.muted
                          : (cuposDisponibles > 0 ? AppColors.primary : AppColors.danger),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (mostrarAcciones) ...[
            const Divider(height: 1, color: AppColors.line),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    label: const Text('Editar'),
                    onPressed: () async {
                      final res = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CrearActividadScreen(actividadExistente: act),
                        ),
                      );
                      if (res == true) _cargarTodo();
                    },
                  ),
                ),
                Container(width: 1, height: 24, color: AppColors.line),
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                    icon: const Icon(Icons.delete_outline, size: 20),
                    label: const Text('Eliminar'),
                    onPressed: () => _confirmarEliminacion(act['id']),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _pildora(String texto, Color fondo, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  Widget _buildVistaVacia({required String mensaje, bool mostrarBotonCrear = false}) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 100),
        const Icon(Icons.sports_soccer_outlined, size: 64, color: AppColors.primaryBorder),
        const SizedBox(height: 16),
        Text(
          mensaje,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, color: AppColors.muted),
        ),
        if (mostrarBotonCrear) ...[
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final creado = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CrearActividadScreen()),
                );
                if (creado == true) _cargarTodo();
              },
              icon: const Icon(Icons.add),
              label: const Text('Crear Partido'),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_usuarioActual == null || _usuarioActual!.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mis Partidos')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline, size: 72, color: AppColors.primaryBorder),
                const SizedBox(height: 16),
                const Text(
                  'Sesión requerida',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Debes iniciar sesión para ver y administrar tus partidos.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mis partidos'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Recargar partidos',
              onPressed: _cargarTodo,
            ),
          ],
          bottom: TabBar(
            indicatorColor: AppColors.primary,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.muted,
            tabs: [
              Tab(
                icon: const Icon(Icons.campaign),
                text: 'Organizadas (${_organizadas.length})',
              ),
              Tab(
                icon: const Icon(Icons.sports),
                text: 'Inscrito (${_inscripciones.length})',
              ),
            ],
          ),
        ),
        body: _cargando
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
          children: [
            // Pestaña 1: Partidos Organizados por el usuario
            RefreshIndicator(
              onRefresh: _cargarTodo,
              child: _organizadas.isEmpty
                  ? _buildVistaVacia(
                mensaje: 'Aún no has organizado ningún partido.',
                mostrarBotonCrear: true,
              )
                  : ListView.builder(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
                itemCount: _organizadas.length,
                itemBuilder: (context, index) {
                  return _buildTarjetaActividad(
                    _organizadas[index],
                    esInscripcion: false,
                  );
                },
              ),
            ),

            // Pestaña 2: Partidos donde está Inscrito o Pendiente
            RefreshIndicator(
              onRefresh: _cargarTodo,
              child: _inscripciones.isEmpty
                  ? _buildVistaVacia(
                mensaje: 'No estás inscrito en ningún partido actualmente.',
              )
                  : ListView.builder(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
                itemCount: _inscripciones.length,
                itemBuilder: (context, index) {
                  return _buildTarjetaActividad(
                    _inscripciones[index],
                    esInscripcion: true,
                  );
                },
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(heroTag: 'fab_mis_actividades',
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          onPressed: () async {
            final creado = await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CrearActividadScreen()),
            );
            if (creado == true) _cargarTodo();
          },
          icon: const Icon(Icons.add),
          label: const Text('Crear Partido'),
        ),
      ),
    );
  }
}