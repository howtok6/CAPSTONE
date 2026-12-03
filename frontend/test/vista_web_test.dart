// Vista web: desde 900 px de ancho (Chrome de escritorio) la app usa toda la
// ventana: el mapa detrás, los paneles en una columna a la izquierda y
// «Configuración» y «Proponer ruta» como ventanas del tamaño de un teléfono.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mockup/main.dart';
import 'package:mockup/rutas_osm.dart';
import 'package:mockup/via_api.dart';

import 'apoyo.dart';

/// Backend que no responde: la app queda en demo.
final _sinBackend = MockClient((_) async => http.Response('', 503));

Widget _app(MapaFalso mapa, {bool demo = false}) => MaterialApp(
  builder: (context, child) => MarcoTelefono(child: child!),
  home: MobilityPage(
    recorridosDemo: demo,
    api: ViaApi(baseUrl: 'http://api.test', client: _sinBackend),
    buscador: BuscadorLugares(baseUrl: 'http://api.test', client: _sinBackend),
    enrutador: Enrutador(baseUrl: 'http://api.test', client: _sinBackend),
    ubicacion: sinGps(),
    constructorMapa: mapa.construir,
  ),
);

void _ventana(WidgetTester tester, Size tamano) {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _cargar(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(app);
  await tester.pump();
  await tester.pump();
}

void main() {
  for (final tamano in [const Size(1440, 1000), const Size(1024, 700)]) {
    testWidgets('Vista web a $tamano: mapa a lo ancho y paneles al costado', (
      tester,
    ) async {
      _ventana(tester, tamano);
      final mapa = MapaFalso();
      await _cargar(tester, _app(mapa, demo: true));

      expect(find.byKey(const Key('web-view')), findsOneWidget);
      expect(find.byKey(const Key('marco-telefono')), findsNothing);
      expect(
        tester.getSize(find.byKey(const Key('mapa-falso'))).width,
        tamano.width,
      );
      final columna = tester.getRect(find.byKey(const Key('web-sidebar')));
      expect(columna.left, 16);
      expect(columna.width, 400);
      final controles = tester.getRect(find.byKey(const Key('route-controls')));
      expect(columna.contains(controles.topLeft), isTrue);
      expect(controles.bottom, lessThanOrEqualTo(columna.bottom + .5));
      // El semáforo va sobre el mapa, a la derecha de la columna.
      final semaforo = tester.getRect(find.byKey(const Key('traffic-panel')));
      expect(semaforo.left, greaterThan(columna.right));
      expect(semaforo.right, lessThan(tamano.width));
      // Al encuadrar rutas, el mapa deja libre el ancho de la columna.
      expect(mapa.ultimo!.margenIzquierdo, greaterThanOrEqualTo(400));
      expect(mapa.ultimo!.margenInferior, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Vista web limpia: búsqueda siempre visible y cómo empezar', (
    tester,
  ) async {
    _ventana(tester, const Size(1440, 1000));
    await _cargar(tester, _app(MapaFalso()));

    expect(find.byKey(const Key('map-search-field')), findsOneWidget);
    expect(find.byKey(const Key('web-start')), findsOneWidget);
    expect(find.byKey(const Key('route-controls')), findsNothing);
    expect(find.byKey(const Key('traffic-panel')), findsNothing);

    await tester.tap(find.byKey(const Key('map-search-field')));
    await tester.pump();
    expect(find.byKey(const Key('search-results')), findsOneWidget);
    expect(find.byKey(const Key('web-start')), findsNothing);

    await tester.tap(find.byKey(const Key('close-search')));
    await tester.pump();
    expect(find.byKey(const Key('search-results')), findsNothing);
    expect(find.byKey(const Key('web-start')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Vista web: Configuración y Proponer ruta abren como ventana', (
    tester,
  ) async {
    _ventana(tester, const Size(1440, 1000));
    await _cargar(tester, _app(MapaFalso()));

    await tester.tap(find.byKey(const Key('settings-button')));
    await tester.pumpAndSettle();
    final ajustes = tester.getRect(
      find.ancestor(
        of: find.byKey(const Key('settings-page')),
        matching: find.byType(Scaffold),
      ),
    );
    expect(ajustes.width, MarcoTelefono.anchoMaximo);
    expect(ajustes.center.dx, 720);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-page')), findsNothing);

    await tester.tap(find.byKey(const Key('web-propose-route')));
    await tester.pumpAndSettle();
    final proponer = tester.getRect(
      find.ancestor(
        of: find.byKey(const Key('place-search')),
        matching: find.byType(Scaffold),
      ),
    );
    expect(proponer.width, MarcoTelefono.anchoMaximo);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
