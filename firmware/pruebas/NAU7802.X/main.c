#include "mcc_generated_files/system/system.h"
#include "nau7802.h"
#include <stdio.h>

int main(void) {
    SYSTEM_Initialize();

    // Necesario si I2C1 o UART están configurados con interrupciones en MCC Melody
    INTERRUPT_GlobalInterruptEnable();

    printf("\r\n--- PRUEBA NAU7802 ---\r\n");

    if (!NAU7802_Init()) {
        printf("ERROR: No se pudo inicializar el NAU7802 (revisa I2C / direccion 0x2A)\r\n");
        while (1);
    }

    printf("NAU7802 inicializado y calibrado correctamente.\r\n");

    int32_t lectura_cruda = 0;

    while (1) {
        // Promedia 5 lecturas para reducir el ruido de la celda
        if (NAU7802_ReadAverage(5, &lectura_cruda)) {
            printf("NAU7802 RAW: %ld\r\n", (long)lectura_cruda);
        } else {
            printf("ERROR: Fallo al leer el NAU7802\r\n");
        }

        __delay_ms(500);
    }
}