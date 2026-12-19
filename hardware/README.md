# Hardware

| Archivo | Contenido |
|---|---|
| `Lisimetro.fsch` | Esquemático del nodo de campo (Autodesk Fusion Electronics) |
| `Lisimetro.fbrd` | Diseño de la PCB (Autodesk Fusion Electronics) |
| `pid/Diagrama_PID_lisimetro.png` / `.svg` | Diagrama P&ID según ISA-5.1 |

## Estructura mecánica

- Palo de madera apoyado sobre dos columnas de ladrillo (sin techo).
- Celda de carga tipo S de 100 kg colgada con cadenas, trabajando a tracción.
- Base de fierro suspendida de la celda con cuatro cadenas; sobre ella, el balde de Ø 30 cm × 40 cm.
- Termopar tipo K en los tornillos de la celda.
- Balancín DFRobot SEN0575 bajo el balde para medir el agua drenada.
- Panel con la electrónica; el BME280 y la antena LoRa quedan al aire libre.

## Celda de carga

| Característica | Valor |
|---|---|
| Tipo | S, a tracción, rosca M12 × 1,75 |
| Capacidad | 100 kg |
| Sensibilidad | 2 mV/V |
| Creep | ≤ ±0,016 % F.S. / 30 min |
| Protección | IP67 |
| Sobrecarga | 150 % segura, 200 % de rotura |
| Cableado | Rojo EXC+ · Negro EXC− · Blanco SIG+ · Verde SIG− |
