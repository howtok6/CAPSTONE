// Cliente del backend Go de «Vía» (backend/via-api/ del repositorio): viajes,
// semáforos y ubicación. La app habla solo con el backend; él consulta la
// simulación, OSRM y Nominatim.
//
// La URL base se fija al compilar:
//   flutter run --dart-define=API_URL=http://192.168.1.50:8080
// Por defecto usa http://127.0.0.1:8080, que funciona en un celular conectado
// por USB tras `adb reverse tcp:8080 tcp:8080`.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'rutas_osm.dart';
import 'ubicacion.dart';

const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8080',
);

/// Recorrido de demostración de la simulación (`GET /v1/simulacion/destinos`):
/// el camino que hará el vehículo simulado, con los semáforos que cruza.
class Destino {
  const Destino(
    this.ruta,
    this.nombre,
    this.distanciaKm, {
    this.origen = '',
    this.trazado = const [],
    this.semaforos = const [],
  });
  final int ruta;
  final String nombre;
  final double distanciaKm;
  final String origen;
  final List<LatLng> trazado;
  final List<SemaforoEnRuta> semaforos;

  factory Destino.fromJson(Map<String, dynamic> j) => Destino(
    j['ruta'] as int,
    j['nombre'] as String,
    (j['distancia_km'] as num).toDouble(),
    origen: j['origen'] as String? ?? '',
    trazado: trazadoDesdeJson(j['trazado']),
    semaforos: [
      for (final s in j['semaforos'] as List? ?? const [])
        SemaforoEnRuta.fromJson(s as Map<String, dynamic>),
    ],
  );

  /// El recorrido como ruta para el mapa: origen (A), destino (B), trazado y
  /// semáforos. null si la simulación no entregó el trazado.
  RutaPropuesta? get comoRuta => trazado.length < 2
      ? null
      : RutaPropuesta(
          nombre: nombre,
          paradas: [
            Lugar(origen.isEmpty ? 'Origen' : origen, trazado.first),
            Lugar(nombre, trazado.last),
          ],
          distanciaKm: distanciaKm,
          duracionMin: 0,
          trazado: trazado,
          pasos: const [],
          semaforos: semaforos,
        );
}

/// Próximo semáforo en el camino del usuario, según el backend.
///
/// [segundos] es null cuando no se puede predecir el cambio. [exacto] indica
/// si la cuenta regresiva es exacta (plan fijo) o una estimación (controlador
/// adaptativo).
class ProximoSemaforo {
  const ProximoSemaforo({
    this.id = '',
    required this.nombre,
    required this.distanciaM,
    required this.color,
    required this.segundos,
    required this.siguiente,
    required this.exacto,
  });
  final String id;
  final String nombre;
  final int distanciaM;
  final String color; // verde | amarillo | rojo | apagado | desconocido
  final int? segundos;
  final String? siguiente;
  final bool exacto;

  factory ProximoSemaforo.fromJson(Map<String, dynamic> j) => ProximoSemaforo(
    id: j['id'] as String? ?? '',
    nombre: j['nombre'] as String,
    distanciaM: (j['distancia_m'] as num).round(),
    color: j['color'] as String,
    segundos: (j['segundos_para_cambio'] as num?)?.round(),
    siguiente: j['siguiente_color'] as String?,
    exacto: j['exacto'] as bool? ?? false,
  );
}

/// Estado de un viaje (respuesta de `POST /v1/viajes`, `GET /v1/viajes/{id}`
/// y `POST /v1/viajes/{id}/ubicacion`).
class EstadoViaje {
  const EstadoViaje({
    required this.id,
    required this.estado,
    required this.destino,
    this.modo = 'simulado',
    this.semaforo,
    this.distanciaRestanteM,
    this.tieneUbicacion = false,
    this.posicion,
  });
  final String id;
  final String estado; // esperando | en_ruta | llego | finalizado | reiniciado
  final String destino;
  final String modo; // gps (ubicación real del celular) | simulado
  final ProximoSemaforo? semaforo;
  final int? distanciaRestanteM;

  /// En un viaje GPS, si el backend ya recibió alguna ubicación.
  final bool tieneUbicacion;

  /// Última ubicación conocida del viaje: la que envió el celular (GPS) o la
  /// del vehículo dentro de la simulación (simulado).
  final LatLng? posicion;

  bool get esGps => modo == 'gps';

  /// true mientras el vehículo no ha llegado ni se ha retirado; solo entonces
  /// tiene sentido seguir consultando.
  bool get activo => estado == 'esperando' || estado == 'en_ruta';

  factory EstadoViaje.fromJson(Map<String, dynamic> j) {
    final s = j['proximo_semaforo'];
    final u = j['ubicacion'];
    return EstadoViaje(
      id: j['id'] as String,
      estado: j['estado'] as String,
      destino: j['destino'] as String? ?? '',
      modo: j['modo'] as String? ?? 'simulado',
      tieneUbicacion: u != null,
      posicion: u is Map && u['lat'] != null && u['lon'] != null
          ? LatLng((u['lat'] as num).toDouble(), (u['lon'] as num).toDouble())
          : null,
      semaforo: s == null
          ? null
          : ProximoSemaforo.fromJson(s as Map<String, dynamic>),
      distanciaRestanteM: (j['distancia_restante_m'] as num?)?.round(),
    );
  }
}

/// Velocidad y perfil de demanda de la simulación (`/v1/simulacion/ajustes`).
/// [lista] es false mientras la simulación se reinicia por un cambio de perfil.
class AjustesSimulacion {
  const AjustesSimulacion({
    required this.velocidad,
    required this.perfil,
    this.perfiles = const [],
    this.lista = true,
  });
  final double velocidad; // 1 = tiempo real
  final String perfil; // eod_valle | eod_punta_tarde
  final List<String> perfiles;
  final bool lista;

  factory AjustesSimulacion.fromJson(Map<String, dynamic> j) =>
      AjustesSimulacion(
        velocidad: (j['velocidad'] as num).toDouble(),
        perfil: j['perfil'] as String? ?? '',
        perfiles: [for (final p in j['perfiles'] as List? ?? const []) '$p'],
        lista: j['lista'] as bool? ?? true,
      );
}

/// Cliente HTTP del backend. Cada método lanza una excepción si el backend no
/// responde o devuelve error; quien llama decide si pasar a demo.
class ViaApi {
  ViaApi({String? baseUrl, http.Client? client})
    : base = Uri.parse(baseUrl ?? apiUrl),
      _http = client ?? http.Client();

  final Uri base;
  final http.Client _http;
  static const _espera = Duration(seconds: 4);

  /// Recorridos de demostración de la simulación, con su distancia.
  Future<List<Destino>> destinos() async {
    final r = await _http
        .get(base.resolve('/v1/simulacion/destinos'))
        .timeout(_espera);
    _revisar(r);
    return (_json(r) as List)
        .map((d) => Destino.fromJson(d as Map<String, dynamic>))
        .toList();
  }

  /// Viaje simulado: un vehículo de la simulación va hacia el destino [ruta].
  /// Admite una espera más larga porque el vehículo debe entrar a la red.
  Future<EstadoViaje> crearViaje(int ruta) =>
      _crear({'modo': 'simulado', 'destino': ruta});

  /// Viaje GPS por la ruta elegida: la app enviará la ubicación del celular.
  /// [trazado] son pares [lat, lon], tal como vienen de `/v1/rutas`.
  Future<EstadoViaje> crearViajeGps({
    required List<List<double>> trazado,
    String destino = '',
  }) => _crear({'modo': 'gps', 'trazado': trazado, 'nombre_destino': destino});

  /// Viaje simulado entre dos puntos elegidos por el usuario: un vehículo de
  /// la simulación recorre la ruta más rápida de [origen] a [destino] (ambos
  /// dentro del área simulada). Devuelve el viaje y el recorrido que sigue el
  /// vehículo, para dibujarlo en el mapa; el recorrido es null si la
  /// simulación no lo entregó. Un punto fuera del área responde 400.
  Future<(EstadoViaje, RutaPropuesta?)> crearViajeSimuladoLibre({
    required Lugar origen,
    required Lugar destino,
  }) async {
    final j = await _crearJson({
      'modo': 'simulado',
      'nombre_destino': destino.nombre,
      'paradas': [
        {'lat': origen.punto.latitude, 'lon': origen.punto.longitude},
        {'lat': destino.punto.latitude, 'lon': destino.punto.longitude},
      ],
    });
    return (
      EstadoViaje.fromJson(j),
      recorridoDesdeJson(j['recorrido'], origen: origen, destino: destino),
    );
  }

  Future<EstadoViaje> _crear(Map<String, Object> cuerpo) async =>
      EstadoViaje.fromJson(await _crearJson(cuerpo));

  Future<Map<String, dynamic>> _crearJson(Map<String, Object> cuerpo) async {
    final r = await _http
        .post(
          base.resolve('/v1/viajes'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(cuerpo),
        )
        .timeout(const Duration(seconds: 15));
    _revisar(r);
    return _json(r) as Map<String, dynamic>;
  }

  /// Velocidad y horario vigentes de la simulación.
  Future<AjustesSimulacion> ajustes() async {
    final r = await _http
        .get(base.resolve('/v1/simulacion/ajustes'))
        .timeout(_espera);
    _revisar(r);
    return AjustesSimulacion.fromJson(_json(r) as Map<String, dynamic>);
  }

  /// Cambia la velocidad (al instante) o el perfil de demanda (reinicia la
  /// simulación por unos segundos).
  Future<AjustesSimulacion> cambiarAjustes({
    double? velocidad,
    String? perfil,
  }) async {
    final r = await _http
        .post(
          base.resolve('/v1/simulacion/ajustes'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'velocidad': ?velocidad, 'perfil': ?perfil}),
        )
        .timeout(_espera);
    _revisar(r);
    return AjustesSimulacion.fromJson(_json(r) as Map<String, dynamic>);
  }

  /// Envía la ubicación del GPS; devuelve el viaje con su próximo semáforo.
  Future<EstadoViaje> enviarUbicacion(String id, Posicion p) async {
    final r = await _http
        .post(
          base.resolve('/v1/viajes/$id/ubicacion'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(p.toJson()),
        )
        .timeout(_espera);
    _revisar(r);
    return EstadoViaje.fromJson(_json(r) as Map<String, dynamic>);
  }

  /// Estado actual del viaje [id], con su próximo semáforo.
  Future<EstadoViaje> viaje(String id) async {
    final r = await _http.get(base.resolve('/v1/viajes/$id')).timeout(_espera);
    _revisar(r);
    return EstadoViaje.fromJson(_json(r) as Map<String, dynamic>);
  }

  /// Termina el viaje [id]; en uno simulado, retira el vehículo.
  Future<void> finalizarViaje(String id) async {
    await _http.delete(base.resolve('/v1/viajes/$id')).timeout(_espera);
  }

  // Siempre como UTF-8: sin esto, package:http decodificaría como latin-1 si
  // falta el charset, y los nombres con tildes o «×» saldrían mal.
  static dynamic _json(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));

  /// Lanza [ViaApiException] si la respuesta no es exitosa (código 300 o más).
  void _revisar(http.Response r) {
    if (r.statusCode >= 300) {
      throw ViaApiException(r.statusCode, utf8.decode(r.bodyBytes));
    }
  }
}

/// El recorrido de un viaje simulado libre (`recorrido` en `POST /v1/viajes`)
/// como ruta para el mapa: A y B, trazado y semáforos. null si no viene o no
/// tiene trazado.
RutaPropuesta? recorridoDesdeJson(
  Object? datos, {
  required Lugar origen,
  required Lugar destino,
}) {
  if (datos is! Map<String, dynamic>) return null;
  final trazado = trazadoDesdeJson(datos['trazado']);
  if (trazado.length < 2) return null;
  return RutaPropuesta(
    nombre: '${origen.nombre} → ${destino.nombre}',
    paradas: [
      Lugar(origen.nombre, trazado.first),
      Lugar(destino.nombre, trazado.last),
    ],
    distanciaKm: (datos['distancia_km'] as num?)?.toDouble() ?? 0,
    duracionMin: 0,
    trazado: trazado,
    pasos: const [],
    semaforos: [
      for (final s in datos['semaforos'] as List? ?? const [])
        SemaforoEnRuta.fromJson(s as Map<String, dynamic>),
    ],
  );
}

/// Error HTTP del backend, con el código y el detalle que devolvió
/// (`{"error": {"codigo", "mensaje"}}`).
class ViaApiException implements Exception {
  ViaApiException(this.status, this.detalle);
  final int status;
  final String detalle;

  /// El mensaje del backend para mostrar al usuario, sin el prefijo
  /// «solicitud inválida:»; si el cuerpo no trae uno, el detalle tal cual.
  String get mensaje {
    try {
      final j = jsonDecode(detalle);
      final error = j is Map ? j['error'] : null;
      final m = error is Map ? error['mensaje'] : null;
      if (m is String && m.isNotEmpty) {
        return m.replaceFirst(RegExp(r'^solicitud inválida:\s*'), '');
      }
    } on FormatException {
      // No es JSON: se usa el detalle.
    }
    return detalle;
  }

  @override
  String toString() => 'API $status: $detalle';
}
