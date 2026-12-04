import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:mockup/main.dart';
import 'package:mockup/rutas_osm.dart';
import 'package:mockup/ubicacion.dart';
import 'package:mockup/via_api.dart';

import 'apoyo.dart';

http.Response _json(Object cuerpo, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(cuerpo)),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _paso(String tipo, String? modificador, String calle) => {
  'tipo': tipo,
  'modificador': ?modificador,
  'calle': calle,
  'distancia_m': 100.0,
};

/// Respuesta de `POST /v1/rutas` recortada: dos alternativas, trazado [lat, lon].
final _rutas = [
  {
    'distancia_km': 4.1677,
    'duracion_min': 7.69,
    'trazado': [
      [-33.4378, -70.6506],
      [-33.4372, -70.6275],
    ],
    'pasos': [
      _paso('depart', 'left', 'Plaza de Armas'),
      _paso('turn', 'right', 'Bandera'),
      _paso('new name', 'straight', 'Alameda'),
      _paso('arrive', null, ''),
    ],
    'semaforos': [
      {
        'id': 'GS_1',
        'nombre': 'Alameda × San Antonio',
        'lat': -33.44,
        'lon': -70.645,
        'distancia_desde_inicio_m': 1054,
      },
    ],
  },
  {
    'distancia_km': 5.3,
    'duracion_min': 10.0,
    'trazado': [
      [-33.4378, -70.6506],
      [-33.4300, -70.6400],
      [-33.4372, -70.6275],
    ],
    'pasos': [_paso('depart', null, 'Plaza de Armas')],
    'semaforos': <Object>[],
  },
];

const _destino = Lugar('Cerro Santa Lucía', LatLng(-33.4372, -70.6275));

void main() {
  test('Enrutador pide la ruta al backend e interpreta distancia, trazado, pasos y semáforos', () async {
    late http.Request pedido;
    final enrutador = Enrutador(
      baseUrl: 'http://api.test',
      client: MockClient((req) async {
        pedido = req;
        return _json(_rutas);
      }),
    );
    final rutas = await enrutador.calcular([
      const Lugar('Plaza de Armas', LatLng(-33.4378, -70.6506)),
      _destino,
    ]);

    expect(pedido.method, 'POST');
    expect(pedido.url.path, '/v1/rutas');
    final cuerpo = jsonDecode(pedido.body) as Map<String, dynamic>;
    expect(cuerpo['alternativas'], true);
    expect(cuerpo['paradas'], [
      {'lat': -33.4378, 'lon': -70.6506},
      {'lat': -33.4372, 'lon': -70.6275},
    ]);
    expect(rutas, hasLength(2));
    final r = rutas.first;
    expect(r.nombre, 'Plaza de Armas → Cerro Santa Lucía');
    expect(r.distanciaKm, closeTo(4.17, .01));
    expect(r.duracionMin, closeTo(7.69, .01));
    expect(r.trazado.first.latitude, -33.4378);
    expect(r.trazado.first.longitude, -70.6506);
    expect(r.trazadoLatLon.first, [-33.4378, -70.6506]);
    expect(r.semaforos.single.nombre, 'Alameda × San Antonio');
    expect(r.pasos.map((p) => p.indicacion), [
      '←  Sal por Plaza de Armas',
      '→  Gira a la derecha por Bandera',
      '↑  Continúa por Alameda',
      '⚑  Llegas a tu destino',
    ]);
  });

  test(
    'Las paradas intermedias que marca el backend se muestran como parada',
    () {
      final ruta = RutaPropuesta.fromJson(
        {
          'distancia_km': 1.0,
          'duracion_min': 2.0,
          'trazado': <Object>[],
          'pasos': [
            _paso('depart', null, 'A'),
            _paso('parada', null, ''),
            _paso('arrive', null, ''),
          ],
        },
        [plazaDeArmas, _destino],
      );
      expect(ruta.pasos.map((p) => p.indicacion), [
        '↑  Sal por A',
        '◉  Llegas a la parada',
        '⚑  Llegas a tu destino',
      ]);
      expect(ruta.semaforos, isEmpty);
    },
  );

  test('Sin ruta posible, el backend responde sin_ruta y se informa con un mensaje claro', () async {
    final enrutador = Enrutador(
      baseUrl: 'http://api.test',
      client: MockClient(
        (_) async => _json({
          'error': {'codigo': 'sin_ruta', 'mensaje': 'no hay ruta'},
        }, 422),
      ),
    );
    expect(
      () => enrutador.calcular([plazaDeArmas, _destino]),
      throwsA(
        isA<ServicioMapaException>().having(
          (e) => e.mensaje,
          'mensaje',
          'No hay ruta en auto entre esos puntos',
        ),
      ),
    );
  });

  test('BuscadorLugares consulta /v1/lugares en el backend', () async {
    late Uri pedido;
    final buscador = BuscadorLugares(
      baseUrl: 'http://api.test',
      client: MockClient((req) async {
        pedido = req.url;
        return _json([
          {
            'nombre': 'Costanera Center',
            'detalle': 'Costanera Center, Providencia, Santiago, Chile',
            'lat': -33.4176,
            'lon': -70.6064,
          },
        ]);
      }),
    );
    final lugares = await buscador.buscar('Costanera');
    expect(pedido.path, '/v1/lugares');
    expect(pedido.queryParameters['q'], 'Costanera');
    expect(lugares.single.nombre, 'Costanera Center');
    expect(lugares.single.punto, const LatLng(-33.4176, -70.6064));
  });

  testWidgets('El usuario propone una ruta y queda elegida en el selector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Simulación activa: las rutas propuestas conviven con sus destinos.
    final llamadas = <String>[];
    final cuerpos = <String>[];
    final gps = GpsFalso();
    final mapa = MapaFalso();
    final simulacion = MockClient((req) async {
      final clave = '${req.method} ${req.url.path}';
      llamadas.add(clave);
      if (clave == 'POST /v1/viajes') cuerpos.add(req.body);
      switch (clave) {
        case 'GET /v1/simulacion/destinos':
          return _json([
            {
              'ruta': 0,
              'nombre': 'Av. General Bustamante',
              'distancia_km': 1.7,
            },
          ]);
        case 'POST /v1/viajes':
          final cuerpo = jsonDecode(req.body) as Map<String, dynamic>;
          if (cuerpo['modo'] == 'gps') {
            return _json({
              'id': 'vg',
              'modo': 'gps',
              'estado': 'en_ruta',
              'destino': cuerpo['nombre_destino'],
              'semaforos_en_ruta': 1,
              'proximo_semaforo': null,
            }, 201);
          }
          return _json({
            'id': 'v1',
            'modo': 'simulado',
            'estado': 'esperando',
            'ruta': 0,
            'destino': 'Av. General Bustamante',
          }, 201);
        case 'POST /v1/viajes/vg/ubicacion':
          return _json({
            'id': 'vg',
            'modo': 'gps',
            'estado': 'en_ruta',
            'destino': 'Cerro Santa Lucía',
            'ubicacion': {'lat': -33.4378, 'lon': -70.6506},
            'proximo_semaforo': {
              'id': 'GS_1',
              'nombre': 'Alameda × San Antonio',
              'distancia_m': 140,
              'color': 'verde',
              'segundos_para_cambio': 9,
              'siguiente_color': 'amarillo',
              'exacto': true,
            },
          });
      }
      return http.Response('', 204);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: MobilityPage(
          recorridosDemo: true,
          api: ViaApi(baseUrl: 'http://api.test', client: simulacion),
          buscador: BuscadorLugares(
            baseUrl: 'http://api.test',
            client: MockClient(
              (_) async => _json([
                {
                  'nombre': 'Cerro Santa Lucía',
                  'detalle': 'Cerro Santa Lucía, Santiago, Chile',
                  'lat': -33.4372,
                  'lon': -70.6275,
                },
              ]),
            ),
          ),
          enrutador: Enrutador(
            baseUrl: 'http://api.test',
            client: MockClient((_) async => _json(_rutas)),
          ),
          ubicacion: gps,
          constructorMapa: mapa.construir,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Av. General Bustamante · 1,7 km'), findsOneWidget);

    await tester.tap(find.byKey(const Key('propose-route')));
    await tester.pumpAndSettle();
    expect(find.text('Plaza de Armas'), findsOneWidget);
    expect(find.text('Elige el destino'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('place-search')),
      'Santa Lucía',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerro Santa Lucía').last);
    await tester.pumpAndSettle();

    expect(find.text('Más rápida · 4,2 km · 8 min'), findsOneWidget);
    expect(find.text('Alternativa 1 · 5,3 km · 10 min'), findsOneWidget);
    await tester.tap(find.byKey(const Key('alternative-1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-route')));
    await tester.pumpAndSettle();

    expect(
      find.text('★ Plaza de Armas → Cerro Santa Lucía · 5,3 km'),
      findsOneWidget,
    );
    expect(find.text('Desde Plaza de Armas · 10 min'), findsOneWidget);
    expect(find.text('↑  Sal por Plaza de Armas'), findsOneWidget);

    // El mapa principal muestra la ruta elegida, sus paradas y sus semáforos.
    final enMapa = mapa.ultimo!;
    expect(enMapa.trazados.single, hasLength(3));
    expect(enMapa.paradas.map((p) => p.etiqueta), ['A', 'B']);
    expect(enMapa.semaforos, isEmpty); // la alternativa 1 no tiene semáforos
    expect(enMapa.posicion, isNull); // aún no llega ninguna ubicación

    // Una ruta propuesta se recorre como viaje GPS con el trazado elegido.
    await tester.tap(find.text('Iniciar recorrido'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('en vivo'), findsWidgets);
    expect(find.text('Recorrido en curso · GPS en vivo'), findsOneWidget);
    expect(find.text('Buscando tu ubicación…'), findsOneWidget);
    final pedidoGps = jsonDecode(cuerpos.single) as Map<String, dynamic>;
    expect(pedidoGps['modo'], 'gps');
    expect(pedidoGps['nombre_destino'], 'Cerro Santa Lucía');
    expect(pedidoGps['trazado'], hasLength(3)); // la alternativa 1 elegida

    // Cada ubicación del GPS va al backend, que responde el próximo semáforo.
    gps.posiciones.add(const Posicion(-33.4378, -70.6506, rumbo: 90));
    await tester.pump();
    await tester.pump();
    expect(llamadas, contains('POST /v1/viajes/vg/ubicacion'));
    expect(find.text('Alameda × San Antonio'), findsOneWidget);
    // La ubicación se dibuja en el mapa, y la cámara la sigue hasta que el
    // usuario mueve el mapa.
    expect(mapa.ultimo!.posicion!.punto, const LatLng(-33.4378, -70.6506));
    expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
    await tester.tap(find.byKey(const Key('mapa-falso')), warnIfMissed: false);
    await tester.pump();
    expect(find.byIcon(Icons.my_location_rounded), findsNothing);
    await tester.tap(find.byKey(const Key('recenter')));
    await tester.pump();
    expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
    expect(find.text('9s'), findsOneWidget);
    expect(find.text('Verde → amarillo · a 140 m'), findsOneWidget);

    // Volver a un destino de la simulación termina el recorrido y lo inicia en vivo.
    await tester.tap(find.byKey(const Key('route-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Av. General Bustamante · 1,7 km').last);
    await tester.pumpAndSettle();
    expect(find.text('Iniciar recorrido'), findsOneWidget);
    await tester.tap(find.text('Iniciar recorrido'));
    await tester.pump();
    await tester.pump();
    expect(llamadas, contains('DELETE /v1/viajes/vg'));
    expect(jsonDecode(cuerpos.last)['modo'], 'simulado');
    expect(find.textContaining('en vivo'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Sin permiso de ubicación, la ruta propuesta se recorre en demo',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final llamadas = <String>[];
      final backend = MockClient((req) async {
        llamadas.add('${req.method} ${req.url.path}');
        if (req.url.path == '/v1/lugares') {
          return _json([
            {'nombre': 'Cerro Santa Lucía', 'lat': -33.4372, 'lon': -70.6275},
          ]);
        }
        if (req.url.path == '/v1/rutas') return _json(_rutas);
        return http.Response('', 503);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: MobilityPage(
            recorridosDemo: true,
            api: ViaApi(baseUrl: 'http://api.test', client: backend),
            buscador: BuscadorLugares(
              baseUrl: 'http://api.test',
              client: backend,
            ),
            enrutador: Enrutador(baseUrl: 'http://api.test', client: backend),
            ubicacion: GpsFalso(resultado: ResultadoPermiso.denegado),
            constructorMapa: MapaFalso().construir,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('propose-route')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('place-search')),
        'Santa Lucía',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerro Santa Lucía').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-route')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Iniciar recorrido'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Recorrido en curso · Demo'), findsOneWidget);
      expect(
        find.text('Activa la ubicación para seguir la ruta en vivo: modo demo'),
        findsOneWidget,
      );
      expect(llamadas, isNot(contains('POST /v1/viajes')));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Simular recorrido: la ruta propuesta la hace un vehículo de la simulación',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final llamadas = <String>[];
      final cuerpos = <Map<String, dynamic>>[];
      var fueraDelArea = true;
      final mapa = MapaFalso();
      final backend = MockClient((req) async {
        final clave = '${req.method} ${req.url.path}';
        llamadas.add(clave);
        switch (clave) {
          case 'GET /v1/simulacion/destinos':
            return _json([
              {
                'ruta': 0,
                'nombre': 'Av. General Bustamante',
                'distancia_km': 1.7,
              },
            ]);
          case 'GET /v1/lugares':
            return _json([
              {'nombre': 'Cerro Santa Lucía', 'lat': -33.4372, 'lon': -70.6275},
            ]);
          case 'POST /v1/rutas':
            return _json(_rutas);
          case 'POST /v1/viajes':
            cuerpos.add(jsonDecode(req.body) as Map<String, dynamic>);
            if (fueraDelArea) {
              return _json({
                'error': {
                  'codigo': 'solicitud_invalida',
                  'mensaje':
                      'solicitud inválida: el origen queda fuera del área '
                      'simulada (Las Condes y Providencia)',
                },
              }, 400);
            }
            return _json({
              'id': 'vs',
              'modo': 'simulado',
              'estado': 'esperando',
              'destino': 'Cerro Santa Lucía',
              'semaforos_en_ruta': 1,
              'proximo_semaforo': null,
              // El camino que calculó la simulación: distinto del propuesto.
              'recorrido': {
                'distancia_km': 4.4,
                'trazado': [
                  [-33.4380, -70.6500],
                  [-33.4400, -70.6420],
                  [-33.4390, -70.6350],
                  [-33.4370, -70.6280],
                ],
                'semaforos': [
                  {
                    'id': 'GS_9',
                    'nombre': 'Alameda × Santa Rosa',
                    'lat': -33.4400,
                    'lon': -70.6420,
                    'distancia_desde_inicio_m': 800,
                  },
                ],
              },
            }, 201);
          case 'GET /v1/viajes/vs':
            return _json({
              'id': 'vs',
              'modo': 'simulado',
              'estado': 'en_ruta',
              'destino': 'Cerro Santa Lucía',
              'ubicacion': {'lat': -33.4390, 'lon': -70.6470},
              'proximo_semaforo': {
                'id': 'GS_9',
                'nombre': 'Alameda × Santa Rosa',
                'distancia_m': 230,
                'color': 'rojo',
                'segundos_para_cambio': 21,
                'siguiente_color': 'verde',
                'exacto': true,
              },
            });
        }
        return http.Response('', 204);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: MobilityPage(
            recorridosDemo: true,
            api: ViaApi(baseUrl: 'http://api.test', client: backend),
            buscador: BuscadorLugares(
              baseUrl: 'http://api.test',
              client: backend,
            ),
            enrutador: Enrutador(baseUrl: 'http://api.test', client: backend),
            ubicacion: GpsFalso(resultado: ResultadoPermiso.denegado),
            constructorMapa: mapa.construir,
          ),
        ),
      );
      await tester.pump();
      // Sin ruta propuesta no hay interruptor: los destinos de demostración
      // siguen igual.
      expect(find.byKey(const Key('simulate-route')), findsNothing);

      await tester.tap(find.byKey(const Key('propose-route')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('place-search')),
        'Santa Lucía',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerro Santa Lucía').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-route')));
      await tester.pumpAndSettle();
      expect(mapa.ultimo!.trazados.single, hasLength(2)); // la ruta propuesta

      expect(find.text('Simular recorrido'), findsOneWidget);
      await tester.tap(find.byKey(const Key('simulate-route')));
      await tester.pump();
      // Con el interruptor, el panel crece y el botón de recentrar sube con él.
      expect(
        tester.getRect(find.byKey(const Key('recenter'))).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const Key('route-controls'))).top,
        ),
      );

      // Un punto fuera del área: no empieza y se explica por qué.
      await tester.tap(find.text('Iniciar recorrido'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'No se puede simular: el origen queda fuera del área simulada '
          '(Las Condes y Providencia)',
        ),
        findsOneWidget,
      );
      expect(find.text('Iniciar recorrido'), findsOneWidget);
      expect(find.textContaining('en vivo'), findsNothing);
      // Se cierra el aviso para que no tape los botones de abajo.
      ScaffoldMessenger.of(tester.element(find.text('Iniciar recorrido')))
          .removeCurrentSnackBar();
      await tester.pump();

      // Dentro del área: un vehículo de la simulación va de A a B, sin GPS.
      fueraDelArea = false;
      await tester.tap(find.text('Iniciar recorrido'));
      await tester.pump();
      await tester.pump();
      final pedido = cuerpos.last;
      expect(pedido['modo'], 'simulado');
      expect(pedido['nombre_destino'], 'Cerro Santa Lucía');
      expect(pedido['paradas'], [
        {'lat': -33.4378, 'lon': -70.6504},
        {'lat': -33.4372, 'lon': -70.6275},
      ]);
      expect(find.textContaining('en vivo'), findsWidgets);
      expect(
        find.text('Recorrido en curso · Simulación en vivo'),
        findsOneWidget,
      );
      expect(find.text('Entrando a la vía…'), findsOneWidget);
      // El mapa dibuja el camino del vehículo y sus semáforos.
      expect(mapa.ultimo!.trazados.single, hasLength(4));
      expect(mapa.ultimo!.semaforos.single.id, 'GS_9');
      expect(mapa.ultimo!.paradas.map((p) => p.etiqueta), ['A', 'B']);
      // Con un recorrido en curso el interruptor no se puede cambiar.
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('simulate-route')))
            .onChanged,
        isNull,
      );

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Alameda × Santa Rosa'), findsOneWidget);
      expect(find.text('21s'), findsOneWidget);
      expect(find.text('Rojo → verde · a 230 m'), findsOneWidget);
      expect(mapa.ultimo!.posicion!.vehiculo, isTrue);
      expect(mapa.ultimo!.posicion!.punto, const LatLng(-33.4390, -70.6470));
      expect(llamadas, isNot(contains('POST /v1/viajes/vs/ubicacion')));

      await tester.tap(find.text('Finalizar recorrido'));
      await tester.pump();
      expect(llamadas, contains('DELETE /v1/viajes/vs'));
      expect(find.textContaining('en vivo'), findsNothing);
      expect(mapa.ultimo!.trazados.single, hasLength(2)); // vuelve la propuesta
      await tester.pumpWidget(const SizedBox());
    },
  );
}
