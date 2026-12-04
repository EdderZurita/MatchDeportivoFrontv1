import 'package:flutter/material.dart';
import '../widgets/horario_cuadros.dart';
import '../theme/app_theme.dart';
import '../widgets/estados.dart';
import 'mapa_screen.dart' show MapaScreenState;
import 'package:geolocator/geolocator.dart';
import '../services/actividades_api.dart';
import '../utils/deporte_icono.dart';
import '../utils/geo_utils.dart';
import '../utils/ubicacion.dart';
import 'detalle_actividad_screen.dart';
import 'suscripcion_premium_screen.dart';

class ActividadesScreen extends StatefulWidget {
  /// Sin sesión solo se muestra «Explorar»; con sesión se suma «Para ti».
  final bool conSesion;

  const ActividadesScreen({super.key, this.conSesion = false});

  @override
  State<ActividadesScreen> createState() => _ActividadesScreenState();
}

class _ActividadesScreenState extends State<ActividadesScreen> {
  final FocusNode _searchFocusNode = FocusNode();
  List<dynamic> _todasActividades = [];
  List<dynamic> _actividadesRecomendadas = [];
  bool _cargando = true;
  bool _errorCarga = false;
  bool _esPremium = true;
  Position? _miPosicion;

  // Filtros manuales de búsqueda
  String _busquedaTexto = '';
  String _deporteSeleccionado = 'TODOS';
  String _nivelSeleccionado = 'TODOS';
  double? _radioMaximoKm;
  bool _soloConCupos = false;

  final List<String> _deportes = [
    'TODOS',
    'Fútbol',
    'Básquetbol',
    'Pádel',
    'Tenis',
    'Voleibol',
    'Running',
  ];

  final List<String> _niveles = [
    'TODOS',
    'Principiante',
    'Intermedio',
    'Avanzado',
  ];

  @override
  void initState() {
    super.initState();
    _inicializarDatos();
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _inicializarDatos() async {
    setState(() => _cargando = true);
    // La ubicación solo sirve para calcular distancias: no debe frenar la lista.
    // (Antes se esperaba hasta 12 s al GPS ANTES de pedir los partidos.)
    final ubicacion = _obtenerUbicacionActual();
    _errorCarga = false;
    await Future.wait([
      _cargarActividades(),
      _cargarRecomendadas(),
    ]);
    if (mounted) setState(() => _cargando = false);
    await ubicacion;
  }

  // Calcula la distancia de cada recomendado cuando la ubicación llega después de los datos.
  void _recalcularDistancias() {
    final pos = _miPosicion;
    if (pos == null) return;
    for (final act in _actividadesRecomendadas) {
      if (act is! Map<String, dynamic>) continue;
      final lat = double.tryParse('${act['latitud'] ?? act['latitude'] ?? ''}');
      final lng = double.tryParse('${act['longitud'] ?? act['longitude'] ?? ''}');
      if (lat == null || lng == null) continue;
      act['_distancia_calculada'] =
          GeoUtils.calcularDistanciaHaversine(pos.latitude, pos.longitude, lat, lng);
    }
  }

  Future<void> _obtenerUbicacionActual() async {
    try {
      // El Mapa pide primero el permiso de ubicación; Android no admite dos diálogos
      // de permisos a la vez, así que se espera a que termine.
      await MapaScreenState.permisosListos.future
          .timeout(const Duration(seconds: 120), onTimeout: () {});
      final habilitado = await Geolocator.isLocationServiceEnabled();
      if (!habilitado) return;

      LocationPermission permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
        if (permiso == LocationPermission.denied) return;
      }
      if (permiso == LocationPermission.deniedForever) return;

      // Última ubicación conocida (instantánea) o, si no hay, una lectura nueva.
      final pos = await obtenerPosicion(espera: const Duration(seconds: 12));
      if (pos == null) return;
      if (mounted) {
        setState(() {
          _miPosicion = pos;
          _recalcularDistancias();
        });
      }
    } catch (_) {}
  }

  // Filtra solo actividades activas (no canceladas/finalizadas y con fecha futura)
  bool _esActividadActiva(Map<String, dynamic> act) {
    final estado = (act['estado'] ?? '').toString().toUpperCase();
    if (estado == 'CANCELADA' || estado == 'FINALIZADA') {
      return false;
    }

    final fecha = DateTime.tryParse(act['fecha_hora']?.toString() ?? '');
    if (fecha == null || !fecha.isAfter(DateTime.now())) {
      return false;
    }

    return true;
  }

  Future<void> _cargarActividades() async {
    final lista = await ActividadesApi.getActividadesOrNull();
    if (!mounted) return;
    if (lista == null) {
      setState(() => _errorCarga = true);
      return;
    }
    final data = lista;
    setState(() {
      _todasActividades = data
          .where((a) => a is Map && _esActividadActiva(Map<String, dynamic>.from(a)))
          .toList();
    });
  }

  // Carga y validación de acceso al motor de Matchmaking
  Future<void> _cargarRecomendadas() async {
    final dynamic resp = await ActividadesApi.getActividadesRecomendadas();
    if (!mounted) return;

    bool esPrem = true;
    List<dynamic> data = [];

    // Compatibilidad tanto si devuelve Map (con es_premium) como List directa
    if (resp is Map) {
      esPrem = resp['es_premium'] ?? false;
      data = (resp['data'] as List<dynamic>?) ?? [];
    } else if (resp is List) {
      data = resp;
      esPrem = true;
    }

    final procesadas = data
        .whereType()
        .map((act) => Map<String, dynamic>.from(act))
        .where(_esActividadActiva)
        .map((actMap) {
      final latRaw = actMap['latitud'] ?? actMap['latitude'];
      final lngRaw = actMap['longitud'] ?? actMap['longitude'];
      final lat = double.tryParse(latRaw?.toString() ?? '');
      final lng = double.tryParse(lngRaw?.toString() ?? '');

      if (_miPosicion != null && lat != null && lng != null) {
        actMap['_distancia_calculada'] = GeoUtils.calcularDistanciaHaversine(
          _miPosicion!.latitude,
          _miPosicion!.longitude,
          lat,
          lng,
        );
      }
      return actMap;
    }).toList();

    setState(() {
      _esPremium = esPrem;
      _actividadesRecomendadas = procesadas;
    });
  }

  /// Cuántas actividades hay por deporte, con los demás filtros aplicados
  /// (búsqueda, nivel, cupos, radio) pero sin el filtro de deporte.
  Map<String, int> _contarPorDeporte() {
    final base = _filtrarYOrdenar(ignorarDeporte: true);
    final conteo = <String, int>{'TODOS': base.length};
    for (final dep in _deportes) {
      if (dep == 'TODOS') continue;
      final clave = dep.toLowerCase();
      conteo[dep] = base.where((a) {
        final nombre = (a['deporte_display'] ?? a['deporte'] ?? '').toString().toLowerCase();
        return nombre.contains(clave);
      }).length;
    }
    return conteo;
  }

  List<dynamic> _filtrarYOrdenar({bool ignorarDeporte = false}) {
    final resultado = <dynamic>[];

    for (final act in _todasActividades) {
      final actMap = Map<String, dynamic>.from(act);
      if (!_esActividadActiva(actMap)) continue;

      final titulo = (actMap['titulo'] ?? '').toString().toLowerCase();
      final comuna = (actMap['comuna'] ?? '').toString().toLowerCase();
      final direccion = (actMap['direccion'] ?? '').toString().toLowerCase();
      final deporte = (actMap['deporte_display'] ?? actMap['deporte'] ?? '').toString().toLowerCase();

      final nivelRaw = (actMap['nivel_esperado'] ??
          actMap['nivel_esperado_display'] ??
          actMap['nivel'] ??
          actMap['nivel_display'] ??
          '')
          .toString()
          .toLowerCase();

      final cupos = actMap['cupos_disponibles'] ?? 0;

      // 1. Filtro por búsqueda de texto
      if (_busquedaTexto.isNotEmpty) {
        final query = _busquedaTexto.toLowerCase();
        if (!titulo.contains(query) && !comuna.contains(query) && !direccion.contains(query)) {
          continue;
        }
      }

      // 2. Filtro por deporte
      if (!ignorarDeporte && _deporteSeleccionado != 'TODOS') {
        final depFiltro = _deporteSeleccionado.toLowerCase();
        if (!deporte.contains(depFiltro)) {
          continue;
        }
      }

      // 3. Filtro por Nivel de Juego
      if (_nivelSeleccionado != 'TODOS') {
        final nivFiltro = _nivelSeleccionado.toLowerCase();
        if (nivelRaw.isEmpty) continue;

        bool coincideNivel = false;
        if (nivFiltro.startsWith('princ') &&
            (nivelRaw.contains('princ') || nivelRaw == 'pr' || nivelRaw.contains('basic'))) {
          coincideNivel = true;
        } else if (nivFiltro.startsWith('inter') &&
            (nivelRaw.contains('inter') || nivelRaw == 'int' || nivelRaw.contains('medio'))) {
          coincideNivel = true;
        } else if (nivFiltro.startsWith('avan') &&
            (nivelRaw.contains('avan') || nivelRaw == 'av' || nivelRaw.contains('alto'))) {
          coincideNivel = true;
        } else if (nivelRaw.contains(nivFiltro)) {
          coincideNivel = true;
        }

        if (!coincideNivel) continue;
      }

      // 4. Filtro por cupos
      if (_soloConCupos && cupos <= 0) continue;

      // 5. Cálculo Haversine
      double? distanciaKm;
      final latRaw = actMap['latitud'] ?? actMap['latitude'];
      final lngRaw = actMap['longitud'] ?? actMap['longitude'];
      final lat = double.tryParse(latRaw?.toString() ?? '');
      final lng = double.tryParse(lngRaw?.toString() ?? '');

      if (_miPosicion != null && lat != null && lng != null) {
        distanciaKm = GeoUtils.calcularDistanciaHaversine(
          _miPosicion!.latitude,
          _miPosicion!.longitude,
          lat,
          lng,
        );
      }

      // 6. Filtro por radio de distancia
      if (_radioMaximoKm != null) {
        if (distanciaKm == null || distanciaKm > _radioMaximoKm!) {
          continue;
        }
      }

      actMap['_distancia_calculada'] = distanciaKm;
      resultado.add(actMap);
    }

    if (_miPosicion != null) {
      resultado.sort((a, b) {
        final distA = a['_distancia_calculada'] as double? ?? 999999.0;
        final distB = b['_distancia_calculada'] as double? ?? 999999.0;
        return distA.compareTo(distB);
      });
    } else {
      resultado.sort((a, b) {
        final fechaA = DateTime.tryParse(a['fecha_hora'] ?? '') ?? DateTime.now();
        final fechaB = DateTime.tryParse(b['fecha_hora'] ?? '') ?? DateTime.now();
        return fechaA.compareTo(fechaB);
      });
    }

    return resultado;
  }

  void _abrirModalFiltros() {
    FocusScope.of(context).unfocus();
    _searchFocusNode.unfocus();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Filtros de Búsqueda',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              _deporteSeleccionado = 'TODOS';
                              _nivelSeleccionado = 'TODOS';
                              _radioMaximoKm = null;
                              _soloConCupos = false;
                            });
                            setState(() {});
                          },
                          child: const Text('Restablecer'),
                        )
                      ],
                    ),
                    const Divider(),

                    const Text('Deporte:', style: TextStyle(fontWeight: FontWeight.bold)),
                    Wrap(
                      spacing: 8,
                      children: _deportes.map((dep) {
                        final sel = _deporteSeleccionado == dep;
                        return ChoiceChip(
                          label: Text(dep),
                          selected: sel,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => _deporteSeleccionado = dep);
                              setState(() {});
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),

                    const Text(
                      'Radio Máximo de Distancia (Haversine):',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Sin límite'),
                          selected: _radioMaximoKm == null,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => _radioMaximoKm = null);
                              setState(() {});
                            }
                          },
                        ),
                        ChoiceChip(
                          label: const Text('< 5 km'),
                          selected: _radioMaximoKm == 5.0,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => _radioMaximoKm = 5.0);
                              setState(() {});
                            }
                          },
                        ),
                        ChoiceChip(
                          label: const Text('< 10 km'),
                          selected: _radioMaximoKm == 10.0,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => _radioMaximoKm = 10.0);
                              setState(() {});
                            }
                          },
                        ),
                        ChoiceChip(
                          label: const Text('< 25 km'),
                          selected: _radioMaximoKm == 25.0,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => _radioMaximoKm = 25.0);
                              setState(() {});
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    const Text('Nivel de Juego:', style: TextStyle(fontWeight: FontWeight.bold)),
                    Wrap(
                      spacing: 8,
                      children: _niveles.map((niv) {
                        final sel = _nivelSeleccionado == niv;
                        return ChoiceChip(
                          label: Text(niv),
                          selected: sel,
                          onSelected: (val) {
                            if (val) {
                              setModalState(() => _nivelSeleccionado = niv);
                              setState(() {});
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),

                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Solo partidos con cupos libres'),
                      value: _soloConCupos,
                      onChanged: (val) {
                        setModalState(() => _soloConCupos = val);
                        setState(() {});
                      },
                    ),

                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          _searchFocusNode.unfocus();
                          Navigator.pop(ctx);
                        },
                        child: const Text('Ver Resultados'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  static const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  static const _diasCortos = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

  Widget _pildora(String texto, Color fondo, Color color, {Widget? icono}) {
    return Container(
      padding: EdgeInsets.fromLTRB(icono != null ? 5 : 9, 3, 9, 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[icono, const SizedBox(width: 4)],
          Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }

  String _textoNivel(Map<String, dynamic> act) {
    final raw = '${act['nivel_esperado_display'] ?? act['nivel_esperado'] ?? ''}'.trim();
    if (raw.isEmpty) return '';
    final low = raw.toLowerCase();
    return low[0].toUpperCase() + low.substring(1);
  }

  Widget _encabezadoDia(DateTime dia) {
    final hoy = DateTime.now();
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    String texto;
    if (dia == h) {
      texto = 'HOY';
    } else if (dia == h.add(const Duration(days: 1))) {
      texto = 'MAÑANA';
    } else {
      texto = '${_diasCortos[dia.weekday - 1]} ${dia.day} ${_mesesCortos[dia.month - 1]}'.toUpperCase();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Text(
        texto,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.4),
      ),
    );
  }

  // Agrupa por día (cronológico); dentro de cada día respeta el orden previo (cercanía).
  List<Widget> _itemsPorDia(List<dynamic> acts) {
    final grupos = <DateTime, List<Map<String, dynamic>>>{};
    for (final a in acts) {
      final m = Map<String, dynamic>.from(a);
      final f = DateTime.tryParse('${m['fecha_hora']}')?.toLocal();
      final k = f == null ? DateTime(2100) : DateTime(f.year, f.month, f.day);
      grupos.putIfAbsent(k, () => []).add(m);
    }
    final dias = grupos.keys.toList()..sort();
    final out = <Widget>[];
    for (final d in dias) {
      out.add(_encabezadoDia(d));
      for (final m in grupos[d]!) {
        out.add(_buildTarjetaActividad(m));
      }
    }
    return out;
  }

  // Componente reutilizable para tarjetas de partido activo
  Widget _buildTarjetaActividad(Map<String, dynamic> act, {bool destacarMatch = false}) {
    final estadoMostrar = '${act['estado'] ?? 'ABIERTA'}';
    final double? distKm = act['_distancia_calculada'];
    final int? matchPct = act['porcentaje_match'] is int
        ? act['porcentaje_match']
        : int.tryParse(act['porcentaje_match']?.toString() ?? '');
    final int cuposLibres = int.tryParse('${act['cupos_disponibles'] ?? 0}') ?? 0;
    final bool destacada = destacarMatch && matchPct != null && matchPct >= 75;
    final bool abierta = estadoMostrar == 'ABIERTA';
    final nivel = _textoNivel(act);
    final deporteTxt = '${act['deporte_display'] ?? act['deporte'] ?? 'Deporte'}';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: destacada ? AppColors.primary : AppColors.line,
          width: destacada ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DetalleActividadScreen(actividad: act),
            ),
          );
          _cargarActividades();
          _cargarRecomendadas();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                act['titulo'] ?? 'Sin título',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${act['comuna'] ?? ''} ${act['direccion'] ?? ''}'.trim(),
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (distKm != null) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.near_me, size: 13, color: AppColors.muted),
                    const SizedBox(width: 3),
                    Text(
                      GeoUtils.formatearDistancia(distKm),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _pildora(
                    deporteTxt,
                    AppColors.primarySoft,
                    AppColors.primaryDark,
                    icono: IconoDeporte(deporte: '${act['deporte_display'] ?? act['deporte'] ?? ''}', size: 16),
                  ),
                  if (nivel.isNotEmpty) _pildora(nivel, const Color(0xFFF0F2EE), AppColors.ink),
                  if (matchPct != null)
                    _pildora(
                      '$matchPct% match',
                      matchPct >= 75
                          ? AppColors.primary
                          : (matchPct >= 50 ? AppColors.warning : AppColors.muted),
                      Colors.white,
                      icono: const Icon(Icons.bolt, color: AppColors.lime, size: 14),
                    ),
                  if (!abierta)
                    _pildora(estadoMostrar, const Color(0xFFFBE4E2), AppColors.danger)
                  else if (cuposLibres <= 0)
                    _pildora('Llena', const Color(0xFFFBE4E2), AppColors.danger)
                  else
                    _pildora(
                      cuposLibres == 1 ? '1 cupo' : '$cuposLibres cupos',
                      cuposLibres <= 2 ? const Color(0xFFFFF1CC) : AppColors.primarySoft,
                      cuposLibres <= 2 ? AppColors.warning : AppColors.primaryDark,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              HorarioCuadros(actividad: act),
            ],
          ),
        ),
      ),
    );
  }

  // Pestaña 1: Partidos Recomendados por Matchmaking (Protegida)
  Widget _buildTabMatchmaking() {
    // Si la cuenta no es Premium, muestra la vista promocional de bloqueo
    if (!_esPremium) {
      return RefreshIndicator(
        onRefresh: _inicializarDatos,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20.0),
          child: _buildVistaBloqueoPremium(),
        ),
      );
    }

    if (_actividadesRecomendadas.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.bolt_outlined, size: 64, color: AppColors.primaryBorder),
              const SizedBox(height: 12),
              const Text(
                'No hay partidos compatibles por ahora',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                'Asegúrate de configurar tus deportes preferidos, comuna y nivel de juego en tu perfil.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _inicializarDatos,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _actividadesRecomendadas.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Container(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primaryBorder),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: AppColors.primary, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Partidos ordenados por afinidad según tus deportes favoritos, comuna, nivel y reputación.',
                      style: TextStyle(fontSize: 12, color: AppColors.primaryDark),
                    ),
                  ),
                ],
              ),
            );
          }

          final act = _actividadesRecomendadas[index - 1];
          return _buildTarjetaActividad(act, destacarMatch: true);
        },
      ),
    );
  }

  // Vista promocional de conversión para usuarios no Premium
  Widget _buildVistaBloqueoPremium() {
    return Center(
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.workspace_premium, size: 50, color: AppColors.premiumDark),
              ),
              const SizedBox(height: 16),
              const Text(
                'Matchmaking Inteligente',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'EXCLUSIVO PREMIUM',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Nuestro motor de compatibilidad analiza en tiempo real tu deporte favorito, nivel de habilidad, cercanía GPS y reputación para sugerirte los partidos ideales para ti.',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade700, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    _buildBeneficioItem(Icons.bolt, 'Porcentaje de compatibilidad en vivo (% Match)'),
                    const SizedBox(height: 10),
                    _buildBeneficioItem(Icons.near_me, 'Priorización por proximidad GPS y comuna'),
                    const SizedBox(height: 10),
                    _buildBeneficioItem(Icons.sports_soccer, 'Filtro por nivel de juego equilibrado'),
                    const SizedBox(height: 10),
                    _buildBeneficioItem(Icons.verified_user_outlined, 'Evaluación de reputación de jugadores'),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.premiumDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 2,
                  ),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SuscripcionPremiumScreen()),
                    );
                    _inicializarDatos();
                  },
                  icon: const Icon(Icons.star, size: 20),
                  label: const Text(
                    'Pasar a MatchDeportivo Premium',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBeneficioItem(IconData icono, String texto) {
    return Row(
      children: [
        Icon(icono, size: 18, color: AppColors.premiumDark),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            texto,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  // Pestaña 2: Explorador general con buscador y filtros
  Widget _buildTabExplorar(List<dynamic> actividadesFiltradas, Map<String, int> conteoDeportes) {
    return Column(
      children: [
        // Buscador y botón de filtros
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  focusNode: _searchFocusNode,
                  autofocus: false,
                  decoration: InputDecoration(
                    hintText: 'Buscar por comuna o actividad...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.fieldBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.fieldBorder),
                    ),
                  ),
                  onChanged: (val) => setState(() => _busquedaTexto = val.trim()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.tune),
                tooltip: 'Filtros avanzados',
                onPressed: _abrirModalFiltros,
              ),
            ],
          ),
        ),

        // Chips rápidos de deporte (con pixel art)
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            itemCount: _deportes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final dep = _deportes[i];
              final sel = _deporteSeleccionado == dep;
              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(() => _deporteSeleccionado = dep),
                child: Container(
                  padding: EdgeInsets.fromLTRB(dep == 'TODOS' ? 14 : 8, 0, 14, 0),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: sel ? AppColors.primary : AppColors.line),
                  ),
                  child: Row(
                    children: [
                      if (dep != 'TODOS') ...[
                        IconoDeporte(deporte: dep, size: 22),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        '${dep == 'TODOS' ? 'Todos' : dep} (${conteoDeportes[dep] ?? 0})',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: sel ? Colors.white : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Indicador de proximidad GPS
        if (_miPosicion != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Row(
              children: [
                const Icon(Icons.near_me, size: 14, color: AppColors.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Por día · más cerca primero',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

        // Listado filtrado
        Expanded(
          child: actividadesFiltradas.isEmpty
              ? const EstadoVacio(
                  icono: Icons.search_off,
                  titulo: 'No hay partidos con esos filtros',
                  mensaje: 'Prueba quitando algún filtro o buscando en otra comuna.',
                )
              : RefreshIndicator(
            onRefresh: _inicializarDatos,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: _itemsPorDia(actividadesFiltradas),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final actividadesFiltradas = _filtrarYOrdenar();
    final conteoDeportes = _contarPorDeporte();

    final acciones = [
      IconButton(
        icon: const Icon(Icons.refresh),
        tooltip: 'Actualizar',
        onPressed: _inicializarDatos,
      )
    ];

    // Sin sesión: solo la lista para explorar, sin pestañas.
    if (!widget.conSesion) {
      return Scaffold(
        appBar: AppBar(title: const Text('Lista de partidos'), actions: acciones),
        body: _cargando
            ? const EsqueletoLista()
            : _errorCarga
                ? EstadoError(onReintentar: _inicializarDatos)
                : _buildTabExplorar(actividadesFiltradas, conteoDeportes),
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Lista de partidos'),
          bottom: TabBar(
            indicatorColor: AppColors.primary,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.muted,
            tabs: [
              Tab(text: 'Explorar (${actividadesFiltradas.length})'),
              Tab(text: _esPremium ? 'Para ti (${_actividadesRecomendadas.length})' : 'Para ti'),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Actualizar',
              onPressed: _inicializarDatos,
            )
          ],
        ),
        body: _cargando
            ? const EsqueletoLista()
            : _errorCarga
                ? EstadoError(onReintentar: _inicializarDatos)
                : TabBarView(
          children: [
            _buildTabExplorar(actividadesFiltradas, conteoDeportes),
            _buildTabMatchmaking(),
          ],
        ),
      ),
    );
  }
}