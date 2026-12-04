package servicios

import (
	"context"
	"testing"

	"via/backend/internal/dominio"
	"via/backend/internal/geo"
)

// Viaje de ~10 km hacia el oriente por una sola calle. Sin punto de paso
// devuelve solo esa ruta (como OSRM en la ciudad); con punto de paso, un
// rectángulo que sube o baja hasta la latitud del punto y vuelve al final.
type enrutadorRecto struct{}

func (enrutadorRecto) Rutas(_ context.Context, p []geo.Punto, _ bool) ([]dominio.Ruta, error) {
	a, b := p[0], p[len(p)-1]
	trazado := [][2]float64{{a.Lat, a.Lon}, {b.Lat, b.Lon}}
	pasos := []dominio.Paso{{Tipo: "depart"}, {Tipo: "arrive"}}
	if len(p) == 3 {
		v := p[1]
		trazado = [][2]float64{{a.Lat, a.Lon}, {v.Lat, a.Lon}, {v.Lat, b.Lon}, {b.Lat, b.Lon}}
		pasos = []dominio.Paso{{Tipo: "depart"}, {Tipo: "parada"}, {Tipo: "turn"}, {Tipo: "arrive"}}
	}
	km := geo.NuevaPolilinea(geo.DesdeLatLon(trazado)).Largo() / 1000
	return []dominio.Ruta{{DistanciaKm: km, DuracionMin: km * 1.2, Trazado: trazado, Pasos: pasos}}, nil
}

var viajeLargo = []geo.Punto{{Lat: -33.44, Lon: -70.70}, {Lat: -33.44, Lon: -70.592}}

func TestAgregaDesviosParalelosCuandoElEnrutadorDaUnaSolaRuta(t *testing.T) {
	r := NuevasRutas(enrutadorRecto{}, NuevaNavegacion(nuevoTraficoFalso()))
	rutas, err := r.Calcular(context.Background(), viajeLargo, true)
	if err != nil {
		t.Fatal(err)
	}
	// Los desvíos a 1,2 km (+24 %) son los más rápidos y completan el máximo de 3 rutas;
	// los que se repiten (mismo rectángulo) se descartan.
	if len(rutas) != 3 {
		t.Fatalf("se esperaban la ruta directa y dos desvíos, hay %d", len(rutas))
	}
	if len(rutas[0].Trazado) != 2 {
		t.Errorf("la ruta del enrutador debía quedar primera: %v", rutas[0].Trazado)
	}
	norte, sur := rutas[1].Trazado[1][0], rutas[2].Trazado[1][0]
	if (norte-(-33.44))*(sur-(-33.44)) >= 0 {
		t.Errorf("los desvíos debían ir uno a cada lado: %v y %v", norte, sur)
	}
	for _, ru := range rutas[1:] {
		if ru.DistanciaKm > rutas[0].DistanciaKm*maxRazonDesvio {
			t.Errorf("desvío demasiado largo: %.1f km", ru.DistanciaKm)
		}
		for _, p := range ru.Pasos {
			if p.Tipo == "parada" {
				t.Errorf("el punto de paso no debe verse como parada: %+v", ru.Pasos)
			}
		}
	}
}

func TestSinAlternativasNoSeBuscanDesvios(t *testing.T) {
	r := NuevasRutas(enrutadorRecto{}, NuevaNavegacion(nuevoTraficoFalso()))
	rutas, err := r.Calcular(context.Background(), viajeLargo, false)
	if err != nil {
		t.Fatal(err)
	}
	if len(rutas) != 1 {
		t.Errorf("sin alternativas debía quedar una ruta, hay %d", len(rutas))
	}
	corto := []geo.Punto{{Lat: -33.44, Lon: -70.65}, {Lat: -33.44, Lon: -70.645}} // ~460 m
	if vias := puntosDeDesvio(corto[0], corto[1]); vias != nil {
		t.Errorf("en un viaje corto no hay desvíos: %v", vias)
	}
}

func TestDaVueltasDetectaIdaYVuelta(t *testing.T) {
	ida := [][2]float64{{-33.44, -70.65}, {-33.44, -70.64}}
	idaYVuelta := [][2]float64{{-33.44, -70.65}, {-33.44, -70.64}, {-33.44, -70.645}}
	if daVueltas(muestrear(ida), nil) {
		t.Error("una recta no da vueltas")
	}
	if !daVueltas(muestrear(idaYVuelta), nil) {
		t.Error("ir y volver por la misma calle es dar vueltas")
	}
	// Si la ruta base hace la misma ida y vuelta (p. ej. para salir del origen),
	// no se le descuenta al desvío.
	if daVueltas(muestrear(idaYVuelta), muestrear(idaYVuelta)) {
		t.Error("una vuelta que también hace la ruta base no cuenta")
	}
}

func TestParecidasYSinParadas(t *testing.T) {
	a := muestrear([][2]float64{{-33.44, -70.65}, {-33.44, -70.63}})
	b := muestrear([][2]float64{{-33.4401, -70.65}, {-33.4401, -70.63}}) // 11 m al sur
	c := muestrear([][2]float64{{-33.45, -70.65}, {-33.45, -70.63}})     // 1,1 km al sur
	if !parecidas(a, b) || parecidas(a, c) {
		t.Error("parecidas: debía unir calles a 11 m y separar las de 1,1 km")
	}
	pasos := sinParadas([]dominio.Paso{{Tipo: "depart"}, {Tipo: "parada"}, {Tipo: "arrive"}})
	if len(pasos) != 2 || pasos[1].Tipo != "arrive" {
		t.Errorf("sinParadas: %+v", pasos)
	}
}

func TestTramosDeTraficoUneSegmentosIguales(t *testing.T) {
	trazado := [][2]float64{{0, 0}, {0, 1}, {0, 2}, {0, 3}, {0, 4}}
	niveles := []string{dominio.NivelFluido, dominio.NivelFluido, dominio.NivelCongestionado, dominio.NivelSinDato}
	tramos := tramosDeTrafico(trazado, niveles)
	if len(tramos) != 3 {
		t.Fatalf("se esperaban 3 tramos: %+v", tramos)
	}
	if tramos[0].Nivel != dominio.NivelFluido || len(tramos[0].Trazado) != 3 {
		t.Errorf("primer tramo: %+v", tramos[0])
	}
	if tramos[1].Trazado[0] != tramos[0].Trazado[2] {
		t.Error("los tramos deben compartir el punto de unión")
	}
	if tramosDeTrafico(trazado, niveles[:2]) != nil {
		t.Error("con niveles incompletos no se arman tramos")
	}
}
