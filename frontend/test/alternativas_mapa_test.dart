import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:mockup/hora_salida.dart';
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

/// `POST /v1/rutas` como lo entrega el backend: el desvío primero (recomendado,
/// con poca congestión) y la ruta directa después (casi toda congestionada).
final _rutas = [
  {
    'distancia_km': 4.5,
    'duracion_min': 7.8,
    'trazado': [
      [-33.4378, -70.6504],
      [-33.4300, -70.6400],
      [-33.4180, -70.6016],
    ],
    'pasos': [
      {'tipo': 'depart', 'calle': 'Av. Andrés Bello', 'distancia_m': 100.0},
    ],
    'semaforos': <Object>[],
    'recomendada': true,
    'motivo':
        'La más rápida en punta tarde: 19 min, 13 min menos que la siguiente.',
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
          [-33.4180, -70.6016],
        ],
      },
    ],
  },
  {
    'distancia_km': 4.0,
    'duracion_min': 6.3,
    'trazado': [
      [-33.4378, -70.6504],
      [-33.4180, -70.6016],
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
          [-33.4180, -70.6016],
        ],
      },
    ],
  },
];

const _tocado = LatLng(-33.4180, -70.6016);

/// Reloj del «teléfono» en las pruebas: un miércoles a las 09:15.
final _ahora = DateTime(2026, 12, 2, 9, 15);

/// Con «Llegar a las», el backend agrega a cada ruta la hora de salida.
const _salidaUtc = '2026-12-02T21:11:00Z';

/// Pantalla principal con un backend falso: nombra el punto tocado y devuelve
/// [_rutas]. La simulación no responde (modo demo) y no hay ubicación.
Future<(MapaFalso, List<Map<String, dynamic>>)> _abrir(
  WidgetTester tester,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final pedidos = <Map<String, dynamic>>[];
  final backend = MockClient((req) async {
    switch (req.url.path) {
      case '/v1/lugares/inverso':
        return _json({
          'nombre': 'Costanera Center',
          'lat': _tocado.latitude,
          'lon': _tocado.longitude,
        });
      case '/v1/rutas':
        final pedido = jsonDecode(req.body) as Map<String, dynamic>;
        pedidos.add(pedido);
        return _json([
          for (final r in _rutas)
            {...r, if (pedido.containsKey('llegada')) 'salida': _salidaUtc},
        ]);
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
        enrutador: Enrutador(
          baseUrl: 'http://api.test',
          client: backend,
          ahora: () => _ahora,
        ),
        ubicacion: sinGps(),
        constructorMapa: mapa.construir,
      ),
    ),
  );
  await tester.pump();
  return (mapa, pedidos);
}

void main() {
  testWidgets(
    'Tocar el mapa muestra alternativas con su tráfico y la elegida pasa al selector',
    (tester) async {
      final (mapa, pedidos) = await _abrir(tester);
      expect(find.byKey(const Key('alternatives-panel')), findsNothing);

      mapa.ultimo!.alTocar(_tocado);
      await tester.pumpAndSettle();

      // Se pide la ruta desde Plaza de Armas (sin ubicación), saliendo a la
      // hora del teléfono: el usuario no eligió otra.
      expect(pedidos, hasLength(1));
      expect(pedidos.single['hora'], _ahora.toUtc().toIso8601String());
      expect(pedidos.single.containsKey('llegada'), isFalse);
      expect(pedidos.single['alternativas'], isTrue);
      expect(find.text('Salir ahora'), findsOneWidget);

      expect(find.byKey(const Key('alternatives-panel')), findsOneWidget);
      expect(find.byKey(const Key('route-controls')), findsNothing);
      expect(find.text('Hacia Costanera Center'), findsOneWidget);
      expect(find.text('Recomendada'), findsOneWidget);
      expect(find.text('19 min'), findsOneWidget);
      expect(find.text('35 min'), findsOneWidget);
      expect(find.textContaining('km con tráfico'), findsNWidgets(2));
      expect(find.textContaining('13 min menos'), findsOneWidget);
      expect(find.byKey(const Key('traffic-legend')), findsOneWidget);

      // En el mapa: las dos alternativas, la recomendada elegida y coloreada
      // por tramos (verde y rojo), con el destino como B.
      var datos = mapa.ultimo!;
      expect(datos.trazados, hasLength(2));
      expect(datos.elegida, 0);
      expect(
        [for (final t in datos.tramosElegida) t.color],
        [NivelTrafico.fluido.color, NivelTrafico.congestionado.color],
      );
      expect(datos.paradas.map((p) => p.etiqueta), ['A', 'B']);

      // Elegir la ruta directa: explica cuánto más demora.
      await tester.tap(find.byKey(const Key('map-alternative-1')));
      await tester.pumpAndSettle();
      datos = mapa.ultimo!;
      expect(datos.elegida, 1);
      expect(
        datos.tramosElegida.single.color,
        NivelTrafico.congestionado.color,
      );
      expect(
        find.text('Simulación, punta tarde: 16 min más que la recomendada.'),
        findsOneWidget,
      );

      // Usarla: vuelve el panel de recorrido con la ruta en el selector (★).
      await tester.tap(find.byKey(const Key('use-alternative')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('alternatives-panel')), findsNothing);
      expect(find.byKey(const Key('route-controls')), findsOneWidget);
      expect(
        find.textContaining('★ Plaza de Armas → Costanera Center'),
        findsOneWidget,
      );
      expect(find.text('Desde Plaza de Armas · 35 min'), findsOneWidget);
      // En el mapa queda solo esa ruta, todavía coloreada por tráfico.
      datos = mapa.ultimo!;
      expect(datos.trazados, hasLength(1));
      expect(datos.tramosElegida, isNotEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Hora de salida: «Llegar a las» recalcula y dice cuándo salir; «Salir ahora» vuelve a la hora del teléfono',
    (tester) async {
      final (mapa, pedidos) = await _abrir(tester);
      mapa.ultimo!.alTocar(_tocado);
      await tester.pumpAndSettle();
      expect(pedidos, hasLength(1));

      await tester.tap(find.byKey(const Key('departure-time')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('departure-sheet')), findsOneWidget);
      expect(find.text('Hoy'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tab-arrive')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('departure-done')));
      await tester.pumpAndSettle();

      // Se recalcula pidiendo la llegada (y no la salida).
      expect(pedidos, hasLength(2));
      expect(pedidos.last.containsKey('llegada'), isTrue);
      expect(pedidos.last.containsKey('hora'), isFalse);
      expect(find.textContaining('Llegar a las'), findsOneWidget);
      final sal = HoraViaje.hhmm(DateTime.parse(_salidaUtc).toLocal());
      expect(find.textContaining('Sal a las $sal'), findsNWidgets(2));

      // «Salir ahora» vuelve a la hora del teléfono.
      await tester.tap(find.byKey(const Key('departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('depart-now')));
      await tester.pumpAndSettle();
      expect(pedidos, hasLength(3));
      expect(pedidos.last['hora'], _ahora.toUtc().toIso8601String());
      expect(find.text('Salir ahora'), findsOneWidget);
      expect(find.textContaining('Sal a las'), findsNothing);

      // Elegir otra hora y cerrar: la próxima búsqueda vuelve a «Salir ahora».
      await tester.tap(find.byKey(const Key('departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('departure-done')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Salir a las'), findsOneWidget);
      await tester.tap(find.byKey(const Key('close-alternatives')));
      await tester.pumpAndSettle();
      mapa.ultimo!.alTocar(_tocado);
      await tester.pumpAndSettle();
      expect(find.text('Salir ahora'), findsOneWidget);
      expect(pedidos.last['hora'], _ahora.toUtc().toIso8601String());
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('Etiqueta del botón de hora, como en un navegador', () {
    final hoy = DateTime(2026, 12, 2, 9, 15); // miércoles
    expect(const HoraViaje.ahora().etiqueta(hoy), 'Salir ahora');
    expect(
      HoraViaje.salirA(DateTime(2026, 12, 2, 18, 5)).etiqueta(hoy),
      'Salir a las 18:05',
    );
    expect(
      HoraViaje.llegarA(DateTime(2026, 12, 3, 8, 0)).etiqueta(hoy),
      'Llegar mañana a las 08:00',
    );
    expect(
      HoraViaje.salirA(DateTime(2026, 12, 4, 7, 30)).etiqueta(hoy),
      'Salir el vie 4 dic a las 07:30',
    );
    final llegar = HoraViaje.llegarA(DateTime(2026, 12, 2, 18, 30));
    expect(llegar.llegada, DateTime(2026, 12, 2, 18, 30));
    expect(llegar.salida, isNull);
    expect(const HoraViaje.ahora().salida, isNull);
  });

  testWidgets('Cerrar las alternativas vuelve al recorrido sin agregar rutas', (
    tester,
  ) async {
    final (mapa, _) = await _abrir(tester);
    mapa.ultimo!.alTocar(_tocado);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('close-alternatives')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('alternatives-panel')), findsNothing);
    expect(find.byKey(const Key('route-controls')), findsOneWidget);
    expect(find.textContaining('★'), findsNothing);
    expect(mapa.ultimo!.trazados.length, lessThanOrEqualTo(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Durante un recorrido, tocar el mapa no cambia el destino', (
    tester,
  ) async {
    final (mapa, pedidos) = await _abrir(tester);
    await tester.tap(find.text('Iniciar recorrido'));
    await tester.pump();
    mapa.ultimo!.alTocar(_tocado);
    await tester.pumpAndSettle();
    expect(pedidos, isEmpty);
    expect(find.byKey(const Key('alternatives-panel')), findsNothing);
    await tester.tap(find.text('Finalizar recorrido'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
  });
}
