# Resultados finales: las_condes_providencia

Generado por `scripts/analisis/resumen_area.py` (versión 2, 4-dic-2026). Todos los controladores corrieron en la red actual y con las mismas réplicas de demanda. Métrica primaria: `delay_all` (demora media por vehículo, incluye a los que siguen en la red o esperan entrar). Media ± IC 95 % (t de Student); p = Wilcoxon pareado por réplica frente a Webster. Negativo = mejor.


## Valle (10 réplicas)

| Controlador | delay_all (s) | vs Webster | p | timeLoss (s) | Cola media | Terminados |
|---|---:|---:|---:|---:|---:|---:|
| Tiempo fijo | 335 ± 15 | +64,3 % | 0,002 | 259 ± 4 | 1.028 ± 28 | 14.521 |
| **Webster** | 204 ± 13 | — | — | 157 ± 4 | 519 ± 28 | 15.771 |
| Voraz | 254 ± 11 | +24,5 % | 0,002 | 141 ± 3 | 545 ± 33 | 15.015 |
| Max-Pressure ajustado | 223 ± 12 | +9,5 % | 0,014 | 128 ± 2 | 473 ± 43 | 15.314 |
| IPPO s0 | 241 ± 13 | +18,4 % | 0,002 | 150 ± 3 | 373 ± 29 | 15.223 |
| IPPO s1 | 268 ± 19 | +31,7 % | 0,002 | 147 ± 4 | 436 ± 49 | 14.726 |
| IPPO s2 | 249 ± 14 | +22,0 % | 0,002 | 139 ± 3 | 359 ± 31 | 15.030 |

## Punta tarde (10 réplicas)

| Controlador | delay_all (s) | vs Webster | p | timeLoss (s) | Cola media | Terminados |
|---|---:|---:|---:|---:|---:|---:|
| Tiempo fijo | 631 ± 17 | +14,7 % | 0,002 | 292 ± 9 | 3.168 ± 93 | 18.486 |
| **Webster** | 550 ± 17 | — | — | 225 ± 10 | 2.573 ± 82 | 19.765 |
| Voraz | 598 ± 21 | +8,8 % | 0,006 | 205 ± 10 | 2.547 ± 116 | 18.450 |
| Max-Pressure ajustado | 599 ± 19 | +8,9 % | 0,004 | 209 ± 11 | 2.627 ± 103 | 18.453 |
| IPPO s0 | 572 ± 25 | +3,9 % | 0,193 | 190 ± 8 | 2.036 ± 123 | 18.960 |
| IPPO s1 | 574 ± 16 | +4,3 % | 0,006 | 187 ± 7 | 2.012 ± 53 | 18.945 |
| IPPO s2 | 553 ± 18 | +0,5 % | 0,846 | 189 ± 7 | 1.902 ± 100 | 19.414 |

## H3: IPPO vs MAPPO controlando los 206 semáforos de Providencia (n = 30)

El resto del área queda en tiempo fijo. MAPPO vs IPPO: pareado por semilla del modelo y réplica (n = 3 × 10). Frente a tiempo fijo: promedio de las semillas en cada réplica (n = 10).

| Perfil | IPPO | MAPPO | MAPPO vs IPPO | p | IPPO vs tiempo fijo | MAPPO vs tiempo fijo |
|---|---:|---:|---:|---:|---:|---:|
| Valle | 299 ± 7 | 325 ± 11 | +8,6 % | < 0,001 | −10,8 % (p 0,002) | −3,1 % (p 0,160) |
| Punta tarde | 615 ± 7 | 616 ± 11 | +0,3 % | 0,792 | −2,6 % (p 0,020) | −2,3 % (p 0,193) |

## Robustez (punta tarde, 5 réplicas pareadas con la misma base)

Δ sobre `delay_all` (s/veh) y, para el alza, también sobre la demora total (`delay_all` × vehículos considerados), porque el alza agrega vehículos.

| Controlador | Base | Cierre de pista | Δ cierre | p | Alza del 30 % | Δ alza | p | Δ demora total (alza) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Tiempo fijo | 620 | 652 | +5,2 % | 0,062 | 631 | +1,7 % | 0,062 | +17,1 % |
| Webster | 543 | 573 | +5,6 % | 0,062 | 556 | +2,5 % | 0,062 | +18,1 % |
| Voraz | 592 | 603 | +1,9 % | 0,625 | 606 | +2,4 % | 0,062 | +17,9 % |
| Max-Pressure ajustado | 611 | 641 | +4,9 % | 0,188 | 617 | +1,0 % | 0,125 | +16,3 % |
| IPPO s0 | 558 | 585 | +4,7 % | 0,062 | 566 | +1,4 % | 0,062 | +16,8 % |
| IPPO s1 | 570 | 587 | +2,9 % | 0,312 | 582 | +2,0 % | 0,125 | +17,5 % |
| IPPO s2 | 541 | 570 | +5,3 % | 0,062 | 555 | +2,6 % | 0,062 | +18,1 % |

Con n = 5 el p mínimo posible del Wilcoxon bilateral es 0,0625.
