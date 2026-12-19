#ifndef LLUVIA_H
#define LLUVIA_H
#include <stdint.h>
#include <stdbool.h>

/* DFRobot SEN0575 en I2C1 (switch en I2C) */
bool LLUVIA_Read(uint32_t *basculas); /* vuelcos desde que se encendio; 1 vuelco = 0.28 mm */

#endif