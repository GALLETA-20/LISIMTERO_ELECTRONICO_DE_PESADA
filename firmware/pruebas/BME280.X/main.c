#include "mcc_generated_files/system/system.h"
#include <stdio.h>
#include "BME280_I2C.h"

static uint8_t status_bme280 = 0;
static bme280_raw_t data_read_bme280 = {0};

int main(void){
    SYSTEM_Initialize();
    INTERRUPT_GlobalInterruptEnable();
    
    if(BME280_INIT() == 0){
        status_bme280 = 1;
    }
    
    __delay_ms(200);

    while(1){
        if(status_bme280){
            if(BME280_ASK_DATA(&data_read_bme280) == 0){
               printf("VALORES RECIBIDOS\n");
               printf("PRESION: %ld\n", (int32_t)data_read_bme280.presion);
               printf("TEMPERATURA: %ld\n", (int32_t)data_read_bme280.temperatura);
               printf("HUMEDAD: %ld\n", (int32_t)data_read_bme280.humedad);
            } else {
               printf("ERROR AL PEDIR DATOS.\n");
            }
            __delay_ms(1000);
            
        } else {
            
        }
    }
}