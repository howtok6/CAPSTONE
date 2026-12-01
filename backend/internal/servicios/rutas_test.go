package servicios

import (
	"context"
	"strings"
	"testing"
	"time"

	"via/backend/internal/dominio"
	"via/backend/internal/geo"
)

// Dos rutas: la del eje es la más rápida a flujo libre; la alternativa va por fuera.
type enrutadorDosRutas struct{}

func (enrutadorDosRutas) Rutas(context.Context, []geo.Punto, bool) ([]dominio.Ruta, error) {
	return []dominio.Ruta{
		{DistanciaKm: 3, DuracionMin: 6, Trazado: [][2]float64{{-33.44, -70.65}, {-33.44, -70.62}}},
		{DistanciaKm: 4, DuracionMin: 8, Trazado: [][2]float64{{-33.45, -70.65}, {-33.45, -70.62}}},
	}, nil
}

// En punta, el eje está congestionado (25 min; 15 con control adaptativo) y de la
// alternativa no hay datos (8 min del enrutador por el índice 2 = 16 min).
type estimadorFalso struct{ hayDatos bool }

func (e estimadorFalso) Estimar(trazado []geo.Punto, _ time.Time) (dominio.TramoEstimado, bool) {
	if !e.hayDatos {
		return dominio.TramoEstimado{}, false
	}
	t := dominio.TramoEstimado{Franja: "punta_tarde", FranjaNombre: "Punta tarde", TotalM: 3000, IndiceCongestion: 2}
	if trazado[0].Lat > -33.445 {
		t.CubiertoM, t.SegActual, t.SegAdaptativo = 3000, 1500, 900
	}
	return t, true
}

var paradasDePrueba = []geo.Punto{{Lat: -33.44, Lon: -70.65}, {Lat: -33.44, Lon: -70.62}}

func TestRecomiendaLaRutaMasRapidaALaHoraPedida(t *testing.T) {
	r := NuevasRutas(enrutadorDosRutas{}, NuevaNavegacion(nuevoTraficoFalso())).ConEstimador(estimadorFalso{true})
	rutas, err := r.CalcularEn(context.Background(), paradasDePrueba, true, time.Now())
	if err != nil {
		t.Fatal(err)
	}
	if len(rutas) != 2 || rutas[0].DistanciaKm != 4 {
		t.Fatalf("la alternativa debía quedar primera: %+v", rutas)
	}
	mejor, eje := rutas[0], rutas[1]
	if !mejor.Recomendada || eje.Recomendada {
		t.Errorf("recomendada: %v y %v", mejor.Recomendada, eje.Recomendada)
	}
	if mejor.Estimacion.DuracionMin != 16 || mejor.Estimacion.Cobertura != 0 {
		t.Errorf("alternativa: %+v", *mejor.Estimacion)
	}
	e := eje.Estimacion
	if e.DuracionMin != 25 || e.DuracionAdaptativoMin != 15 || e.AhorroAdaptativoMin != 10 || e.Cobertura != 1 {
		t.Errorf("eje: %+v", *e)
	}
	for _, parte := range []string{"punta tarde", "16 min", "9 min menos", "pocos datos"} {
		if !strings.Contains(mejor.Motivo, parte) {
			t.Errorf("al motivo le falta %q: %s", parte, mejor.Motivo)
		}
	}
	// El enrutador no se toca: la duración a flujo libre sigue en la ruta
	if mejor.DuracionMin != 8 || eje.DuracionMin != 6 {
		t.Errorf("duración del enrutador alterada: %v y %v", mejor.DuracionMin, eje.DuracionMin)
	}
}

func TestSinDatosParaLaHoraQuedanComoLasEntregaElEnrutador(t *testing.T) {
	nav := NuevaNavegacion(nuevoTraficoFalso())
	for nombre, r := range map[string]*Rutas{
		"sin tabla":          NuevasRutas(enrutadorDosRutas{}, nav),
		"tabla sin esa hora": NuevasRutas(enrutadorDosRutas{}, nav).ConEstimador(estimadorFalso{false}),
	} {
		rutas, err := r.Calcular(context.Background(), paradasDePrueba, true)
		if err != nil {
			t.Fatal(err)
		}
		if rutas[0].DistanciaKm != 3 || rutas[0].Estimacion != nil || rutas[0].Recomendada || rutas[0].Motivo != "" {
			t.Errorf("%s: %+v", nombre, rutas[0])
		}
	}
}

// Como estimadorFalso, pero la franja depende de la hora: desde las 18:00 es punta
// (el eje demora 25 min) y antes es valle (el eje demora 5 min). La alternativa
// no tiene datos y demora 16 min en ambas.
type estimadorPorHora struct{}

func (estimadorPorHora) Estimar(trazado []geo.Punto, m time.Time) (dominio.TramoEstimado, bool) {
	t := dominio.TramoEstimado{Franja: "valle", FranjaNombre: "Valle", TotalM: 3000, IndiceCongestion: 2}
	seg := 300.0
	if m.Hour() >= 18 {
		t.Franja, t.FranjaNombre, seg = "punta_tarde", "Punta tarde", 1500
	}
	if trazado[0].Lat > -33.445 {
		t.CubiertoM, t.SegActual, t.SegAdaptativo = 3000, seg, seg
	}
	return t, true
}

func horaSantiago(t *testing.T, texto string) time.Time {
	t.Helper()
	m, err := time.Parse(time.RFC3339, texto)
	if err != nil {
		t.Fatal(err)
	}
	return m
}

func TestParaLlegarDiceCuandoSalir(t *testing.T) {
	nav := NuevaNavegacion(nuevoTraficoFalso())
	llegada := horaSantiago(t, "2026-12-02T18:30:00-03:00")

	r := NuevasRutas(enrutadorDosRutas{}, nav).ConEstimador(estimadorFalso{true})
	rutas, err := r.CalcularParaLlegar(context.Background(), paradasDePrueba, true, llegada)
	if err != nil {
		t.Fatal(err)
	}
	// La alternativa demora 16 min y el eje 25: con la alternativa se sale más tarde.
	if !rutas[0].Recomendada || rutas[0].DistanciaKm != 4 {
		t.Fatalf("la alternativa debía ser la recomendada: %+v", rutas[0])
	}
	if s := rutas[0].Salida.Format("15:04"); s != "18:14" {
		t.Errorf("salida recomendada %s; se esperaba 18:14", s)
	}
	if s := rutas[1].Salida.Format("15:04"); s != "18:05" {
		t.Errorf("salida por el eje %s; se esperaba 18:05", s)
	}
	if !strings.Contains(rutas[0].Motivo, "sal a las 18:14") {
		t.Errorf("al motivo le falta la hora de salida: %s", rutas[0].Motivo)
	}
	// La app manda la hora en UTC: el texto igual va en hora de Santiago.
	rutas, _ = r.CalcularParaLlegar(context.Background(), paradasDePrueba, true, llegada.UTC())
	if !strings.Contains(rutas[0].Motivo, "llegar a las 18:30, sal a las 18:14") {
		t.Errorf("con la hora en UTC: %s", rutas[0].Motivo)
	}

	// Sin tabla, la salida sale de la duración del enrutador (6 y 8 min).
	sinTabla := NuevasRutas(enrutadorDosRutas{}, nav)
	rutas, err = sinTabla.CalcularParaLlegar(context.Background(), paradasDePrueba, true, llegada)
	if err != nil {
		t.Fatal(err)
	}
	if rutas[0].Salida == nil || rutas[0].Salida.Format("15:04") != "18:24" || rutas[0].Estimacion != nil {
		t.Errorf("sin tabla: %+v", rutas[0])
	}
}

func TestParaLlegarEnElBordeDeDosFranjasLlegaATiempo(t *testing.T) {
	r := NuevasRutas(enrutadorDosRutas{}, NuevaNavegacion(nuevoTraficoFalso())).ConEstimador(estimadorPorHora{})
	llegada := horaSantiago(t, "2026-12-02T18:10:00-03:00")
	rutas, err := r.CalcularParaLlegar(context.Background(), paradasDePrueba, true, llegada)
	if err != nil {
		t.Fatal(err)
	}
	salidas := map[float64]string{}
	for _, ru := range rutas {
		salidas[ru.DistanciaKm] = ru.Salida.Format("15:04")
	}
	// El eje oscila entre salir 18:04 (punta, 25 min) y 17:45 (valle, 5 min): se
	// toma la estimación más lenta y se sale 17:45. La alternativa (16 min) converge.
	if salidas[3] != "17:45" || salidas[4] != "17:54" {
		t.Errorf("salidas: %v", salidas)
	}
}
