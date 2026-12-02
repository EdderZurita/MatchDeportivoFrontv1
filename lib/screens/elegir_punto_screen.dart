import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../config/app_config.dart';
import '../theme/app_theme.dart';
import '../utils/geocodificacion.dart';
import '../utils/ubicacion.dart';

/// Pantalla completa para elegir el punto de inicio del partido.
///
/// El pin queda fijo al centro y lo que se mueve es el mapa (más preciso que arrastrar un marcador
/// dentro de una pantalla que también se desplaza). Devuelve la [UbicacionElegida] al confirmar.
class ElegirPuntoScreen extends StatefulWidget {
  final LatLng puntoInicial;
  final String direccionInicial;
  final String comunaInicial;

  const ElegirPuntoScreen({
    super.key,
    required this.puntoInicial,
    this.direccionInicial = '',
    this.comunaInicial = '',
  });

  @override
  State<ElegirPuntoScreen> createState() => _ElegirPuntoScreenState();
}

class _ElegirPuntoScreenState extends State<ElegirPuntoScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _busquedaCtrl = TextEditingController();
  Timer? _debounce;

  late LatLng _centro;
  String _direccion = '';
  String _comuna = '';
  bool _buscandoDireccion = false;
  bool _buscandoTexto = false;
  bool _obteniendoGps = false;
  List<UbicacionElegida> _resultados = [];

  // Evita que una respuesta lenta pise a una más reciente.
  int _ticket = 0;

  @override
  void initState() {
    super.initState();
    _centro = widget.puntoInicial;
    _direccion = widget.direccionInicial;
    _comuna = widget.comunaInicial;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _busquedaCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _alMoverMapa(MapCamera camara, bool porGesto) {
    _centro = camara.center;
    if (!porGesto) return;
    // Nominatim pide máximo 1 consulta por segundo: esperamos a que el mapa se quede quieto.
    _debounce?.cancel();
    setState(() => _buscandoDireccion = true);
    _debounce = Timer(const Duration(milliseconds: 900), _resolverDireccion);
  }

  Future<void> _resolverDireccion() async {
    final mio = ++_ticket;
    final punto = _centro;
    if (mounted) setState(() => _buscandoDireccion = true);
    final u = await geocodificarInverso(punto);
    if (!mounted || mio != _ticket) return;
    setState(() {
      _direccion = u.direccion;
      _comuna = u.comuna;
      _buscandoDireccion = false;
    });
  }

  Future<void> _buscar() async {
    final texto = _busquedaCtrl.text.trim();
    if (texto.length < 3) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _buscandoTexto = true;
      _resultados = [];
    });
    final r = await buscarDirecciones(texto);
    if (!mounted) return;
    setState(() {
      _resultados = r;
      _buscandoTexto = false;
    });
    if (r.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No encontramos esa dirección. Mueve el mapa hasta el lugar.')),
      );
    }
  }

  void _irA(UbicacionElegida u) {
    _debounce?.cancel();
    _ticket++;
    setState(() {
      _centro = u.punto;
      _direccion = u.direccion;
      _comuna = u.comuna;
      _resultados = [];
      _buscandoDireccion = false;
    });
    _mapController.move(u.punto, 17);
  }

  Future<void> _irAMiUbicacion() async {
    setState(() => _obteniendoGps = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _aviso('Activa el GPS de tu teléfono.');
        return;
      }
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.denied || permiso == LocationPermission.deniedForever) {
        _aviso('Sin permiso de ubicación. Puedes mover el mapa a mano.');
        return;
      }
      final pos = await obtenerPosicion(aceptarUltimaConocida: false);
      if (pos == null) {
        _aviso('No pudimos obtener tu ubicación. Prueba al aire libre.');
        return;
      }
      final punto = LatLng(pos.latitude, pos.longitude);
      _mapController.move(punto, 17);
      _centro = punto;
      await _resolverDireccion();
    } catch (_) {
      _aviso('No se pudo usar el GPS. Mueve el mapa a mano.');
    } finally {
      if (mounted) setState(() => _obteniendoGps = false);
    }
  }

  void _aviso(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _confirmar() {
    Navigator.of(context).pop(
      UbicacionElegida(punto: _centro, direccion: _direccion, comuna: _comuna),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textoDireccion = _direccion.isEmpty
        ? 'Mueve el mapa hasta el lugar del partido'
        : (_comuna.isEmpty ? _direccion : '$_direccion, $_comuna');

    return Scaffold(
      appBar: AppBar(title: const Text('Elige el punto de inicio')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: widget.puntoInicial,
              initialZoom: 16,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.pinchZoom |
                    InteractiveFlag.drag |
                    InteractiveFlag.doubleTapZoom |
                    InteractiveFlag.flingAnimation,
              ),
              onPositionChanged: _alMoverMapa,
            ),
            children: [
              TileLayer(
                urlTemplate: AppConfig.mapTilesUrl,
                userAgentPackageName: 'com.example.matchdeportivo',
                maxNativeZoom: 19,
              ),
            ],
          ),

          // Pin fijo al centro: la punta queda justo sobre el centro del mapa.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 48),
                child: Icon(Icons.location_on, color: AppColors.primary, size: 48),
              ),
            ),
          ),

          // Buscador
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(12),
                  child: TextField(
                    controller: _busquedaCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _buscar(),
                    decoration: InputDecoration(
                      hintText: 'Buscar calle, cancha o lugar',
                      filled: true,
                      fillColor: Colors.white,
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _buscandoTexto
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                  width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                            )
                          : IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _buscar),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (_resultados.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(maxHeight: 260),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: _resultados.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final r = _resultados[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.place_outlined, color: AppColors.primary),
                          title: Text(r.direccion.isEmpty ? 'Punto en el mapa' : r.direccion,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: r.comuna.isEmpty ? null : Text(r.comuna),
                          onTap: () => _irA(r),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Botón "mi ubicación"
          Positioned(
            right: 12,
            bottom: 172,
            child: FloatingActionButton.small(
              heroTag: 'mi_ubicacion_picker',
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primary,
              tooltip: 'Mi ubicación',
              onPressed: _obteniendoGps ? null : _irAMiUbicacion,
              child: _obteniendoGps
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
            ),
          ),

          // Tarjeta inferior con la dirección y el botón de confirmar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buscandoDireccion
                            ? const Text('Buscando dirección…', style: TextStyle(color: AppColors.muted))
                            : Text(textoDireccion,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Podrás corregir la dirección después.',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _confirmar,
                      child: const Text('Confirmar este punto'),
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
