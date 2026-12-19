#ifndef LORA_UART_H
#define	LORA_UART_H

void vaciar_buff_uart(void);
void com_uart1_uart2(void);
void send_uart2(char *MSJ_SENSORS, int largo_msj);

/* Saca al LoRa del modo AT.
   Devuelve:  1 = salió de AT (confirmó "Exit")
              0 = no respondió AT (se asume que ya está en transmisión o dormido)
             -1 = respondió AT pero no confirmó "Exit" */
int LORA_INIT(void);

#endif	/* LORA_UART_H */