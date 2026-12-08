// Simulaciones fijas: lectura de los archivos grabados, reproducción y textos
// que explican lo que hizo Vía. Las pantallas se prueban con una simulación
// pequeña inventada; los archivos reales de assets/ se revisan aparte.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mockup/main.dart';
import 'package:mockup/mapa_simulacion.dart';
import 'package:mockup/rutas_osm.dart';
import 'package:mockup/simulaciones_fijas.dart';
import 'package:mockup/simulaciones_fijas_page.dart';
import 'package:mockup/via_api.dart';

import 'apoyo.dart';

/// Auto que recorre [n] segundos hacia el oriente, detenido entre [paraDesde]
/// y [paraHasta], y llega en [llegada].
Map<String, dynamic> _auto(
  String id,
  String nombre, {
  required int llegada,
  int paraDesde = -1,
  int paraHasta = -1,
}) {
  final pos = <int>[], vel = <int>[];
  var lon = -7062000;
  for (var k = 0; k < 200; k++) {
    final detenido = k >= paraDesde && k < paraHasta;
    final enRed = k < llegada;
    final v = enRed && !detenido ? 36 : 0; // 10 m/s
    pos.addAll(enRed ? [-3342000, lon] : [0, 0]);
    vel.add(v);
    if (enRed && !detenido) lon += 10; // ~10 m
  }
  return {
    'id': id,
    'nombre': nombre,
    'pos': pos,
    'vel': vel,
    'calle': [
      [0, 'Av. Providencia'],
      [50, 'Av. Apoquindo'],
    ],
    'rutas': [
      {
        'desde_s': 0,
        'trazado': [
          [-3342000, -7062000],
          [-3342000, -7060000],
        ],
        'km': 2.0,
      },
      if (id == 'con_via')
        {
          'desde_s': 30,
          'trazado': [
            [-3342000, -7062000],
            [-3341800, -7061000],
            [-3342000, -7060000],
          ],
          'km': 2.2,
        },
    ],
    'salida_s': 0,
    'llegada_s': llegada,
    'duracion_s': llegada,
    'detenido_s': paraHasta - paraDesde,
    'paradas': paraDesde >= 0 ? 1 : 0,
    'km': 1.5,
  };
}

Map<String, dynamic> _semaforo({List<dynamic> colas = const []}) => {
  'id': 'J1',
  'nombre': 'Av. Providencia × Los Leones',
  'calle': 'Av. Providencia',
  'cruce': 'Los Leones',
  'dist_m': 500,
  'lat': -3342000,
  'lon': -7061500,
  'colores': 'g' * 20 + 'y' * 3 + 'r' * 30 + 'g' * 147,
  'colas': colas,
};

Map<String, dynamic> _desvios() => {
  'version': 1,
  'id': 'desvios',
  'titulo': 'Rutas que esquivan la congestión',
  'perfil': 'Punta tarde',
  'control': 'Plan Webster',
  'fuente': 'Simulación de prueba.',
  'inicio_sim_s': 1200,
  'duracion_s': 200,
  'origen': {'nombre': 'Origen', 'lat': -3342000, 'lon': -7062000},
  'destino': {'nombre': 'Destino', 'lat': -3342000, 'lon': -7060000},
  'encuadre': [
    [-3342100, -7062100],
    [-3341700, -7059900],
  ],
  'calles': [
    {
      'f': [
        [-3342000, -7062000],
        [-3342000, -7061000],
      ],
      'n': 'Av. Providencia',
    },
    {
      'f': [
        [-3342000, -7061000],
        [-3342000, -7060000],
      ],
      'n': 'Av. Apoquindo',
    },
  ],
  'mundos': [
    {
      'id': 'base',
      'nombre': 'Punta tarde',
      'trafico': {
        'cada_s': 15,
        'niveles': ['13', '23', '33', '11'],
      },
      'semaforos': [_semaforo()],
      'autos': [
        _auto(
          'sin_via',
          'Sin Vía',
          llegada: 180,
          paraDesde: 60,
          paraHasta: 140,
        ),
        _auto('con_via', 'Con Vía', llegada: 120, paraDesde: 60, paraHasta: 70),
      ],
      'decisiones': <String, dynamic>{},
    },
  ],
  'eventos': [
    {
      't': 30,
      'auto': 'con_via',
      'lat': -3342000,
      'lon': -7061700,
      'calle_actual': 'Av. Providencia',
      'ahorro_s': 240,
      'resto_antes_s': 900,
      'resto_despues_s': 660,
      'evita': [
        {'calle': 'Av. Apoquindo', 'km': 1.4, 'kmh': 6.2, 'min': 13.5},
      ],
      'toma': [
        {'calle': 'Los Militares', 'km': 1.1},
        {'calle': 'Martín de Zamora', 'km': 0.6},
      ],
      'ruta': 1,
    },
  ],
};

Map<String, dynamic> _semaforos() {
  final base = _desvios();
  Map<String, dynamic> mundo(
    String id,
    String nombre,
    Map<String, dynamic> auto, {
    bool decide = false,
  }) => {
    'id': id,
    'nombre': nombre,
    'trafico': {
      'cada_s': 15,
      'niveles': ['33', '33', '23', '11'],
    },
    'semaforos': [
      _semaforo(
        colas: [
          [0, 14, 3, 'Los Leones'],
          [10, 9, 4, 'Los Leones'],
        ],
      ),
    ],
    'autos': [auto],
    'decisiones': decide
        ? {
            'J1': [
              [5, 0, 1, 1, 22, 14, 3, 'Los Leones'],
              [10, 1, 1, 0, 3, 12, 3, 'Los Leones'],
              [15, 1, 1, 0, 8, 10, 4, 'Los Leones'],
              [20, 1, 1, 0, 13, 9, 4, 'Los Leones'],
            ],
          }
        : <String, dynamic>{},
  };
  return {
    ...base,
    'id': 'semaforos',
    'titulo': 'Semáforos que se adaptan al tráfico',
    'control': 'Programa fijo vs Vía',
    'mundos': [
      mundo(
        'fijo',
        'Programa fijo (hoy)',
        _auto(
          'fijo',
          'Tiempo fijo',
          llegada: 170,
          paraDesde: 40,
          paraHasta: 120,
        ),
      ),
      mundo(
        'ippo',
        'Vía adaptativo (IPPO)',
        _auto(
          'ippo',
          'Vía adaptativo',
          llegada: 130,
          paraDesde: 40,
          paraHasta: 70,
        ),
        decide: true,
      ),
    ],
    'eventos': <dynamic>[],
  };
}

/// Recursos falsos: las dos simulaciones inventadas.
class _Recursos extends CachingAssetBundle {
  _Recursos(this.archivos);
  final Map<String, Map<String, dynamic>> archivos;
  @override
  Future<ByteData> load(String key) async {
    final j = archivos[key];
    if (j == null) throw FlutterError('no existe $key');
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(j)));
    return ByteData.sublistView(bytes);
  }
}

_Recursos _recursos() => _Recursos({
  'assets/simulaciones_fijas/desvios.json': _desvios(),
  'assets/simulaciones_fijas/semaforos.json': _semaforos(),
});

/// Mapa falso: guarda la última escena.
class _MapaFalso {
  EscenaSimulacion? ultima;
  Widget construir(EscenaSimulacion e) {
    ultima = e;
    return const SizedBox.expand(key: Key('mapa-sim-falso'));
  }
}

void _ventana(WidgetTester tester, Size tamano) {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _abrirReproductor(
  WidgetTester tester,
  _MapaFalso mapa,
  String id,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: SimulacionesFijasPage(
        bundle: _recursos(),
        constructorMapa: mapa.construir,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('sim-abrir-$id')));
  // Parte reproduciendo (no se puede esperar a que «se asiente»): se deja
  // terminar la transición y se pausa para controlar el tiempo.
  await tester.pump();
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(_estado(tester).reproduciendo, isTrue);
  await tester.tap(find.byKey(const Key('sim-play')));
  await tester.pump();
}

ReproductorSimulacionPageState _estado(WidgetTester tester) =>
    tester.state(find.byType(ReproductorSimulacionPage));

void main() {
  group('Lectura y reproducción', () {
    final sim = SimulacionFija.desdeJson(_desvios());
    final (_, sinVia) = sim.referencia;
    final (mundo, conVia) = sim.conVia;

    test('interpola la posición y deja el auto en el destino al llegar', () {
      final a = conVia.posicion(10)!, b = conVia.posicion(11)!;
      final medio = conVia.posicion(10.5)!;
      expect(medio.longitude, closeTo((a.longitude + b.longitude) / 2, 1e-9));
      expect(conVia.llego(119), isFalse);
      expect(conVia.llego(120), isTrue);
      expect(conVia.posicion(150), conVia.posicion(119.5));
      expect(conVia.velocidad(150), 0);
    });

    test('tiempos detenido, recorrido y calle', () {
      expect(sinVia.detenidoDesde(59), 0);
      expect(sinVia.detenidoDesde(80), 21);
      expect(sinVia.detenidoHasta(200), 80);
      expect(sinVia.recorrido(10), closeTo(100, 1));
      expect(sinVia.calle(10), 'Av. Providencia');
      expect(sinVia.calle(60), 'Av. Apoquindo');
      expect(sim.ahorroS, 60);
    });

    test('ruta vigente, desvío y congestión por muestra', () {
      expect(conVia.indiceRuta(29), 0);
      expect(conVia.indiceRuta(30), 1);
      expect(sim.ultimoDesvio(29), isNull);
      expect(sim.ultimoDesvio(31)!.ahorroS, 240);
      expect(mundo.nivelesEn(0), '13');
      expect(mundo.nivelesEn(31), '33');
      expect(mundo.nivelesEn(1000), '11');
    });

    test('próximo semáforo por distancia recorrida y su color', () {
      final s = mundo.proximoSemaforo(conVia, 10)!;
      expect(s.id, 'J1');
      expect(s.color(0), 'g');
      expect(s.color(21), 'y');
      expect(s.segundosParaCambio(0), 20);
      // Pasado el semáforo (500 m) ya no hay otro.
      expect(mundo.proximoSemaforo(conVia, 100), isNull);
    });

    test('decisiones del semáforo adaptativo', () {
      final s = SimulacionFija.desdeJson(_semaforos());
      final via = s.mundos.last;
      expect(via.adaptativo, isTrue);
      expect(s.mundos.first.adaptativo, isFalse);
      // A los 12 s: la decisión de 10 s no cuenta (verde de 3 s, aún no podía
      // cambiar); sí la de 5 s.
      final recientes = via.decisionesRecientes('J1', 12);
      expect(recientes.map((d) => d.k), [5]);
      expect(recientes.first.tipo, TipoDecision.daVerde);
      expect(via.decisionesRecientes('J1', 30).map((d) => d.k), [20, 5]);
      expect(via.decision('J1', 21)!.tipo, TipoDecision.extiende);
    });
  });

  group('Textos', () {
    test('desvío', () {
      final e = SimulacionFija.desdeJson(_desvios()).eventos.first;
      expect(
        textoDesvio(e),
        'Vía vio congestión en Av. Apoquindo (1,4 km a 6 km/h) y cambió la '
        'ruta por Los Militares, Martín de Zamora. Con el tráfico de ese '
        'momento, lo que faltaba tomaría 11 min en vez de 15 min.',
      );
    });

    test('decisiones', () {
      DecisionSemaforo d(int antes, int despues, int cambio, {int cola = 1}) =>
          DecisionSemaforo.desdeJson([
            0,
            antes,
            despues,
            cambio,
            14,
            cola,
            3,
            'Los Leones',
          ]);
      expect(
        textoDecision(d(0, 1, 1, cola: 1), 'Av. Providencia'),
        'Da verde a Av. Providencia: hay 1 auto esperando; en Los Leones quedan 3.',
      );
      expect(
        textoDecision(d(1, 1, 0, cola: 9), 'Av. Providencia'),
        'Alarga el verde de Av. Providencia (14 s): aún hay 9 autos detenidos; en Los Leones esperan 3.',
      );
      expect(
        textoDecision(d(1, 1, 0, cola: 0), 'Av. Providencia'),
        'Mantiene el verde de Av. Providencia (14 s); en Los Leones esperan 3.',
      );
      expect(
        DecisionSemaforo.desdeJson(const [0, 0, 1, 1, 14, 0, 0, '']).relevante,
        isFalse,
        reason: 'sin colas no hay nada que explicar',
      );
      expect(
        textoDecision(d(1, 0, 1), 'Av. Providencia'),
        'Da paso a Los Leones, con 3 autos esperando; en Av. Providencia hay 1.',
      );
      expect(
        textoDecision(d(0, 0, 0), ''),
        'Sigue en verde para Los Leones (3 autos); en la calle del auto esperan 1.',
      );
    });

    test('formatos de tiempo', () {
      expect(formatoReloj(65), '1:05');
      expect(formatoReloj(3725), '1:02:05');
      expect(formatoMinutos(89), '1 min');
      expect(formatoMinutos(3900), '1 h 5 min');
    });
  });

  group('Pantallas', () {
    testWidgets('La lista muestra las dos simulaciones con su resultado', (
      tester,
    ) async {
      _ventana(tester, const Size(420, 900));
      await tester.pumpWidget(
        MaterialApp(home: SimulacionesFijasPage(bundle: _recursos())),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sim-tarjeta-desvios')), findsOneWidget);
      expect(find.byKey(const Key('sim-tarjeta-semaforos')), findsOneWidget);
      expect(find.text('Sin Vía: 3 min'), findsOneWidget);
      expect(find.text('Con Vía: 2 min'), findsOneWidget);
      expect(find.text('Vía ahorra 1 min'), findsNWidgets(2));
    });

    testWidgets('Reproductor de desvíos en el celular', (tester) async {
      _ventana(tester, const Size(420, 900));
      final mapa = _MapaFalso();
      await _abrirReproductor(tester, mapa, 'desvios');
      expect(find.byKey(const Key('sim-vista-celular')), findsOneWidget);
      expect(find.text('Los dos salen por la ruta habitual'), findsOneWidget);
      final e0 = mapa.ultima!;
      expect(e0.calles, hasLength(2));
      expect(e0.autos.map((a) => a.etiqueta), ['Sin Vía', 'Vía']);
      expect(e0.marcas.map((m) => m.etiqueta), ['A', 'B']);

      // Después del desvío: el panel lo explica, la ruta nueva se dibuja y la
      // anterior queda marcada.
      _estado(tester).irA(35);
      await tester.pump();
      expect(find.textContaining('Desvío 1 de 1'), findsOneWidget);
      expect(find.textContaining('Los Militares'), findsOneWidget);
      expect(mapa.ultima!.rutas, hasLength(3));
      expect(mapa.ultima!.marcas.map((m) => m.etiqueta), ['A', 'B', '1']);
      expect(mapa.ultima!.versionCalles, isNot(e0.versionCalles));

      // Detenido en el taco.
      _estado(tester).irA(90);
      await tester.pump();
      expect(find.textContaining('Detenido hace 0:31'), findsOneWidget);

      // Al final: resultado.
      _estado(tester).irA(200);
      await tester.pump();
      expect(find.byKey(const Key('sim-resultado')), findsOneWidget);
      expect(
        find.textContaining('Con Vía llegó 1 min antes (33 % menos)'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Reproducir avanza el tiempo y se detiene al final', (
      tester,
    ) async {
      _ventana(tester, const Size(420, 900));
      await _abrirReproductor(tester, _MapaFalso(), 'desvios');
      final estado = _estado(tester);
      expect(estado.reproduciendo, isFalse);
      final antes = estado.t;
      await tester.pump(const Duration(seconds: 1));
      expect(estado.t, antes, reason: 'en pausa no avanza');
      await tester.tap(find.byKey(const Key('sim-play')));
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(estado.t, greaterThan(antes + 5));
      // A 10x, cada 0,4 s son 4 s simulados.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(estado.t, 200);
      expect(estado.reproduciendo, isFalse);
    });

    testWidgets(
      'Semáforos en la vista web: columna, dos corridas y decisiones',
      (tester) async {
        _ventana(tester, const Size(1440, 1000));
        final mapa = _MapaFalso();
        await _abrirReproductor(tester, mapa, 'semaforos');
        expect(find.byKey(const Key('sim-vista-web')), findsOneWidget);
        expect(mapa.ultima!.margenIzquierdo, greaterThanOrEqualTo(400));
        expect(find.byKey(const Key('sim-mundo')), findsOneWidget);
        expect(find.text('Semáforos de Vía'), findsOneWidget);

        _estado(tester).irA(12);
        await tester.pump();
        expect(
          find.textContaining('Da verde a Av. Providencia'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Programa fijo: el ciclo se repite'),
          findsOneWidget,
        );
        // Cambiar la corrida visible cambia la congestión dibujada.
        final antes = mapa.ultima!.versionCalles;
        await tester.tap(find.text('Programa fijo'));
        await tester.pump();
        expect(mapa.ultima!.versionCalles, isNot(antes));
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets('La pantalla principal abre «Simulaciones fijas»', (
    tester,
  ) async {
    _ventana(tester, const Size(420, 900));
    final sinBackend = MockClient((_) async => http.Response('', 503));
    await tester.pumpWidget(
      MaterialApp(
        home: MobilityPage(
          api: ViaApi(baseUrl: 'http://api.test', client: sinBackend),
          buscador: BuscadorLugares(
            baseUrl: 'http://api.test',
            client: sinBackend,
          ),
          enrutador: Enrutador(baseUrl: 'http://api.test', client: sinBackend),
          ubicacion: sinGps(),
          constructorMapa: MapaFalso().construir,
          constructorMapaSimulacion: _MapaFalso().construir,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('fixed-simulations-button')));
    // La pantalla principal tiene un reloj de 1 s: no se «asienta» nunca.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('simulaciones-fijas')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Los archivos de la app se leen y son coherentes', (
    tester,
  ) async {
    for (final info in catalogoSimulaciones) {
      final s = (await tester.runAsync(() => SimulacionFija.cargar(info)))!;
      expect(s.id, info.id);
      expect(s.duracionS, greaterThan(60));
      expect(s.calles, isNotEmpty);
      for (final m in s.mundos) {
        expect(m.niveles, isNotEmpty);
        for (final n in m.niveles) {
          expect(n.length, s.calles.length);
        }
        expect(m.semaforos, isNotEmpty);
        for (final a in m.autos) {
          expect(a.pos.length, 2 * a.vel.length);
          expect(a.salida, isNotNull);
        }
      }
      // El auto de Vía siempre llega y la grabación lo incluye completo; el de
      // referencia puede quedar en un taco (y entonces se sabe cuánto le falta).
      final (_, via) = s.conVia;
      expect(via.duracion, isNotNull, reason: '${info.id}: Vía no llega');
      expect(via.llegada!, lessThanOrEqualTo(s.duracionS));
      final (_, ref) = s.referencia;
      expect(ref.duracion != null || ref.kmRestantes != null, isTrue);
      if (info.id == 'desvios') {
        expect(s.mundos, hasLength(1));
        expect(s.eventos, isNotEmpty);
      } else {
        expect(s.mundos, hasLength(2));
        expect(s.mundos.last.decisiones, isNotEmpty);
      }
    }
  });
}
