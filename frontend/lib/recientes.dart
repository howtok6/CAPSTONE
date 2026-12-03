// Destinos recientes: un solo historial para la lupa «¿A dónde vas?» y para
// «Proponer ruta».
//
// Entra un lugar cuando el usuario lo elige de los resultados de una búsqueda
// (en cualquiera de las dos pantallas) y cuando confirma una ruta hacia él
// («Usar esta ruta» o «Usar ruta»). Se guarda entre sesiones con
// shared_preferences: el más nuevo primero, sin repetidos y hasta [maximo].

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rutas_osm.dart';
import 'tema.dart';

class HistorialDestinos {
  HistorialDestinos({this.maximo = 6, this.persistente = true});

  /// El historial de la app: lo comparten la pantalla principal y «Proponer
  /// ruta». Las pruebas pasan uno propio o lo reinician.
  static final compartido = HistorialDestinos();

  final int maximo;

  /// Si se guarda en el teléfono (o el navegador). Sin almacenamiento
  /// disponible (p. ej. en pruebas) dura mientras la app está abierta.
  final bool persistente;

  static const _clave = 'destinos_recientes';

  /// Lugares, el más reciente primero.
  final lugares = ValueNotifier<List<Lugar>>(const []);

  bool _cargado = false;

  /// Lee el historial guardado (una sola vez).
  Future<void> cargar() async {
    if (_cargado) return;
    _cargado = true;
    if (!persistente) return;
    try {
      final p = await SharedPreferences.getInstance();
      final texto = p.getString(_clave);
      if (texto == null) return;
      final leidos = <Lugar>[
        for (final j in jsonDecode(texto) as List)
          Lugar(
            (j as Map<String, dynamic>)['nombre'] as String,
            LatLng((j['lat'] as num).toDouble(), (j['lon'] as num).toDouble()),
            detalle: j['detalle'] as String? ?? '',
          ),
      ];
      // Lo agregado antes de terminar de leer va primero.
      lugares.value = _sinRepetidos([...lugares.value, ...leidos]);
    } catch (_) {
      // Historial ilegible o sin almacenamiento: se parte vacío.
    }
  }

  /// Pone [lugar] al principio. Si ya estaba (mismo nombre a menos de 100 m),
  /// sube en vez de repetirse. «Mi ubicación» no se guarda: cambia con el
  /// usuario.
  void agregar(Lugar lugar) {
    if (lugar.nombre == 'Mi ubicación') return;
    lugares.value = _sinRepetidos([lugar, ...lugares.value]);
    _guardar();
  }

  /// Vacía el historial (botón «Borrar»).
  void borrar() {
    lugares.value = const [];
    _guardar();
  }

  /// Olvida todo sin tocar lo guardado (para las pruebas).
  @visibleForTesting
  void reiniciar() {
    lugares.value = const [];
    _cargado = true;
  }

  static bool mismoLugar(Lugar a, Lugar b) =>
      a.nombre.toLowerCase() == b.nombre.toLowerCase() &&
      const Distance().as(LengthUnit.Meter, a.punto, b.punto) < 100;

  List<Lugar> _sinRepetidos(List<Lugar> lista) {
    final salida = <Lugar>[];
    for (final l in lista) {
      if (!salida.any((s) => mismoLugar(s, l))) salida.add(l);
      if (salida.length == maximo) break;
    }
    return List.unmodifiable(salida);
  }

  Future<void> _guardar() async {
    if (!persistente) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _clave,
        jsonEncode([
          for (final l in lugares.value)
            {
              'nombre': l.nombre,
              'detalle': l.detalle,
              'lat': l.punto.latitude,
              'lon': l.punto.longitude,
            },
        ]),
      );
    } catch (_) {
      // Sin almacenamiento: el historial dura mientras la app está abierta.
    }
  }
}

/// Una fila de lugar (resultado de búsqueda o destino reciente). Se ve igual
/// en la lupa y en «Proponer ruta».
class FilaLugar extends StatelessWidget {
  const FilaLugar({
    super.key,
    required this.lugar,
    required this.alTocar,
    this.reciente = false,
  });

  final Lugar lugar;
  final VoidCallback alTocar;

  /// Con el ícono de reloj de los recientes en vez del de lugar.
  final bool reciente;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: alTocar,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        children: [
          Icon(
            reciente ? Icons.history_rounded : Icons.place_outlined,
            color: subdued,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lugar.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (lugar.detalle.isNotEmpty)
                  Text(
                    lugar.detalle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: subdued),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Bloque «Recientes» que muestran la lupa y «Proponer ruta» mientras el
/// campo de búsqueda está vacío. Sin recientes no ocupa espacio.
class ListaRecientes extends StatelessWidget {
  const ListaRecientes({
    super.key,
    required this.historial,
    required this.alElegir,
  });

  final HistorialDestinos historial;
  final void Function(Lugar) alElegir;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<Lugar>>(
    valueListenable: historial.lugares,
    builder: (context, lista, _) {
      if (lista.isEmpty) return const SizedBox.shrink();
      return Column(
        key: const Key('recents'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 0),
            child: Row(
              children: [
                Text(
                  'RECIENTES',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: .8,
                    fontWeight: FontWeight.w700,
                    color: subdued,
                  ),
                ),
                const Spacer(),
                TextButton(
                  key: const Key('recents-clear'),
                  onPressed: historial.borrar,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: subdued,
                  ),
                  child: const Text('Borrar', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
          for (var i = 0; i < lista.length; i++)
            FilaLugar(
              key: Key('recent-$i'),
              lugar: lista[i],
              reciente: true,
              alTocar: () => alElegir(lista[i]),
            ),
        ],
      );
    },
  );
}
