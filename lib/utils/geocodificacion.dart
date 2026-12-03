import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';

/// Un punto del mapa con la dirección y comuna que le corresponden.
class UbicacionElegida {
  final LatLng punto;
  final String direccion;
  final String comuna;

  const UbicacionElegida({
    required this.punto,
    this.direccion = '',
    this.comuna = '',
  });
}

const _cabeceras = {'User-Agent': 'MatchDeportivo-App (contacto@matchdeportivo.cl)'};

/// Comuna (o lo más cercano) dentro del bloque `address` de Nominatim.
String comunaDesdeAddress(Map addr) {
  return (addr['suburb'] ??
          addr['city_district'] ??
          addr['town'] ??
          addr['city'] ??
          addr['municipality'] ??
          '')
      .toString();
}

/// "Calle 123" desde el bloque `address`; si no hay calle usa el nombre del lugar.
String direccionDesdeAddress(Map addr, {String nombre = '', String numeroForzado = ''}) {
  final calle = (addr['road'] ?? addr['pedestrian'] ?? addr['street'] ?? '').toString();
  final numero = numeroForzado.isNotEmpty ? numeroForzado : (addr['house_number'] ?? '').toString();
  if (calle.isNotEmpty) return numero.isNotEmpty ? '$calle $numero' : calle;
  if (nombre.isNotEmpty) return numero.isNotEmpty ? '$nombre $numero' : nombre;
  return '';
}

/// Convierte la respuesta de `reverse` de Nominatim en una [UbicacionElegida].
UbicacionElegida ubicacionDesdeReverse(LatLng punto, Map data) {
  final addr = (data['address'] is Map) ? data['address'] as Map : const {};
  final nombre = (data['name'] ?? '').toString();
  return UbicacionElegida(
    punto: punto,
    direccion: direccionDesdeAddress(addr, nombre: nombre),
    comuna: comunaDesdeAddress(addr),
  );
}

/// Convierte un resultado de `search` de Nominatim; null si no trae coordenadas válidas.
UbicacionElegida? ubicacionDesdeBusqueda(Map item, {String numeroForzado = ''}) {
  final lat = double.tryParse(item['lat']?.toString() ?? '');
  final lon = double.tryParse(item['lon']?.toString() ?? '');
  if (lat == null || lon == null || (lat == 0.0 && lon == 0.0)) return null;
  final addr = (item['address'] is Map) ? item['address'] as Map : const {};
  var direccion = direccionDesdeAddress(
    addr,
    nombre: (item['name'] ?? '').toString(),
    numeroForzado: numeroForzado,
  );
  if (direccion.isEmpty) {
    direccion = (item['display_name'] ?? '').toString().split(',').first.trim();
  }
  return UbicacionElegida(
    punto: LatLng(lat, lon),
    direccion: direccion,
    comuna: comunaDesdeAddress(addr),
  );
}

/// Dirección y comuna de un punto. Si falla la red devuelve el punto sin textos.
Future<UbicacionElegida> geocodificarInverso(LatLng punto) async {
  try {
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/reverse?'
      'lat=${punto.latitude}&lon=${punto.longitude}&format=json&addressdetails=1&zoom=18',
    );
    final resp = await http.get(url, headers: _cabeceras).timeout(const Duration(seconds: 8));
    if (resp.statusCode == 200) {
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is Map) return ubicacionDesdeReverse(punto, data);
    }
  } catch (e) {
    debugPrint('Error en geocodificación inversa: $e');
  }
  return UbicacionElegida(punto: punto);
}

/// Busca direcciones en Chile. Tolera que el número no exista en el mapa
/// (busca la calle y conserva el número que escribió la persona).
Future<List<UbicacionElegida>> buscarDirecciones(String consulta) async {
  final texto = consulta.trim();
  if (texto.length < 3) return [];

  final numero = RegExp(r'\b\d+\b').firstMatch(texto)?.group(0) ?? '';
  final sinNumero = texto.replaceAll(RegExp(r'\b\d+\b'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<List<dynamic>> pedir(String q) async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/search?'
        'q=${Uri.encodeComponent(q)}&format=json&addressdetails=1&limit=6&countrycodes=cl',
      );
      final resp = await http.get(url, headers: _cabeceras).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final data = jsonDecode(utf8.decode(resp.bodyBytes));
        if (data is List) return data;
      }
    } catch (e) {
      debugPrint('Error buscando dirección: $e');
    }
    return [];
  }

  var datos = await pedir(texto);
  if (datos.isEmpty && numero.isNotEmpty && sinNumero.length >= 3) {
    datos = await pedir(sinNumero);
  }
  return datos
      .whereType<Map>()
      .map((m) => ubicacionDesdeBusqueda(m, numeroForzado: numero))
      .whereType<UbicacionElegida>()
      .toList();
}

/// Convierte un resultado de la búsqueda de MapTiler (GeoJSON) en una [UbicacionElegida];
/// null si no trae coordenadas válidas. `center` viene como [longitud, latitud].
UbicacionElegida? ubicacionDesdeMapTiler(Map feature) {
  final centro = feature['center'];
  if (centro is! List || centro.length < 2) return null;
  final lon = (centro[0] is num) ? (centro[0] as num).toDouble() : double.tryParse('${centro[0]}');
  final lat = (centro[1] is num) ? (centro[1] as num).toDouble() : double.tryParse('${centro[1]}');
  if (lat == null || lon == null || (lat == 0.0 && lon == 0.0)) return null;

  final texto = (feature['text'] ?? '').toString().trim();
  final numero = (feature['address'] ?? '').toString().trim();
  final direccion = texto.isEmpty ? '' : (numero.isNotEmpty ? '$texto $numero' : texto);

  // La comuna viene en `context`; si el propio resultado es una comuna, es su texto.
  final tipos = feature['place_type'] is List ? (feature['place_type'] as List).map((e) => '$e').toList() : const <String>[];
  var comuna = '';
  if (tipos.contains('municipality') || tipos.contains('joint_municipality')) {
    comuna = texto;
  } else if (feature['context'] is List) {
    const prioridad = ['municipality', 'joint_municipality', 'locality', 'place', 'county'];
    final contexto = (feature['context'] as List).whereType<Map>().toList();
    for (final tipo in prioridad) {
      final c = contexto.where((m) => '${m['id'] ?? ''}'.startsWith('$tipo.')).toList();
      if (c.isNotEmpty) {
        comuna = '${c.first['text'] ?? ''}'.trim();
        break;
      }
    }
  }
  return UbicacionElegida(punto: LatLng(lat, lon), direccion: direccion, comuna: comuna);
}

/// Sugerencias de lugares en Chile mientras la persona escribe (MapTiler).
/// Prioriza lo cercano a [cerca]. Si falla la red o la llave, devuelve lista vacía.
Future<List<UbicacionElegida>> sugerirLugares(String consulta, {LatLng? cerca, http.Client? cliente}) async {
  final texto = consulta.trim();
  if (texto.length < 3) return [];
  final c = cliente ?? http.Client();
  try {
    final cercania = cerca == null ? '' : '&proximity=${cerca.longitude},${cerca.latitude}';
    final url = Uri.parse(
      'https://api.maptiler.com/geocoding/${Uri.encodeComponent(texto)}.json?'
      'key=${AppConfig.mapTilerKey}&country=cl&language=es&limit=6&autocomplete=true$cercania',
    );
    final resp = await c.get(url).timeout(const Duration(seconds: 6));
    if (resp.statusCode != 200) return [];
    final data = jsonDecode(utf8.decode(resp.bodyBytes));
    final items = (data is Map && data['features'] is List) ? data['features'] as List : const [];
    return items.whereType<Map>().map(ubicacionDesdeMapTiler).whereType<UbicacionElegida>().toList();
  } catch (e) {
    debugPrint('Error pidiendo sugerencias: $e');
    return [];
  } finally {
    if (cliente == null) c.close();
  }
}
