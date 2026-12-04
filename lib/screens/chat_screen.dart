import 'dart:async';
import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import '../services/actividades_api.dart';
import '../services/api_service.dart';
import '../services/chat_api.dart';
import '../services/mensajes_sin_leer.dart';
import '../utils/deporte_icono.dart';

class ChatScreen extends StatefulWidget {
  final String titulo;
  final String? subtitulo;
  final String? deporte;
  final String miUsername;
  final int? actividadId;
  final int? amigoId;

  const ChatScreen({
    super.key,
    required this.titulo,
    this.subtitulo,
    this.deporte,
    required this.miUsername,
    this.actividadId,
    this.amigoId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _mensajeCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  List<dynamic> _mensajes = [];
  bool _cargandoInicial = true;
  bool _enviando = false;
  Timer? _timerPolling;

  static const List<String> _respuestasRapidas = [
    'Voy en camino',
    'Llego en 10 min',
    '¿Quién lleva balón?',
    'Gracias',
  ];

  // Chat de un partido: cuántos mensajes sin leer había al abrir (para el separador) y
  // dónde va ese separador en la lista.
  int _nuevosAlAbrir = 0;
  int? _indiceNuevos;

  // Chat de un partido: se cierra (solo lectura) al cancelar la actividad o 24 horas después
  // del partido. Mientras no sepamos, se trata como abierto: el servidor decide al enviar.
  bool _chatAbierto = true;
  bool _actividadCancelada = false;
  DateTime? _cierraEn;
  DateTime? _inicioPartido;

  @override
  void initState() {
    super.initState();
    final id = widget.actividadId;
    if (id != null) {
      _nuevosAlAbrir = MensajesSinLeer.deActividad(id);
      MensajesSinLeer.marcarLeidosActividadLocal(id);
    }
    _cargarMensajes(esPrimeraVez: true);
    _cargarEstadoDelChat();

    // Polling: consulta mensajes nuevos cada 3 segundos
    _timerPolling = Timer.periodic(const Duration(seconds: 3), (_) {
      _cargarMensajes(esPrimeraVez: false);
    });
  }

  @override
  void dispose() {
    _timerPolling?.cancel();
    _mensajeCtrl.dispose();
    _scrollCtrl.dispose();
    if (widget.actividadId != null) MensajesSinLeer.actualizar();
    super.dispose();
  }

  Future<void> _cargarEstadoDelChat() async {
    final id = widget.actividadId;
    if (id == null) return;
    final act = await ActividadesApi.getDetalleActividad(id);
    if (!mounted || act == null) return;
    setState(() {
      _chatAbierto = act['chat_abierto'] != false;
      _actividadCancelada = '${act['estado'] ?? ''}'.toUpperCase() == 'CANCELADA';
      _cierraEn = DateTime.tryParse('${act['chat_cierra_en'] ?? ''}')?.toLocal();
      _inicioPartido = DateTime.tryParse('${act['fecha_hora'] ?? ''}')?.toLocal();
    });
  }

  /// El chat de un partido sigue escribible solo si el servidor lo dijo y la ventana no venció.
  bool get _puedeEscribir {
    if (widget.actividadId == null) return true;
    if (!_chatAbierto) return false;
    final cierra = _cierraEn;
    return cierra == null || DateTime.now().isBefore(cierra);
  }

  String _cuandoCierra(DateTime fecha) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final dia = DateTime(fecha.year, fecha.month, fecha.day);
    final hora = '${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
    final diferencia = dia.difference(hoy).inDays;
    if (diferencia <= 0) return 'hoy a las $hora';
    if (diferencia == 1) return 'mañana a las $hora';
    return 'el ${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')} a las $hora';
  }

  Widget _aviso({required bool cerrado, required String titulo, required String texto}) {
    final Color fondo = cerrado ? const Color(0xFFECEFE8) : const Color(0xFFFFF8E1);
    final Color borde = cerrado ? const Color(0xFFD5DAD2) : const Color(0xFFF2C94C);
    final Color color = cerrado ? const Color(0xFF3F4F45) : const Color(0xFF6B5A1E);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borde),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(cerrado ? Icons.lock_outline : Icons.schedule, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
                const SizedBox(height: 2),
                Text(texto, style: TextStyle(fontSize: 13.5, height: 1.3, color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _avisoDelChat() {
    if (widget.actividadId == null) return null;
    if (!_puedeEscribir) {
      return _aviso(
        cerrado: true,
        titulo: _actividadCancelada ? 'Actividad cancelada' : 'Chat cerrado',
        texto: _actividadCancelada
            ? 'El chat quedó en solo lectura. Puedes consultar lo que se escribió, pero no enviar mensajes nuevos.'
            : 'Puedes leer el historial, pero ya no se pueden enviar mensajes. Para seguir hablando, agrega a las personas como amigos.',
      );
    }
    final cierra = _cierraEn;
    final inicio = _inicioPartido;
    if (cierra != null && inicio != null && DateTime.now().isAfter(inicio)) {
      return _aviso(
        cerrado: false,
        titulo: 'El partido ya pasó',
        texto: 'Puedes escribir ${_cuandoCierra(cierra)}. Después el chat quedará solo de lectura.',
      );
    }
    return null;
  }

  Future<void> _cargarMensajes({bool esPrimeraVez = false}) async {
    final data = await ChatApi.getMensajes(
      actividadId: widget.actividadId,
      amigoId: widget.amigoId,
    );

    if (!mounted) return;

    final int cantidadPrevia = _mensajes.length;

    setState(() {
      _mensajes = data;
      if (esPrimeraVez) {
        _cargandoInicial = false;
        _indiceNuevos = _buscarIndiceNuevos();
      }
    });

    // Baja automáticamente el scroll si llegaron mensajes nuevos
    if (data.length > cantidadPrevia) {
      _bajarScroll();
    }
  }

  /// Posición del primer mensaje sin leer: se cuentan, desde el final, los mensajes de otras
  /// personas hasta llegar a los que el servidor dijo que faltaban.
  int? _buscarIndiceNuevos() {
    if (_nuevosAlAbrir <= 0) return null;
    var faltan = _nuevosAlAbrir;
    for (var i = _mensajes.length - 1; i >= 0; i--) {
      final emisor = '${_mensajes[i]['emisor_username'] ?? ''}'.toLowerCase();
      if (emisor == widget.miUsername.toLowerCase()) continue;
      faltan--;
      if (faltan == 0) return i;
    }
    return null;
  }

  Widget _separadorNuevos() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Expanded(child: Divider(color: AppColors.primaryBorder)),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: AppColors.lime, borderRadius: BorderRadius.circular(20)),
            child: Text(
              _nuevosAlAbrir == 1 ? '1 mensaje nuevo' : '$_nuevosAlAbrir mensajes nuevos',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
            ),
          ),
          const Expanded(child: Divider(color: AppColors.primaryBorder)),
        ],
      ),
    );
  }

  void _bajarScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _enviar() async {
    final texto = _mensajeCtrl.text.trim();
    if (texto.isEmpty || _enviando || !_puedeEscribir) return;

    setState(() => _enviando = true);
    _mensajeCtrl.clear();

    final exito = await ChatApi.enviarMensaje(
      actividadId: widget.actividadId,
      amigoId: widget.amigoId,
      contenido: texto,
    );

    if (mounted) {
      setState(() => _enviando = false);
      if (exito) {
        await _cargarMensajes();
        _bajarScroll();
      } else {
        // Si el servidor cerró el chat mientras escribías, se actualiza el aviso.
        _cargarEstadoDelChat();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ApiService.ultimoError ?? 'No se pudo enviar el mensaje.'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 68,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            if (widget.deporte != null) ...[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(child: IconoDeporte(deporte: widget.deporte, size: 32)),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  if (widget.subtitulo != null && widget.subtitulo!.isNotEmpty)
                    Text(
                      widget.subtitulo!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.primaryBorder),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _cargandoInicial
                ? const Center(child: CircularProgressIndicator())
                : _mensajes.isEmpty
                ? Center(
              child: Text(
                'No hay mensajes aún.\n¡Sé el primero en escribir!',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            )
                : ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _mensajes.length,
              itemBuilder: (context, index) {
                final msg = _mensajes[index];
                final emisor = msg['emisor_username'] ?? '';
                final bool esMio = emisor.toLowerCase() == widget.miUsername.toLowerCase();
                final contenido = msg['contenido'] ?? '';
                final f = DateTime.tryParse('${msg['fecha_envio']}')?.toLocal();
                final hora = f == null
                    ? ''
                    : '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';

                final burbuja = Align(
                  alignment: esMio ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.75,
                    ),
                    decoration: BoxDecoration(
                      color: esMio ? AppColors.primary : AppColors.line,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(18),
                        topRight: const Radius.circular(18),
                        bottomLeft: Radius.circular(esMio ? 18 : 4),
                        bottomRight: Radius.circular(esMio ? 4 : 18),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment:
                      esMio ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        if (!esMio && widget.actividadId != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              emisor,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        Text(
                          contenido,
                          style: TextStyle(
                            color: esMio ? Colors.white : AppColors.ink,
                            fontSize: 16,
                          ),
                        ),
                        if (hora.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              hora,
                              style: TextStyle(
                                fontSize: 12,
                                color: esMio ? Colors.white70 : AppColors.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
                if (index != _indiceNuevos) return burbuja;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_separadorNuevos(), burbuja],
                );
              },
            ),
          ),
          if (widget.actividadId != null && _puedeEscribir)
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                itemCount: _respuestasRapidas.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final r = _respuestasRapidas[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() {
                      _mensajeCtrl.text = r;
                      _mensajeCtrl.selection = TextSelection.collapsed(offset: r.length);
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.primaryBorder),
                      ),
                      child: Text(
                        r,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ?_avisoDelChat(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 2),
            child: Text(
              'Los mensajes pueden ser revisados por moderación si hay un reporte.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, height: 1.3, color: AppColors.muted),
            ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                border: const Border(top: BorderSide(color: AppColors.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _mensajeCtrl,
                      enabled: _puedeEscribir,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: _puedeEscribir ? 'Escribe un mensaje...' : 'Chat cerrado',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        filled: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                      onSubmitted: (_) => _enviar(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Material(
                    color: _puedeEscribir ? AppColors.primary : const Color(0xFFC9D0C7),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: (_enviando || !_puedeEscribir) ? null : _enviar,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: _enviando
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.send, color: Colors.white, size: 22),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}