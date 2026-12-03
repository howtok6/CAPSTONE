// Lupa de búsqueda y menú «Capas del mapa» de la pantalla principal
// (propuesta de diseño del 1-dic): la lupa se expande en una barra que busca
// el destino, y el botón de capas despliega tres interruptores: recorridos
// alternativos, congestión de tráfico y tiempos de semáforo.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:mockup/main.dart';
import 'package:mockup/rutas_osm.dart';
import 'package:mockup/via_api.dart';

import 'apoyo.dart';

http.Response _json(Object cuerpo, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(cuerpo)),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _estimacion(double minutos) => {
  'franja': 'punta_tarde',
  'franja_nombre': 'Punta tarde',
  'duracion_min': minutos,
  'duracion_adaptativo_min': minutos,
  'ahorro_adaptativo_min': 0,
  'cobertura': 0.99,
  'fuente': 'simulacion',
};

/// Dos rutas como las entrega el backend: el desvío recomendado y la directa.
final _rutas = [
  {
    'distancia_km': 4.5,
    'duracion_min': 7.8,
    'trazado': [
      [-33.4378, -70.6504],
      [-33.4300, -70.6400],
      [-33.4372, -70.6346],
    ],
    'pasos': [
      {'tipo': 'depart', 'calle': 'Av. Andrés Bello', 'distancia_m': 100.0},
    ],
    'semaforos': [
      {
        'id': 'uoct-1',
        'nombre': 'Andrés Bello / Los Leones',
        'distancia_desde_inicio_m': 800.0,
        'lat': -33.4300,
        'lon': -70.6400,
      },
    ],
    'recomendada': true,
    'motivo': 'La más rápida en punta tarde.',
    'estimacion': _estimacion(18.8),
    'trafico': [
      {
        'nivel': 'fluido',
        'trazado': [
          [-33.4378, -70.6504],
          [-33.4300, -70.6400],
        ],
      },
      {
        'nivel': 'congestionado',
        'trazado': [
          [-33.4300, -70.6400],
          [-33.4372, -70.6346],
        ],
      },
    ],
  },
  {
    'distancia_km': 4.0,
    'duracion_min': 6.3,
    'trazado': [
      [-33.4378, -70.6504],
      [-33.4372, -70.6346],
    ],
    'pasos': [
      {'tipo': 'depart', 'calle': 'Av. Providencia', 'distancia_m': 100.0},
    ],
    'semaforos': <Object>[],
    'estimacion': _estimacion(34.5),
    'trafico': [
      {
        'nivel': 'congestionado',
        'trazado': [
          [-33.4378, -70.6504],
          [-33.4372, -70.6346],
        ],
      },
    ],
  },
];

const _plazaItalia = LatLng(-33.4372, -70.6346);

/// Pantalla principal con un backend falso: busca y nombra lugares y devuelve
/// [_rutas]. La simulación no responde (modo demo) y no hay ubicación.
Future<(MapaFalso, List<String>, List<Map<String, dynamic>>)> _abrir(
  WidgetTester tester, {
  Size tamano = const Size(390, 844),
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final busquedas = <String>[];
  final pedidos = <Map<String, dynamic>>[];
  final backend = MockClient((req) async {
    switch (req.url.path) {
      case '/v1/lugares':
        busquedas.add(req.url.queryParameters['q'] ?? '');
        return _json([
          {
            'nombre': 'Plaza Italia',
            'lat': _plazaItalia.latitude,
            'lon': _plazaItalia.longitude,
            'detalle': 'Providencia',
          },
        ]);
      case '/v1/lugares/inverso':
        return _json({
          'nombre': 'Plaza Italia',
          'lat': _plazaItalia.latitude,
          'lon': _plazaItalia.longitude,
        });
      case '/v1/rutas':
        pedidos.add(jsonDecode(req.body) as Map<String, dynamic>);
        return _json(_rutas);
    }
    return http.Response('', 503);
  });
  final mapa = MapaFalso();
  await tester.pumpWidget(
    MaterialApp(
      home: MobilityPage(
        recorridosDemo: true,
        api: ViaApi(baseUrl: 'http://api.test', client: backend),
        buscador: BuscadorLugares(baseUrl: 'http://api.test', client: backend),
        enrutador: Enrutador(baseUrl: 'http://api.test', client: backend),
        ubicacion: sinGps(),
        constructorMapa: mapa.construir,
      ),
    ),
  );
  await tester.pump();
  return (mapa, busquedas, pedidos);
}

/// Abre el panel de capas, cambia un interruptor y lo cierra con «Listo».
Future<void> _cambiarCapa(WidgetTester tester, String clave) async {
  await tester.tap(find.byKey(const Key('layers-button')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('layers-panel')), findsOneWidget);
  await tester.tap(find.byKey(Key(clave)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('layers-done')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('layers-panel')), findsNothing);
}

void main() {
  testWidgets('La lupa se expande, busca el destino y calcula sus rutas', (
    tester,
  ) async {
    final (mapa, busquedas, pedidos) = await _abrir(tester);
    expect(find.byKey(const Key('search-bar')), findsNothing);
    expect(find.byKey(const Key('settings-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search-bar')), findsOneWidget);
    expect(find.byKey(const Key('search-hint')), findsOneWidget);

    // Escribir busca tras la pausa, una sola vez.
    await tester.enterText(
      find.byKey(const Key('map-search-field')),
      'Plaza Ital',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(
      find.byKey(const Key('map-search-field')),
      'Plaza Italia',
    );
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(busquedas, ['Plaza Italia']);
    expect(find.text('Providencia'), findsOneWidget);

    // El resultado queda como destino: se piden las rutas y la búsqueda se
    // cierra.
    await tester.tap(find.byKey(const Key('search-result-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search-bar')), findsNothing);
    expect(pedidos, hasLength(1));
    expect(find.byKey(const Key('alternatives-panel')), findsOneWidget);
    expect(find.text('Hacia Plaza Italia'), findsOneWidget);
    expect(mapa.ultimo!.trazados, hasLength(2));
    expect(mapa.ultimo!.paradas.last.punto, _plazaItalia);
  });

  testWidgets('Cerrar la búsqueda vuelve al encabezado sin buscar', (
    tester,
  ) async {
    final (_, busquedas, pedidos) = await _abrir(tester);
    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('map-search-field')), 'Pla');
    await tester.tap(find.byKey(const Key('close-search')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('search-bar')), findsNothing);
    expect(find.byKey(const Key('settings-button')), findsOneWidget);
    expect(busquedas, isEmpty);
    expect(pedidos, isEmpty);
  });

  testWidgets('Sin «Recorridos alternativos» se muestra solo la recomendada', (
    tester,
  ) async {
    final (mapa, _, _) = await _abrir(tester);
    mapa.ultimo!.alTocar(_plazaItalia);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-alternative-1')), findsOneWidget);

    // El panel de capas reemplaza por un momento al de alternativas.
    await tester.tap(find.byKey(const Key('layers-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('alternatives-panel')), findsNothing);
    expect(find.text('Capas del mapa'), findsOneWidget);
    await tester.tap(find.byKey(const Key('layer-alternatives')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('layers-done')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('alternatives-panel')), findsOneWidget);
    expect(find.byKey(const Key('map-alternative-0')), findsOneWidget);
    expect(find.byKey(const Key('map-alternative-1')), findsNothing);
    expect(find.text('Recomendada'), findsOneWidget);
    expect(find.byKey(const Key('alternatives-hidden')), findsOneWidget);
    expect(mapa.ultimo!.trazados, hasLength(1));
    expect(mapa.ultimo!.elegida, 0);

    // Usarla pasa la recomendada al selector.
    await tester.tap(find.byKey(const Key('use-alternative')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route-controls')), findsOneWidget);
    expect(find.textContaining('★'), findsWidgets);

    // Al encenderla de nuevo vuelven todas.
    mapa.ultimo!.alTocar(_plazaItalia);
    await tester.pumpAndSettle();
    expect(mapa.ultimo!.trazados, hasLength(1));
    await _cambiarCapa(tester, 'layer-alternatives');
    expect(mapa.ultimo!.trazados, hasLength(2));
    expect(find.byKey(const Key('alternatives-hidden')), findsNothing);
  });

  testWidgets('Sin «Congestión de tráfico» la ruta va sin tramos ni leyenda', (
    tester,
  ) async {
    final (mapa, _, _) = await _abrir(tester);
    mapa.ultimo!.alTocar(_plazaItalia);
    await tester.pumpAndSettle();
    expect(mapa.ultimo!.tramosElegida, hasLength(2));
    expect(find.byKey(const Key('traffic-legend')), findsOneWidget);

    await _cambiarCapa(tester, 'layer-traffic');
    expect(mapa.ultimo!.tramosElegida, isEmpty);
    expect(find.byKey(const Key('traffic-legend')), findsNothing);
    // Los minutos y kilómetros con tráfico de cada ruta siguen a la vista.
    expect(find.textContaining('km con tráfico'), findsNWidgets(2));

    await _cambiarCapa(tester, 'layer-traffic');
    expect(mapa.ultimo!.tramosElegida, hasLength(2));
  });

  testWidgets(
    'Sin «Tiempos de semáforo» se ocultan el panel y los semáforos, y el '
    'recorrido sigue funcionando',
    (tester) async {
      final (mapa, _, _) = await _abrir(tester);
      mapa.ultimo!.alTocar(_plazaItalia);
      await tester.pumpAndSettle();
      expect(mapa.ultimo!.semaforos, hasLength(1));
      expect(find.byKey(const Key('traffic-panel')), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // capas encendidas

      await _cambiarCapa(tester, 'layer-lights');
      expect(find.byKey(const Key('traffic-panel')), findsNothing);
      expect(mapa.ultimo!.semaforos, isEmpty);
      expect(find.text('2'), findsOneWidget);

      // Iniciar y finalizar un recorrido (el de demostración) no depende de
      // las capas.
      await tester.tap(find.byKey(const Key('close-alternatives')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Iniciar recorrido'));
      await tester.pumpAndSettle();
      expect(find.text('Finalizar recorrido'), findsOneWidget);
      // Durante el recorrido no se busca otro destino.
      final lupa = tester.widget<IconButton>(
        find.byKey(const Key('search-button')),
      );
      expect(lupa.onPressed, isNull);
      await tester.tap(find.text('Finalizar recorrido'));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar recorrido'), findsOneWidget);

      await _cambiarCapa(tester, 'layer-lights');
      expect(find.byKey(const Key('traffic-panel')), findsOneWidget);
    },
  );

  for (final tamano in const [Size(320, 568), Size(390, 844)]) {
    testWidgets('Lupa, capas y su panel caben en la pantalla a $tamano', (
      tester,
    ) async {
      await _abrir(tester, tamano: tamano);
      final escena = tester.getRect(find.byKey(const Key('driving-view')));
      bool dentro(Rect r) =>
          escena.contains(r.topLeft) && escena.contains(r.bottomRight);

      final lupa = tester.getRect(find.byKey(const Key('search-button')));
      final capas = tester.getRect(find.byKey(const Key('layers-button')));
      final recentrar = tester.getRect(find.byKey(const Key('recenter')));
      final controles = tester.getRect(find.byKey(const Key('route-controls')));
      final semaforo = tester.getRect(find.byKey(const Key('traffic-panel')));
      for (final r in [lupa, capas, recentrar, controles, semaforo]) {
        expect(dentro(r), isTrue);
      }
      expect(lupa.bottom, lessThanOrEqualTo(semaforo.top));
      expect(capas.bottom, lessThanOrEqualTo(controles.top));
      expect(capas.left, lessThan(recentrar.left));
      expect(capas.overlaps(recentrar), isFalse);

      await tester.tap(find.byKey(const Key('layers-button')));
      await tester.pumpAndSettle();
      expect(
        dentro(tester.getRect(find.byKey(const Key('layers-panel')))),
        isTrue,
      );

      await tester.tap(find.byKey(const Key('close-layers')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('search-button')));
      await tester.pumpAndSettle();
      expect(
        dentro(tester.getRect(find.byKey(const Key('search-bar')))),
        isTrue,
      );
      expect(
        dentro(tester.getRect(find.byKey(const Key('search-results')))),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
