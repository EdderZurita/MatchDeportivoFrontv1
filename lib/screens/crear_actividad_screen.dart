import 'dart:async';
import 'dart:ui' as ui;

import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../services/actividades_api.dart';
import '../utils/deporte_icono.dart';
import '../utils/regiones_chile.dart';
import '../utils/ubicacion.dart';
import '../utils/geocodificacion.dart';
import 'elegir_punto_screen.dart';
import 'suscripcion_premium_screen.dart';

/// Borde de "caja" para campos con la etiqueta adentro (estilo relleno de Material, pero con
/// el contorno completo y redondeado en vez de solo la línea de abajo).
class _BordeCaja extends UnderlineInputBorder {
  const _BordeCaja({super.borderSide = const BorderSide()})
      : super(borderRadius: const BorderRadius.all(Radius.circular(12)));

  @override
  _BordeCaja copyWith({BorderSide? borderSide, BorderRadius? borderRadius}) =>
      _BordeCaja(borderSide: borderSide ?? this.borderSide);

  @override
  ui.Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      ui.Path()..addRRect(borderRadius.toRRect(rect).deflate(borderSide.width));

  @override
  ui.Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      ui.Path()..addRRect(borderRadius.toRRect(rect));

  @override
  _BordeCaja scale(double t) => _BordeCaja(borderSide: borderSide.scale(t));

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is _BordeCaja) return _BordeCaja(borderSide: BorderSide.lerp(a.borderSide, borderSide, t));
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is _BordeCaja) return _BordeCaja(borderSide: BorderSide.lerp(borderSide, b.borderSide, t));
    return super.lerpTo(b, t);
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none) return;
    canvas.drawRRect(
      borderRadius.toRRect(rect).deflate(borderSide.width / 2),
      borderSide.toPaint(),
    );
  }
}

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

  String _deporte = 'FUTBOL';
  String _nivel = 'INTERMEDIO';
  DateTime _fechaHora = DateTime.now().add(const Duration(hours: 2));
  // Hora de término: por defecto una hora y media después del inicio.
  DateTime _fechaFin = DateTime.now().add(const Duration(hours: 2, minutes: 90));
  LatLng? _posicionElegida;
  bool _guardando = false;
  bool _obteniendoGps = false;
  // Si la persona ya eligió el punto a mano, el GPS del arranque no debe pisarlo.
  bool _puntoManual = false;

  // Última dirección que salió del mapa o del GPS (o la que ya traía el partido al editarlo).
  // Si el texto del campo es distinto, esa dirección fue escrita a mano y el pin no se movió.
  String _direccionUbicada = '';

  // Sugerencias de lugares bajo el campo Dirección: 350 ms sin teclear y desde 3 letras.
  Timer? _debounceDireccion;
  int _ticketDireccion = 0;
  List<UbicacionElegida> _sugerenciasDireccion = [];
  final Map<String, List<UbicacionElegida>> _cacheSugerencias = {};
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
    _direccionUbicada = _direccionCtrl.text.trim();
    _comunaCtrl = TextEditingController(text: a?['comuna'] ?? '');
    _cuposCtrl = TextEditingController(text: a != null ? a['cupos_totales'].toString() : '10');
    _sincronizarRegion();

    if (a != null) {
      _deporte = a['deporte'] ?? 'FUTBOL';
      _nivel = a['nivel_esperado'] ?? 'INTERMEDIO';
      _fechaHora = DateTime.tryParse(a['fecha_hora'] ?? '') ?? DateTime.now().add(const Duration(hours: 2));
      _fechaFin = DateTime.tryParse(a['fecha_fin'] ?? a['fecha_fin_efectiva'] ?? '') ??
          _fechaHora.add(const Duration(minutes: 90));
      _posicionElegida = LatLng(
        double.parse(a['latitud'].toString()),
        double.parse(a['longitud'].toString()),
      );
    } else {
      _posicionElegida = const LatLng(-33.4489, -70.6693);
      // Para un partido nuevo, parte en la ubicación actual (si hay permiso); se puede cambiar a mano.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _usarUbicacionActual(silencioso: true);
      });
    }
  }

  @override
  void dispose() {
    _debounceDireccion?.cancel();
    _tituloCtrl.dispose();
    _descCtrl.dispose();
    _direccionCtrl.dispose();
    _comunaCtrl.dispose();
    _cuposCtrl.dispose();
    super.dispose();
  }

  // Mapa grande de solo lectura: se toca para abrir el selector a pantalla completa.
  Widget _tarjetaMapa() {
    final centro = _posicionElegida ?? const LatLng(-33.4489, -70.6693);
    return GestureDetector(
      onTap: _elegirPuntoEnMapa,
      child: Container(
        height: 170,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            IgnorePointer(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: centro,
                  initialZoom: 16,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  TileLayer(
                    urlTemplate: AppConfig.mapTilesUrl,
                    userAgentPackageName: 'com.example.matchdeportivo',
                    maxNativeZoom: 19,
                  ),
                ],
              ),
            ),
            // El mapa siempre queda centrado en el punto, así que el pin va fijo al centro.
            const IgnorePointer(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 36),
                  child: Icon(Icons.location_on, color: AppColors.primary, size: 36),
                ),
              ),
            ),
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.touch_app_outlined, size: 16, color: AppColors.primary),
                    SizedBox(width: 4),
                    Text('Toca para cambiar el punto',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ink)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Toma el GPS y rellena dirección y comuna. `silencioso` = al abrir la pantalla: sin avisos de error
  // y sin pisar lo que la persona ya haya escrito.
  Future<void> _usarUbicacionActual({bool silencioso = false}) async {
    if (_obteniendoGps) return;
    setState(() => _obteniendoGps = true);

    void aviso(String msg) {
      if (silencioso || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        aviso('Por favor, activa el GPS de tu teléfono.');
        return;
      }
      var permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      if (permiso == LocationPermission.denied) return;
      if (permiso == LocationPermission.deniedForever) {
        aviso('Permisos de GPS denegados en la configuración del teléfono.');
        return;
      }

      final pos = await obtenerPosicion();
      if (pos == null) {
        aviso('No pudimos obtener tu ubicación. Prueba al aire libre o usa "Cambiar punto".');
        return;
      }

      final u = await geocodificarInverso(LatLng(pos.latitude, pos.longitude));
      if (!mounted || (silencioso && _puntoManual)) return;
      setState(() {
        _posicionElegida = u.punto;
        if (u.direccion.isNotEmpty && (!silencioso || _direccionCtrl.text.trim().isEmpty)) {
          _direccionCtrl.text = u.direccion;
          _direccionUbicada = u.direccion.trim();
        }
        if (u.comuna.isNotEmpty && (!silencioso || _comunaCtrl.text.trim().isEmpty)) {
          _comunaCtrl.text = u.comuna;
        }
        _sincronizarRegion();
      });
      _mapController.move(u.punto, 16);
    } catch (e) {
      aviso('No se pudo usar el GPS. Usa "Cambiar punto" para ubicarlo en el mapa.');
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
      _puntoManual = true;
      _posicionElegida = u.punto;
      if (u.direccion.isNotEmpty) {
        _direccionCtrl.text = u.direccion;
        _direccionUbicada = u.direccion.trim();
      }
      if (u.comuna.isNotEmpty) _comunaCtrl.text = u.comuna;
      _sincronizarRegion();
    });
    _mapController.move(u.punto, 16);
  }

  // Se llama solo cuando la persona escribe en el campo (no cuando lo rellenan el mapa o el GPS).
  void _alEscribirDireccion(String texto) {
    setState(() {});
    _debounceDireccion?.cancel();
    final t = texto.trim();
    if (t.length < 3) {
      _ticketDireccion++;
      if (_sugerenciasDireccion.isNotEmpty) setState(() => _sugerenciasDireccion = []);
      return;
    }
    _debounceDireccion = Timer(const Duration(milliseconds: 350), () => _pedirSugerenciasDireccion(t));
  }

  Future<void> _pedirSugerenciasDireccion(String texto) async {
    final mio = ++_ticketDireccion;
    final clave = texto.toLowerCase();
    var r = _cacheSugerencias[clave];
    if (r == null) {
      r = await sugerirLugares(texto, cerca: _posicionElegida);
      if (r.isNotEmpty) _cacheSugerencias[clave] = r;
    }
    if (!mounted || mio != _ticketDireccion) return;
    setState(() => _sugerenciasDireccion = r!);
  }

  // Elegir una sugerencia mueve el pin y rellena dirección, comuna y región.
  void _elegirSugerenciaDireccion(UbicacionElegida u) {
    _debounceDireccion?.cancel();
    _ticketDireccion++;
    FocusScope.of(context).unfocus();
    setState(() {
      _sugerenciasDireccion = [];
      _puntoManual = true;
      _posicionElegida = u.punto;
      if (u.direccion.isNotEmpty) {
        _direccionCtrl.text = u.direccion;
        _direccionUbicada = u.direccion.trim();
      }
      if (u.comuna.isNotEmpty) _comunaCtrl.text = u.comuna;
      _sincronizarRegion();
    });
    _mapController.move(u.punto, 16);
  }

  // La dirección está escrita a mano (distinta de la que dio el mapa o el GPS).
  bool get _direccionSinUbicar {
    final t = _direccionCtrl.text.trim();
    return t.isNotEmpty && t.toLowerCase() != _direccionUbicada.toLowerCase();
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
    _moverInicio(nueva);
  }

  // Cambia el inicio y corre el término para conservar la duración.
  void _moverInicio(DateTime nuevoInicio) {
    final duracion = _fechaFin.difference(_fechaHora);
    setState(() {
      _fechaHora = nuevoInicio;
      _fechaFin = nuevoInicio.add(duracion);
    });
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
    _moverInicio(nueva);
  }

  Future<void> _elegirHoraFin() async {
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_fechaFin),
      helpText: 'Hora de término',
    );
    if (hora == null || !mounted) return;
    var fin = DateTime(_fechaHora.year, _fechaHora.month, _fechaHora.day, hora.hour, hora.minute);
    // Si la hora elegida no es posterior al inicio, el partido termina pasada la medianoche.
    if (!fin.isAfter(_fechaHora)) fin = fin.add(const Duration(days: 1));
    setState(() => _fechaFin = fin);
  }

  String _textoDuracion() {
    final m = _fechaFin.difference(_fechaHora).inMinutes;
    final h = m ~/ 60;
    final r = m % 60;
    if (h == 0) return '$r min';
    return r == 0 ? '$h h' : '$h h $r min';
  }

  bool get _duracionValida {
    final m = _fechaFin.difference(_fechaHora).inMinutes;
    return m > 0 && m <= 12 * 60;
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

    if (!_duracionValida) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El partido no puede durar más de 12 horas. Ajusta la hora de término.'),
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
      'fecha_fin': _fechaFin.toUtc().toIso8601String(),
      'direccion': _direccionCtrl.text.trim(),
      'comuna': _comunaCtrl.text.trim(),
      'latitud': double.parse(_posicionElegida!.latitude.toStringAsFixed(6)),
      'longitud': double.parse(_posicionElegida!.longitude.toStringAsFixed(6)),
      'cupos_totales': int.parse(_cuposCtrl.text.trim()),
      'estado': 'ABIERTA',
    };

    final esEdicion = widget.actividadExistente != null;
    final Map<String, dynamic> respuesta = esEdicion
        ? await ActividadesApi.editarActividadConDetalle(widget.actividadExistente!['id'], payload)
        : await ActividadesApi.crearActividadConDetalle(payload);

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

  String _textoHoraFin() {
    final hh = _fechaFin.hour.toString().padLeft(2, '0');
    final mm = _fechaFin.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  // Aviso bajo los campos: duración, y el día de término si pasa de medianoche.
  String _resumenDuracion() {
    if (!_duracionValida) return 'Dura ${_textoDuracion()}: el máximo son 12 h. Ajusta la hora de término.';
    final pasaDeDia = !_mismaFecha(_fechaHora, _fechaFin);
    final dia = '${_dias[_fechaFin.weekday - 1]} ${_fechaFin.day} ${_meses[_fechaFin.month - 1]}';
    return pasaDeDia
        ? 'Termina el $dia a las ${_textoHoraFin()} · ${_textoDuracion()}.'
        : 'Duración: ${_textoDuracion()}.';
  }

  Widget _campoCuando({required IconData icono, required String etiqueta, required String valor, required VoidCallback onTap}) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.fieldBorder),
          ),
          child: Row(
            children: [
              Icon(icono, color: AppColors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(etiqueta,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted)),
                    Text(valor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink)),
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

  // La etiqueta va dentro de la caja, arriba y pequeña (siempre visible, también con el campo vacío).
  InputDecoration _decoracionTexto(String etiqueta, String pista, {Widget? prefijo, Widget? sufijo}) {
    _BordeCaja borde(Color c, [double w = 1.2]) => _BordeCaja(borderSide: BorderSide(color: c, width: w));
    const estiloEtiqueta = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.muted);
    return InputDecoration(
      labelText: etiqueta,
      labelStyle: estiloEtiqueta,
      floatingLabelStyle: estiloEtiqueta,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: pista.isEmpty ? null : pista,
      hintStyle: const TextStyle(fontSize: 15, color: AppColors.muted),
      prefixIcon: prefijo,
      suffixIcon: sufijo,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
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
    return '$dia · $hh:$mm a ${_textoHoraFin()} hrs';
  }

  Widget _chipSeleccion({
    required bool activo,
    required VoidCallback? onTap,
    required Widget hijo,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: padding,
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
    return LayoutBuilder(builder: (context, c) {
      const espacio = 8.0;
      final ancho = (c.maxWidth - espacio * 2) / 3;
      return Wrap(
        spacing: espacio,
        runSpacing: espacio,
        children: _deportes.map((d) {
          final activo = _deporte == d['val'];
          return SizedBox(
            width: ancho,
            height: 46,
            child: _chipSeleccion(
              activo: activo,
              onTap: () => setState(() => _deporte = d['val']!),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              hijo: Row(
                children: [
                  IconoDeporte(deporte: d['val'], size: 28),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      d['label']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: activo ? FontWeight.w800 : FontWeight.w600,
                        color: activo ? AppColors.primaryDark : AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      );
    });
  }

  // Caja con la etiqueta chica adentro, para controles que no son un campo de texto.
  Widget _cajaConEtiqueta(String etiqueta, Widget hijo) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted)),
          const SizedBox(height: 6),
          hijo,
        ],
      ),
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
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _chipSeleccion(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              activo: _nivel == niveles[i][0],
              onTap: () => setState(() => _nivel = niveles[i][0]),
              hijo: Center(
                child: Text(
                  niveles[i][1],
                  style: TextStyle(
                    fontSize: 13,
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
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: onTap == null ? AppColors.line : AppColors.primarySoft,
          border: Border.all(color: onTap == null ? AppColors.line : AppColors.primaryBorder),
        ),
        child: Icon(icono, size: 20, color: onTap == null ? AppColors.muted : AppColors.primary),
      ),
    );
  }

  Widget _selectorCupos() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.fieldBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.groups_outlined, color: AppColors.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cupos totales',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted)),
                Text('Contándote · ${(_cupos - 1).clamp(0, 49)} libres',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.ink)),
              ],
            ),
          ),
          _botonRedondo(Icons.remove, _cupos > 2 ? () => _cambiarCupos(-1) : null),
          SizedBox(
            width: 40,
            child: Text(
              '$_cupos',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.ink),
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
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
                    style: const TextStyle(color: Colors.white, fontSize: 13.5)),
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

  Widget _tituloSeccion(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        texto.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: AppColors.primary,
        ),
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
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
                      style: const TextStyle(fontSize: 15),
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
            _tituloSeccion('¿Qué vas a jugar?'),
            _selectorDeporte(),
            const SizedBox(height: 28),

            _tituloSeccion('Detalles'),
            TextFormField(
              controller: _tituloCtrl,
              decoration: _decoracionTexto('Título de la actividad *', 'Ej: Pichanga 7 vs 7'),
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => v!.trim().isEmpty ? 'Ingresa un título' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _descCtrl,
              minLines: 2,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: _decoracionTexto('Detalles (opcional)', 'Qué llevar, tipo de cancha, reglas...'),
            ),
            const SizedBox(height: 10),
            _cajaConEtiqueta('Nivel esperado', _selectorNivel()),
            const SizedBox(height: 10),
            _selectorCupos(),
            const SizedBox(height: 28),

            _tituloSeccion('¿Cuándo?'),
            Row(
              children: [
                _campoCuando(
                  icono: Icons.calendar_today_outlined,
                  etiqueta: 'Fecha',
                  valor: _textoDia(),
                  onTap: _elegirFecha,
                ),
                const SizedBox(width: 10),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _campoCuando(
                  icono: Icons.schedule,
                  etiqueta: 'Hora de inicio',
                  valor: _textoHora(),
                  onTap: _elegirHora,
                ),
                const SizedBox(width: 10),
                _campoCuando(
                  icono: Icons.flag_outlined,
                  etiqueta: 'Hora de término',
                  valor: _textoHoraFin(),
                  onTap: _elegirHoraFin,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _resumenDuracion(),
              style: TextStyle(
                fontSize: 13,
                color: _duracionValida ? AppColors.muted : AppColors.danger,
                fontWeight: _duracionValida ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 28),

            _tituloSeccion('¿Dónde?'),
            _tarjetaMapa(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _obteniendoGps
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location, size: 18, color: AppColors.primary),
                    label: Text(_obteniendoGps ? 'Buscando…' : 'Mi ubicación'),
                    onPressed: _obteniendoGps ? null : () => _usarUbicacionActual(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                    label: const Text('Cambiar punto'),
                    onPressed: _elegirPuntoEnMapa,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            TextFormField(
              controller: _direccionCtrl,
              textCapitalization: TextCapitalization.sentences,
              onChanged: _alEscribirDireccion,
              decoration: _decoracionTexto(
                'Dirección o recinto *',
                'Ej: Cancha Los Aromos, Av. Matta 123',
                prefijo: const Icon(Icons.place_outlined, size: 20, color: AppColors.muted),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Escribe la dirección o el nombre del recinto' : null,
            ),
            if (_sugerenciasDireccion.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 6),
                constraints: const BoxConstraints(maxHeight: 240),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.line),
                  boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _sugerenciasDireccion.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = _sugerenciasDireccion[i];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined, color: AppColors.primary),
                      title: Text(r.direccion.isEmpty ? 'Punto en el mapa' : r.direccion,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: r.comuna.isEmpty ? null : Text(r.comuna),
                      onTap: () => _elegirSugerenciaDireccion(r),
                    );
                  },
                ),
              ),
            if (_direccionSinUbicar && _sugerenciasDireccion.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, size: 16, color: AppColors.warning),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.3),
                          children: [
                            const TextSpan(text: 'Escribir la dirección no mueve el pin del mapa. Si el lugar es otro, usa '),
                            TextSpan(
                              text: 'Cambiar punto',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('region_$_regionSel'),
                    initialValue: _regionSel,
                    isExpanded: true,
                    menuMaxHeight: 360,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink),
                    decoration: _decoracionTexto('Región', ''),
                    items: comunasPorRegion.keys
                        .map((reg) => DropdownMenuItem(value: reg, child: Text(reg, overflow: TextOverflow.ellipsis)))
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
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('comuna_${_regionSel}_${_comunaCtrl.text}'),
                    initialValue: (comunasPorRegion[_regionSel] ?? const <String>[]).contains(_comunaCtrl.text)
                        ? _comunaCtrl.text
                        : null,
                    isExpanded: true,
                    menuMaxHeight: 360,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink),
                    hint: const Text('Elige', style: TextStyle(fontSize: 14, color: AppColors.muted)),
                    decoration: _decoracionTexto('Comuna *', ''),
                    items: (comunasPorRegion[_regionSel] ?? const <String>[])
                        .map((com) => DropdownMenuItem(value: com, child: Text(com, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _comunaCtrl.text = val);
                    },
                    validator: (v) => (v == null || v.isEmpty) ? 'Elige la comuna' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            _resumen(),
          ],
        ),
      ),
    );
  }
}