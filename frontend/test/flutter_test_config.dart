// Configuración común de las pruebas: cada prueba parte con el historial de
// destinos recientes vacío, para que lo que busca una no aparezca en otra.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mockup/recientes.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(HistorialDestinos.compartido.reiniciar);
  await testMain();
}
