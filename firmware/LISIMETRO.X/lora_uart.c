#include "mcc_generated_files/system/system.h"
#include "lora_uart.h"
#include "reloj.h"
#include <stdbool.h>
#include <stdio.h>

#define LORA_INTENTOS       5     // intentos de "AT" (1 s cada uno) esperando que despierte
#define LORA_GUARDA_MS      1000   // silencio antes de "+++"
#define LORA_DEBUG          1      // 1 = imprime las respuestas del LoRa por UART1, 0 = silencio

/*
 * DEJAMOS EL BUFFER VACIO EN CADA CAMBIO DE MODO PARA QUE AL ENTRAR EN ALGUNO DE ELLOS, EL BUFER ESTÉ VACÍO PARA LA TRANSMISIÓN
 * Y RECEPCIÓN DE DATOS
 */
void vaciar_buff_uart(void){
    while(UART1_IsRxReady()){
        UART1_Read();
    }
    while(UART2_IsRxReady()){
        UART2_Read();
    }
}

void com_uart1_uart2(void){
    if(UART1_IsRxReady() && UART2_IsTxReady()){
        UART2_Write(UART1_Read());
    }
    if(UART2_IsRxReady() && UART1_IsTxReady()){
        UART1_Write(UART2_Read());
    }
}

void send_uart2(char *MSJ_SENSORS, int largo_msj){
    //ENVIO DE DATOS DE LOS SENSORES POR UART2
    for(int i = 0; i < largo_msj; i++){
        UART2_Write(MSJ_SENSORS[i]);
    }
}

/* ---------- INICIO DEL LORA (SALIR DE AT) ---------- */

static void uart2_print(const char *s){
    while(*s){
        while(!UART2_IsTxReady());
        UART2_Write((uint8_t)*s++);
    }
}

/* Captura todo lo que llegue por UART2 durante ms milisegundos, sin imprimir.
   Usa el Timer1 (reloj.c): el callback debe estar registrado antes. */
static uint8_t capturar_uart2(char *buf, uint8_t max, uint16_t ms){
    uint8_t n = 0;
    temporizador_t t = {0, ms, 0};

    arranque_tmp(&t);
    while(time_delay_ms(&t) == 0){
        if(UART2_IsRxReady()){
            char c = (char)UART2_Read();
            if(n < max) buf[n++] = c;
        }
    }
    return n;
}

#if LORA_DEBUG
/* Muestra lo capturado en texto y en hexadecimal. */
static void mostrar_captura(const char *titulo, const char *buf, uint8_t n){
    printf("%s (%u bytes): [", titulo, n);
    for(uint8_t i = 0; i < n; i++){
        if(buf[i] >= 32 && buf[i] < 127) putchar(buf[i]);
        else putchar('.');
    }
    printf("]  HEX:");
    for(uint8_t i = 0; i < n; i++) printf(" %02X", (uint8_t)buf[i]);
    printf("\r\n");
}
#else
#define mostrar_captura(t, b, n)
#endif

static bool contiene(const char *buf, uint8_t n, const char *txt){
    uint8_t len = 0;
    while(txt[len]) len++;
    if(len == 0 || n < len) return false;

    for(uint8_t i = 0; i + len <= n; i++){
        uint8_t j = 0;
        while(j < len && buf[i + j] == txt[j]) j++;
        if(j == len) return true;
    }
    return false;
}

/* Devuelve true si el módulo responde OK a "AT" (o sea, está en modo AT). */
static bool lora_en_at(void){
    char rx[64];
    vaciar_buff_uart();
    uart2_print("AT\r\n");
    uint8_t n = capturar_uart2(rx, sizeof(rx), 1000);
    mostrar_captura("RESP AT", rx, n);
    return contiene(rx, n, "OK");
}

/* El LR03 exige "+++\r\n" (con CR LF). Con "+++" solo responde ERROR=102. */
int LORA_INIT(void){
    char rx[64];
    uint8_t n;

    __delay_ms(500);                       // espera inicial

    for(uint8_t i = 0; i < LORA_INTENTOS; i++){
        if(!lora_en_at()) continue;

        __delay_ms(LORA_GUARDA_MS);        // silencio antes de +++
        vaciar_buff_uart();
        uart2_print("+++\r\n");

        n = capturar_uart2(rx, sizeof(rx), 2000);
        mostrar_captura("RESP +++", rx, n);

        if(contiene(rx, n, "Exit")){
            printf("LORA: salio de AT\r\n");
            return 1;
        }
        printf("LORA: no confirmo Exit AT\r\n");
        return -1;
    }

    printf("LORA: sin respuesta a AT, se asume modo transmision\r\n");
    return 0;
}