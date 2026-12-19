# Receptor: Orange Pi Zero 2W

La estación receptora está formada por un segundo módulo **LoRa DX-LR03** conectado por UART a una **Orange Pi Zero 2W** (Armbian). Un programa en C lee cada trama, la valida, la convierte a unidades físicas y la inserta en MariaDB al instante. Grafana muestra los datos en tiempo real.

```
DX-LR03 (RX) ──UART──► Orange Pi Zero 2W ──► reg_datos_v3 ──► MariaDB (lisimetro.lecturas) ──► Grafana
                                                   └──► datos_celda.txt (respaldo crudo)
```

## Archivos

| Archivo | Descripción |
|---|---|
| `src/reg_datos_v3.c` | Registrador: lee el puerto serie, valida la trama, calcula el peso y hace `INSERT` en MariaDB; además guarda cada línea cruda en un archivo de respaldo |
| `src/LR03.c` / `LR03.h` | Consola de comandos AT para configurar el DX-LR03 desde la terminal; también aporta la función `uart_init()` (9600 baudios, 8N1, modo raw) que usa el registrador |

## Requisitos

```bash
sudo apt install build-essential libgpiod-dev libmariadb-dev mariadb-server
```

## Compilación

`LR03.c` tiene su propia función `main` (la consola AT). Para reutilizar su `uart_init()` en el registrador, se renombra ese `main` antes de enlazar:

```bash
cd receptor/src
gcc -c LR03.c -o LR03.o
objcopy --redefine-sym main=lr03_main LR03.o
gcc -Wall reg_datos_v3.c LR03.o -o reg_datos_v3 -lgpiod $(mariadb_config --cflags --libs)
```

La consola AT se compila sola:

```bash
gcc -Wall LR03.c -o lr03_consola
./lr03_consola /dev/ttyS5
```

## Ejecución

```bash
sudo LISI_PASS='clave_de_mariadb' ./reg_datos_v3 [/dev/ttyS2] [datos_celda.txt]
```

| Parámetro | Valor por defecto | Descripción |
|---|---|---|
| Puerto serie | `/dev/ttyS2` | UART conectada al DX-LR03 |
| Archivo de respaldo | `datos_celda.txt` | Cada línea recibida con su fecha y hora |
| `LISI_PASS` | — | Contraseña del usuario `lisi` de MariaDB (variable de entorno, no queda en el código) |
| GPIO | línea 260 de `gpiochip0` | Se pone en alto al iniciar para sacar al LoRa del modo de bajo consumo |
| `cero.txt` | 213 370 cuentas | Cero (tara) de la balanza; si existe el archivo, se lee de ahí |

## Procesamiento de cada trama

1. Valida el formato: el primer campo debe tener signo y 8 dígitos, y la trama de 5 a 7 campos numéricos.
2. Calcula el peso: `peso_g = (adc − cero) / 42,30`.
3. Convierte temperatura, humedad y presión (÷100); un valor `99999` del nodo se guarda como `NULL`.
4. Inserta la fila con la hora local de la Orange Pi. Si la conexión con MariaDB se cayó, reconecta en la siguiente línea.

## Base de datos

- Base de datos: `lisimetro` · usuario: `lisi` · tabla: `lecturas`
- La columna `hora` se guarda en hora local de Lima (UTC−5).

Columnas que inserta `reg_datos_v3`:

| Columna | Contenido |
|---|---|
| `hora` | Fecha y hora de recepción |
| `peso_g` | Masa en gramos |
| `temp_tc` | Temperatura del termopar (°C) |
| `temp_bme` | Temperatura del aire, BME280 (°C) |
| `humedad` | Humedad relativa (%) |
| `presion_hpa` | Presión atmosférica (hPa) |
| `adc` | Cuentas del NAU7802 |
| `dispersion` | Máximo − mínimo de la ventana de 10 s (cuentas) |
| `vuelcos` | Contador del balancín SEN0575 |

La tabla tiene además `id` (autoincremental) y las columnas de drenaje `vuelcos_sensor` y `ml_acum` que se calculan en MariaDB. El balancín tiene un embudo de 110 mm × 50 mm (55 cm²) y 0,28 mm por vuelco, es decir **1,54 mL por vuelco**.

> **Nota:** la Orange Pi no tiene reloj de tiempo real. Si se reinicia sin internet, las primeras lecturas quedan con la hora del último apagado hasta que sincroniza por NTP.

## Exportar datos para el análisis

Las ventanas de tiempo se exportan desde DBeaver (o el cliente `mariadb`) a CSV y se leen con `analisis/matlab/leer_export_mariadb.m`.

```sql
SELECT * FROM lecturas
WHERE hora BETWEEN '2026-12-17 11:00:00' AND '2026-12-18 10:30:00'
ORDER BY id;
```

## Grafana

Dashboard **LISIMETRO** con origen de datos MySQL/MariaDB: masa en gramos, temperatura del termopar y del BME280, humedad y drenaje acumulado en mL.

![Grafana](../docs/figuras/grafana.png)
