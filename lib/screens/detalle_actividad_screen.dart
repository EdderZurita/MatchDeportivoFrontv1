import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import '../services/actividades_api.dart';
import '../services/amistades_api.dart';
import '../widgets/aviso_limite_amigos.dart';
import '../widgets/calificar_dialog.dart';
import '../widgets/opiniones_partido.dart';
import '../widgets/resena_actividad_dialog.dart';
import 'crear_actividad_screen.dart';
import 'chat_screen.dart';
import '../widgets/insignia_numero.dart';
import 'perfil_amigo_screen.dart';
import '../utils/deporte_icono.dart';
import '../utils/texto_actividad.dart';

class DetalleActividadScreen extends StatefulWidget {
  final Map<String, dynamic> actividad;

  const DetalleActividadScreen({super.key, required this.actividad});

  @override
  State<DetalleActividadScreen> createState() => _DetalleActividadScreenState();
}

class _DetalleActividadScreenState extends State<DetalleActividadScreen> {
  late Map<String, dynamic> _actividad;
  List<dynamic> _participantes = [];
  int _vistaOrg = 0; // organizador: 0 = Jugadores, 1 = Solicitudes
  bool _cargando = true;
  bool _procesandoAccion = false;
  String? _miUsuario;
  // Relación con cada jugador (en minúsculas): 'ACEPTADA' = amigos, 'PENDIENTE' = solicitud enviada o recibida.
  final Map<String, String> _amistad = {};

  @override
  void initState() {
    super.initState();
    _actividad = widget.actividad;
    _recargarDetalles();
    _cargarAmistades();
  }

  Future<void> _cargarAmistades() async {
    final relaciones = await AmistadesApi.getRelacionesOrNull();
    final yo = (await ApiService.getUsername() ?? '').toLowerCase();
    if (!mounted || relaciones == null) return;
    setState(() {
      _amistad.clear();
      for (final r in relaciones) {
        if (r is! Map) continue;
        final de = '${r['solicitante_username'] ?? ''}'.toLowerCase();
        final para = '${r['receptor_username'] ?? ''}'.toLowerCase();
        final otro = de == yo ? para : de;
        final estado = '${r['estado'] ?? ''}';
        if (otro.isNotEmpty && (estado == 'ACEPTADA' || estado == 'PENDIENTE')) {
          _amistad[otro] = estado;
        }
      }
    });
  }

  Future<void> _recargarDetalles() async {
    setState(() => _cargando = true);
    final user = await ApiService.getUsername();
    final datosFrescos = await ActividadesApi.getDetalleActividad(_actividad['id']);
    final inscritos = await ActividadesApi.getParticipantesActividad(_actividad['id']);

    if (!mounted) return;
    setState(() {
      _miUsuario = user;
      if (datosFrescos != null) _actividad = datosFrescos;
      _participantes = inscritos;
      _cargando = false;
    });
  }

  /// Cómo se llama esta actividad según su deporte: partido, carrera o actividad.
  TextoActividad get _t =>
      textoDeActividad('${_actividad['deporte_display'] ?? _actividad['deporte'] ?? ''}');

  bool get _esOrganizador =>
      _miUsuario != null && _actividad['organizador_nombre'] == _miUsuario;

  String? get _miEstadoInscripcion {
    if (_miUsuario == null) return null;
    final miInscripcion = _participantes.firstWhere(
          (p) {
        final username = p['usuario_nombre'] ??
            (p['usuario'] is Map ? p['usuario']['username'] : null);
        return username != null &&
            username.toString().toLowerCase() == _miUsuario!.toLowerCase();
      },
      orElse: () => null,
    );
    return miInscripcion != null ? miInscripcion['estado'] : null;
  }

  bool get _estoyConfirmado => _miEstadoInscripcion == 'CONFIRMADA';
  bool get _estoyPendiente => _miEstadoInscripcion == 'PENDIENTE';
  bool get _fuiExpulsado => _miEstadoInscripcion == 'EXPULSADA';

  bool get _puedeChatear => _esOrganizador || _estoyConfirmado;

  void _abrirChat() {
    if (_miUsuario == null || _miUsuario!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Debes iniciar sesión para ingresar al chat.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          titulo: '${_actividad['titulo'] ?? 'Partido'}',
          subtitulo: _subtituloChat(),
          deporte: '${_actividad['deporte_display'] ?? _actividad['deporte'] ?? ''}',
          miUsername: _miUsuario!,
          actividadId: _actividad['id'],
        ),
      ),
    );
  }

  String _subtituloChat() {
    final f = DateTime.tryParse('${_actividad['fecha_hora']}')?.toLocal();
    final n = _participantes.where((p) => p['estado'] == 'CONFIRMADA').length;
    final jugadores = n == 1 ? '1 jugador' : '$n jugadores';
    if (f == null) return jugadores;
    final hoy = DateTime.now();
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    final d = DateTime(f.year, f.month, f.day);
    final hh = f.hour.toString().padLeft(2, '0');
    final mm = f.minute.toString().padLeft(2, '0');
    final dia = d == h
        ? 'Hoy'
        : (d == h.add(const Duration(days: 1)) ? 'Mañana' : '${f.day}/${f.month}');
    return '$dia $hh:$mm · $jugadores';
  }

  void _abrirPerfilUsuario({required int usuarioId, required String username}) {
    if (username.toLowerCase() == (_miUsuario ?? '').toLowerCase()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este es tu propio perfil deportivo.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    if (usuarioId <= 0) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PerfilAmigoScreen(
          usuarioId: usuarioId,
          username: username,
          miUsername: _miUsuario ?? '',
        ),
      ),
    );
  }

  /// Icono según la relación: agregar, solicitud pendiente o ya son amigos.
  Widget _botonAmistad(String username) {
    final estado = _amistad[username.toLowerCase()];
    if (estado == 'ACEPTADA') {
      return const IconButton(
        icon: Icon(Icons.how_to_reg, color: AppColors.primary),
        tooltip: 'Ya son amigos',
        onPressed: null,
      );
    }
    if (estado == 'PENDIENTE') {
      return const IconButton(
        icon: Icon(Icons.hourglass_top, color: AppColors.muted),
        tooltip: 'Solicitud pendiente',
        onPressed: null,
      );
    }
    return IconButton(
      icon: const Icon(Icons.person_add_alt_1, color: AppColors.primary),
      tooltip: 'Agregar como amigo',
      onPressed: () => _agregarAmigo(username),
    );
  }

  /// Después del partido: manda solicitud de amistad a alguien con quien jugaste.
  Future<void> _agregarAmigo(String username) async {
    final res = await AmistadesApi.enviarSolicitudAmistad(username);
    if (!mounted) return;
    if (res['codigo'] == 'limite_amigos') {
      await mostrarAvisoLimiteAmigos(context);
      return;
    }
    final bool exito = res['exito'] == true;
    if (exito) setState(() => _amistad[username.toLowerCase()] = 'PENDIENTE');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${res['detail']}'),
        backgroundColor: exito ? AppColors.primary : AppColors.danger,
      ),
    );
  }

  Future<void> _abrirDialogoCalificacion({required int usuarioId, required String username}) async {
    final calificado = await showDialog<bool>(
      context: context,
      builder: (_) => CalificarJugadorDialog(
        actividadId: _actividad['id'],
        usuarioId: usuarioId,
        username: username,
      ),
    );
    if (calificado == true) {
      _recargarDetalles();
    }
  }

  // RF-27: Apertura y validación previa de reseña general
  Future<void> _abrirDialogoResenaActividad() async {
    final res = await ActividadesApi.getMiResenaActividad(_actividad['id']);
    if (!mounted) return;

    if (res['existe'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ya enviaste tu reseña general para este encuentro.'),
          backgroundColor: AppColors.muted,
        ),
      );
      return;
    }

    final evaluado = await showDialog<bool>(
      context: context,
      builder: (_) => ResenaActividadDialog(
        actividadId: _actividad['id'],
        tituloActividad: _actividad['titulo'] ?? 'Sin título',
        deporte: '${_actividad['deporte_display'] ?? _actividad['deporte'] ?? ''}',
      ),
    );

    if (evaluado == true) {
      _recargarDetalles();
    }
  }

  Future<void> _inscribirme() async {
    setState(() => _procesandoAccion = true);
    final res = await ActividadesApi.inscribirseActividad(_actividad['id']);
    setState(() => _procesandoAccion = false);

    if (!mounted) return;
    // Si salió bien, el estado queda a la vista abajo ("Tu solicitud fue enviada...");
    // repetirlo en una barra era el mismo mensaje dos veces. Solo se avisan los errores.
    if (res['exito']) {
      _recargarDetalles();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['detail']),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _abandonar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar solicitud / abandonar?'),
        content: Text('Liberarás tu lugar en ${_t.este} ${_t.nombre}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    setState(() => _procesandoAccion = true);
    final res = await ActividadesApi.abandonarActividad(_actividad['id']);
    setState(() => _procesandoAccion = false);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['detail']),
        backgroundColor: res['exito'] ? AppColors.warning : AppColors.danger,
      ),
    );
    if (res['exito']) _recargarDetalles();
  }

  Future<void> _moderarParticipante(int usuarioId, String nombre, String nuevoEstado) async {
    String accionTexto = 'actualizar a este participante';
    if (nuevoEstado == 'CONFIRMADA') accionTexto = 'aceptar a $nombre en ${_t.el} ${_t.nombre}';
    if (nuevoEstado == 'RECHAZADA') accionTexto = 'rechazar la solicitud de $nombre';
    if (nuevoEstado == 'EXPULSADA') accionTexto = 'expulsar a $nombre ${_t.del} ${_t.nombre}';

    final bool? confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmar acción'),
        content: Text('¿Estás seguro de que deseas $accionTexto?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: nuevoEstado == 'CONFIRMADA' ? AppColors.primary : AppColors.danger,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    setState(() => _procesandoAccion = true);
    final exito = await ActividadesApi.gestionarParticipante(_actividad['id'], usuarioId, nuevoEstado);
    setState(() => _procesandoAccion = false);

    if (!mounted) return;
    if (exito) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (nuevoEstado) {
            'CONFIRMADA' => 'Participante confirmado.',
            'RECHAZADA' => 'Solicitud rechazada.',
            'EXPULSADA' => 'Participante expulsado ${_t.del} ${_t.nombre}.',
            _ => 'Participante actualizado.',
          }),
          backgroundColor: nuevoEstado == 'CONFIRMADA' ? AppColors.primary : AppColors.warning,
        ),
      );
      _recargarDetalles();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.ultimoError ?? 'No se pudo actualizar al participante.'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  (int, String) _idNombre(dynamic p) {
    final int uId = (p['usuario'] is int)
        ? p['usuario']
        : (p['usuario'] is Map ? p['usuario']['id'] : int.tryParse(p['usuario'].toString()) ?? 0);
    final String nombre = p['usuario_nombre'] ??
        (p['usuario'] is Map ? p['usuario']['username'] : 'Jugador');
    return (uId, nombre);
  }

  static const List<String> _meses = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];

  Widget _selectorOrganizador(int jugadores, int solicitudes) {
    Widget item(int i, String texto) {
      final sel = _vistaOrg == i;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _vistaOrg = i),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? AppColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              texto,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: sel ? Colors.white : AppColors.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          item(0, 'Jugadores ($jugadores)'),
          item(1, 'Solicitudes ($solicitudes)'),
        ],
      ),
    );
  }

  List<Widget> _listaSolicitudes(List<dynamic> pendientes) {
    if (pendientes.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Center(
            child: Text(
              'No tienes solicitudes pendientes.',
              style: TextStyle(color: AppColors.muted, fontSize: 16),
            ),
          ),
        ),
      ];
    }

    return [
      const Text(
        'Toca al jugador para revisar su perfil e historial antes de decidir.',
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      const SizedBox(height: 8),
      ...pendientes.map((p) {
        final (uId, nombre) = _idNombre(p);
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _abrirPerfilUsuario(usuarioId: uId, username: nombre),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      nombre.isNotEmpty ? nombre[0].toUpperCase() : 'J',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nombre,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: AppText.cuerpoGrande),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Quiere unirse ${_t.al} ${_t.nombre}',
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    children: [
                      FilledButton(
                        onPressed: () => _moderarParticipante(uId, nombre, 'CONFIRMADA'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          minimumSize: const Size(92, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: const Text('Aceptar'),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: () => _moderarParticipante(uId, nombre, 'RECHAZADA'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.line),
                          shape: const StadiumBorder(),
                          minimumSize: const Size(92, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: const Text('Rechazar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    ];
  }

  Widget _contenedorBarra(Widget hijo) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: hijo,
        ),
      ),
    );
  }

  Widget _botonChat() {
    return SizedBox(
      width: 52,
      height: 52,
      child: InsigniaChatPartido(
        actividadId: _actividad['id'],
        tamano: 22,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            side: const BorderSide(color: AppColors.primary),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _abrirChat,
          child: const Icon(Icons.chat_bubble_outline, color: AppColors.primary),
        ),
      ),
    );
  }

  /// Barra fija inferior con la acción principal según el estado del usuario.
  Widget? _barraAcciones({
    required bool esPasada,
    required String estado,
    required int cuposLibres,
    required List<dynamic> confirmados,
    required bool yoParticipe,
  }) {
    final bool hayChat = _puedeChatear && !(esPasada && confirmados.isEmpty);
    final estiloPrincipal = ElevatedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
    final estiloPeligro = OutlinedButton.styleFrom(
      foregroundColor: AppColors.danger,
      side: const BorderSide(color: AppColors.danger),
      minimumSize: const Size.fromHeight(52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );

    if (esPasada) {
      final bool puedeEvaluar = yoParticipe && (confirmados.isNotEmpty || !_esOrganizador);
      if (!puedeEvaluar && !hayChat) return null;
      return _contenedorBarra(
        Row(
          children: [
            Expanded(
              child: puedeEvaluar
                  ? ElevatedButton(
                      style: estiloPrincipal,
                      onPressed: _abrirDialogoResenaActividad,
                      child: const Text('Evaluar el partido', style: TextStyle(fontSize: 16)),
                    )
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _abrirChat,
                      child: const Text('Ver chat', style: TextStyle(fontSize: 16)),
                    ),
            ),
            if (puedeEvaluar && hayChat) ...[
              const SizedBox(width: 10),
              _botonChat(),
            ],
          ],
        ),
      );
    }

    if (_esOrganizador) {
      if (!hayChat) return null;
      return _contenedorBarra(
        InsigniaChatPartido(
          actividadId: _actividad['id'],
          tamano: 22,
          child: ElevatedButton.icon(
            style: estiloPrincipal,
            onPressed: _abrirChat,
            icon: const Icon(Icons.forum_outlined),
            label: Text('Abrir chat ${_t.del} ${_t.nombre}', style: const TextStyle(fontSize: 16)),
          ),
        ),
      );
    }

    if (_estoyConfirmado) {
      return _contenedorBarra(
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: estiloPeligro,
                onPressed: _procesandoAccion ? null : _abandonar,
                child: Text('Salir ${_t.del} ${_t.nombre}', style: const TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(width: 10),
            _botonChat(),
          ],
        ),
      );
    }

    if (_estoyPendiente) {
      return _contenedorBarra(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Tu solicitud fue enviada. Esperando aprobación del organizador.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppText.cuerpo, color: AppColors.warning),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: estiloPeligro,
              onPressed: _procesandoAccion ? null : _abandonar,
              child: const Text('Cancelar solicitud de cupo', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      );
    }

    if (_fuiExpulsado) {
      return _contenedorBarra(
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFBE4E2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Fuiste retirado ${_t.del} ${_t.nombre} por el organizador.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (estado == 'ABIERTA' && cuposLibres > 0) {
      return _contenedorBarra(
        ElevatedButton(
          style: estiloPrincipal,
          onPressed: _procesandoAccion ? null : _inscribirme,
          child: Text('Solicitar unirme ${_t.al} ${_t.nombre}', style: const TextStyle(fontSize: 16)),
        ),
      );
    }

    return _contenedorBarra(
      ElevatedButton(
        style: estiloPrincipal,
        onPressed: null,
        child: Text(estado == 'LLENA' ? 'Cupos agotados' : '${_t.nombreMayus} ${_t.terminado}', style: const TextStyle(fontSize: 16)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fecha = DateTime.tryParse(_actividad['fecha_hora'] ?? '') ?? DateTime.now();
    final cuposLibres = _actividad['cupos_disponibles'] ?? 0;
    final cuposTotales = _actividad['cupos_totales'] ?? 0;
    final estado = _actividad['estado'] ?? 'ABIERTA';

    final esPasada = fecha.isBefore(DateTime.now()) || estado == 'FINALIZADA';

    final int organizadorId = (_actividad['organizador'] is int)
        ? _actividad['organizador']
        : int.tryParse(_actividad['organizador']?.toString() ?? '') ?? 0;
    final String organizadorNombre = _actividad['organizador_nombre'] ?? 'Anónimo';

    final confirmados = _participantes.where((p) => p['estado'] == 'CONFIRMADA').toList();
    final pendientes = _participantes.where((p) => p['estado'] == 'PENDIENTE').toList();
    final bool yoParticipe = _esOrganizador || _estoyConfirmado;
    final int cuposLibresN = int.tryParse('$cuposLibres') ?? 0;
    final int cuposTotalesN = int.tryParse('$cuposTotales') ?? 0;
    // El organizador ocupa un cupo: cuenta como jugador del partido.
    final int ocupadosN = confirmados.length + 1;
    final bool mostrarGestion = confirmados.isNotEmpty &&
        ((esPasada && yoParticipe) || (_esOrganizador && !esPasada));
    final Color colorCabecera = esPasada ? const Color(0xFF37474F) : AppColors.primaryDark;
    final String deporteTxt = '${_actividad['deporte_display'] ?? _actividad['deporte'] ?? 'Deporte'}';
    final String nivelTxt = {
      'PRINCIPIANTE': 'Principiante',
      'INTERMEDIO': 'Intermedio',
      'AVANZADO': 'Avanzado',
    }['${_actividad['nivel_esperado'] ?? ''}'] ?? '';
    final String etiquetaEstado = esPasada
        ? 'Terminó el ${fecha.day} ${_meses[fecha.month - 1]}'
        : estado == 'ABIERTA'
            ? 'Abierta · $cuposLibresN ${cuposLibresN == 1 ? 'cupo' : 'cupos'}'
            : estado == 'LLENA'
                ? 'Llena'
                : '$estado';

    return Scaffold(
      appBar: AppBar(
        title: const SizedBox.shrink(),
        backgroundColor: colorCabecera,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_esOrganizador && !esPasada)
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: 'Editar ${_t.nombre}',
              onPressed: () async {
                final editado = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CrearActividadScreen(actividadExistente: _actividad),
                  ),
                );
                if (editado == true) _recargarDetalles();
              },
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
            onPressed: _recargarDetalles,
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
        padding: EdgeInsets.zero,
        children: [
          // Cabecera con lo que se decide primero: qué, cuándo y dónde
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            decoration: BoxDecoration(
              color: colorCabecera,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: IconoDeporte(deporte: deporteTxt, size: 36),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _t.nombreMayus,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        height: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: esPasada
                            ? Colors.white
                            : estado == 'ABIERTA'
                                ? AppColors.lime
                                : estado == 'LLENA'
                                    ? const Color(0xFFFFF1CC)
                                    : const Color(0xFFFBE4E2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        etiquetaEstado,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: esPasada
                              ? const Color(0xFF37474F)
                              : estado == 'ABIERTA'
                                  ? AppColors.primaryDark
                                  : estado == 'LLENA'
                                      ? AppColors.warning
                                      : AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  (nivelTxt.isEmpty ? deporteTxt : '$deporteTxt · $nivelTxt').toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.lime,
                    fontSize: 12,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _actividad['titulo'] ?? '',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: AppText.titulo,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.calendar_month, size: 18, color: Colors.white70),
                    const SizedBox(width: 6),
                    Text(
                      '${fecha.day}/${fecha.month} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')} hrs',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.place, size: 18, color: Colors.white70),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${_actividad['direccion']}, ${_actividad['comuna']}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          if ('${_actividad['descripcion'] ?? ''}'.trim().isNotEmpty) ...[
            Text(
              '${_actividad['descripcion']}',
              style: const TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
          ],

          // Organizador, con opción de calificar si ya concluyó el partido
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _abrirPerfilUsuario(
              usuarioId: organizadorId,
              username: organizadorNombre,
            ),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      organizadorNombre.isNotEmpty ? organizadorNombre[0].toUpperCase() : 'O',
                      style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: organizadorNombre,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                        children: const [
                          TextSpan(
                            text: ' organiza',
                            style: TextStyle(fontWeight: FontWeight.w400, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (esPasada && !_esOrganizador && _estoyConfirmado && organizadorId > 0)
                    IconButton(
                      icon: const Icon(Icons.star_rate, color: AppColors.premium),
                      tooltip: 'Calificar organizador',
                      onPressed: () => _abrirDialogoCalificacion(
                        usuarioId: organizadorId,
                        username: organizadorNombre,
                      ),
                    ),
                  const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          if (esPasada) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_available, color: AppColors.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      confirmados.isEmpty
                          ? '${_t.esteMayus} ${_t.nombre} ya terminó.'
                          : '${_t.nombreMayus} ${_t.concluido}. Califica a tus compañeros más abajo.',
                      style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 4. ORGANIZADOR: pestañas Jugadores / Solicitudes
          if (_esOrganizador && !esPasada) ...[
            _selectorOrganizador(ocupadosN, pendientes.length),
            const SizedBox(height: 14),
          ],
          if (_esOrganizador && !esPasada && _vistaOrg == 1)
            ..._listaSolicitudes(pendientes)
          else ...[
          // 5. JUGADORES: avatares (con cupos libres vacíos) y, si hay acciones, la lista
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Jugadores',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                esPasada ? 'Jugaron $ocupadosN' : '$ocupadosN de $cuposTotalesN',
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
              ),
            ],
          ),
          if (!esPasada && cuposTotalesN > 0) ...[
            const SizedBox(height: 8),
            Semantics(
              label: '$ocupadosN de $cuposTotalesN cupos ocupados',
              child: ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (ocupadosN / cuposTotalesN).clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: AppColors.line,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (esPasada && confirmados.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.line),
              ),
              child: Text(
                'Nadie se inscribió en ${_t.este} ${_t.nombre}. Calificar no está disponible.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _abrirPerfilUsuario(usuarioId: organizadorId, username: organizadorNombre),
                  child: Tooltip(
                    message: '$organizadorNombre · organizador',
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.lime),
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primaryDark,
                        child: Text(
                          organizadorNombre.isNotEmpty ? organizadorNombre[0].toUpperCase() : 'O',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
                ...confirmados.map((p) {
                  final (uId, nombre) = _idNombre(p);
                  return InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _abrirPerfilUsuario(usuarioId: uId, username: nombre),
                    child: Tooltip(
                      message: nombre,
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          nombre.isNotEmpty ? nombre[0].toUpperCase() : 'J',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  );
                }),
                if (!esPasada)
                  ...List.generate(
                    cuposLibresN.clamp(0, 20),
                    (_) => Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primaryBorder, width: 1.6),
                      ),
                    ),
                  ),
              ],
            ),
          if (mostrarGestion) ...[
            const SizedBox(height: 18),
            Text(
              esPasada ? 'Calificar jugadores' : 'Gestionar jugadores',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              esPasada
                  ? 'Toca la estrella para calificar a tus compañeros de juego, o el icono de persona para agregarlos como amigos'
                  : 'Toca a un jugador para ver su perfil e historial deportivo',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
          ],

          if (mostrarGestion)
            Card(
              margin: const EdgeInsets.symmetric(vertical: 4),
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: AppColors.line),
              ),
              child: ListTile(
                onTap: () => _abrirPerfilUsuario(usuarioId: organizadorId, username: organizadorNombre),
                leading: CircleAvatar(
                  backgroundColor: AppColors.primaryDark,
                  child: Text(
                    organizadorNombre.isNotEmpty ? organizadorNombre[0].toUpperCase() : 'O',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        _esOrganizador ? '$organizadorNombre (tú)' : organizadorNombre,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'ORGANIZADOR',
                        style: TextStyle(fontSize: AppText.etiqueta, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (mostrarGestion)
            ...confirmados.map((p) {
              final int uId = (p['usuario'] is int)
                  ? p['usuario']
                  : (p['usuario'] is Map ? p['usuario']['id'] : int.tryParse(p['usuario'].toString()) ?? 0);
              final String nombre = p['usuario_nombre'] ??
                  (p['usuario'] is Map ? p['usuario']['username'] : 'Jugador');
              final bool soyYo = nombre.toLowerCase() == (_miUsuario ?? '').toLowerCase();

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppColors.line),
                ),
                child: ListTile(
                  onTap: () => _abrirPerfilUsuario(usuarioId: uId, username: nombre),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(nombre.isNotEmpty ? nombre[0].toUpperCase() : 'J'),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          nombre,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (soyYo) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Tú',
                            style: TextStyle(
                              fontSize: AppText.etiqueta,
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  subtitle: const Text('Confirmado'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (esPasada && !soyYo && yoParticipe)
                        _botonAmistad(nombre),
                      if (esPasada && !soyYo && yoParticipe)
                        IconButton(
                          icon: const Icon(Icons.star_rate, color: AppColors.premium),
                          tooltip: 'Calificar jugador',
                          onPressed: () => _abrirDialogoCalificacion(
                            usuarioId: uId,
                            username: nombre,
                          ),
                        ),
                      if (_esOrganizador && !esPasada && !soyYo)
                        TextButton(
                          onPressed: () => _moderarParticipante(uId, nombre, 'EXPULSADA'),
                          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                          child: const Text('Expulsar'),
                        ),
                      const Icon(Icons.chevron_right, color: AppColors.muted),
                    ],
                  ),
                ),
              );
            }),
          ],
          if (esPasada) ...[
            const SizedBox(height: 22),
            OpinionesPartido(
              actividadId: _actividad['id'] as int,
              total: int.tryParse('${_actividad['resenas_total'] ?? ''}'),
              promedio: double.tryParse('${_actividad['resenas_promedio'] ?? ''}'),
            ),
          ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _cargando
          ? null
          : _barraAcciones(
              esPasada: esPasada,
              estado: '$estado',
              cuposLibres: cuposLibresN,
              confirmados: confirmados,
              yoParticipe: yoParticipe,
            ),
    );
  }
}