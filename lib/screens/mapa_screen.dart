import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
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
  bool _obteniendoGps = false;
  final LatLng _centroInicial = const LatLng(-33.4489, -70.6693); // Santiago Centro por defecto

  // Nivel de zoom dinámico en tiempo real
  double _zoomActual = 13.0;

  @override
  void initState() {
    super.initState();
    cargarDatos();
    _determinarPosicionInicial();
  }

  // Selección de icono pixel art según el deporte de la actividad
  String _obtenerRutaIcono(String? deporte) {
    final dep = (deporte ?? '').toLowerCase().trim();

    if (dep.contains('fútbol') || dep.contains('futbol') || dep.contains('soccer')) {
      return 'assets/icons/marker_futbol.png';
    } else if (dep.contains('básquet') || dep.contains('basquet') || dep.contains('basket')) {
      return 'assets/icons/marker_basquet.png';
    } else if (dep.contains('tenis') || dep.contains('tennis')) {
      return 'assets/icons/marker_tenis.png';
    } else if (dep.contains('pádel') || dep.contains('padel')) {
      return 'assets/icons/marker_padel.png';
    } else if (dep.contains('voleibol') || dep.contains('voley') || dep.contains('vóley') || dep.contains('volleyball')) {
      return 'assets/icons/marker_voleibol.png';
    } else if (dep.contains('running') || dep.contains('correr') || dep.contains('trote')) {
      return 'assets/icons/marker_running.png';
    } else {
      return 'assets/icons/marker_default.png';
    }
  }

  // 1. Manejo de Permisos y lectura de GPS
  Future<void> _determinarPosicionInicial({bool centrarCamara = false}) async {
    setState(() => _obteniendoGps = true);
    try {
      bool servicioHabilitado = await Geolocator.isLocationServiceEnabled();
      if (!servicioHabilitado) {
        setState(() => _obteniendoGps = false);
        return;
      }

      LocationPermission permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
        if (permiso == LocationPermission.denied) {
          setState(() => _obteniendoGps = false);
          return;
        }
      }

      if (permiso == LocationPermission.deniedForever) {
        setState(() => _obteniendoGps = false);
        return;
      }

      // 1) Al abrir el mapa: última ubicación conocida, que es instantánea
      //    (no existe en la versión web). Si el usuario pulsa el botón de GPS se pide una lectura nueva.
      Position? position;
      if (!centrarCamara) {
        try {
          position = await Geolocator.getLastKnownPosition();
        } catch (_) {}
      }
      // 2) Lectura nueva con tiempo límite: el GPS puro puede no fijar nunca dentro de un
      //    edificio y la app se quedaba "buscando" para siempre. Si vence, salta al catch de abajo.
      position ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );

      final nuevaUbicacion = LatLng(position.latitude, position.longitude);

      if (mounted) {
        setState(() {
          _miUbicacion = nuevaUbicacion;
          _obteniendoGps = false;
        });

        if (centrarCamara) {
          _mapController.move(nuevaUbicacion, 15.0);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _obteniendoGps = false);
    }
  }

  Future<void> cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    final data = await ApiService.getActividadesOrNull();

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

  void _mostrarDetalle(Map<String, dynamic> actividad) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final titulo = actividad['titulo'] ?? actividad['nombre'] ?? 'Actividad';
    final descripcion = actividad['descripcion'] ?? 'Sin descripción adicional.';
    final deporte = actividad['deporte_display'] ?? actividad['deporte'] ?? 'Deporte';
    final cupos = actividad['cupos_disponibles'] ?? 0;
    final totalCupos = actividad['cupos_totales'] ?? 0;
    final direccion = actividad['direccion'] ?? actividad['ubicacion'] ?? 'Santiago';
    final comuna = actividad['comuna'] ?? '';
    final bool esPremium = actividad['organizador_es_premium'] == true;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final int cuposLibres = int.tryParse('$cupos') ?? 0;
        final int cuposTot = int.tryParse('$totalCupos') ?? 0;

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
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          deporte,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    if (esPremium) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Colors.amber, Colors.deepOrange],
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.workspace_premium, size: 14, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'ORGANIZADOR VIP',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  titulo,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.place, size: 18, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        comuna.isNotEmpty ? '$direccion, $comuna' : direccion,
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  descripcion,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? Colors.grey.shade300 : AppColors.muted,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Cupos libres: $cuposLibres de $cuposTot',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: cuposLibres > 0 ? AppColors.primary : AppColors.danger,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: cuposTot > 0
                        ? ((cuposTot - cuposLibres) / cuposTot).clamp(0.0, 1.0).toDouble()
                        : 0.0,
                    backgroundColor: AppColors.line,
                    color: cuposLibres > 0 ? AppColors.primary : AppColors.danger,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DetalleActividadScreen(actividad: actividad),
                        ),
                      );
                      cargarDatos();
                    },
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Ver detalle e inscribirme',
                      style: TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_error!),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: cargarDatos,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final List<Marker> marcadores = [];

    // Marcadores de partidos con escalado dinámico por zoom
    for (final item in _actividades) {
      if (item is Map<String, dynamic>) {
        final estado = item['estado'];
        final fecha = DateTime.tryParse(item['fecha_hora'] ?? '');

        if (estado == 'CANCELADA' || estado == 'FINALIZADA') continue;
        if (fecha != null && fecha.isBefore(DateTime.now())) continue;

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
            tamanoMarcador = 26.0;
            tamanoIcono = 24.0;
            mostrarEstrella = false;
          } else if (_zoomActual < 13.5) {
            // Vista intermedia (comuna): tamaño mediano sin estrella
            tamanoMarcador = 46.0;
            tamanoIcono = 42.0;
            mostrarEstrella = false;
          } else {
            // Vista cercana (calles y recintos deportivos): tamaño completo con estrella VIP
            tamanoMarcador = 76.0;
            tamanoIcono = 70.0;
            mostrarEstrella = esPremium;
          }

          marcadores.add(
            Marker(
              point: LatLng(lat, lng),
              width: tamanoMarcador,
              height: tamanoMarcador,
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
                              colors: [Colors.amber, Colors.deepOrange],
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
              ),
            ),
          );
        }
      }
    }

    // Marcador de ubicación actual del usuario
    if (_miUbicacion != null) {
      marcadores.add(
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
      body: FlutterMap(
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
            urlTemplate: 'https://api.maptiler.com/maps/dataviz/{z}/{x}/{y}.png?key=e4xPAyc5rrsbCKddop5Z',
            userAgentPackageName: 'com.example.matchdeportivo',
            maxNativeZoom: 18,
            errorTileCallback: (tile, error, stackTrace) {
              debugPrint('Mapa: no se pudo cargar un cuadro del mapa: $error');
            },
          ),
          MarkerLayer(markers: marcadores),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 70.0),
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