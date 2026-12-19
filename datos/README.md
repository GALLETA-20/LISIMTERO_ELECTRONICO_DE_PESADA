# Datos de las pruebas

| Carpeta / archivo | Prueba | Formato |
|---|---|---|
| `registro_inicial/datos_celda_12dic.txt` | Primer registro de la celda (12/12/2026) | `fecha hora,adc,termopar` |
| `calibracion/pesos_calibracion.txt` | Carga y descarga con pesa de 6 kg y botellas (14/12/2026) | `fecha hora,adc,termopar,tBME,humedad,presion` |
| `deriva_cero/deriva_cero.txt` | Deriva de cero, noche del 13 al 14/12/2026 | `fecha hora,adc,termopar` |
| `ensayos/riego_15dic_parte1.csv` y `_parte2.csv` | Riego del 15/12/2026 (09:56–22:56) | Exportación de MariaDB (DBeaver) |
| `ensayos/riego_16dic_850ml.csv` | Riego de 850 mL del 16/12/2026 (13:36–21:26) | Exportación de MariaDB |
| `ensayos/riego_17dic_18dic.csv` | Riego del 17/12 y registro de 23 h hasta el 18/12/2026 | Exportación de MariaDB |

Notas:

- `adc` está en cuentas del NAU7802; las temperaturas, en centésimas de °C; la humedad, en centésimas de %; la presión, en Pa.
- En las exportaciones de MariaDB la columna `hora` está en hora local de Lima (UTC−5).
- Las lecturas con `dispersion` mayor de ~5000 cuentas corresponden a movimientos del balde (riego, viento o manipulación) y se descartan en el análisis.
- En `riego_17dic_18dic.csv`, las filas con hora 22:29–23:07 del 16/12 se registraron en realidad la mañana del 17/12, antes de que la Orange Pi sincronizara su reloj; el análisis empieza el 17/12 a las 11:10.
