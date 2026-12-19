# Firmware del nodo de campo

| | |
|---|---|
| Microcontrolador | PIC18F57Q84 (Curiosity Nano) |
| IDE / compilador | MPLAB X + XC8 |
| Configuración de periféricos | MCC Melody (`LISIMETRO.mc3`) |
| Pack | PIC18F-Q_DFP 1.30.487 |

## Proyectos

| Carpeta | Descripción |
|---|---|
| `LISIMETRO.X/` | Firmware completo del nodo: lee todos los sensores y transmite por LoRa |
| `pruebas/NAU7802.X/` | Prueba aislada del ADC de la celda de carga |
| `pruebas/MAX31855.X/` | Prueba aislada del termopar |
| `pruebas/BME280.X/` | Prueba aislada del sensor ambiental |

Para abrir un proyecto: **MPLAB X → File → Open Project →** seleccione la carpeta `.X`. Las carpetas `build/` y `dist/` no se suben al repositorio; se regeneran al compilar.

## Módulos de `LISIMETRO.X`

| Archivo | Función |
|---|---|
| `main.c` | Máquina de estados, filtro de la celda, armado y envío de la trama, LED indicador |
| `NAU7802.c/.h` | Driver del ADC de 24 bits (I²C 0x2A, ganancia ×128, 10 SPS, LDO 3,0 V) |
| `max31855.c/.h` | Lectura del termopar tipo K por SPI |
| `BME280_I2C.c/.h` | Temperatura, humedad y presión (I²C) |
| `LLUVIA.c/.h` | Contador de vuelcos del balancín DFRobot SEN0575 (I²C 0x1D) |
| `lora_uart.c/.h` | Arranque del DX-LR03 (salida del modo AT), envío por UART2 y puente UART1↔UART2 |
| `reloj.c/.h` | Temporizadores no bloqueantes con Timer1 |

## Asignación de pines

| Señal | Pin | Periférico |
|---|---|---|
| UART1 TX / RX (consola de depuración) | RF0 / RF1 | UART1 |
| UART2 TX / RX (módulo LoRa) | RB0 / RB1 | UART2 |
| I²C SCL / SDA (NAU7802, BME280, SEN0575) | RC2 / RC3 | I2C1 |
| SPI SCK / SDO / SDI (MAX31855) | RB4 / RC5 / RC0 | SPI1 |
| CS del MAX31855 | RB5 | GPIO |
| MODE (selector CONFIG/MEDIR) | RD0 | INT1 |
| M1 del LoRa | RD2 | GPIO |
| AUX del LoRa | RB2 | GPIO |
| LED INDICADOR | RF3 | GPIO |

## Funcionamiento

1. Al arrancar inicializa el LoRa y la celda; si cualquiera de los dos falla, el LED parpadea rápido y no transmite. El termopar y el BME280 no bloquean el arranque: si fallan se envía `99999`.
2. **Filtro de la celda:** cada segundo promedia las muestras del NAU7802. A los 10 s ordena los 10 promedios, descarta el menor y el mayor y promedia el resto (media recortada). La `dispersion` (máximo − mínimo) indica si hubo viento o un golpe.
3. Cada 10 s arma la trama y la envía por UART2 al DX-LR03.
4. **Modo CONFIG** (pin MODE en alto): el PIC hace de puente UART1↔UART2 para configurar el LoRa con comandos AT desde la PC.

### Trama

```
celda,termopar,tBME,humedad,presion,dispersion,vuelcos\r\n
+00209141,+03325,+02950,07520,100034,00038,00000
```

Conversión a gramos: `peso_g = (celda − cero) / 42,30` (42 300 cuentas/kg).

### LED indicador

| Patrón | Significado |
|---|---|
| Encendido fijo | Arrancando |
| Parpadeo rápido continuo | Fallo de arranque (LoRa o celda) o ventana sin datos |
| 3 parpadeos + pausa | Modo CONFIG |
| Apagado, destello en cada envío | Funcionando |
