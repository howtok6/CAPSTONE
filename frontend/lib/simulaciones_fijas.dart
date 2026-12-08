// Simulaciones fijas: dos recorridos grabados en SUMO que la app reproduce sin
// backend ni simulación en vivo, en el celular y en la web.
//
// - «desvios»: un auto con Vía cambia de ruta según la congestión y otro sigue
//   la ruta habitual, en la punta tarde simulada.
// - «semaforos»: la misma ruta y el mismo tráfico con el programa fijo de los
//   semáforos (el de hoy) y con los semáforos adaptativos de Vía (agente IPPO
//   de la tesis), con las decisiones del agente en cada cruce.
//
// Los archivos están en assets/simulaciones_fijas/ y los genera
// simulacion/experimentos/scripts/app/simulaciones_fijas.py. Las coordenadas
// van en enteros de 1e-5 grados; los autos y semáforos, un dato por segundo.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

/// Lo que se muestra de cada simulación antes de cargarla.
class InfoSimulacion {
  const InfoSimulacion({
    required this.id,
    required this.titulo,
    required this.pregunta,
    required this.descripcion,
  });
  final String id;
  final String titulo;

  /// Qué muestra, en una línea.
  final String pregunta;
  final String descripcion;

  String get archivo => 'assets/simulaciones_fijas/$id.json';
}

const catalogoSimulaciones = [
  InfoSimulacion(
    id: 'desvios',
    titulo: 'Rutas que esquivan la congestión',
    pregunta: '¿Cuánto se gana cambiando de ruta según el tráfico?',
    descripcion:
        'Dos autos salen juntos en la punta tarde. Uno sigue la ruta '
        'habitual; el otro, con Vía, revisa la congestión cada minuto y '
        'se desvía cuando encuentra una ruta más rápida.',
  ),
  InfoSimulacion(
    id: 'semaforos',
    titulo: 'Semáforos que se adaptan al tráfico',
    pregunta: '¿Qué hacen los semáforos de Vía para descongestionar?',
    descripcion:
        'El mismo auto, la misma ruta y el mismo tráfico, dos veces: con el '
        'programa fijo de hoy y con los semáforos adaptativos de Vía, que '
        'miran las colas de cada acceso y deciden cuándo dar verde.',
  ),
];

LatLng _punto(List<dynamic> p) =>
    LatLng((p[0] as num) / 1e5, (p[1] as num) / 1e5);

List<LatLng> _linea(List<dynamic> l) => [
  for (final p in l) _punto(p as List<dynamic>),
];

int? _entero(dynamic v) => v == null ? null : (v as num).round();

/// Un extremo del recorrido.
class LugarFijo {
  const LugarFijo(this.nombre, this.punto);
  final String nombre;
  final LatLng punto;

  factory LugarFijo.desdeJson(Map<String, dynamic> j) => LugarFijo(
    j['nombre'] as String,
    LatLng((j['lat'] as num) / 1e5, (j['lon'] as num) / 1e5),
  );
}

/// Calle principal cerca de la ruta, que se colorea según la congestión.
class CalleGrabada {
  const CalleGrabada(this.forma, this.nombre);
  final List<LatLng> forma;
  final String nombre;
}

/// Ruta que sigue un auto desde el segundo [desde] (la primera, desde 0).
class RutaGrabada {
  const RutaGrabada(this.desde, this.trazado, this.km);
  final int desde;
  final List<LatLng> trazado;
  final double km;
}

/// Un auto grabado segundo a segundo.
class AutoGrabado {
  AutoGrabado({
    required this.id,
    required this.nombre,
    required this.pos,
    required this.vel,
    required this.calles,
    required this.rutas,
    required this.salida,
    required this.llegada,
    required this.detenidoS,
    required this.paradas,
    required this.km,
    this.kmRestantes,
  }) {
    var d = 0.0;
    for (final v in vel) {
      _recorrido.add(d);
      d += v / 3.6;
    }
  }

  final String id;
  final String nombre;

  /// Latitud y longitud intercaladas (1e-5 grados); 0, 0 cuando no está en la
  /// red (antes de salir o después de llegar).
  final List<int> pos;

  /// km/h por segundo.
  final List<int> vel;

  /// (segundo, calle) cada vez que cambia de calle.
  final List<(int, String)> calles;
  final List<RutaGrabada> rutas;
  final int? salida;
  final int? llegada;
  final int detenidoS;
  final int paradas;
  final double km;

  /// Lo que le faltaba al terminar la grabación, si no llegó.
  final double? kmRestantes;
  final _recorrido = <double>[];

  int get segundos => vel.length;
  int? get duracion =>
      salida == null || llegada == null ? null : llegada! - salida!;

  factory AutoGrabado.desdeJson(Map<String, dynamic> j) => AutoGrabado(
    id: j['id'] as String,
    nombre: j['nombre'] as String,
    pos: [for (final v in j['pos'] as List<dynamic>) (v as num).toInt()],
    vel: [for (final v in j['vel'] as List<dynamic>) (v as num).toInt()],
    calles: [
      for (final c in j['calle'] as List<dynamic>)
        (((c as List<dynamic>)[0] as num).toInt(), c[1] as String),
    ],
    rutas: [
      for (final r in j['rutas'] as List<dynamic>)
        RutaGrabada(
          ((r as Map<String, dynamic>)['desde_s'] as num).toInt(),
          _linea(r['trazado'] as List<dynamic>),
          (r['km'] as num).toDouble(),
        ),
    ],
    salida: _entero(j['salida_s']),
    llegada: _entero(j['llegada_s']),
    detenidoS: _entero(j['detenido_s']) ?? 0,
    paradas: _entero(j['paradas']) ?? 0,
    km: (j['km'] as num?)?.toDouble() ?? 0,
    kmRestantes: (j['km_restantes'] as num?)?.toDouble(),
  );

  LatLng? _en(int k) {
    if (k < 0 || k >= segundos) return null;
    final lat = pos[2 * k], lon = pos[2 * k + 1];
    if (lat == 0 && lon == 0) return null;
    return LatLng(lat / 1e5, lon / 1e5);
  }

  /// Última posición conocida hasta el segundo [k] (para dejar el auto en el
  /// destino una vez que llegó).
  LatLng? _ultimaHasta(int k) {
    for (var i = k.clamp(0, segundos - 1); i >= 0; i--) {
      final p = _en(i);
      if (p != null) return p;
    }
    return null;
  }

  /// Posición en el instante [t] (segundos desde la salida común),
  /// interpolando entre segundos. Null antes de salir.
  LatLng? posicion(double t) {
    final k = t.floor();
    if (salida == null || k < salida!) return null;
    if (llego(t)) return _ultimaHasta(llegada! - 1);
    final a = _en(k), b = _en(k + 1);
    if (a == null) return _ultimaHasta(k);
    if (b == null) return a;
    final f = t - k;
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * f,
      a.longitude + (b.longitude - a.longitude) * f,
    );
  }

  bool salio(double t) => salida != null && t >= salida!;
  bool llego(double t) => llegada != null && t >= llegada!;

  int velocidad(double t) {
    final k = t.floor();
    if (!salio(t) || llego(t) || k >= segundos) return 0;
    return vel[k];
  }

  /// Metros recorridos hasta [t].
  double recorrido(double t) {
    if (_recorrido.isEmpty) return 0;
    final k = t.floor().clamp(0, _recorrido.length - 1);
    return _recorrido[k];
  }

  /// Segundos que lleva detenido seguidos hasta [t] (0 si avanza).
  int detenidoDesde(double t) {
    var k = t.floor();
    if (!salio(t) || llego(t) || k >= segundos) return 0;
    var n = 0;
    while (k >= (salida ?? 0) && vel[k] == 0) {
      n++;
      k--;
    }
    return n;
  }

  /// Segundos detenido (velocidad 0) entre la salida y [t].
  int detenidoHasta(double t) {
    final fin = t.floor().clamp(0, segundos);
    var n = 0;
    for (
      var k = salida ?? 0;
      k < fin && (llegada == null || k < llegada!);
      k++
    ) {
      if (vel[k] == 0) n++;
    }
    return n;
  }

  String? calle(double t) {
    String? actual;
    for (final (k, c) in calles) {
      if (k > t) break;
      actual = c;
    }
    return actual;
  }

  /// Índice de la ruta vigente en [t].
  int indiceRuta(double t) {
    var i = 0;
    for (var j = 0; j < rutas.length; j++) {
      if (rutas[j].desde <= t) i = j;
    }
    return i;
  }

  /// Segundos de viaje en [t]: desde la salida hasta [t] o hasta la llegada.
  int transcurrido(double t) {
    if (!salio(t)) return 0;
    final fin = llego(t) ? llegada!.toDouble() : t;
    return (fin - salida!).floor();
  }
}

/// Cola medida en un semáforo: autos detenidos en el acceso de la ruta y en el
/// acceso con más autos detenidos de los otros.
class ColaMedida {
  const ColaMedida(this.k, this.ruta, this.otra, this.nombreOtra);
  final int k;
  final int ruta;
  final int otra;
  final String nombreOtra;
}

/// Una decisión del agente en un semáforo de la ruta (cada 5 s).
class DecisionSemaforo {
  const DecisionSemaforo({
    required this.k,
    required this.antesSirve,
    required this.despuesSirve,
    required this.cambio,
    required this.verdeS,
    required this.colaRuta,
    required this.colaOtra,
    required this.otra,
  });

  final int k;

  /// Si la fase verde servía a la calle de la ruta antes y después de decidir.
  final bool antesSirve;
  final bool despuesSirve;

  /// Si cambió de fase (pasa por amarillo).
  final bool cambio;

  /// Segundos que llevaba en verde la fase anterior.
  final int verdeS;
  final int colaRuta;
  final int colaOtra;
  final String otra;

  factory DecisionSemaforo.desdeJson(List<dynamic> d) => DecisionSemaforo(
    k: (d[0] as num).toInt(),
    antesSirve: d[1] == 1,
    despuesSirve: d[2] == 1,
    cambio: d[3] == 1,
    verdeS: (d[4] as num).toInt(),
    colaRuta: (d[5] as num).toInt(),
    colaOtra: (d[6] as num).toInt(),
    otra: d[7] as String,
  );

  /// Decisiones que vale la pena contar: un cambio de fase, o seguir en verde
  /// cuando ya podía cambiar (pasado el verde mínimo de 10 s).
  /// Sin autos detenidos en ningún acceso no hay nada que explicar.
  bool get relevante => (cambio || verdeS >= 10) && colaRuta + colaOtra > 0;

  TipoDecision get tipo {
    // Pasar entre dos fases que dan verde a la ruta (p. ej., la del viraje)
    // no le quita el verde: para el auto, se alarga.
    if (antesSirve && despuesSirve) return TipoDecision.extiende;
    if (cambio && despuesSirve) return TipoDecision.daVerde;
    if (cambio) return TipoDecision.daPaso;
    if (despuesSirve) return TipoDecision.extiende;
    return TipoDecision.mantieneOtra;
  }
}

enum TipoDecision { daVerde, extiende, daPaso, mantieneOtra }

/// Semáforo de la ruta: su color en el acceso de la ruta segundo a segundo y,
/// cada 5 s, las colas.
class SemaforoGrabado {
  const SemaforoGrabado({
    required this.id,
    required this.nombre,
    required this.calle,
    required this.cruce,
    required this.distM,
    required this.punto,
    required this.colores,
    required this.colas,
  });
  final String id;
  final String nombre;
  final String calle;
  final String cruce;

  /// Metros desde el inicio de la ruta hasta la línea de detención.
  final int distM;
  final LatLng punto;

  /// g, y, r u o (apagado), un carácter por segundo.
  final String colores;
  final List<ColaMedida> colas;

  factory SemaforoGrabado.desdeJson(Map<String, dynamic> j) => SemaforoGrabado(
    id: j['id'] as String,
    nombre: j['nombre'] as String,
    calle: j['calle'] as String? ?? '',
    cruce: j['cruce'] as String? ?? '',
    distM: (j['dist_m'] as num).toInt(),
    punto: LatLng((j['lat'] as num) / 1e5, (j['lon'] as num) / 1e5),
    colores: j['colores'] as String,
    colas: [
      for (final c in (j['colas'] as List<dynamic>?) ?? const [])
        ColaMedida(
          ((c as List<dynamic>)[0] as num).toInt(),
          (c[1] as num).toInt(),
          (c[2] as num).toInt(),
          c[3] as String,
        ),
    ],
  );

  String color(double t) {
    if (colores.isEmpty) return 'o';
    return colores[t.floor().clamp(0, colores.length - 1)];
  }

  /// Segundos que faltan para que cambie el color (según lo grabado).
  int? segundosParaCambio(double t) {
    final k = t.floor();
    if (k < 0 || k >= colores.length) return null;
    final c = colores[k];
    for (var i = k + 1; i < colores.length; i++) {
      if (colores[i] != c) return i - k;
    }
    return null;
  }

  ColaMedida? cola(double t) {
    ColaMedida? ultima;
    for (final c in colas) {
      if (c.k > t) break;
      ultima = c;
    }
    return ultima;
  }
}

/// Una de las corridas de la simulación. «desvios» tiene una con los dos
/// autos; «semaforos», una por tipo de control con su auto.
class MundoSimulado {
  const MundoSimulado({
    required this.id,
    required this.nombre,
    required this.cadaS,
    required this.niveles,
    required this.semaforos,
    required this.autos,
    required this.decisiones,
  });
  final String id;
  final String nombre;

  /// Cada cuántos segundos hay una muestra de congestión.
  final int cadaS;

  /// Por muestra, un carácter por calle: 0 sin autos, 1 fluido, 2 moderado,
  /// 3 congestionado.
  final List<String> niveles;
  final List<SemaforoGrabado> semaforos;
  final List<AutoGrabado> autos;
  final Map<String, List<DecisionSemaforo>> decisiones;

  bool get adaptativo => decisiones.isNotEmpty;

  factory MundoSimulado.desdeJson(Map<String, dynamic> j) {
    final trafico = j['trafico'] as Map<String, dynamic>;
    return MundoSimulado(
      id: j['id'] as String,
      nombre: j['nombre'] as String,
      cadaS: (trafico['cada_s'] as num).toInt(),
      niveles: [
        for (final n in trafico['niveles'] as List<dynamic>) n as String,
      ],
      semaforos: [
        for (final s in j['semaforos'] as List<dynamic>)
          SemaforoGrabado.desdeJson(s as Map<String, dynamic>),
      ],
      autos: [
        for (final a in j['autos'] as List<dynamic>)
          AutoGrabado.desdeJson(a as Map<String, dynamic>),
      ],
      decisiones: {
        for (final e
            in ((j['decisiones'] as Map<String, dynamic>?) ?? {}).entries)
          e.key: [
            for (final d in e.value as List<dynamic>)
              DecisionSemaforo.desdeJson(d as List<dynamic>),
          ],
      },
    );
  }

  /// Índice de la muestra de congestión vigente en [t].
  int muestra(double t) {
    if (niveles.isEmpty) return 0;
    return (t ~/ cadaS).clamp(0, niveles.length - 1);
  }

  String nivelesEn(double t) => niveles.isEmpty ? '' : niveles[muestra(t)];

  /// Próximo semáforo de la ruta para [auto] en [t] (por distancia recorrida).
  SemaforoGrabado? proximoSemaforo(AutoGrabado auto, double t) {
    if (!auto.salio(t) || auto.llego(t)) return null;
    final d = auto.recorrido(t);
    for (final s in semaforos) {
      if (s.distM >= d - 5) return s;
    }
    return null;
  }

  /// Última decisión del agente en [semaforo] hasta [t].
  DecisionSemaforo? decision(String semaforo, double t) {
    DecisionSemaforo? ultima;
    for (final d in decisiones[semaforo] ?? const <DecisionSemaforo>[]) {
      if (d.k > t) break;
      ultima = d;
    }
    return ultima;
  }

  /// Últimas [n] decisiones relevantes en [semaforo] hasta [t], de la más
  /// nueva a la más antigua.
  List<DecisionSemaforo> decisionesRecientes(
    String semaforo,
    double t, {
    int n = 3,
  }) {
    final todas = decisiones[semaforo] ?? const <DecisionSemaforo>[];
    final out = <DecisionSemaforo>[];
    for (var i = todas.length - 1; i >= 0 && out.length < n; i--) {
      final d = todas[i];
      if (d.k <= t && d.relevante) out.add(d);
    }
    return out;
  }
}

/// Calle evitada en un desvío, con su congestión.
class CalleEvitada {
  const CalleEvitada(this.calle, this.km, this.kmh, this.minutos);
  final String calle;
  final double km;
  final double kmh;
  final double minutos;
}

/// Un desvío del auto con Vía.
class EventoDesvio {
  const EventoDesvio({
    required this.k,
    required this.auto,
    required this.punto,
    required this.calleActual,
    required this.ahorroS,
    required this.antesS,
    required this.despuesS,
    required this.evita,
    required this.toma,
    required this.ruta,
  });
  final int k;
  final String auto;
  final LatLng punto;
  final String calleActual;
  final int ahorroS;
  final int antesS;
  final int despuesS;
  final List<CalleEvitada> evita;
  final List<String> toma;
  final int ruta;

  factory EventoDesvio.desdeJson(Map<String, dynamic> j) => EventoDesvio(
    k: (j['t'] as num).toInt(),
    auto: j['auto'] as String,
    punto: LatLng((j['lat'] as num) / 1e5, (j['lon'] as num) / 1e5),
    calleActual: j['calle_actual'] as String? ?? '',
    ahorroS: (j['ahorro_s'] as num).toInt(),
    antesS: (j['resto_antes_s'] as num).toInt(),
    despuesS: (j['resto_despues_s'] as num).toInt(),
    evita: [
      for (final e in j['evita'] as List<dynamic>)
        CalleEvitada(
          (e as Map<String, dynamic>)['calle'] as String,
          (e['km'] as num).toDouble(),
          (e['kmh'] as num).toDouble(),
          (e['min'] as num).toDouble(),
        ),
    ],
    toma: [
      for (final e in j['toma'] as List<dynamic>)
        (e as Map<String, dynamic>)['calle'] as String,
    ],
    ruta: (j['ruta'] as num).toInt(),
  );
}

/// Una simulación fija completa.
class SimulacionFija {
  const SimulacionFija({
    required this.id,
    required this.titulo,
    required this.perfil,
    required this.control,
    required this.fuente,
    this.nota = '',
    required this.inicioSimS,
    required this.duracionS,
    required this.origen,
    required this.destino,
    required this.encuadre,
    required this.calles,
    required this.mundos,
    required this.eventos,
  });
  final String id;
  final String titulo;
  final String perfil;
  final String control;
  final String fuente;

  /// Cómo leer el resultado (p. ej., si es un caso ilustrativo).
  final String nota;

  /// Segundo de la hora simulada en que salen los autos.
  final int inicioSimS;

  /// Largo de la grabación, en segundos.
  final int duracionS;
  final LugarFijo origen;
  final LugarFijo destino;
  final List<LatLng> encuadre;
  final List<CalleGrabada> calles;
  final List<MundoSimulado> mundos;
  final List<EventoDesvio> eventos;

  factory SimulacionFija.desdeJson(Map<String, dynamic> j) => SimulacionFija(
    id: j['id'] as String,
    titulo: j['titulo'] as String,
    perfil: j['perfil'] as String? ?? '',
    control: j['control'] as String? ?? '',
    fuente: j['fuente'] as String? ?? '',
    nota: j['nota'] as String? ?? '',
    inicioSimS: (j['inicio_sim_s'] as num).toInt(),
    duracionS: (j['duracion_s'] as num).toInt(),
    origen: LugarFijo.desdeJson(j['origen'] as Map<String, dynamic>),
    destino: LugarFijo.desdeJson(j['destino'] as Map<String, dynamic>),
    encuadre: _linea(j['encuadre'] as List<dynamic>),
    calles: [
      for (final c in j['calles'] as List<dynamic>)
        CalleGrabada(
          _linea((c as Map<String, dynamic>)['f'] as List<dynamic>),
          c['n'] as String? ?? '',
        ),
    ],
    mundos: [
      for (final m in j['mundos'] as List<dynamic>)
        MundoSimulado.desdeJson(m as Map<String, dynamic>),
    ],
    eventos: [
      for (final e in (j['eventos'] as List<dynamic>?) ?? const [])
        EventoDesvio.desdeJson(e as Map<String, dynamic>),
    ],
  );

  /// Lee una simulación de los recursos de la app.
  static Future<SimulacionFija> cargar(
    InfoSimulacion info, {
    AssetBundle? bundle,
  }) async {
    // load + utf8 en vez de loadString: para archivos grandes, loadString
    // decodifica en otro isolate, que en las pruebas no corre.
    final datos = await (bundle ?? rootBundle).load(info.archivo);
    final texto = utf8.decode(
      datos.buffer.asUint8List(datos.offsetInBytes, datos.lengthInBytes),
    );
    return SimulacionFija.desdeJson(jsonDecode(texto) as Map<String, dynamic>);
  }

  /// Todos los autos, de todas las corridas, con la corrida a la que
  /// pertenecen.
  List<(MundoSimulado, AutoGrabado)> get autos => [
    for (final m in mundos)
      for (final a in m.autos) (m, a),
  ];

  /// El auto de referencia (sin Vía o con el programa fijo) y el de Vía.
  (MundoSimulado, AutoGrabado) get referencia => autos.first;
  (MundoSimulado, AutoGrabado) get conVia => autos.last;

  /// Segundos que ahorra el auto de Vía (null si alguno no llegó).
  int? get ahorroS {
    final a = referencia.$2.duracion, b = conVia.$2.duracion;
    return a == null || b == null ? null : a - b;
  }

  /// Último desvío hasta [t].
  EventoDesvio? ultimoDesvio(double t) {
    EventoDesvio? ultimo;
    for (final e in eventos) {
      if (e.k > t) break;
      ultimo = e;
    }
    return ultimo;
  }
}

/// «12:05» (minutos y segundos) o «1:02:05».
String formatoReloj(num segundos) {
  final s = segundos.floor().abs();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, r = s % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  final txt = '$mm:${r.toString().padLeft(2, '0')}';
  return h > 0 ? '$h:$txt' : txt;
}

/// «18 min» o «1 h 5 min».
String formatoMinutos(num segundos) {
  final m = (segundos / 60).round();
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${m % 60} min';
}
