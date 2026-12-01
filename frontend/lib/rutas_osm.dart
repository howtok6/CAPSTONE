// Búsqueda de lugares y cálculo de rutas, a través del backend Go de «Vía».
//
// La app ya no llama directo a OpenStreetMap: el backend (`/v1/lugares` y
// `/v1/rutas`) consulta Nominatim y OSRM, respeta sus límites de uso, guarda
// en caché y agrega a cada ruta los semáforos por los que pasa.
//
// La URL del backend es la misma de via_api.dart (API_URL). Solo las teselas
// del mapa se piden directo al servidor de OpenStreetMap.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'via_api.dart' show apiUrl;

/// Punto de partida por defecto, el mismo origen del modo demo.
const plazaDeArmas = Lugar('Plaza de Armas', LatLng(-33.4378, -70.6504));

/// Un punto con nombre: origen, parada o destino de una ruta.
class Lugar {
  const Lugar(this.nombre, this.punto, {this.detalle = ''});
  final String nombre;
  final LatLng punto;
  final String detalle;

  /// Lee un lugar del backend (`GET /v1/lugares`).
  factory Lugar.fromJson(Map<String, dynamic> j) => Lugar(
    j['nombre'] as String,
    LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
    detalle: j['detalle'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'lat': punto.latitude,
    'lon': punto.longitude,
  };
}

/// Una maniobra de la ruta: salir, girar, continuar, parada o llegar.
class Paso {
  const Paso(this.tipo, this.modificador, this.calle, this.distanciaM);
  final String tipo; // depart | turn | arrive | parada | roundabout | ...
  final String? modificador; // left | slight right | straight | uturn | ...
  final String calle;
  final double distanciaM;

  static const _flechas = {
    'straight': '↑',
    'slight right': '↗',
    'right': '→',
    'sharp right': '↘',
    'slight left': '↖',
    'left': '←',
    'sharp left': '↙',
    'uturn': '↩',
  };
  static const _giros = {
    'slight right': 'Mantente a la derecha',
    'right': 'Gira a la derecha',
    'sharp right': 'Gira cerrado a la derecha',
    'slight left': 'Mantente a la izquierda',
    'left': 'Gira a la izquierda',
    'sharp left': 'Gira cerrado a la izquierda',
    'uturn': 'Da la vuelta',
  };

  /// Texto para el conductor con su flecha, por ejemplo
  /// «→  Gira a la derecha por Bandera».
  String get indicacion {
    final via = calle.isEmpty ? 'la vía' : calle;
    final flecha = _flechas[modificador] ?? '↑';
    switch (tipo) {
      case 'depart':
        return '$flecha  Sal por $via';
      case 'arrive':
        return '⚑  Llegas a tu destino';
      case 'parada':
        return '◉  Llegas a la parada';
      case 'roundabout':
      case 'rotary':
        return '⟳  Toma la rotonda hacia $via';
    }
    final giro = _giros[modificador];
    return giro == null
        ? '$flecha  Continúa por $via'
        : '$flecha  $giro por $via';
  }
}

/// Semáforo por el que pasa una ruta, según el backend.
class SemaforoEnRuta {
  const SemaforoEnRuta(
    this.nombre,
    this.distanciaDesdeInicioM, {
    this.id = '',
    this.punto,
  });
  final String nombre;
  final double distanciaDesdeInicioM;

  /// Identificador del semáforo en la simulación (el mismo que trae el próximo
  /// semáforo de un viaje) y su ubicación, para dibujarlo en el mapa.
  final String id;
  final LatLng? punto;

  /// Lee un semáforo de `/v1/rutas` o de `/v1/simulacion/destinos`.
  factory SemaforoEnRuta.fromJson(Map<String, dynamic> s) => SemaforoEnRuta(
    s['nombre'] as String,
    (s['distancia_desde_inicio_m'] as num).toDouble(),
    id: s['id'] as String? ?? '',
    punto: s['lat'] == null || s['lon'] == null
        ? null
        : LatLng((s['lat'] as num).toDouble(), (s['lon'] as num).toDouble()),
  );
}

/// Lee un trazado del backend: lista de pares [lat, lon] (o null).
List<LatLng> trazadoDesdeJson(Object? datos) => [
  for (final c in datos as List? ?? const [])
    LatLng((c[0] as num).toDouble(), (c[1] as num).toDouble()),
];

/// Cuánto demora una ruta a la hora de salida, según la simulación del eje
/// Alameda–Providencia–Apoquindo (`estimacion` en `POST /v1/rutas`).
class EstimacionRuta {
  const EstimacionRuta({
    required this.franja,
    required this.franjaNombre,
    required this.duracionMin,
    required this.duracionAdaptativoMin,
    required this.ahorroAdaptativoMin,
    required this.cobertura,
  });

  final String franja; // valle | punta_manana | punta_tarde
  final String franjaNombre;

  /// Minutos con el control de semáforos actual y con el adaptativo de la tesis.
  final double duracionMin;
  final double duracionAdaptativoMin;
  final double ahorroAdaptativoMin;

  /// Fracción de la ruta (0 a 1) que pasa por calles con datos de la simulación.
  final double cobertura;

  factory EstimacionRuta.fromJson(Map<String, dynamic> j) => EstimacionRuta(
    franja: j['franja'] as String? ?? '',
    franjaNombre: j['franja_nombre'] as String? ?? '',
    duracionMin: (j['duracion_min'] as num).toDouble(),
    duracionAdaptativoMin: (j['duracion_adaptativo_min'] as num).toDouble(),
    ahorroAdaptativoMin: (j['ahorro_adaptativo_min'] as num? ?? 0).toDouble(),
    cobertura: (j['cobertura'] as num? ?? 0).toDouble(),
  );

  /// Texto para el selector de rutas: qué cambiaría con semáforos adaptativos
  /// y cuánta de la ruta tiene datos.
  String get resumen {
    final datos = '${(cobertura * 100).round()} % de la ruta con datos del eje';
    if (cobertura < 0.05) return '$franjaNombre · $datos';
    // El control adaptativo baja la demora de la red completa; en una ruta
    // puntual puede salir igual o incluso algo más lento, y se dice tal cual.
    final diferencia = ahorroAdaptativoMin.abs().round();
    final adaptativo = ahorroAdaptativoMin.abs() < 0.5
        ? 'con semáforos adaptativos demoraría lo mismo'
        : 'con semáforos adaptativos: ${duracionAdaptativoMin.round()} min '
              '($diferencia min ${ahorroAdaptativoMin > 0 ? 'menos' : 'más'})';
    return '$franjaNombre · $adaptativo · $datos';
  }
}

/// Nivel de congestión de un tramo de ruta según la simulación: velocidad
/// simulada respecto de la libre de la calle (fluido ≥ 55 %, moderado 30–55 %,
/// congestionado < 30 %). `sinDato`: la calle está fuera de la red simulada.
enum NivelTrafico {
  fluido('#6BD5A0'),
  moderado('#F5CB45'),
  congestionado('#FF7773'),
  sinDato('#8A909B');

  const NivelTrafico(this.color);

  /// Color del tramo en el mapa (hex).
  final String color;

  static NivelTrafico desde(String? id) => switch (id) {
    'fluido' => fluido,
    'moderado' => moderado,
    'congestionado' => congestionado,
    _ => sinDato,
  };
}

/// Parte continua de una ruta con el mismo nivel de congestión.
class TramoTrafico {
  const TramoTrafico(this.nivel, this.trazado);
  final NivelTrafico nivel;
  final List<LatLng> trazado;

  factory TramoTrafico.fromJson(Map<String, dynamic> j) => TramoTrafico(
    NivelTrafico.desde(j['nivel'] as String?),
    trazadoDesdeJson(j['trazado']),
  );

  /// Largo aproximado del tramo, en metros.
  double get largoM {
    const d = Distance();
    var m = 0.0;
    for (var i = 1; i < trazado.length; i++) {
      m += d(trazado[i - 1], trazado[i]);
    }
    return m;
  }
}

/// Ruta calculada por el backend, lista para mostrarse en el mapa y en el selector.
class RutaPropuesta {
  const RutaPropuesta({
    required this.nombre,
    required this.paradas,
    required this.distanciaKm,
    required this.duracionMin,
    required this.trazado,
    required this.pasos,
    this.semaforos = const [],
    this.estimacion,
    this.recomendada = false,
    this.motivo = '',
    this.trafico = const [],
    this.salida,
  });
  final String nombre;
  final List<Lugar> paradas; // origen, paradas intermedias y destino
  final double distanciaKm;
  final double duracionMin;
  final List<LatLng> trazado;
  final List<Paso> pasos;
  final List<SemaforoEnRuta> semaforos;

  /// Estimación según la hora de salida; null si el backend no tiene datos
  /// para esa hora. Con ella el backend ordena las rutas y marca la
  /// [recomendada], con su [motivo] en una frase.
  final EstimacionRuta? estimacion;
  final bool recomendada;
  final String motivo;

  /// Tramos de la ruta con su nivel de congestión en la franja de salida;
  /// vacío si no hay estimación.
  final List<TramoTrafico> trafico;

  /// Con «Llegar a las»: hora local a la que hay que salir; null si no.
  final DateTime? salida;

  /// Minutos que se muestran al usuario: los estimados para la hora de salida
  /// o, sin estimación, los del enrutador a flujo libre.
  double get minutos => estimacion?.duracionMin ?? duracionMin;

  /// Kilómetros de la ruta con congestión según la simulación.
  double get kmCongestionados =>
      trafico
          .where((t) => t.nivel == NivelTrafico.congestionado)
          .fold(0.0, (s, t) => s + t.largoM) /
      1000;

  /// Lee una ruta de `POST /v1/rutas`. El backend ya unió los tramos y marcó
  /// como «parada» las llegadas intermedias; el trazado viene como [lat, lon].
  factory RutaPropuesta.fromJson(Map<String, dynamic> j, List<Lugar> paradas) {
    return RutaPropuesta(
      nombre: '${paradas.first.nombre} → ${paradas.last.nombre}',
      paradas: paradas,
      distanciaKm: (j['distancia_km'] as num).toDouble(),
      duracionMin: (j['duracion_min'] as num).toDouble(),
      trazado: trazadoDesdeJson(j['trazado']),
      pasos: [
        for (final p in j['pasos'] as List? ?? const [])
          Paso(
            p['tipo'] as String,
            p['modificador'] as String?,
            p['calle'] as String? ?? '',
            (p['distancia_m'] as num).toDouble(),
          ),
      ],
      semaforos: [
        for (final s in j['semaforos'] as List? ?? const [])
          SemaforoEnRuta.fromJson(s as Map<String, dynamic>),
      ],
      estimacion: j['estimacion'] == null
          ? null
          : EstimacionRuta.fromJson(j['estimacion'] as Map<String, dynamic>),
      recomendada: j['recomendada'] as bool? ?? false,
      motivo: j['motivo'] as String? ?? '',
      trafico: [
        for (final t in j['trafico'] as List? ?? const [])
          TramoTrafico.fromJson(t as Map<String, dynamic>),
      ],
      salida: j['salida'] == null
          ? null
          : DateTime.parse(j['salida'] as String).toLocal(),
    );
  }

  /// Trazado en el formato que espera el backend: pares [lat, lon].
  List<List<double>> get trazadoLatLon => [
    for (final p in trazado) [p.latitude, p.longitude],
  ];
}

/// Busca lugares por nombre y nombra puntos del mapa (`/v1/lugares`).
class BuscadorLugares {
  BuscadorLugares({String? baseUrl, http.Client? client})
    : base = Uri.parse(baseUrl ?? apiUrl),
      _http = client ?? http.Client();

  final Uri base;
  final http.Client _http;

  /// Hasta 5 lugares del Gran Santiago que coinciden con [texto].
  Future<List<Lugar>> buscar(String texto) async {
    final r = await _http
        .get(base.replace(path: '/v1/lugares', queryParameters: {'q': texto}))
        .timeout(const Duration(seconds: 10));
    final datos = _json(r);
    if (datos is! List) {
      throw const ServicioMapaException('Respuesta inesperada del buscador');
    }
    return [for (final l in datos) Lugar.fromJson(l as Map<String, dynamic>)];
  }

  /// Nombre del lugar tocado en el mapa; si no hay, sus coordenadas.
  Future<Lugar> nombrar(LatLng punto) async {
    final respaldo = Lugar(
      '${punto.latitude.toStringAsFixed(4)}, ${punto.longitude.toStringAsFixed(4)}',
      punto,
    );
    try {
      final r = await _http
          .get(
            base.replace(
              path: '/v1/lugares/inverso',
              queryParameters: {
                'lat': '${punto.latitude}',
                'lon': '${punto.longitude}',
              },
            ),
          )
          .timeout(const Duration(seconds: 10));
      final lugar = Lugar.fromJson(_json(r) as Map<String, dynamic>);
      // Conserva el punto exacto que tocó el usuario.
      return Lugar(lugar.nombre, punto, detalle: lugar.detalle);
    } catch (_) {
      return respaldo;
    }
  }
}

/// Calcula rutas en auto con sus semáforos (`POST /v1/rutas`).
class Enrutador {
  Enrutador({String? baseUrl, http.Client? client, DateTime Function()? ahora})
    : base = Uri.parse(baseUrl ?? apiUrl),
      _http = client ?? http.Client(),
      _ahora = ahora ?? DateTime.now;

  final Uri base;
  final http.Client _http;
  final DateTime Function() _ahora;

  /// Rutas en auto entre las paradas para salir a las [salida] (por defecto,
  /// la hora del teléfono) o, si se da [llegada], para llegar a esa hora: cada
  /// ruta trae entonces su [RutaPropuesta.salida]. El backend las ordena por lo
  /// que demoran a esa hora y marca la recomendada; sin datos para esa hora,
  /// viene primero la más rápida a flujo libre. Solo hay alternativas cuando
  /// hay dos paradas (origen y destino).
  Future<List<RutaPropuesta>> calcular(
    List<Lugar> paradas, {
    DateTime? salida,
    DateTime? llegada,
  }) async {
    if (paradas.length < 2) {
      throw const ServicioMapaException('Faltan el origen o el destino');
    }
    final r = await _http
        .post(
          base.replace(path: '/v1/rutas'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'paradas': [for (final p in paradas) p.toJson()],
            'alternativas': true,
            if (llegada != null)
              'llegada': llegada.toUtc().toIso8601String()
            else
              'hora': (salida ?? _ahora()).toUtc().toIso8601String(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    final datos = _json(r);
    if (datos is! List) {
      throw const ServicioMapaException('Respuesta inesperada del enrutador');
    }
    return [
      for (final ruta in datos)
        RutaPropuesta.fromJson(ruta as Map<String, dynamic>, paradas),
    ];
  }
}

/// Error de búsqueda o de cálculo de ruta, con un mensaje para el usuario.
class ServicioMapaException implements Exception {
  const ServicioMapaException(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

/// Decodifica la respuesta como UTF-8 (para tildes y ñ). Si el backend
/// respondió un error, lo convierte en un mensaje claro para el usuario.
dynamic _json(http.Response r) {
  final cuerpo = utf8.decode(r.bodyBytes);
  if (r.statusCode < 300) return jsonDecode(cuerpo);
  String? codigo;
  try {
    codigo = ((jsonDecode(cuerpo) as Map)['error'] as Map)['codigo'] as String?;
  } catch (_) {}
  throw ServicioMapaException(switch (codigo) {
    'sin_ruta' => 'No hay ruta en auto entre esos puntos',
    'servicio_no_disponible' => 'El servicio de mapas no está disponible',
    'solicitud_invalida' => 'Revisa el origen y el destino',
    _ => 'Servicio de mapas: error ${r.statusCode}',
  });
}
