import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../config/app_config.dart';
import '../theme/app_theme.dart';
import '../widgets/estados.dart';
import '../services/api_service.dart';
import 'chat_screen.dart';
import 'perfil_amigo_screen.dart';

class AmigosScreen extends StatefulWidget {
  final String miUsername;
  const AmigosScreen({super.key, required this.miUsername});

  @override
  State<AmigosScreen> createState() => _AmigosScreenState();
}

class _AmigosScreenState extends State<AmigosScreen> {
  List<dynamic> _amigos = [];
  List<dynamic> _amigosFiltrados = [];
  List<dynamic> _solicitudesPendientes = [];
  bool _cargando = true;
  bool _errorCarga = false;
  final _busquedaLocalCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  @override
  void dispose() {
    _busquedaLocalCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarTodo() async {
    setState(() {
      _cargando = true;
      _errorCarga = false;
    });
    final amigosData = await ApiService.getMisAmigosOrNull();
    final solicitudesData = await ApiService.getSolicitudesRecibidasOrNull();

    if (mounted) {
      setState(() {
        if (amigosData == null || solicitudesData == null) {
          _errorCarga = true;
        } else {
          _amigos = amigosData;
          _amigosFiltrados = amigosData;
          _solicitudesPendientes = solicitudesData;
        }
        _cargando = false;
      });
    }
  }

  void _filtrarAmigos(String query) {
    setState(() {
      if (query.trim().isEmpty) {
        _amigosFiltrados = _amigos;
      } else {
        _amigosFiltrados = _amigos.where((amigo) {
          final username = (amigo['username'] ?? '').toString().toLowerCase();
          return username.contains(query.trim().toLowerCase());
        }).toList();
      }
    });
  }

  // --- SOLICITUDES PENDIENTES ---
  final Set<int> _respondiendo = {}; // evita doble toque mientras se procesa
  Future<void> _responderSolicitud(int solicitudId, String accion) async {
    if (!_respondiendo.add(solicitudId)) return;
    final Map<String, dynamic> res;
    try {
      res = await ApiService.responderSolicitud(solicitudId, accion);
    } finally {
      _respondiendo.remove(solicitudId);
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['detail'] ?? 'Respuesta procesada'),
        backgroundColor: res['exito'] == true ? AppColors.primary : AppColors.danger,
      ),
    );

    if (res['exito'] == true) {
      setState(() {
        _solicitudesPendientes.removeWhere((item) => item['id'] == solicitudId);
      });
      _cargarTodo();
    }
  }

  // --- INVITAR ---
  String get _mensajeInvitacion {
    final enlace = AppConfig.enlaceDescarga.trim();
    final b = StringBuffer('¡Juega conmigo en MatchDeportivo! ')
      ..write('Encuentra y organiza partidos cerca de ti.')
      ..write('\nMi usuario: ${widget.miUsername}');
    if (enlace.isNotEmpty) b.write('\nDescárgala aquí: $enlace');
    return b.toString();
  }

  Future<void> _copiarInvitacion() async {
    await Clipboard.setData(ClipboardData(text: _mensajeInvitacion));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Mensaje copiado'),
        backgroundColor: AppColors.primary,
      ),
    );
  }

  Future<void> _compartirInvitacion() async {
    await Share.share(_mensajeInvitacion);
  }

  Widget _tarjetaInvitar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primaryBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.card_giftcard, color: AppColors.primaryDark),
              SizedBox(width: 8),
              Text(
                'Invita a tus amigos',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Mándales tu usuario por WhatsApp u otra app para que te encuentren y jueguen contigo.',
            style: TextStyle(color: AppColors.muted, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copiarInvitacion,
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copiar mensaje'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.primaryBorder),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _compartirInvitacion,
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Compartir'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _avatar(String username, {double radio = 22}) {
    return CircleAvatar(
      radius: radio,
      backgroundColor: AppColors.primarySoft,
      child: Text(
        username.isNotEmpty ? username[0].toUpperCase() : 'U',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: AppColors.primaryDark,
        ),
      ),
    );
  }

  /// "★ 4.7 · Intermedio" con lo que haya disponible (el backend nuevo lo envía).
  String? _textoPerfilSolicitante(dynamic sol) {
    final partes = <String>[];
    final rep = double.tryParse('${sol['reputacion_promedio'] ?? ''}');
    if (rep != null && rep > 0) partes.add('★ ${rep.toStringAsFixed(1)}');
    final nivel = (sol['nivel_habilidad_display'] ?? '').toString().trim();
    if (nivel.isNotEmpty) partes.add(nivel);
    return partes.isEmpty ? null : partes.join(' · ');
  }

  Widget _pestanaAmigos() {
    if (_cargando) return const EsqueletoLista();
    if (_errorCarga) return EstadoError(onReintentar: _cargarTodo);

    final vacio = _amigosFiltrados.isEmpty;

    return RefreshIndicator(
      onRefresh: _cargarTodo,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              controller: _busquedaLocalCtrl,
              onChanged: _filtrarAmigos,
              decoration: InputDecoration(
                hintText: 'Buscar entre mis amigos...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _busquedaLocalCtrl.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Borrar búsqueda',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _busquedaLocalCtrl.clear();
                          _filtrarAmigos('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: AppColors.fieldBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: AppColors.fieldBorder),
                ),
                isDense: true,
              ),
            ),
          ),
          if (vacio)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Column(
                children: [
                  const Icon(Icons.group_off_outlined, size: 56, color: AppColors.primaryBorder),
                  const SizedBox(height: 12),
                  Text(
                    _amigos.isEmpty
                        ? 'Aún no tienes amigos agregados.'
                        : 'No se encontraron resultados.',
                    style: const TextStyle(color: AppColors.muted, fontSize: 16),
                  ),
                  if (_amigos.isEmpty)
                    TextButton.icon(
                      onPressed: _mostrarDialogoAgregarAmigo,
                      icon: const Icon(Icons.person_add),
                      label: const Text('Buscar y agregar uno'),
                    ),
                ],
              ),
            )
          else
            ..._amigosFiltrados.map(_tarjetaAmigo),
          _tarjetaInvitar(),
        ],
      ),
    );
  }

  Widget _tarjetaAmigo(dynamic amigo) {
    final String username = amigo['username'] ?? 'Usuario';
    final int amigoId = amigo['id'] ?? 0;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
      child: ListTile(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PerfilAmigoScreen(
                usuarioId: amigoId,
                username: username,
                miUsername: widget.miUsername,
              ),
            ),
          );
        },
        leading: _avatar(username),
        title: Text(username, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: const Text(
          'Toca para ver perfil e historial',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chat_bubble_outline, color: AppColors.primary),
              tooltip: 'Enviar mensaje directo',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      titulo: 'Chat con $username',
                      miUsername: widget.miUsername,
                      amigoId: amigoId,
                    ),
                  ),
                );
              },
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: AppColors.muted),
              tooltip: 'Opciones de amistad',
              onSelected: (opcion) {
                if (opcion == 'eliminar') {
                  _confirmarEliminarAmigo(amigoId, username);
                } else if (opcion == 'reportar') {
                  _mostrarDialogoReporte(amigoId, username);
                } else if (opcion == 'bloquear') {
                  _confirmarBloqueo(amigoId, username);
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'eliminar',
                  child: Row(
                    children: [
                      Icon(Icons.person_remove_outlined, color: AppColors.danger, size: 20),
                      SizedBox(width: 8),
                      Text('Eliminar amigo'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'reportar',
                  child: Row(
                    children: [
                      Icon(Icons.flag_outlined, color: AppColors.warning, size: 20),
                      SizedBox(width: 8),
                      Text('Reportar usuario'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'bloquear',
                  child: Row(
                    children: [
                      Icon(Icons.block, color: AppColors.danger, size: 20),
                      SizedBox(width: 8),
                      Text('Bloquear usuario', style: TextStyle(color: AppColors.danger)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pestanaSolicitudes() {
    if (_cargando) return const EsqueletoLista();
    if (_errorCarga) return EstadoError(onReintentar: _cargarTodo);

    return RefreshIndicator(
      onRefresh: _cargarTodo,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (_solicitudesPendientes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Column(
                children: [
                  Icon(Icons.mark_email_read_outlined, size: 56, color: AppColors.primaryBorder),
                  SizedBox(height: 12),
                  Text(
                    'No tienes solicitudes pendientes.',
                    style: TextStyle(color: AppColors.muted, fontSize: 16),
                  ),
                ],
              ),
            )
          else
            ..._solicitudesPendientes.map(_tarjetaSolicitud),
        ],
      ),
    );
  }

  Widget _tarjetaSolicitud(dynamic sol) {
    final String username = sol['username'] ?? 'Usuario';
    final int id = sol['id'];
    final perfil = _textoPerfilSolicitante(sol);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            _avatar(username),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    username,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (perfil != null)
                    Text(
                      perfil,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const Text(
                    'Quiere ser tu amigo',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                FilledButton(
                  onPressed: () => _responderSolicitud(id, 'ACEPTAR'),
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
                  onPressed: () => _responderSolicitud(id, 'RECHAZAR'),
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
    );
  }

  // --- AGREGAR NUEVO AMIGO ---
  void _mostrarDialogoAgregarAmigo() {
    final searchCtrl = TextEditingController();
    List<dynamic> resultados = [];
    bool buscando = false;
    String? feedback;
    final enviando = <String>{}; // evita enviar dos veces la misma solicitud

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> buscar() async {
              final q = searchCtrl.text.trim();
              if (q.isEmpty) return;

              setModalState(() {
                buscando = true;
                feedback = null;
              });

              final res = await ApiService.buscarUsuarios(q);

              setModalState(() {
                buscando = false;
                resultados = res;
                if (res.isEmpty) feedback = 'No se encontró a nadie con ese nombre.';
              });
            }

            Future<void> agregar(String targetUser) async {
              if (!enviando.add(targetUser)) return;
              final resp = await ApiService.enviarSolicitudAmistad(targetUser);
              enviando.remove(targetUser);
              setModalState(() {
                feedback = resp['detail'];
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                top: 20,
                left: 16,
                right: 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Buscar nuevos amigos',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Nickname exacto o parcial...',
                            prefixIcon: Icon(Icons.person_search),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => buscar(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: buscando ? null : buscar,
                        child: buscando
                            ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                            : const Text('Buscar'),
                      ),
                    ],
                  ),
                  if (feedback != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      feedback!,
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: resultados.length,
                      itemBuilder: (context, i) {
                        final u = resultados[i];
                        final String username = u['username'] ?? '';
                        final bool esYo = username.toLowerCase() == widget.miUsername.toLowerCase();

                        return ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(username),
                          trailing: esYo
                              ? const Chip(label: Text('Tú'))
                              : ElevatedButton(
                            onPressed: () => agregar(username),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Agregar'),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // --- ELIMINAR AMIGO ---
  Future<void> _confirmarEliminarAmigo(int amigoId, String username) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar amigo'),
        content: Text('¿Seguro que deseas eliminar a $username de tu lista de amigos?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      final res = await ApiService.eliminarAmigo(amigoId);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['detail'] ?? 'Acción realizada'),
          backgroundColor: res['exito'] == true ? AppColors.primary : AppColors.danger,
        ),
      );

      if (res['exito'] == true) {
        _cargarTodo();
      }
    }
  }

  // --- RF-20: REPORTE DE CONDUCTA O CONTENIDO INAPROPIADO ---
  void _mostrarDialogoReporte(int usuarioId, String username) {
    String motivoSeleccionado = 'CONDUCTA_ANTIDEPORTIVA';
    final descripcionCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Reportar a $username'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: motivoSeleccionado,
                  isExpanded: true, // <-- Evita el desbordamiento horizontal
                  decoration: const InputDecoration(
                    labelText: 'Motivo del reporte',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'CONDUCTA_ANTIDEPORTIVA',
                      child: Text('Conducta antideportiva', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'INASISTENCIA',
                      child: Text('Inasistencia / Ausencia', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'LENGUAJE_INAPROPIADO',
                      child: Text('Acoso o insultos', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'SPAM_FRAUDE',
                      child: Text('Spam o estafa', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem(
                      value: 'OTRO',
                      child: Text('Otro motivo', overflow: TextOverflow.ellipsis),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => motivoSeleccionado = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descripcionCtrl,
                  maxLines: 3,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    hintText: 'Describe el incidente para moderación...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final scaffoldMessenger = ScaffoldMessenger.of(context);
                final navigator = Navigator.of(ctx);
                final res = await ApiService.reportarUsuario(
                  reportadoId: usuarioId,
                  motivo: motivoSeleccionado,
                  descripcion: descripcionCtrl.text.trim(),
                );
                if (!mounted) return;
                navigator.pop();
                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text(res['detail'] ?? 'Reporte procesado'),
                    backgroundColor: res['exito'] == true ? AppColors.primary : AppColors.danger,
                  ),
                );
              },
              child: const Text('Enviar Reporte'),
            ),
          ],
        ),
      ),
    );
  }

  // --- RF-21: BLOQUEO DE USUARIO ---
  Future<void> _confirmarBloqueo(int usuarioId, String username) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Bloquear a $username?'),
        content: const Text(
          'No podrá enviarte mensajes directos, solicitudes de amistad ni compartir partidos contigo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bloquear'),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      final exito = await ApiService.bloquearUsuario(usuarioId);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(exito ? 'Usuario bloqueado exitosamente.' : ApiService.ultimoError ?? 'No se pudo bloquear a esta persona.'),
          backgroundColor: exito ? AppColors.ink : AppColors.danger,
        ),
      );

      if (exito) {
        _cargarTodo();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Amigos'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _mostrarDialogoAgregarAmigo,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('Agregar'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ],
          bottom: TabBar(
            labelColor: AppColors.primaryDark,
            unselectedLabelColor: AppColors.muted,
            indicatorColor: AppColors.primary,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            tabs: [
              Tab(text: 'Amigos (${_amigos.length})'),
              Tab(text: 'Solicitudes (${_solicitudesPendientes.length})'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _pestanaAmigos(),
            _pestanaSolicitudes(),
          ],
        ),
      ),
    );
  }
}
