import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/estados.dart';
import '../services/api_service.dart';
import '../services/actividades_api.dart';
import '../utils/deporte_icono.dart';
import '../utils/texto_actividad.dart';
import 'crear_actividad_screen.dart';
import 'detalle_actividad_screen.dart';
import 'chat_screen.dart';
import '../services/mensajes_sin_leer.dart';
import '../widgets/insignia_numero.dart';

class MisActividadesScreen extends StatefulWidget {
  final String? miUsername;
  final VoidCallback? onExplorar;

  const MisActividadesScreen({super.key, this.miUsername, this.onExplorar});

  @override
  State<MisActividadesScreen> createState() => _MisActividadesScreenState();
}

class _MisActividadesScreenState extends State<MisActividadesScreen> {
  List<dynamic> _organizadas = [];
  List<dynamic> _inscripciones = [];
  bool _cargando = true;
  bool _errorCarga = false;
  String? _usuarioActual;
  bool _verPasados = false;

  @override
  void initState() {
    super.initState();
    _usuarioActual = widget.miUsername;
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() {
      _cargando = true;
      _errorCarga = false;
    });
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
        ActividadesApi.getMisActividadesOrNull(),
        ActividadesApi.getMisInscripcionesOrNull(),
      ]);

      if (mounted) {
        setState(() {
          if (resultados[0] == null || resultados[1] == null) {
            _errorCarga = true;
          } else {
            _organizadas = resultados[0]!;
            _inscripciones = resultados[1]!;
          }
          _cargando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorCarga = true;
          _cargando = false;
        });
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

  Future<void> _confirmarEliminacion(int id) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar actividad?'),
        content: const Text('Esta acción cancelará la actividad.'),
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
      final exito = await ActividadesApi.eliminarActividad(id);
      if (exito) {
        _cargarTodo();
      }
    }
  }

  static const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  String _textoCuando(String? fechaStr, {required bool historica, bool cancelada = false}) {
    final f = DateTime.tryParse(fechaStr ?? '')?.toLocal();
    if (f == null) return '';
    final hoy = DateTime.now();
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    final d = DateTime(f.year, f.month, f.day);
    if (historica) return '${cancelada ? 'Era el' : 'Terminó el'} ${f.day} ${_meses[f.month - 1]}';
    if (d == h) return 'Hoy';
    if (d == h.add(const Duration(days: 1))) return 'Mañana';
    return '${f.day} ${_meses[f.month - 1]}';
  }

  String _horaDe(String? fechaStr) {
    final f = DateTime.tryParse(fechaStr ?? '')?.toLocal();
    if (f == null) return '';
    return '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _abrirChatDe(dynamic act) async {
    final usuario = await ApiService.getUsername();
    if (usuario == null || usuario.isEmpty || !mounted) return;
    final int id = act['id'] as int;
    MensajesSinLeer.marcarLeidosActividadLocal(id);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          titulo: '${act['titulo'] ?? 'Chat'}',
          deporte: '${act['deporte_display'] ?? act['deporte'] ?? ''}',
          miUsername: usuario,
          actividadId: id,
        ),
      ),
    );
    MensajesSinLeer.actualizar();
  }

  Widget _buildTarjetaActividad(dynamic act, {required bool esInscripcion}) {
    final bool historica = _esHistorica(act);
    final String deporte = '${act['deporte_display'] ?? act['deporte'] ?? 'Deporte'}';
    final String comuna = act['comuna'] ?? '';
    final int cuposDisponibles = int.tryParse('${act['cupos_disponibles'] ?? 0}') ?? 0;
    final int cuposTotales = int.tryParse('${act['cupos_totales'] ?? 0}') ?? 0;
    final int ocupados = (cuposTotales - cuposDisponibles).clamp(0, cuposTotales).toInt();
    final String? miEstado = act['mi_estado_inscripcion'];
    final String estadoAct = '${act['estado'] ?? 'ABIERTA'}';
    final bool mostrarAcciones = !esInscripcion && !historica;
    final bool mostrarEvaluar = esInscripcion && historica && miEstado == 'CONFIRMADA';
    final bool puedeChatear = !historica && (!esInscripcion || miEstado == 'CONFIRMADA');
    final cuando = _textoCuando(act['fecha_hora'], historica: historica, cancelada: estadoAct == 'CANCELADA');
    final femenino = textoDeActividad(deporte).femenino;
    final hora = _horaDe(act['fecha_hora']);

    late String estadoTxt;
    late Color estadoFondo;
    late Color estadoColor;
    if (historica) {
      estadoTxt = estadoAct == 'CANCELADA'
          ? (femenino ? 'Cancelada' : 'Cancelado')
          : (femenino ? 'Realizada' : 'Realizado');
      estadoFondo = estadoAct == 'CANCELADA' ? const Color(0xFFFBE4E2) : AppColors.line;
      estadoColor = estadoAct == 'CANCELADA' ? AppColors.danger : AppColors.muted;
    } else if (esInscripcion) {
      final conf = miEstado == 'CONFIRMADA';
      estadoTxt = conf ? 'Confirmado' : 'Pendiente';
      estadoFondo = conf ? AppColors.lime : const Color(0xFFFFF1CC);
      estadoColor = conf ? AppColors.primaryDark : AppColors.warning;
    } else {
      final llena = estadoAct == 'LLENA' || cuposDisponibles <= 0;
      estadoTxt = llena ? 'Llena' : 'Abierta';
      estadoFondo = llena ? const Color(0xFFFBE4E2) : AppColors.lime;
      estadoColor = llena ? AppColors.danger : AppColors.primaryDark;
    }

    Future<void> abrirDetalle() async {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => DetalleActividadScreen(actividad: act)),
      );
      _cargarTodo();
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: historica ? AppColors.surface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: abrirDetalle,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          act['titulo'] ?? 'Sin título',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: historica ? AppColors.muted : AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _pildora(estadoTxt, estadoFondo, estadoColor),
                      if (puedeChatear) ...[
                        const SizedBox(width: 12),
                        InsigniaChatPartido(
                          actividadId: act['id'] as int,
                          child: Tooltip(
                            message: 'Abrir chat',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _abrirChatDe(act),
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.primaryBorder),
                                ),
                                child: const Icon(Icons.chat_bubble_outline, color: AppColors.primary, size: 22),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [cuando, comuna].where((e) => e.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(5, 3, 9, 3),
                        decoration: BoxDecoration(
                          color: historica ? AppColors.line : AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconoDeporte(deporte: deporte, size: 16),
                            const SizedBox(width: 4),
                            Text(
                              deporte,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: historica ? AppColors.muted : AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _pildora(
                        historica ? (ocupados == 1 ? '1 jugó' : '$ocupados jugaron') : '$ocupados de $cuposTotales',
                        const Color(0xFFF0F2EE),
                        AppColors.ink,
                      ),
                      if (hora.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: historica ? AppColors.muted : AppColors.ink,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            hora,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (mostrarEvaluar) ...[
            const Divider(height: 1, color: AppColors.line),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: abrirDetalle,
                child: Text('Opinar sobre ${textoDeActividad(deporte).el} ${textoDeActividad(deporte).nombre}'),
              ),
            ),
          ],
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  Widget _buildVistaVacia({
    required String titulo,
    required String mensaje,
    bool mostrarBotonCrear = false,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
      children: [
        Center(
          child: Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
            child: const Center(
              child: Opacity(opacity: 0.55, child: IconoDeporte(deporte: 'Fútbol', size: 62)),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          titulo,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink),
        ),
        const SizedBox(height: 6),
        Text(
          mensaje,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.muted),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            if (widget.onExplorar != null)
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.onExplorar,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    side: const BorderSide(color: AppColors.primaryBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Explorar'),
                ),
              ),
            if (widget.onExplorar != null && mostrarBotonCrear) const SizedBox(width: 10),
            if (mostrarBotonCrear)
              Expanded(
                child: ElevatedButton(
                  onPressed: () async {
                    final creado = await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CrearActividadScreen()),
                    );
                    if (creado == true) _cargarTodo();
                  },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Crear actividad'),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // Próximos (más cercano primero) o pasados (más reciente primero)
  List<dynamic> _filtrarPorTiempo(List<dynamic> items) {
    final lista = items.where((a) => _esHistorica(a) == _verPasados).toList();
    lista.sort((a, b) {
      final fa = DateTime.tryParse('${a['fecha_hora']}') ?? DateTime.now();
      final fb = DateTime.tryParse('${b['fecha_hora']}') ?? DateTime.now();
      return _verPasados ? fb.compareTo(fa) : fa.compareTo(fb);
    });
    return lista;
  }

  Widget _chipTiempo(String texto, bool pasados) {
    final sel = _verPasados == pasados;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() => _verPasados = pasados),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: sel ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? AppColors.primary : AppColors.line),
        ),
        child: Text(
          texto,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: sel ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }

  Widget _pestanaLista(List<dynamic> origen, {required bool esInscripcion}) {
    final items = _filtrarPorTiempo(origen);
    return RefreshIndicator(
      onRefresh: _cargarTodo,
      child: items.isEmpty
          ? _buildVistaVacia(
              titulo: _verPasados
                  ? (esInscripcion ? 'Aún no tienes actividades pasadas' : 'Aún no has organizado actividades pasadas')
                  : (esInscripcion ? 'No estás inscrito en ninguna actividad' : 'Aún no has organizado ninguna actividad'),
              mensaje: _verPasados
                  ? 'Cuando termine una actividad aparecerá aquí.'
                  : (esInscripcion
                      ? 'Busca una actividad cerca de ti y solicita unirte.'
                      : 'Publica tu primera actividad y arma el equipo.'),
              mostrarBotonCrear: !esInscripcion && !_verPasados,
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 24),
              itemCount: items.length,
              itemBuilder: (context, index) =>
                  _buildTarjetaActividad(items[index], esInscripcion: esInscripcion),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sinUsuario = _usuarioActual == null || _usuarioActual!.isEmpty;
    // Mientras se confirma la sesión (justo después de iniciar sesión) solo se ve una barra de carga.
    if (sinUsuario && _cargando) {
      return Scaffold(
        appBar: AppBar(title: const Text('Actividades')),
        body: const Align(
          alignment: Alignment.topCenter,
          child: LinearProgressIndicator(minHeight: 3, color: AppColors.primary),
        ),
      );
    }
    if (sinUsuario) {
      return Scaffold(
        appBar: AppBar(title: const Text('Actividades')),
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
                const Text(
                  'Debes iniciar sesión para ver y administrar tus partidos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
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
          title: const Text('Actividades'),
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
              Tab(text: 'Organizadas (${_organizadas.length})'),
              Tab(text: 'Inscritas (${_inscripciones.length})'),
            ],
          ),
        ),
        body: _cargando
            ? const EsqueletoLista()
            : _errorCarga
                ? EstadoError(onReintentar: _cargarTodo)
                : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        _chipTiempo('Próximos', false),
                        const SizedBox(width: 8),
                        _chipTiempo('Pasados', true),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _pestanaLista(_organizadas, esInscripcion: false),
                        _pestanaLista(_inscripciones, esInscripcion: true),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
