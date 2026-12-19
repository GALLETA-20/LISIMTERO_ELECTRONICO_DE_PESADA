
#include "mcc_generated_files/system/system.h"
#include <stdlib.h> 
/*
    Main application
*/
uint32_t MAX31855_READ(void){
    uint32_t data = 0;
    SPI1_Open(HOST_CONFIG);
    CS_SetLow();
    
    for(uint8_t i = 0; i < 4; i++){
        data = (data << 8) | SPI1_ByteExchange(0x00);
    }
    
    CS_SetHigh();
    SPI1_Close();
    
    return data;
}
int main(void)
{
    SYSTEM_Initialize();
    CS_SetHigh();
    printf("MAX31855 LISTO PARA USARSE\n");
    // If using interrupts in PIC18 High/Low Priority Mode you need to enable the Global High and Low Interrupts 
    // If using interrupts in PIC Mid-Range Compatibility Mode you need to enable the Global Interrupts 
    // Use the following macros to: 

    // Enable the Global Interrupts 
    //INTERRUPT_GlobalInterruptEnable(); 

    // Disable the Global Interrupts 
    //INTERRUPT_GlobalInterruptDisable(); 


    while(1)
    {
        printf("MAX31855: \n");
        uint32_t data = MAX31855_READ();

        if(data & 0x00010000UL){
            if(data & 0x01) printf("ERROR: TERMOPAR ABIERTO\r\n");
            if(data & 0x02) printf("ERROR: CORTO A GND\r\n");
            if(data & 0x04) printf("ERROR: CORTO A VCC\r\n");
        } else {
            int16_t tc = (int16_t)(data >> 16) >> 2;
            int32_t tc_x100 = (int32_t)tc * 25;

            int16_t ij = (int16_t)(data & 0xFFF0) >> 4; 
            int32_t ij_x100 = ((int32_t)ij * 625) / 100;

            printf("TERMOPAR: %s%ld.%02ld C - INTERNA: %s%ld.%02ld C\r\n",
                    (tc_x100 < 0) ? "-" : "",
                    labs(tc_x100) / 100, labs(tc_x100) % 100,
                    (ij_x100 < 0) ? "-" : "",
                    labs(ij_x100) / 100, labs(ij_x100) % 100);
        }
        
        __delay_ms(1000);
    }    
}