/* ============================================================================
 *  LISIMETRO - PIC18F57Q84
 *  Celda de carga (NAU7802) con filtro digital + termopar (MAX31855) + BME280.
 *  Envia por LoRa (UART2) una linea cada 10 s. Sin bloqueos largos.
 *
 *  Linea enviada (todo entero, cada campo con ancho fijo):
 *    celda,termopar,tBME,humedad,presion,dispersion,lluvia\r\n
 *    +00209141,+03325,+02950,07520,100034,00038,00000
 *
 *    celda       cuentas del ADC (filtradas)        gramos = (celda - cero) / 42.30
 *    termopar    centesimas de grado C              99999 = fallo
 *    tBME        centesimas de grado C              99999 = fallo
 *    humedad     centesimas de %                    99999 = fallo
 *    presion     Pa                                 99999 = fallo
 *    dispersion  maximo - minimo de los 10 promedios (cuentas). Alta = hubo golpe/viento.
 *    lluvia      vuelcos del pluviometro (0.28 mm c/u)  99999 = fallo
 *
 *  LED (INDICADOR):
 *    fijo encendido ............ arrancando
 *    parpadeo rapido continuo .. fallo de arranque (LoRa o celda) o ventana sin datos
 *    3 parpadeos + pausa ....... modo CONFIG (puente UART1 <-> UART2)
 *    apagado, destello por envio  funcionando
 * ========================================================================== */

#include "mcc_generated_files/system/system.h"
#include <stdio.h>
#include <stdbool.h>
#include "lora_uart.h"
#include "reloj.h"
#include "BME280_I2C.h"
#include "MAX31855.h"
#include "NAU7802.h"
#include "LLUVIA.h"

/* ---------------- Parametros ---------------- */
#define N_SEG                 10      /* segundos por ventana (un promedio por segundo)    */
#define N_MIN_OK               6      /* minimo de segundos validos para aceptar la ventana */
#define PERIODO_ANTIREBOTE_MS 100

#define LED_DESTELLO_MS       150
#define LED_RAPIDO_MS         200
#define LED_CONFIG_MS         150
#define LED_CONFIG_PAUSA_MS  1000

#define FALLO_SENSOR       99999L

/* ---------------- Estado general ---------------- */
typedef enum { CONFIG, MEDIR } modo_t;
static modo_t MODO_ACTUAL = MEDIR;

static volatile uint8_t flag_sw_val = 0;
static temporizador_t tmp_antirrebote = {0, PERIODO_ANTIREBOTE_MS, 0};

static bool bme_ok = false;
static bme280_raw_t bme = {0};

void flag_sw_mode(void){
    flag_sw_val = 1;
}

/* ============================================================================
 *  LED sin bloqueo
 * ========================================================================== */
typedef enum { LED_FIJO, LED_ERROR, LED_CONFIG, LED_MEDIR } led_t;

static led_t led_estado = LED_FIJO;
static temporizador_t tmp_led = {0, 1, 0};
static uint8_t led_fase = 0;

static void led_set(led_t e){
    if(e != led_estado){
        led_estado = e;
        led_fase = 0;
        INDICADOR_SetLow();
        tmp_led.periodo_ms = 1;          /* arranca el patron de inmediato */
        arranque_tmp(&tmp_led);
    }
}

/* Un destello corto (se usa en cada envio correcto). */
static void led_destello(void){
    if(led_estado == LED_MEDIR){
        INDICADOR_SetHigh();
        tmp_led.periodo_ms = LED_DESTELLO_MS;
        arranque_tmp(&tmp_led);
    }
}

/* Llamar en cada vuelta del while(1). */
static void led_tarea(void){
    switch(led_estado){

        case LED_FIJO:
            INDICADOR_SetHigh();
        break;

        case LED_ERROR:
            if(time_delay_ms(&tmp_led) == 1){
                INDICADOR_Toggle();
                tmp_led.periodo_ms = LED_RAPIDO_MS;
                arranque_tmp(&tmp_led);
            }
        break;

        case LED_CONFIG:                 /* 3 parpadeos y pausa */
            if(time_delay_ms(&tmp_led) == 1){
                if(led_fase % 2 == 0) INDICADOR_SetHigh();
                else                  INDICADOR_SetLow();
                led_fase++;
                if(led_fase >= 6){
                    led_fase = 0;
                    tmp_led.periodo_ms = LED_CONFIG_PAUSA_MS;
                } else {
                    tmp_led.periodo_ms = LED_CONFIG_MS;
                }
                arranque_tmp(&tmp_led);
            }
        break;

        case LED_MEDIR:                  /* apagado; el destello termina aqui */
            if(time_delay_ms(&tmp_led) == 1){
                INDICADOR_SetLow();
            }
        break;
    }
}

/* ============================================================================
 *  Celda de carga: promedio por segundo + filtro de ventana de 10 s
 *
 *  Cada vuelta del while(1) acumula las muestras nuevas del NAU7802.
 *  Cada segundo se guarda un promedio en prom[]. A los 10 s se ordenan los
 *  promedios, se descartan el menor y el mayor y se promedian los restantes.
 *  La dispersion (max - min) queda como indicador de calidad.
 * ========================================================================== */
static int32_t  prom[N_SEG];
static uint8_t  seg = 0;
static uint8_t  n_ok = 0;
static int32_t  suma = 0;
static uint8_t  muestras = 0;
static temporizador_t tmp_seg = {0, 1000, 0};

static void celda_reiniciar(void){
    seg = 0;
    n_ok = 0;
    suma = 0;
    muestras = 0;
    arranque_tmp(&tmp_seg);
}

/* Devuelve: 0 = sigue acumulando, 1 = ventana lista, -1 = ventana sin datos suficientes */
static int8_t celda_tarea(int32_t *out, int32_t *disp){
    int32_t v;

    if(NAU7802_DataReady() && NAU7802_ReadRaw(&v)){
        suma += v;
        muestras++;
    }

    if(time_delay_ms(&tmp_seg) == 1){
        arranque_tmp(&tmp_seg);
        if(muestras > 0 && n_ok < N_SEG){
            prom[n_ok++] = suma / muestras;
        }
        suma = 0;
        muestras = 0;
        seg++;
    }

    if(seg < N_SEG) return 0;

    seg = 0;
    uint8_t n = n_ok;
    n_ok = 0;
    if(n < N_MIN_OK) return -1;

    for(uint8_t i = 1; i < n; i++){              /* orden por insercion */
        int32_t k = prom[i];
        int8_t j = (int8_t)i - 1;
        while(j >= 0 && prom[j] > k){
            prom[j + 1] = prom[j];
            j--;
        }
        prom[j + 1] = k;
    }

    *disp = prom[n - 1] - prom[0];

    long s = 0;                                  /* media recortada */
    for(uint8_t i = 1; i < n - 1; i++) s += prom[i];
    *out = (int32_t)(s / (n - 2));
    return 1;
}

/* ============================================================================
 *  Modo (pin MODE): CONFIG = puente UART para configurar el LoRa con AT
 * ========================================================================== */
static void config_modo(void){
    vaciar_buff_uart();

    if(MODE_GetValue() == HIGH){
        MODO_ACTUAL = CONFIG;
        led_set(LED_CONFIG);
        printf("MODO CONFIG\r\n");
    } else {
        MODO_ACTUAL = MEDIR;
        led_set(LED_MEDIR);
        celda_reiniciar();                       /* ventana nueva al volver a medir */
        printf("MODO MEDIR\r\n");
    }
}

/* ============================================================================
 *  Arma y envia una linea por LoRa
 * ========================================================================== */
static void enviar_linea(int32_t carga, int32_t disp){
    char msj[56];

    max31855_data_t d = {0};
    long temp_tc = MAX31855_Read(&d) ? (long)d.tc_x100 : FALLO_SENSOR;

    long b_temp = FALLO_SENSOR, b_hum = FALLO_SENSOR, b_pres = FALLO_SENSOR;
    if(bme_ok && BME280_ASK_DATA(&bme) == 0){
        b_temp = (long)bme.temperatura;                         /* 0.01 C   */
        b_hum  = ((long)bme.humedad * 100L) / 1024L;            /* 0.01 %   */
        b_pres = (long)bme.presion / 256L;                      /* Pa       */
    }

    uint32_t v = 0;
    long lluvia = LLUVIA_Read(&v) ? (long)(v % 99999UL) : FALLO_SENSOR;

    int len = snprintf(msj, sizeof(msj), "%+09ld,%+06ld,%+06ld,%05ld,%06ld,%05ld,%05ld\r\n",
                       (long)carga, temp_tc, b_temp, b_hum, b_pres, (long)disp, lluvia);
    if(len > 0 && len < (int)sizeof(msj)){
        send_uart2(msj, len);
        printf("TX: %s", msj);
        led_destello();
    }
}

/* ============================================================================
 *  main
 * ========================================================================== */
int main(void)
{
    SYSTEM_Initialize();
    MAX31855_Init();
    INT1_SetInterruptHandler(flag_sw_mode);
    TMR1_OverflowCallbackRegister(reloj);        /* LORA_INIT y los temporizadores lo usan */
    INTERRUPT_GlobalInterruptEnable();

    INDICADOR_SetHigh();                         /* LED fijo durante el arranque */
    printf("\r\nINICIO LISIMETRO\r\n");

    /* 1) LoRa: sacar del sleep (M1 con pull-down) y luego del modo AT */
    M1_SetHigh();
    int r_lora = LORA_INIT();                    /* 1 salio de AT, 0 no respondio AT, -1 no confirmo */
    bool lora_ok = (r_lora >= 0);
    printf("LORA: %s\r\n", lora_ok ? "OK" : "FALLO");

    /* 2) Celda de carga */
    bool nau_ok = NAU7802_Init();
    printf("NAU7802: %s\r\n", nau_ok ? "OK" : "FALLO");

    /* 3) Termopar y BME280: no bloquean el arranque, si fallan se envia 99999 */
    max31855_data_t t = {0};
    printf("TERMOPAR: %s\r\n", MAX31855_Read(&t) ? "OK" : "FALLO (se enviara 99999)");

    bme_ok = (BME280_INIT() == 0);
    printf("BME280: %s\r\n", bme_ok ? "OK" : "FALLO (se enviara 99999)");

    /* Se exige LoRa y celda. Si falta alguno, LED en parpadeo rapido y no transmite. */
    if(!(lora_ok && nau_ok)){
        printf("ARRANQUE CON ERRORES: no se transmite. Reinicia el PIC.\r\n");
        led_set(LED_ERROR);
        while(1){ led_tarea(); }
    }

    vaciar_buff_uart();
    printf("TODO OK\r\n");
    config_modo();                               /* define modo, LED y arranca la ventana */

    while(1)
    {
        led_tarea();

        if(flag_sw_val == 1){
            flag_sw_val = 0;
            arranque_tmp(&tmp_antirrebote);
        }
        if(time_delay_ms(&tmp_antirrebote) == 1) config_modo();

        switch(MODO_ACTUAL){

            case CONFIG:
                com_uart1_uart2();               /* puente UART1 <-> UART2 */
            break;

            case MEDIR:
            {
                int32_t carga = 0, disp = 0;
                int8_t r = celda_tarea(&carga, &disp);

                if(r == 1){
                    led_set(LED_MEDIR);
                    enviar_linea(carga, disp);
                } else if(r == -1){
                    printf("VENTANA SIN DATOS SUFICIENTES\r\n");
                    led_set(LED_ERROR);
                }
            }
            break;
        }
    }
}