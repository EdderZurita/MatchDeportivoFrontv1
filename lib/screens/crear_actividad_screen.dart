import 'dart:convert';
import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
import '../utils/deporte_icono.dart';
import '../utils/regiones_chile.dart';
import '../utils/ubicacion.dart';
import '../utils/geocodificacion.dart';
import 'elegir_punto_screen.dart';
import 'suscripcion_premium_screen.dart';

class CrearActividadScreen extends StatefulWidget {
  final Map<String, dynamic>? actividadExistente;

  const CrearActividadScreen({super.key, this.actividadExistente});

  @override
  State<CrearActividadScreen> createState() => _CrearActividadScreenState();
}

class _CrearActividadScreenState extends State<CrearActividadScreen> {
  final _formKey = GlobalKey<FormState>();
  final MapController _mapController = MapController();

  late TextEditingController _tituloCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _direccionCtrl;
  late TextEditingController _comunaCtrl;
  late TextEditingController _cuposCtrl;

  // Controlador para el campo de búsqueda predictiva
  TextEditingController? _autocompleteTextCtrl;

  String _deporte = 'FUTBOL';
  String _nivel = 'INTERMEDIO';
  DateTime _fechaHora = DateTime.now().add(const Duration(hours: 2));
  LatLng? _posicionElegida;
  bool _guardando = false;
  bool _obteniendoGps = false;
  String _regionSel = regionPorDefecto;

  final List<Map<String, String>> _deportes = [
    {'val': 'FUTBOL', 'label': 'Fútbol'},
    {'val': 'BASKETBOL', 'label': 'Básquetbol'},
    {'val': 'PADEL', 'label': 'Pádel'},
    {'val': 'TENIS', 'label': 'Tenis'},
    {'val': 'VOLEIBOL', 'label': 'Voleibol'},
    {'val': 'RUNNING', 'label': 'Running'},
  ];

  @override
  void initState() {
    super.initState();
    final a = widget.actividadExistente;
    _tituloCtrl = TextEditingController(text: a?['titulo'] ?? '');
    _descCtrl = TextEditingController(text: a?['descripcion'] ?? '');
    _direccionCtrl = TextEditingController(text: a?['direccion'] ?? '');
    _comunaCtrl = TextEditingController(text: a?['comuna'] ?? '');
    _cuposCtrl = TextEditingController(text: a != null ? a['cupos_totales'].toString() : '10');
    _sincronizarRegion();

    if (a != null) {
      _deporte = a['deporte'] ?? 'FUTBOL';
      _nivel = a['nivel_esperado'] ?? 'INTERMEDIO';
      _fechaHora = DateTime.tryParse(a['fecha_hora'] ?? '') ?? DateTime.now().add(const Duration(hours: 2));
      _posicionElegida = LatLng(
        double.parse(a['latitud'].toString()),
        double.parse(a['longitud'].toString()),
      );
    } else {
      _posicionElegida = const LatLng(-33.4489, -70.6693);
    }
  }

  @override
  void dispose() {
    _tituloCtrl.dispose();
    _descCtrl.dispose();
    _direccionCtrl.dispose();
    _comunaCtrl.dispose();
    _cuposCtrl.dispose();
    super.dispose();
  }

  // 1. Geolocalización actual nativa (GPS) + Nominatim inverso
  Future<void> _usarUbicacionActual() async {
    setState(() => _obteniendoGps = true);
    try {
      final habilitado = await Geolocator.isLocationServiceEnabled();
      if (!habilitado) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Por favor, activa el GPS de tu teléfono.')),
        );
        return;
      }

      LocationPermission permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
        if (permiso == LocationPermission.denied) return;
      }
      if (permiso == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permisos de GPS denegados en la configuración del teléfono.')),
        );
        return;
      }

      final pos = await obtenerPosicion();
      if (pos == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No pudimos obtener tu ubicación. Prueba al aire libre o elige el punto en el mapa.'),
          ),
        );
        return;
      }

      final nuevoPunto = LatLng(pos.latitude, pos.longitude);

      String direccionDetectada = '';
      String comunaDetectada = '';

      try {
        final url = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?'
              'lat=${pos.latitude}&lon=${pos.longitude}'
              '&format=json&addressdetails=1',
        );
        final resp = await http.get(
          url,
          headers: {'User-Agent': 'MatchDeportivo-App (contacto@matchdeportivo.cl)'},
        );

        if (resp.statusCode == 200) {
          final data = jsonDecode(utf8.decode(resp.bodyBytes));
          final addr = data['address'] ?? {};
          final calle = addr['road'] ?? addr['pedestrian'] ?? '';
          final num = addr['house_number'] ?? '';
          direccionDetectada = '$calle $num'.trim();
          if (direccionDetectada.isEmpty) {
            direccionDetectada = data['name'] ?? '';
          }
          comunaDetectada = addr['suburb'] ??
              addr['city_district'] ??
              addr['town'] ??
              addr['city'] ??
              addr['municipality'] ??
              '';
        }
      } catch (e) {
        debugPrint('Error en geocodificación inversa: $e');
      }

      setState(() {
        _posicionElegida = nuevoPunto;
        if (direccionDetectada.isNotEmpty) _direccionCtrl.text = direccionDetectada;
        if (comunaDetectada.isNotEmpty) _comunaCtrl.text = comunaDetectada;
        _sincronizarRegion();

        // Sincronizar el texto del buscador arriba para evitar desfaces
        if (_autocompleteTextCtrl != null) {
          _autocompleteTextCtrl!.text = direccionDetectada.isNotEmpty
              ? '$direccionDetectada, $comunaDetectada'
              : 'Mi ubicación actual';
        }
      });

      _mapController.move(nuevoPunto, 15.5);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo usar el GPS. Elige el punto tocando el mapa.')),
      );
    } finally {
      if (mounted) setState(() => _obteniendoGps = false);
    }
  }

  // Abre el mapa a pantalla completa para que el organizador ubique el punto de inicio a mano.
  Future<void> _elegirPuntoEnMapa() async {
    final u = await Navigator.of(context).push<UbicacionElegida>(
      MaterialPageRoute(
        builder: (_) => ElegirPuntoScreen(
          puntoInicial: _posicionElegida ?? const LatLng(-33.4489, -70.6693),
          direccionInicial: _direccionCtrl.text.trim(),
          comunaInicial: _comunaCtrl.text.trim(),
        ),
      ),
    );
    if (u == null || !mounted) return;
    setState(() {
      _posicionElegida = u.punto;
      if (u.direccion.isNotEmpty) _direccionCtrl.text = u.direccion;
      if (u.comuna.isNotEmpty) _comunaCtrl.text = u.comuna;
      _sincronizarRegion();
      _autocompleteTextCtrl?.text = u.direccion.isNotEmpty
          ? (u.comuna.isNotEmpty ? '${u.direccion}, ${u.comuna}' : u.direccion)
          : 'Punto elegido en el mapa';
    });
    _mapController.move(u.punto, 16);
  }

  // Consulta limpia a OpenStreetMap con manejo seguro de errores
  Future<List<dynamic>> _fetchNominatim(String query) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?'
            'q=${Uri.encodeComponent(query)}'
            '&format=json'
            '&addressdetails=1'
            '&limit=6'
            '&countrycodes=cl',
      );

      final resp = await http.get(
        url,
        headers: {'User-Agent': 'MatchDeportivo-App (contacto@matchdeportivo.cl)'},
      );

      debugPrint('--> [Nominatim HTTP] Query: "$query" | Status: ${resp.statusCode}');

      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        if (decoded is List) {
          return decoded;
        }
      }
      return [];
    } catch (e) {
      debugPrint('--> [Nominatim ERROR]: $e');
      return [];
    }
  }

  // Búsqueda tolerante a numeración y extracción segura de datos
  Future<List<Map<String, dynamic>>> _buscarEnNominatim(String query) async {
    final texto = query.trim();
    if (texto.length < 3) return [];

    try {
      final matchNumero = RegExp(r'\b\d+\b').firstMatch(texto);
      final numeroExtraido = matchNumero?.group(0);
      final textoSinNumero = texto
          .replaceAll(RegExp(r'\b\d+\b'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      List<dynamic> data = await _fetchNominatim(texto);

      // Si con el número no hubo resultados, busca el nombre de la calle
      if (data.isEmpty && numeroExtraido != null && textoSinNumero.length >= 3) {
        data = await _fetchNominatim(textoSinNumero);
      }

      return data.map<Map<String, dynamic>>((item) {
        final addr = (item['address'] is Map) ? item['address'] : {};

        final String comuna = (addr['suburb'] ??
            addr['city_district'] ??
            addr['town'] ??
            addr['city'] ??
            addr['municipality'] ??
            '')
            .toString();

        final String calle = (addr['road'] ??
            addr['pedestrian'] ??
            addr['street'] ??
            '')
            .toString();

        final String numEnOsm = (addr['house_number'] ?? '').toString();
        final String numFinal = (numeroExtraido != null && numeroExtraido.isNotEmpty)
            ? numeroExtraido
            : numEnOsm;

        final String nombre = (item['name'] ?? '').toString();

        String direccionFormateada = '';
        if (calle.isNotEmpty) {
          direccionFormateada = numFinal.isNotEmpty ? '$calle $numFinal' : calle;
        } else if (nombre.isNotEmpty) {
          direccionFormateada = numFinal.isNotEmpty ? '$nombre $numFinal' : nombre;
        } else {
          final primero = (item['display_name'] ?? '').toString().split(',').first.trim();
          direccionFormateada = numFinal.isNotEmpty ? '$primero $numFinal' : primero;
        }

        return {
          'display_name': item['display_name']?.toString() ?? '',
          'direccion': direccionFormateada,
          'comuna': comuna,
          'lat': double.tryParse(item['lat']?.toString() ?? '') ?? 0.0,
          'lon': double.tryParse(item['lon']?.toString() ?? '') ?? 0.0,
        };
      }).where((m) => (m['lat'] as double) != 0.0).toList();
    } catch (e) {
      debugPrint('--> [Error procesando resultados Nominatim]: $e');
      return [];
    }
  }

  void _avisoHoraPasada() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('La hora seleccionada ya pasó. Elige un horario futuro.'),
        backgroundColor: AppColors.danger,
      ),
    );
  }

  Future<void> _elegirFecha() async {
    final ahora = DateTime.now();
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaHora.isBefore(ahora) ? ahora : _fechaHora,
      firstDate: ahora,
      lastDate: ahora.add(const Duration(days: 90)),
    );
    if (fecha == null || !mounted) return;
    final nueva = DateTime(fecha.year, fecha.month, fecha.day, _fechaHora.hour, _fechaHora.minute);
    if (nueva.isBefore(DateTime.now())) {
      _avisoHoraPasada();
      return;
    }
    setState(() => _fechaHora = nueva);
  }

  Future<void> _elegirHora() async {
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_fechaHora),
    );
    if (hora == null || !mounted) return;
    final nueva = DateTime(_fechaHora.year, _fechaHora.month, _fechaHora.day, hora.hour, hora.minute);
    if (nueva.isBefore(DateTime.now())) {
      _avisoHoraPasada();
      return;
    }
    setState(() => _fechaHora = nueva);
  }

  void _mostrarModalLimitePremium(String mensaje) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.workspace_premium, color: AppColors.premium, size: 28),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Límite Diario Alcanzado',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          mensaje,
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SuscripcionPremiumScreen()),
              );
            },
            icon: const Icon(Icons.star, size: 18),
            label: const Text('Ver Plan Premium'),
          ),
        ],
      ),
    );
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_posicionElegida == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, indica una ubicación para la actividad.')),
      );
      return;
    }

    if (_fechaHora.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No puedes crear o editar partidos con fechas en el pasado.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _guardando = true);

    final payload = {
      'titulo': _tituloCtrl.text.trim(),
      'descripcion': _descCtrl.text.trim(),
      'deporte': _deporte,
      'nivel_esperado': _nivel,
      'fecha_hora': _fechaHora.toUtc().toIso8601String(),
      'direccion': _direccionCtrl.text.trim(),
      'comuna': _comunaCtrl.text.trim(),
      'latitud': double.parse(_posicionElegida!.latitude.toStringAsFixed(6)),
      'longitud': double.parse(_posicionElegida!.longitude.toStringAsFixed(6)),
      'cupos_totales': int.parse(_cuposCtrl.text.trim()),
      'estado': 'ABIERTA',
    };

    final esEdicion = widget.actividadExistente != null;
    final Map<String, dynamic> respuesta = esEdicion
        ? await ApiService.editarActividadConDetalle(widget.actividadExistente!['id'], payload)
        : await ApiService.crearActividadConDetalle(payload);

    setState(() => _guardando = false);

    if (!mounted) return;

    if (respuesta['exito'] == true) {
      Navigator.pop(context, true);
    } else {
      final String mensajeError = respuesta['detail'] ?? 'No se pudo guardar la actividad. Inténtalo de nuevo.';
      final int codigo = respuesta['codigo'] ?? 0;

      if (codigo == 403 || mensajeError.contains('límite') || mensajeError.contains('Premium')) {
        _mostrarModalLimitePremium(mensajeError);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(mensajeError),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  static const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  static const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

  int get _cupos => int.tryParse(_cuposCtrl.text.trim()) ?? 10;

  void _cambiarCupos(int delta) {
    final nuevo = (_cupos + delta).clamp(2, 50);
    setState(() => _cuposCtrl.text = nuevo.toString());
  }

  bool _mismaFecha(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _textoDia() {
    final hoy = DateTime.now();
    final manana = hoy.add(const Duration(days: 1));
    if (_mismaFecha(_fechaHora, hoy)) return 'Hoy';
    if (_mismaFecha(_fechaHora, manana)) return 'Mañana';
    return '${_dias[_fechaHora.weekday - 1]} ${_fechaHora.day} ${_meses[_fechaHora.month - 1]}';
  }

  String _textoHora() =>
      '${_fechaHora.hour.toString().padLeft(2, '0')}:${_fechaHora.minute.toString().padLeft(2, '0')}';

  Widget _campoCuando({required IconData icono, required String etiqueta, required String valor, required VoidCallback onTap}) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primaryBorder),
          ),
          child: Row(
            children: [
              Icon(icono, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(etiqueta,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
                    Text(valor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Región de la comuna ya escrita (editar un partido, GPS o búsqueda); si no calza, queda la actual.
  void _sincronizarRegion() {
    final r = regionDeComuna(_comunaCtrl.text.trim());
    if (r != null) _regionSel = r;
  }

  // La etiqueta va sobre el campo (ver _etiqueta), no flotando dentro: `etiqueta` queda
  // en la firma solo para no tocar todos los usos.
  InputDecoration _decoracionTexto(String etiqueta, String pista, {Widget? prefijo, Widget? sufijo}) {
    OutlineInputBorder borde(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: pista,
      prefixIcon: prefijo,
      suffixIcon: sufijo,
      alignLabelWithHint: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: borde(AppColors.fieldBorder),
      enabledBorder: borde(AppColors.fieldBorder),
      focusedBorder: borde(AppColors.primary, 1.6),
      errorBorder: borde(AppColors.danger),
      focusedErrorBorder: borde(AppColors.danger, 1.6),
    );
  }

  String _textoFecha() {
    final hoy = DateTime.now();
    final manana = hoy.add(const Duration(days: 1));
    final hh = _fechaHora.hour.toString().padLeft(2, '0');
    final mm = _fechaHora.minute.toString().padLeft(2, '0');
    String dia;
    if (_mismaFecha(_fechaHora, hoy)) {
      dia = 'Hoy';
    } else if (_mismaFecha(_fechaHora, manana)) {
      dia = 'Mañana';
    } else {
      dia = '${_dias[_fechaHora.weekday - 1]} ${_fechaHora.day} ${_meses[_fechaHora.month - 1]}';
    }
    return '$dia · $hh:$mm hrs';
  }

  Widget _chipSeleccion({
    required bool activo,
    required VoidCallback? onTap,
    required Widget hijo,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: activo ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: activo ? AppColors.primary : AppColors.line,
            width: activo ? 1.6 : 1,
          ),
        ),
        child: hijo,
      ),
    );
  }

  Widget _selectorDeporte() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _deportes.map((d) {
        final activo = _deporte == d['val'];
        return _chipSeleccion(
          activo: activo,
          onTap: () => setState(() => _deporte = d['val']!),
          hijo: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconoDeporte(deporte: d['val'], size: 28),
              const SizedBox(width: 8),
              Text(
                d['label']!,
                style: TextStyle(
                  fontWeight: activo ? FontWeight.w800 : FontWeight.w600,
                  color: activo ? AppColors.primaryDark : AppColors.ink,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _selectorNivel() {
    const niveles = [
      ['PRINCIPIANTE', 'Principiante'],
      ['INTERMEDIO', 'Intermedio'],
      ['AVANZADO', 'Avanzado'],
    ];
    return Row(
      children: [
        for (int i = 0; i < niveles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _chipSeleccion(
              activo: _nivel == niveles[i][0],
              onTap: () => setState(() => _nivel = niveles[i][0]),
              hijo: Center(
                child: Text(
                  niveles[i][1],
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: _nivel == niveles[i][0] ? FontWeight.w800 : FontWeight.w600,
                    color: _nivel == niveles[i][0] ? AppColors.primaryDark : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _botonRedondo(IconData icono, VoidCallback? onTap) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: onTap == null ? AppColors.line : AppColors.primarySoft,
          border: Border.all(color: onTap == null ? AppColors.line : AppColors.primaryBorder),
        ),
        child: Icon(icono, color: onTap == null ? AppColors.muted : AppColors.primary),
      ),
    );
  }

  Widget _selectorCupos() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          const Icon(Icons.groups_outlined, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cupos totales',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                Text('Contándote a ti · ${(_cupos - 1).clamp(0, 49)} libres para otros',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
          _botonRedondo(Icons.remove, _cupos > 2 ? () => _cambiarCupos(-1) : null),
          SizedBox(
            width: 48,
            child: Text(
              '$_cupos',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.ink),
            ),
          ),
          _botonRedondo(Icons.add, _cupos < 50 ? () => _cambiarCupos(1) : null),
        ],
      ),
    );
  }

  Widget _resumen() {
    final lugar = _direccionCtrl.text.trim().isEmpty
        ? 'Aún sin ubicación'
        : '${_direccionCtrl.text.trim()}${_comunaCtrl.text.trim().isEmpty ? '' : ', ${_comunaCtrl.text.trim()}'}';
    final titulo = _tituloCtrl.text.trim().isEmpty ? 'Tu actividad' : _tituloCtrl.text.trim();
    final nivel = _nivel[0] + _nivel.substring(1).toLowerCase();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: IconoDeporte(deporte: _deporte, size: 36),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('RESUMEN',
                    style: TextStyle(color: AppColors.lime, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
                const SizedBox(height: 2),
                Text(titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('${_textoFecha()} · $_cupos cupos (contándote) · $nivel',
                    style: const TextStyle(color: Colors.white, fontSize: 14)),
                const SizedBox(height: 2),
                Text(lugar,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _etiqueta(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.muted)),
      );

  Widget _tituloSeccion(String texto) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Text(
        texto,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esEdicion = widget.actividadExistente != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(esEdicion ? 'Editar actividad' : 'Crear actividad'),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _guardando ? null : _guardar,
              child: _guardando
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      esEdicion ? 'Actualizar actividad' : 'Publicar actividad',
                      style: const TextStyle(fontSize: 16),
                    ),
            ),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _tituloSeccion('Datos de la actividad'),
            _etiqueta('Título de la actividad *'),
            TextFormField(
              controller: _tituloCtrl,
              decoration: _decoracionTexto('Título de la actividad *', 'Ej: Pichanga 7 vs 7'),
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => v!.trim().isEmpty ? 'Ingresa un título' : null,
            ),
            const SizedBox(height: 12),
            _etiqueta('Detalles (opcional)'),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: _decoracionTexto('Detalles (opcional)', 'Qué llevar, tipo de cancha, reglas...'),
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 16),
            _etiqueta('Deporte'),
            _selectorDeporte(),
            const SizedBox(height: 16),
            _etiqueta('Nivel esperado'),
            _selectorNivel(),
            const SizedBox(height: 16),
            _selectorCupos(),
            const SizedBox(height: 24),

            _tituloSeccion('Cuándo'),
            Row(
              children: [
                _campoCuando(
                  icono: Icons.calendar_today_outlined,
                  etiqueta: 'Fecha',
                  valor: _textoDia(),
                  onTap: _elegirFecha,
                ),
                const SizedBox(width: 10),
                _campoCuando(
                  icono: Icons.schedule,
                  etiqueta: 'Hora',
                  valor: _textoHora(),
                  onTap: _elegirHora,
                ),
              ],
            ),
            const SizedBox(height: 24),

            // SECCIÓN: LOCALIZACIÓN DEL RECINTO
            _tituloSeccion('Dónde'),

            // Botón GPS actual
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: _obteniendoGps
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location, color: AppColors.primary),
              label: Text(_obteniendoGps ? 'Obteniendo GPS...' : 'Usar mi ubicación actual'),
              onPressed: _obteniendoGps ? null : _usarUbicacionActual,
            ),
            const SizedBox(height: 12),

            // Buscador predictivo sincronizado
            _etiqueta('Buscar recinto o calle por nombre'),
            Autocomplete<Map<String, dynamic>>(
            displayStringForOption: (opt) => opt['direccion'] ?? '',
            optionsBuilder: (TextEditingValue textVal) async {
              return await _buscarEnNominatim(textVal.text);
            },
            onSelected: (seleccion) {
              final lat = seleccion['lat'] as double;
              final lon = seleccion['lon'] as double;
              final punto = LatLng(lat, lon);

              setState(() {
                _posicionElegida = punto;
                _direccionCtrl.text = seleccion['direccion'] ?? '';
                _comunaCtrl.text = seleccion['comuna'] ?? '';
                _sincronizarRegion();
              });

              _mapController.move(punto, 15.5);
            },
            fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
              // Guardar la referencia al controlador para sincronizarlo con el GPS
              _autocompleteTextCtrl = controller;

              return TextField(
                controller: controller,
                focusNode: focusNode,
                decoration: _decoracionTexto(
                  'Buscar recinto o calle por nombre',
                  'Ej: Santa Pilar 11091, Cancha San Miguel...',
                  prefijo: const Icon(Icons.search),
                  sufijo: controller.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Borrar',
                          icon: const Icon(Icons.clear, size: 20),
                          onPressed: () {
                            controller.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              );
            },
            optionsViewBuilder: (context, onSelected, options) {
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4.0,
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 250, maxWidth: 340),
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (ctx, index) {
                        final opt = options.elementAt(index);
                        final comuna = opt['comuna'] ?? '';
                        return ListTile(
                          leading: const Icon(Icons.location_on, color: AppColors.primary),
                          title: Text(
                            opt['direccion'],
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          subtitle: Text(
                            comuna.isNotEmpty ? '$comuna • ${opt['display_name']}' : opt['display_name'],
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          onTap: () => onSelected(opt),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
            ),
            const SizedBox(height: 12),

            // Campos de autocompletado ordenados verticalmente (evita cortes)
            _etiqueta('Dirección / recinto *'),
            TextFormField(
              controller: _direccionCtrl,
              readOnly: true,
              decoration: _decoracionTexto(
                'Dirección / Recinto asignado *',
                '',
                prefijo: const Icon(Icons.place_outlined, color: AppColors.muted),
              ),
              validator: (v) => v!.isEmpty ? 'Selecciona una ubicación arriba' : null,
            ),
            const SizedBox(height: 10),
            _etiqueta('Región'),
            DropdownButtonFormField<String>(
              key: ValueKey('region_$_regionSel'),
              initialValue: _regionSel,
              isExpanded: true,
              menuMaxHeight: 360,
              decoration: _decoracionTexto('Región', '', prefijo: const Icon(Icons.map_outlined, color: AppColors.primary)),
              items: comunasPorRegion.keys
                  .map((reg) => DropdownMenuItem(value: reg, child: Text(reg)))
                  .toList(),
              onChanged: (val) {
                if (val != null && val != _regionSel) {
                  // Al cambiar de región hay que volver a elegir la comuna.
                  setState(() {
                    _regionSel = val;
                    _comunaCtrl.text = '';
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            _etiqueta('Comuna *'),
            DropdownButtonFormField<String>(
              key: ValueKey('comuna_${_regionSel}_${_comunaCtrl.text}'),
              initialValue: (comunasPorRegion[_regionSel] ?? const <String>[]).contains(_comunaCtrl.text)
                  ? _comunaCtrl.text
                  : null,
              isExpanded: true,
              menuMaxHeight: 360,
              hint: const Text('Elige la comuna'),
              decoration: _decoracionTexto('Comuna', '', prefijo: const Icon(Icons.location_city_outlined, color: AppColors.primary)),
              items: (comunasPorRegion[_regionSel] ?? const <String>[])
                  .map((com) => DropdownMenuItem(value: com, child: Text(com)))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _comunaCtrl.text = val);
              },
              validator: (v) => (v == null || v.isEmpty) ? 'Elige la comuna' : null,
            ),
            const SizedBox(height: 16),

            // Previsualización en Minimapa (MapTiler Streets-v2)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Previsualización en mapa:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                if (_posicionElegida != null)
                  Text(
                    '${_posicionElegida!.latitude.toStringAsFixed(4)}, ${_posicionElegida!.longitude.toStringAsFixed(4)}',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              height: 200,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.line),
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _posicionElegida ?? const LatLng(-33.4489, -70.6693),
                  initialZoom: 14.0,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: AppConfig.mapTilesUrl,
                    userAgentPackageName: 'com.example.matchdeportivo',
                    maxNativeZoom: 19,
                  ),
                  if (_posicionElegida != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _posicionElegida!,
                          width: 45,
                          height: 45,
                          child: const Icon(Icons.location_on, color: AppColors.primary, size: 45),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _elegirPuntoEnMapa,
                icon: const Icon(Icons.edit_location_alt_outlined),
                label: const Text('Elegir punto de inicio en el mapa'),
              ),
            ),
            const SizedBox(height: 20),
            _resumen(),
          ],
        ),
      ),
    );
  }
}