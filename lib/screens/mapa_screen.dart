import 'dart:async';

import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../theme/app_theme.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
import '../services/actividades_api.dart';
import '../utils/accion_actividad.dart';
import '../utils/deporte_icono.dart';
import '../utils/geo_utils.dart';
import '../utils/texto_actividad.dart';
import '../widgets/estados.dart';
import 'detalle_actividad_screen.dart';

class MapaScreen extends StatefulWidget {
  const MapaScreen({super.key});

  @override
  State<MapaScreen> createState() => MapaScreenState();
}

class MapaScreenState extends State<MapaScreen> {
  final MapController _mapController = MapController();
  List<dynamic> _actividades = [];
  bool _cargando = true;
  String? _error;

  LatLng? _miUbicacion;
  String? _miUsuario; // para no ofrecer "Solicitar unirme" en tus propios partidos
  bool _obteniendoGps = false;

  /// Se completa cuando termina la fase de permisos de ubicación. El registro de push
  /// la espera: Android no admite dos diálogos de permisos a la vez (ubicación y
  /// notificaciones) y uno de los dos puede quedar colgado para siempre.
  static final Completer<void> permisosListos = Completer<void>();
  static void _liberarPermisos() {
    if (!permisosListos.isCompleted) permisosListos.complete();
  }
  final LatLng _centroInicial = const LatLng(-33.4489, -70.6693); // Santiago Centro por defecto

  // Nivel de zoom dinámico en tiempo real
  double _zoomActual = 13.0;

  // Filtros rápidos sobre el mapa
  String _busqueda = '';
  String _deporteFiltro = 'TODOS';
  static const List<String> _deportesFiltro = [
    'TODOS', 'Fútbol', 'Básquetbol', 'Pádel', 'Tenis', 'Voleibol', 'Running',
  ];

  @override
  void initState() {
    super.initState();
    cargarDatos();
    _determinarPosicionInicial();
    ApiService.getUsername().then((u) {
      if (mounted) setState(() => _miUsuario = u);
    });
  }

  // Selección de icono pixel art según el deporte de la actividad
  String _obtenerRutaIcono(String? deporte) => rutaIconoDeporte(deporte);

  // 1. Manejo de Permisos y lectura de GPS
  bool _camaraCentradaEnMi = false;

  void _aviso(String texto, {String? accion, VoidCallback? alPulsar}) {
    if (!mounted) return;
    final mensajes = ScaffoldMessenger.of(context);
    mensajes.hideCurrentSnackBar();
    mensajes.showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: AppColors.ink,
        action: accion == null
            ? null
            : SnackBarAction(
                label: accion,
                textColor: AppColors.lime,
                onPressed: alPulsar ?? () {},
              ),
      ),
    );
  }

  void _moverCamara(LatLng punto, double zoom) {
    try {
      _mapController.move(punto, zoom);
    } catch (e) {
      debugPrint('Mapa: la cámara aún no está lista: $e');
    }
  }

  /// Lo llama la barra inferior al volver a la pestaña Mapa: si todavía no hay
  /// ubicación (permiso pendiente, GPS recién activado) se intenta otra vez, sin avisos.
  void reintentarUbicacion() {
    if (_miUbicacion == null && !_obteniendoGps) {
      _determinarPosicionInicial();
    }
  }

  /// Lee la ubicación. Primero usa la última conocida (instantánea) para que el mapa
  /// responda al tiro, y después afina con una lectura nueva. Al abrir el mapa no se
  /// muestran carteles; si la persona pulsa el botón de GPS (`centrarCamara`), cada
  /// falla se le explica.
  Future<void> _determinarPosicionInicial({bool centrarCamara = false}) async {
    if (_obteniendoGps) return;
    setState(() => _obteniendoGps = true);

    void falla(String texto, {String? accion, VoidCallback? alPulsar}) {
      _liberarPermisos();
      if (mounted) setState(() => _obteniendoGps = false);
      if (centrarCamara) _aviso(texto, accion: accion, alPulsar: alPulsar);
    }

    // Guarda la posición y mueve la cámara. Al botón siempre se le obedece; al abrir,
    // solo la primera vez que hay ubicación (antes el mapa se quedaba en Santiago Centro).
    void aplicar(Position pos) {
      if (!mounted) return;
      final punto = LatLng(pos.latitude, pos.longitude);
      setState(() => _miUbicacion = punto);
      if (centrarCamara || !_camaraCentradaEnMi) {
        _camaraCentradaEnMi = true;
        _moverCamara(punto, centrarCamara ? 15.0 : 14.0);
      }
    }

    try {
      debugPrint('Mapa GPS: inicio');
      if (!await Geolocator.isLocationServiceEnabled()
          .timeout(const Duration(seconds: 8))) {
        falla(
          'La ubicación del teléfono está apagada.',
          accion: 'Activar',
          alPulsar: Geolocator.openLocationSettings,
        );
        return;
      }

      var permiso = await Geolocator.checkPermission().timeout(const Duration(seconds: 8));
      debugPrint('Mapa GPS: permiso=$permiso');
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission().timeout(const Duration(seconds: 90));
        debugPrint('Mapa GPS: permiso tras pedirlo=$permiso');
      }
      if (permiso == LocationPermission.denied) {
        falla('Sin permiso de ubicación no podemos mostrarte partidos cerca de ti.');
        return;
      }
      if (permiso == LocationPermission.deniedForever) {
        falla(
          'El permiso de ubicación está bloqueado para esta app.',
          accion: 'Ajustes',
          alPulsar: Geolocator.openAppSettings,
        );
        return;
      }

      _liberarPermisos(); // permisos resueltos: ya pueden pedirse los de notificaciones

      // 1) Última ubicación conocida: instantánea (no existe en la versión web).
      Position? ultima;
      try {
        ultima = await Geolocator.getLastKnownPosition().timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Mapa GPS: sin última ubicación conocida ($e)');
      }
      debugPrint('Mapa GPS: última conocida=${ultima != null}');
      if (ultima != null) aplicar(ultima);

      // 2) Lectura nueva, solo si no había una conocida o si se pulsó el botón (afina).
      //    La primera vez el teléfono no tiene ninguna ubicación guardada y el GPS en
      //    frío tarda: se pide primero precisión baja (red/wifi, rápida) y, si no llega,
      //    se espera la primera posición del flujo hasta 45 s antes de rendirse.
      if (ultima == null || centrarCamara) {
        Position? nueva;
        try {
          nueva = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: Duration(seconds: 10),
            ),
          );
        } on TimeoutException {
          debugPrint('Mapa GPS: precisión baja sin respuesta, espero el flujo');
          try {
            nueva = await Geolocator.getPositionStream(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
            ).first.timeout(const Duration(seconds: 45));
          } on TimeoutException {
            debugPrint('Mapa GPS: sin posición tras 55 s');
          }
        }
        if (nueva != null) {
          aplicar(nueva);
        } else if (ultima == null) {
          falla('No pudimos fijar tu ubicación. Prueba al aire libre o con la ubicación en "Alta precisión".');
          return;
        }
      }

      if (mounted) setState(() => _obteniendoGps = false);
    } catch (e) {
      debugPrint('Mapa: error al leer el GPS: $e');
      falla('No se pudo leer tu ubicación. Inténtalo de nuevo.');
    }
  }

  Future<void> cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    final data = await ActividadesApi.getActividadesOrNull();

    if (!mounted) return;

    if (data != null) {
      setState(() {
        _actividades = data;
        _cargando = false;
      });
    } else {
      setState(() {
        _error = 'No se pudieron cargar las actividades.';
        _cargando = false;
      });
    }
  }

  bool _pasaFiltros(Map<String, dynamic> item) {
    if (_deporteFiltro != 'TODOS') {
      final dep = '${item['deporte_display'] ?? item['deporte'] ?? ''}'.toLowerCase();
      if (!dep.contains(_deporteFiltro.toLowerCase())) return false;
    }
    if (_busqueda.isNotEmpty) {
      final q = _busqueda.toLowerCase();
      final texto =
          '${item['titulo'] ?? ''} ${item['comuna'] ?? ''} ${item['direccion'] ?? ''}'.toLowerCase();
      if (!texto.contains(q)) return false;
    }
    return true;
  }

  Widget _pildoraMapa(String texto, Color fondo, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20)),
      child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
    );
  }

  /// Averigua, al abrir la ficha, si la persona organiza la actividad o ya participa en ella.
  /// Se consulta cada vez: el mapa vive todo el tiempo y la sesión pudo cambiar desde que arrancó.
  Future<({bool esOrganizador, String? miEstado, bool conocido})> _resolverMiContexto(
    Map<String, dynamic> actividad,
  ) async {
    final usuario = await ApiService.getUsername();
    if (mounted && usuario != _miUsuario) setState(() => _miUsuario = usuario);
    final esOrganizador = usuario != null &&
        '${actividad['organizador_nombre'] ?? ''}'.toLowerCase() == usuario.toLowerCase();
    if (esOrganizador) return (esOrganizador: true, miEstado: null, conocido: true);

    final token = await ApiService.getAccessToken();
    if (token == null || token.isEmpty) return (esOrganizador: false, miEstado: null, conocido: true);

    final mias = await ActividadesApi.getMisInscripcionesOrNull();
    // Si no se pudo saber, se ofrece lo de siempre; el detalle muestra el estado real.
    if (mias == null) return (esOrganizador: false, miEstado: null, conocido: true);

    String? estado;
    for (final a in mias) {
      if (a is Map && '${a['id']}' == '${actividad['id']}') {
        estado = a['mi_estado_inscripcion']?.toString();
        break;
      }
    }
    return (esOrganizador: false, miEstado: estado, conocido: true);
  }

  Widget _botonAccion(
    AccionActividad accion,
    TextoActividad t, {
    required VoidCallback abrir,
    required VoidCallback salir,
  }) {
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final estilo = ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: forma);
    return switch (accion) {
      AccionActividad.cargando => ElevatedButton(
          onPressed: null,
          style: estilo,
          child: const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      AccionActividad.gestionar =>
        ElevatedButton(onPressed: abrir, style: estilo, child: Text('Gestionar ${t.nombre}')),
      AccionActividad.salir => OutlinedButton(
          onPressed: salir,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
            shape: forma,
          ),
          child: Text('Salir ${t.del} ${t.nombre}'),
        ),
      AccionActividad.pendiente =>
        ElevatedButton(onPressed: null, style: estilo, child: const Text('Solicitud enviada')),
      AccionActividad.unirme => ElevatedButton(onPressed: abrir, style: estilo, child: const Text('Solicitar unirme')),
      AccionActividad.ninguna => const SizedBox.shrink(),
    };
  }

  void _mostrarDetalle(Map<String, dynamic> actividad) {
    final titulo = actividad['titulo'] ?? actividad['nombre'] ?? 'Actividad';
    final deporte = '${actividad['deporte_display'] ?? actividad['deporte'] ?? 'Deporte'}';
    final t = textoDeActividad(deporte);
    final direccion = '${actividad['direccion'] ?? actividad['ubicacion'] ?? 'Santiago'}';
    final comuna = '${actividad['comuna'] ?? ''}';
    final bool esPremium = actividad['organizador_es_premium'] == true;
    final int cuposLibres = int.tryParse('${actividad['cupos_disponibles'] ?? 0}') ?? 0;
    final int cuposTot = int.tryParse('${actividad['cupos_totales'] ?? 0}') ?? 0;
    final int ocupados = (cuposTot - cuposLibres).clamp(0, cuposTot).toInt();
    final bool esMio = _miUsuario != null &&
        '${actividad['organizador_nombre'] ?? ''}'.toLowerCase() == _miUsuario!.toLowerCase();

    final fecha = DateTime.tryParse('${actividad['fecha_hora']}')?.toLocal();
    String cuando = '';
    if (fecha != null) {
      final hoy = DateTime.now();
      final h = DateTime(hoy.year, hoy.month, hoy.day);
      final d = DateTime(fecha.year, fecha.month, fecha.day);
      final hh = fecha.hour.toString().padLeft(2, '0');
      final mm = fecha.minute.toString().padLeft(2, '0');
      final dia = d == h
          ? 'Hoy'
          : (d == h.add(const Duration(days: 1)) ? 'Mañana' : '${fecha.day}/${fecha.month}');
      cuando = '$dia $hh:$mm';
    }

    String? distancia;
    final lat = double.tryParse('${actividad['latitud'] ?? actividad['latitude']}');
    final lng = double.tryParse('${actividad['longitud'] ?? actividad['longitude']}');
    if (_miUbicacion != null && lat != null && lng != null) {
      distancia = GeoUtils.formatearDistancia(GeoUtils.calcularDistanciaHaversine(
        _miUbicacion!.latitude,
        _miUbicacion!.longitude,
        lat,
        lng,
      ));
    }
    final lugar = [
      if (cuando.isNotEmpty) cuando,
      comuna.isNotEmpty ? '$direccion, $comuna' : direccion,
      ?distancia,
    ].join(' · ');

    Future<void> abrirDetalle(BuildContext ctx) async {
      Navigator.pop(ctx);
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => DetalleActividadScreen(actividad: actividad)),
      );
      cargarDatos();
    }

    Future<void> salir(BuildContext ctx) async {
      final confirmar = await showDialog<bool>(
        context: ctx,
        builder: (dctx) => AlertDialog(
          title: Text('¿Salir ${t.del} ${t.nombre}?'),
          content: Text('Liberarás tu lugar en ${t.este} ${t.nombre}.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Volver')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(dctx, true),
              child: const Text('Salir', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (confirmar != true) return;
      final res = await ActividadesApi.abandonarActividad(actividad['id'] as int);
      if (!mounted) return;
      if (ctx.mounted) Navigator.pop(ctx);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${res['detail']}'),
          backgroundColor: res['exito'] == true ? AppColors.primary : AppColors.danger,
        ),
      );
      cargarDatos();
    }

    // Quién soy respecto de esta actividad: llega unos instantes después de abrir la ficha.
    final miContexto = ValueNotifier<({bool esOrganizador, String? miEstado, bool conocido})>(
      (esOrganizador: esMio, miEstado: null, conocido: esMio),
    );
    var cerrada = false;
    _resolverMiContexto(actividad).then((r) {
      if (!cerrada) miContexto.value = r;
    });

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Center(child: IconoDeporte(deporte: deporte, size: 40)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            lugar,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _pildoraMapa(deporte, AppColors.primarySoft, AppColors.primaryDark),
                    if (esPremium)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.premium,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.workspace_premium, size: 14, color: AppColors.ink),
                            SizedBox(width: 4),
                            Text(
                              'ORGANIZADOR VIP',
                              style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: cuposTot > 0 ? (ocupados / cuposTot).clamp(0.0, 1.0).toDouble() : 0.0,
                          backgroundColor: AppColors.line,
                          color: cuposLibres > 0 ? AppColors.primary : AppColors.danger,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      cuposLibres > 0
                          ? '$ocupados de $cuposTot · ${cuposLibres == 1 ? '1 cupo' : '$cuposLibres cupos'}'
                          : '${t.nombreMayus} ${t.lleno}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: cuposLibres > 0 ? AppColors.ink : AppColors.danger,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder<({bool esOrganizador, String? miEstado, bool conocido})>(
                  valueListenable: miContexto,
                  builder: (_, c, _) {
                    final accion = accionParaActividad(
                      esOrganizador: c.esOrganizador,
                      miEstado: c.miEstado,
                      cuposLibres: cuposLibres,
                      estadoConocido: c.conocido,
                    );
                    return Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: OutlinedButton(
                            onPressed: () => abrirDetalle(ctx),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              side: const BorderSide(color: AppColors.primaryBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Ver detalle'),
                          ),
                        ),
                        if (accion != AccionActividad.ninguna) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 3,
                            child: _botonAccion(
                              accion,
                              t,
                              abrir: () => abrirDetalle(ctx),
                              salir: () => salir(ctx),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() {
      cerrada = true;
      miContexto.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    // El esqueleto solo en la primera carga. Si ya hay partidos, al recargar se conserva el mapa
    // (y su cámara): antes cada recarga destruía el mapa y lo volvía a armar desde cero.
    if (_cargando && _actividades.isEmpty) {
      return const Scaffold(body: EsqueletoLista());
    }

    if (_error != null) {
      return Scaffold(body: EstadoError(onReintentar: cargarDatos));
    }

    final List<Marker> marcadores = [];

    // Marcadores de partidos con escalado dinámico por zoom
    for (final item in _actividades) {
      if (item is Map<String, dynamic>) {
        final estado = item['estado'];
        final fecha = DateTime.tryParse(item['fecha_hora'] ?? '');

        if (estado == 'CANCELADA' || estado == 'FINALIZADA') continue;
        if (fecha != null && fecha.isBefore(DateTime.now())) continue;
        if (!_pasaFiltros(item)) continue;

        final latRaw = item['latitud'] ?? item['latitude'];
        final lngRaw = item['longitud'] ?? item['longitude'];

        final lat = double.tryParse(latRaw?.toString() ?? '');
        final lng = double.tryParse(lngRaw?.toString() ?? '');

        if (lat != null && lng != null) {
          final deporte = item['deporte_display'] ?? item['deporte'];
          final rutaIcono = _obtenerRutaIcono(deporte);
          final bool esPremium = item['organizador_es_premium'] == true;

          // ========================================================
          // CÁLCULO DE ESCALA Y VISIBILIDAD SEGÚN ZOOM ACTUAL
          // ========================================================
          double tamanoMarcador;
          double tamanoIcono;
          bool mostrarEstrella;

          if (_zoomActual < 11.5) {
            // Vista muy lejana (región / varias comunas): iconos miniatura sin estrella
            tamanoMarcador = 20.0;
            tamanoIcono = 18.0;
            mostrarEstrella = false;
          } else if (_zoomActual < 13.5) {
            // Vista intermedia (comuna): tamaño mediano sin estrella
            tamanoMarcador = 32.0;
            tamanoIcono = 28.0;
            mostrarEstrella = false;
          } else {
            // Vista cercana (calles y recintos deportivos): tamaño completo con estrella VIP
            tamanoMarcador = 46.0;
            tamanoIcono = 40.0;
            mostrarEstrella = esPremium;
          }

          marcadores.add(
            Marker(
              point: LatLng(lat, lng),
              width: tamanoMarcador,
              height: tamanoMarcador,
              child: Semantics(
                button: true,
                label: 'Actividad de $deporte. Ver detalle',
                child: GestureDetector(
                onTap: () => _mostrarDetalle(item),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    // Icono Pixel Art dinámico
                    SizedBox(
                      width: tamanoIcono,
                      height: tamanoIcono,
                      child: Image.asset(
                        rutaIcono,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          Icons.sports_soccer,
                          color: AppColors.primary,
                          size: tamanoIcono * 0.7,
                        ),
                      ),
                    ),

                    // Estrella VIP: solo visible cuando el usuario se acerca al mapa
                    if (mostrarEstrella)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.premium, AppColors.premiumDark],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black38,
                                blurRadius: 2.5,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.star,
                            color: Colors.white,
                            size: 10,
                          ),
                        ),
                      ),
                  ],
                ),
              )),
            ),
          );
        }
      }
    }

    debugPrint('Mapa: ${_actividades.length} partidos recibidos, ${marcadores.length} en el mapa');

    // Marcador de ubicación actual del usuario. Va al principio de la lista para dibujarse
    // DEBAJO de los partidos: si un partido está en tu misma ubicación, no lo tapa.
    if (_miUbicacion != null) {
      marcadores.insert(
        0,
        Marker(
          point: _miUbicacion!,
          width: 50,
          height: 50,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue.withValues(alpha: 0.25),
                ),
              ),
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blueAccent,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar actividades',
            onPressed: cargarDatos,
          ),
        ],
      ),
      body: Stack(
        children: [
      FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: _miUbicacion ?? (marcadores.isNotEmpty ? marcadores.first.point : _centroInicial),
          initialZoom: 13.0,
          minZoom: 5.0,
          maxZoom: 19.0,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag | InteractiveFlag.doubleTapZoom,
          ),
          // Detecta el zoom en tiempo real sin saturar el hilo de renderizado
          onPositionChanged: (camera, hasGesture) {
            if ((camera.zoom - _zoomActual).abs() > 0.25) {
              setState(() {
                _zoomActual = camera.zoom;
              });
            }
          },
        ),
        children: [
          TileLayer(
            urlTemplate: AppConfig.mapTilesUrl,
            userAgentPackageName: 'com.example.matchdeportivo',
            maxNativeZoom: 18,
            errorTileCallback: (tile, error, stackTrace) {
              debugPrint('Mapa: no se pudo cargar un cuadro del mapa: $error');
            },
          ),
          MarkerLayer(markers: marcadores),
        ],
      ),
          Positioned(
            left: 12,
            right: 12,
            top: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(24),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Buscar comuna o recinto',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setState(() => _busqueda = v.trim()),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _deportesFiltro.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final dep = _deportesFiltro[i];
                      final sel = _deporteFiltro == dep;
                      return Material(
                        color: sel ? AppColors.primary : Colors.white,
                        elevation: 2,
                        borderRadius: BorderRadius.circular(19),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(19),
                          onTap: () => setState(() => _deporteFiltro = dep),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(dep == 'TODOS' ? 14 : 8, 0, 14, 0),
                            child: Row(
                              children: [
                                if (dep != 'TODOS') ...[
                                  IconoDeporte(deporte: dep, size: 20),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  dep == 'TODOS' ? 'Todos' : dep,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: sel ? Colors.white : AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 12.0),
        child: FloatingActionButton.small(
          heroTag: 'btn_mi_gps',
          onPressed: _obteniendoGps ? null : () => _determinarPosicionInicial(centrarCamara: true),
          tooltip: 'Mi ubicación',
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          child: _obteniendoGps
              ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
              : const Icon(Icons.my_location),
        ),
      ),
    );
  }
}