// Historial común de destinos recientes (lupa «¿A dónde vas?» y «Proponer
// ruta») y rutas ★ del selector: armar otra ruta sin haber recorrido la
// anterior la reemplaza en vez de sumarla.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:mockup/main.dart';
import 'package:mockup/recientes.dart';
import 'package:mockup/rutas_osm.dart';
import 'package:mockup/via_api.dart';

import 'apoyo.dart';

http.Response _json(Object cuerpo) => http.Response.bytes(
  utf8.encode(jsonEncode(cuerpo)),
  200,
  headers: {'content-type': 'application/json'},
);

const _italia = LatLng(-33.4372, -70.6346);
const _bellavista = LatLng(-33.4330, -70.6350);

Map<String, dynamic> _lugar(String nombre, LatLng p) => {
  'nombre': nombre,
  'lat': p.latitude,
  'lon': p.longitude,
  'detalle': 'Providencia',
};

/// Una sola ruta hasta el destino pedido; el largo depende del destino para
/// que dos rutas distintas no se confundan.
Map<String, dynamic> _ruta(LatLng destino) => {
  'distancia_km': destino == _italia ? 4.5 : 3.2,
  'duracion_min': 8.0,
  'trazado': [
    [-33.4378, -70.6504],
    [destino.latitude, destino.longitude],
  ],
  'pasos': [
    {'tipo': 'depart', 'calle': 'Av. Providencia', 'distancia_m': 100.0},
  ],
  'semaforos': <Object>[],
  'recomendada': true,
  'motivo': 'La única ruta.',
};

/// Busca «Bella…» → Barrio Bellavista; cualquier otra cosa → Plaza Italia.
final _backend = MockClient((req) async {
  switch (req.url.path) {
    case '/v1/lugares':
      final q = req.url.queryParameters['q'] ?? '';
      return _json([
        q.startsWith('Bella')
            ? _lugar('Barrio Bellavista', _bellavista)
            : _lugar('Plaza Italia', _italia),
      ]);
    case '/v1/rutas':
      final cuerpo = jsonDecode(req.body) as Map<String, dynamic>;
      final ultima = (cuerpo['paradas'] as List).last as Map<String, dynamic>;
      final destino = (ultima['lat'] as num) == _italia.latitude
          ? _italia
          : _bellavista;
      return _json([_ruta(destino)]);
  }
  return http.Response('', 503);
});

Future<HistorialDestinos> _abrir(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final historial = HistorialDestinos(persistente: false);
  await tester.pumpWidget(
    MaterialApp(
      home: MobilityPage(
        api: ViaApi(baseUrl: 'http://api.test', client: _backend),
        buscador: BuscadorLugares(baseUrl: 'http://api.test', client: _backend),
        enrutador: Enrutador(baseUrl: 'http://api.test', client: _backend),
        ubicacion: sinGps(),
        constructorMapa: MapaFalso().construir,
        historial: historial,
      ),
    ),
  );
  await tester.pump();
  return historial;
}

/// Con la lupa: busca [texto], elige el primer resultado y usa la ruta.
Future<void> _rutaConLupa(WidgetTester tester, String texto) async {
  await tester.tap(find.byKey(const Key('search-button')));
  await tester.pump();
  await tester.enterText(find.byKey(const Key('map-search-field')), texto);
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump();
  await tester.tap(find.byKey(const Key('search-result-0')));
  await tester.pump();
  await tester.pump();
  await tester.tap(find.byKey(const Key('use-alternative')));
  await tester.pumpAndSettle();
}

/// Rutas ★ en el selector (cuenta también las que no están a la vista).
Finder _estrella(String destino) =>
    find.textContaining('→ $destino ·', skipOffstage: false);

void main() {
  group('HistorialDestinos', () {
    test('el más nuevo primero, sin repetidos y con tope', () {
      final h = HistorialDestinos(maximo: 3, persistente: false);
      const a = Lugar('A', LatLng(-33.40, -70.60));
      const b = Lugar('B', LatLng(-33.41, -70.60));
      h.agregar(a);
      h.agregar(b);
      h.agregar(const Lugar('a', LatLng(-33.40001, -70.60))); // el mismo A
      expect([for (final l in h.lugares.value) l.nombre], ['a', 'B']);
      h.agregar(const Lugar('Mi ubicación', LatLng(-33.42, -70.6)));
      expect(h.lugares.value, hasLength(2));
      h.agregar(const Lugar('C', LatLng(-33.43, -70.60)));
      h.agregar(const Lugar('D', LatLng(-33.44, -70.60)));
      expect([for (final l in h.lugares.value) l.nombre], ['D', 'C', 'a']);
      // Mismo nombre pero lejos: son lugares distintos.
      h.agregar(const Lugar('D', LatLng(-33.50, -70.60)));
      expect(h.lugares.value, hasLength(3));
      h.borrar();
      expect(h.lugares.value, isEmpty);
    });
  });

  testWidgets('La lupa y Proponer ruta muestran los mismos recientes', (
    tester,
  ) async {
    final historial = await _abrir(tester);

    // Sin historial, la lupa no muestra recientes.
    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pump();
    expect(find.byKey(const Key('recents')), findsNothing);
    await tester.tap(find.byKey(const Key('close-search')));
    await tester.pump();

    await _rutaConLupa(tester, 'Plaza');
    expect(historial.lugares.value.single.nombre, 'Plaza Italia');

    // La lupa vacía muestra el destino reciente.
    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('recent-0')),
        matching: find.text('Plaza Italia'),
      ),
      findsOneWidget,
    );

    // «Proponer ruta» muestra el mismo y, al elegirlo, lo fija como destino.
    await tester.tap(find.byKey(const Key('search-propose-route')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('place-search')), findsOneWidget);
    await tester.tap(find.byKey(const Key('recent-0')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('recents')), findsNothing);

    // Proponer ruta busca mientras se escribe, como la lupa.
    await tester.tap(find.byKey(const Key('stop-1')));
    await tester.pump();
    expect(find.byKey(const Key('recents')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('place-search')), 'Bella');
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
    await tester.tap(find.text('Barrio Bellavista'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-route')));
    await tester.pumpAndSettle();

    // Lo elegido en Proponer ruta aparece primero también en la lupa.
    expect(
      [for (final l in historial.lugares.value) l.nombre],
      ['Barrio Bellavista', 'Plaza Italia'],
    );
    await tester.tap(find.byKey(const Key('search-button')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('recent-0')),
        matching: find.text('Barrio Bellavista'),
      ),
      findsOneWidget,
    );

    // «Borrar» vacía el historial de las dos pantallas.
    await tester.tap(find.byKey(const Key('recents-clear')));
    await tester.pump();
    expect(find.byKey(const Key('recents')), findsNothing);
    expect(historial.lugares.value, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Rehacer la ruta reemplaza la ★ que no se recorrió', (
    tester,
  ) async {
    await _abrir(tester);

    await _rutaConLupa(tester, 'Plaza');
    expect(_estrella('Plaza Italia'), findsWidgets);

    // Otra ruta sin haber iniciado la anterior: la reemplaza.
    await _rutaConLupa(tester, 'Bella');
    expect(_estrella('Barrio Bellavista'), findsWidgets);
    expect(_estrella('Plaza Italia'), findsNothing);

    // Se recorre la de Bellavista (simulada: sin GPS ni backend va en demo):
    // esa queda guardada.
    await tester.tap(find.byKey(const Key('simulate-route')));
    await tester.pump();
    await tester.tap(find.text('Iniciar recorrido'));
    await tester.pump();
    await tester.tap(find.text('Finalizar recorrido'));
    await tester.pump();
    // Quita los avisos de «modo demo», que tapan el panel de abajo.
    await tester.pump(const Duration(seconds: 1));
    ScaffoldMessenger.of(
      tester.element(find.byKey(const Key('route-controls'))),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    await _rutaConLupa(tester, 'Plaza');
    expect(_estrella('Barrio Bellavista'), findsWidgets);
    expect(_estrella('Plaza Italia'), findsWidgets);

    // Rehacer la última (sin recorrerla) no la duplica ni borra la recorrida.
    await _rutaConLupa(tester, 'Plaza');
    final rutasItalia = tester.widgetList(_estrella('Plaza Italia')).length;
    final rutasBella = tester.widgetList(_estrella('Barrio Bellavista')).length;
    expect(rutasItalia, rutasBella); // una de cada una
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
