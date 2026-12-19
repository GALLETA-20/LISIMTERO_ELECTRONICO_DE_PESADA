#include "mcc_generated_files/system/system.h"
#include "LLUVIA.h"

#define LLUVIA_ADDR     0x1D
#define REG_RAW_DATA    0x14      /* uint32, byte bajo primero */

static bool esperar_i2c(void) {
    uint16_t t = 20000; /* ~200 ms, sin bloquear para siempre */
    while (I2C1_IsBusy()) {
        if (--t == 0) return false;
        __delay_us(10);
    }
    return I2C1_ErrorGet() == I2C_ERROR_NONE;
}

bool LLUVIA_Read(uint32_t *basculas) {
    uint8_t reg = REG_RAW_DATA;
    uint8_t b[4];

    if (!I2C1_Write(LLUVIA_ADDR, &reg, 1) || !esperar_i2c()) return false;
    if (!I2C1_Read(LLUVIA_ADDR, b, 4) || !esperar_i2c()) return false;

    *basculas = (uint32_t) b[0] | ((uint32_t) b[1] << 8) |
            ((uint32_t) b[2] << 16) | ((uint32_t) b[3] << 24);
    return true;
}