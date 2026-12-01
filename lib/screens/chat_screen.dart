import 'dart:async';
import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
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

  @override
  void initState() {
    super.initState();
    _cargarMensajes(esPrimeraVez: true);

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
    super.dispose();
  }

  Future<void> _cargarMensajes({bool esPrimeraVez = false}) async {
    final data = await ApiService.getMensajes(
      actividadId: widget.actividadId,
      amigoId: widget.amigoId,
    );

    if (!mounted) return;

    final int cantidadPrevia = _mensajes.length;

    setState(() {
      _mensajes = data;
      if (esPrimeraVez) _cargandoInicial = false;
    });

    // Baja automáticamente el scroll si llegaron mensajes nuevos
    if (data.length > cantidadPrevia) {
      _bajarScroll();
    }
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
    if (texto.isEmpty || _enviando) return;

    setState(() => _enviando = true);
    _mensajeCtrl.clear();

    final exito = await ApiService.enviarMensaje(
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

                return Align(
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
              },
            ),
          ),
          if (widget.actividadId != null)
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
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Escribe un mensaje...',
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
                    color: AppColors.primary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _enviando ? null : _enviar,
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