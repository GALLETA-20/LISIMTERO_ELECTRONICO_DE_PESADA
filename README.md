# Lisímetro electrónico de pesada con telemetría LoRa

| | |
|---|---|
| **Universidad** | Universidad Nacional de Piura |
| **Facultad** | Facultad de Ciencias |
| **Carrera** | Ingeniería Electrónica y Telecomunicaciones |
| **Curso** | Instrumentación Industrial |
| **Docente** | Mg. Ing. Yonathan Aguirre Carmen |
| **Integrantes** | Gabriela Alessandra Vilchez Yacila<br>Vitaly Paolo Urbina Arévalo<br>Jorge André Razuri Vegas |
| **Fecha** | Diciembre de 2026 |

Prototipo de bajo costo que mide la **evapotranspiración (ET)** de una planta en maceta pesando continuamente el balde con una celda de carga. Los datos se envían por radio **LoRa** a una **Orange Pi Zero 2W**, se guardan en **MariaDB** y se visualizan en **Grafana**. El análisis se hace en **MATLAB**.

![Estructura del lisímetro](docs/figuras/foto_estructura.jpg)

---

## Contenido

- [Principio de medición](#principio-de-medición)
- [Arquitectura del sistema](#arquitectura-del-sistema)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Hardware](#hardware)
- [Firmware del nodo (PIC18F57Q84)](#firmware-del-nodo-pic18f57q84)
- [Receptor y base de datos](#receptor-y-base-de-datos)
- [Análisis en MATLAB](#análisis-en-matlab)
- [Resultados principales](#resultados-principales)
- [Costo](#costo)
- [Documentación](#documentación)
- [Licencia](#licencia)

---

## Principio de medición

El lisímetro hace un **balance de masa** del conjunto balde + suelo + planta. Como no se mide lluvia (solo riego manual), la evapotranspiración es:

```
ET [mm] = ( R − D − ΔM ) / ( ρw · A ) · 1000
```

| Símbolo | Significado | Cómo se obtiene |
|---|---|---|
| R | Riego aplicado (g) | Volumen conocido o escalón de masa en la balanza |
| D | Agua drenada (g = mL) | Balancín DFRobot SEN0575 bajo el balde |
| ΔM | Cambio de masa del balde (g) | Celda de carga tipo S + NAU7802 |
| A | Área del balde (m²) | Ø 30 cm → A = 0,0707 m² |

Con este balde, **1 mm de lámina de agua = 70,7 g**.

## Arquitectura del sistema

![Diagrama P&ID](hardware/pid/Diagrama_PID_lisimetro.png)

```
 Celda tipo S 100 kg ──► NAU7802 (ADC 24 bit) ─┐
 Termopar tipo K ──────► MAX31855K ─────────────┤
 BME280 (T, HR, P) ─────────────────────────────┼─► PIC18F57Q84 ──► LoRa DX-LR03 ))) ((( LoRa DX-LR03 ──► Orange Pi Zero 2W
 Balancín SEN0575 (drenaje) ────────────────────┘    (trama c/10 s)        433 MHz                         │
                                                                                                    MariaDB ──► Grafana
```

| Etiqueta ISA | Instrumento | Variable |
|---|---|---|
| WE/WT-101 | Celda de carga tipo S 100 kg + NAU7802 | Masa del balde |
| TE/TT-102 | Termopar tipo K + MAX31855K | Temperatura de la celda |
| UT-103 | BME280 | Temperatura, humedad y presión del aire |
| FE/FQT-104 | Balancín SEN0575 | Volumen drenado |
| UY-100 / UR-200 / UI-200 | PIC + LoRa / Orange Pi + MariaDB / Grafana | Transmisión, registro e indicación |

## Estructura del repositorio

```
lisimetro-lora/
├── firmware/
│   ├── LISIMETRO.X/          Proyecto MPLAB X del nodo de campo (PIC18F57Q84)
│   └── pruebas/              Proyectos de prueba de cada sensor por separado
│       ├── BME280.X/
│       ├── MAX31855.X/
│       └── NAU7802.X/
├── receptor/                 Orange Pi Zero 2W: recepción LoRa y registro en MariaDB
├── analisis/matlab/          Scripts de calibración, deriva de cero y evapotranspiración
│   └── ensayos/              Configuración de cada ensayo de riego
├── datos/                    Datos crudos de todas las pruebas
├── hardware/                 Esquemático y PCB (Autodesk Fusion) y diagrama P&ID
└── docs/                     Informe IEEE, diapositivas y figuras
```

## Hardware

| Componente | Función |
|---|---|
| Celda de carga tipo S, 100 kg, 2 mV/V, IP67 | Pesa el balde suspendido por cadenas |
| NAU7802 | ADC de 24 bits para el puente de la celda (G = 128, 10 SPS) |
| MAX31855K + termopar tipo K | Temperatura en los tornillos de la celda |
| BME280 | Temperatura, humedad y presión del aire libre |
| DFRobot SEN0575 | Balancín de 0,28 mm por vuelco; mide el agua **drenada**, no lluvia |
| PIC18F57Q84 Curiosity Nano | Microcontrolador del nodo |
| 2 × DX-LR03 (433 MHz) | Enlace LoRa transmisor–receptor (~500 m probados) |
| Orange Pi Zero 2W | Registrador de datos, MariaDB y Grafana |

**Estructura mecánica:** palo de madera sobre dos columnas de ladrillo; la celda tipo S cuelga de cadenas y sostiene, también con cadenas, una base de fierro con el balde (Ø 30 cm × 40 cm). El balancín está bajo el balde y recoge el agua que drena.

El esquemático y la PCB están en `hardware/` (`Lisimetro.fsch`, `Lisimetro.fbrd`, Autodesk Fusion Electronics).

## Firmware del nodo (PIC18F57Q84)

Proyecto MPLAB X en [`firmware/LISIMETRO.X`](firmware/LISIMETRO.X), generado con MCC Melody y compilado con XC8. Detalles en [`firmware/README.md`](firmware/README.md).

Cada **10 segundos** el nodo envía por LoRa una línea de texto con campos de ancho fijo:

```
celda,termopar,tBME,humedad,presion,dispersion,vuelcos
+00209141,+03325,+02950,07520,100034,00038,00000
```

| Campo | Unidad | Nota |
|---|---|---|
| celda | cuentas del ADC | media recortada de 10 promedios de 1 s |
| termopar | 0,01 °C | `99999` = fallo |
| tBME | 0,01 °C | `99999` = fallo |
| humedad | 0,01 % | `99999` = fallo |
| presion | Pa | `99999` = fallo |
| dispersion | cuentas | máximo − mínimo de la ventana; alta = viento o golpe |
| vuelcos | vuelcos del balancín | contador acumulado del SEN0575 |

## Receptor y base de datos

La Orange Pi Zero 2W recibe las tramas por el segundo DX-LR03 (UART) y un programa en C las inserta en la base de datos `lisimetro`, tabla `lecturas`, de MariaDB. Grafana lee esa tabla (dashboard **LISIMETRO**). Ver [`receptor/README.md`](receptor/README.md).

## Análisis en MATLAB

Los scripts están en [`analisis/matlab`](analisis/matlab) y leen los datos de [`datos/`](datos) con rutas relativas. Ejecútelos desde esa carpeta (también funcionan en GNU Octave).

| Script | Qué hace |
|---|---|
| `calibracion_histeresis.m` | Sensibilidad *k*, linealidad, histéresis, repetibilidad y efecto de la temperatura |
| `deriva_cero.m` | Deriva de cero y ruido durante la noche |
| `evapotranspiracion.m` | Balance de agua del ensayo del 15/12 |
| `ensayos/et_16dic_850ml.m` | Ensayo del 16/12 con 850 mL |
| `ensayos/et_17dic_18dic.m` | Ensayo de 23 h del 17 al 18/12 |
| `leer_lisimetro.m`, `leer_export_mariadb.m` | Lectura de los archivos de texto y de las exportaciones de MariaDB |
| `detectar_mesetas.m`, `ejes_hora.m` | Funciones auxiliares |

Orden recomendado: `calibracion_histeresis.m` (genera `calibracion.mat`) → `deriva_cero.m` → scripts de evapotranspiración.

## Resultados principales

### Caracterización de la celda

| Parámetro | Resultado |
|---|---|
| Sensibilidad *k* | 42 305 cuentas/kg (0,0236 g por cuenta) |
| Linealidad (R²) | 0,99986 |
| Histéresis máxima | 12,9 g = 0,013 % F.S. |
| Repetibilidad | 6,2 g (agrupada) |
| Deriva de cero | −0,49 g en 9,6 h (−0,051 g/h) |
| Ruido nocturno (resolución) | 1,68 g = 0,024 mm de lámina |

### Ensayos de riego

| | 15/12 | 16/12 | 17–18/12 |
|---|---|---|---|
| Duración | 13 h | 7,8 h | 23,1 h |
| Riego | 418 mL (estimado) | 850 mL (balanza: 856,6 g, +0,8 %) | ≈ 1191 mL (estimado) |
| Drenaje | 0 mL (0 %) | 341 mL (40 %) | 682 mL (57 %) |
| Retenido en el suelo | 215 g (51 %) | 430 g (51 %) | 222 g (19 %) |
| **Evapotranspiración** | **2,87 mm** (203 g) | **1,11 mm** (79 g) | **4,06 mm** (287 g) |
| Pico de ET | 0,59 mm/h | 0,76 mm/h | 0,41 mm/h |

<p align="center">
  <img src="docs/figuras/fig_et_17dic_acumulada.png" width="49%">
  <img src="docs/figuras/fig_et_17dic_masa_drenaje.png" width="49%">
</p>

**Conclusiones:**
- La balanza midió el riego de 850 mL con un error de solo **+0,8 %**, lo que valida la calibración en uso real.
- La ET sigue al sol y al calor (máxima entre las 12:00 y las 15:00), pero de noche también hay pérdida: 1,37 mm el 17–18/12.
- La planta consume unos **4,2 mm por día (≈ 300 mL)**; regar más con el suelo húmedo solo aumenta el drenaje.
- Mejora pendiente: calibrar el volumen por vuelco del balancín con un volumen conocido.

El detalle completo está en [`docs/RESULTADOS.md`](docs/RESULTADOS.md) y en el [informe IEEE](docs/Informe_Lisimetro_IEEE.pdf).

## Costo

Componentes principales: **S/ 502,89** (celda de 100 kg, NAU7802, MAX31855K, BME280, 2 LoRa DX-LR03 y SEN0575), frente a 5000–300 000 USD de un lisímetro comercial.

## Documentación

| Archivo | Contenido |
|---|---|
| [`docs/Informe_Lisimetro_IEEE.pdf`](docs/Informe_Lisimetro_IEEE.pdf) | Informe en formato IEEE |
| [`docs/presentacion/Diapositivas_Lisimetro.pptx`](docs/presentacion/Diapositivas_Lisimetro.pptx) | Diapositivas de la exposición |
| [`docs/RESULTADOS.md`](docs/RESULTADOS.md) | Resultados de todas las pruebas |
| [`docs/figuras/`](docs/figuras) | Fotos, Grafana y gráficas de MATLAB |
| [`hardware/pid/`](hardware/pid) | Diagrama P&ID (PNG y SVG) |

## Licencia

Distribuido bajo la licencia MIT. Ver [`LICENSE`](LICENSE).
