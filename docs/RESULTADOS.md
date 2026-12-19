# Resultados de las pruebas

## 1. Calibración, histéresis y repetibilidad (14/12/2026)

Secuencia: cero → pesa de 6 kg → botellas de 625 mL, 625 mL, 1,5 L, 3,03 L y 3,03 L → pesa de 6 kg → descarga en orden inverso. 485 tramas, 14 mesetas.

| Parámetro | Resultado |
|---|---|
| Sensibilidad con la pesa de 6 kg | **k = 42 305 cuentas/kg** (0,0236 g por cuenta) |
| Sensibilidad teórica | 42 950 cuentas/kg (−1,5 %) |
| Ajuste por mínimos cuadrados | k = 42 924 cuentas/kg, R² = 0,99986 |
| Histéresis máxima | 12,9 g = 0,087 % de 14,81 kg = **0,013 % F.S.** |
| Repetibilidad | 1,6–17,1 g; agrupada **6,2 g** |
| Retorno a cero | +4,0 g (ΔT = 2,26 °C) |
| Efecto de la temperatura en la histéresis | 0,4 g/°C |

![Curva de calibración](figuras/fig_cal_curva.png)

## 2. Cero (tara) y deriva de cero (13–14/12/2026)

- **Cero:** 213 372 cuentas = 0 g → `peso_g = 0,023641 × (ADC − 213 372)`.
- Ventana nocturna 20:26–06:00 (9,6 h, 2908 lecturas).

| Parámetro | Resultado |
|---|---|
| Deriva de cero | **−0,49 g en 9,6 h** (−0,051 g/h) |
| Ruido nocturno (σ) | **1,68 g** = 71 cuentas = **0,024 mm** de lámina |
| Correlación con la temperatura | r = 0,08 |
| Tramas corruptas | 6 de 5035 (0,12 %) |

![Deriva de cero](figuras/fig_cero_deriva.png)

## 3. Ensayo de riego del 15/12/2026

| Componente | Valor |
|---|---|
| Riego (estimado por el escalón de masa) | 418 mL |
| Drenaje | 0 mL |
| Retenido en el suelo | 215 g (51 %) |
| **ET (09:56–22:56)** | **2,87 ± 0,15 mm** (203 g, 49 %) |
| ET de 10:00 a 16:00 | 2,43 mm (85 %) |
| Pico | 0,59 mm/h entre 12:00 y 13:00 |

![ET 15/12](figuras/fig_et_15dic_acumulada.png)

## 4. Ensayo de riego del 16/12/2026 (850 mL)

| Componente | Valor |
|---|---|
| Riego aplicado | 850 mL en dos vertidos (13:45 y 13:54) |
| Riego medido por la balanza | 856,6 g (**+0,8 %**) |
| Drenaje | 341 mL (40 %) |
| Retenido en el suelo | 430 g (51 %) |
| **ET (13:36–21:26)** | **1,11 mm** (79 g, 9 %) |
| Pico | 0,76 mm/h a las 14:00 (41,8 °C) |

El contador del SEN0575 sumó 21,5 mL de más en dos reinicios (15:05 y 15:21); el script cuenta un solo vuelco por reinicio.

![ET 16/12](figuras/fig_et_16dic_masa_drenaje.png)

## 5. Ensayo del 17 al 18/12/2026 (23,1 h)

| Componente | Valor |
|---|---|
| Riego (estimado) | ≈ 1191 mL (29 840 → 31 029 g) |
| Drenaje | 682 mL (57 %), constante a ~29 mL/h |
| Retenido en el suelo | 222 g (19 %) |
| **ET (17/12 11:10 – 18/12 10:15)** | **4,06 mm** (287 g, 24 %) |
| ET de día (11:30–18:00) | 1,89 mm |
| ET de noche (18:00–06:00) | 1,37 mm |
| ET de la mañana (06:00–10:10) | 0,92 mm |
| Pico | 0,41 mm/h a las 14:00 |

![ET 17-18/12](figuras/fig_et_17dic_acumulada.png)

## 6. Comparación y conclusiones

| | 15/12 | 16/12 | 17–18/12 |
|---|---|---|---|
| Duración | 13 h | 7,8 h | 23,1 h |
| Riego | 418 mL | 850 mL | ≈ 1191 mL |
| Drenaje | 0 % | 40 % | 57 % |
| Retenido | 51 % | 51 % | 19 % |
| ET | 2,87 mm | 1,11 mm | 4,06 mm |

1. La balanza mide el riego con un error de 0,8 %: la calibración es válida en uso real.
2. Con el suelo húmedo, el agua de más se pierde por drenaje (0 % → 40 % → 57 %).
3. La ET sigue al sol y al calor, pero de noche también hay pérdida (1,37 mm el 17–18/12).
4. La planta consume unos 4,2 mm por día, ≈ 300 mL en este balde.

## 7. Limitaciones y trabajo futuro

- Calibrar el volumen por vuelco del balancín (1,54 mL nominal) vertiendo un volumen conocido; la ET nocturna es sensible a este valor.
- Agregar un reloj de tiempo real o esperar la sincronización NTP antes de registrar.
- Cubrir el suelo para separar transpiración de evaporación.
- Registrar varios días seguidos de 24 h.
