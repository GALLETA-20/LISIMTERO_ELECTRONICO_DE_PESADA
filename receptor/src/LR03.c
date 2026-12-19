#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <termios.h>
#include <poll.h>


// FUNCIONES
int uart_init(const char *ruta);
int SEND_COM(int fd);
int MOD_CONSOLE(char *AT_CONSOLE, size_t str_size);
int RECE_DATA(int fd);

// VARIABLES
#define LIMPIO 0
#define PROMPT 1
#define MENSAJE 2
int estado = LIMPIO;

int main(int argc, char *argv[]){

    const char *ruta = "/dev/ttyS5";
    if(argc > 1) ruta = argv[1];

    int fd = uart_init(ruta);

    // UART INIT ABRE EL DESCRIPTOR Y CONFIGURA EL ARCHIVO UART
    if(fd < 0)
        return -1;

    // P1: ENTRADA DE COMANDO AT DE LA TEMRINAL
	printf("CONSOLA DE COMANDO AT\n");
    
    struct pollfd fds[2];
    fds[0].fd = STDIN_FILENO;   fds[0].events = POLLIN;
    fds[1].fd = fd;             fds[1].events = POLLIN;

    while(1){

        if(estado == LIMPIO){
            printf("[USUARIO] > ");
            fflush(stdout);
            estado = PROMPT;
        }

        int r = poll(fds, 2, -1);
        if(r < 0){
            perror("Poll");
            break;
        }

        if(fds[1].revents & POLLIN){
            if(RECE_DATA(fd) < 0) break;
        }

        if(fds[1].revents & (POLLERR | POLLHUP | POLLNVAL))
        {
            fprintf(stderr, "ERROR EN EL DISPOSITIVO O DESCONECTADO \n");
            break;
        }

        if(fds[0].revents & POLLIN){
            int v = SEND_COM(fd);
            if(v < 0) break;
            if(v == 1) continue;
        }
    }

    close(fd);

    // P2: INICIALIZACIÓN DEL 

    printf("\n");
	return 0;
}


int uart_init(const char *ruta){
    int fd = open(ruta, O_RDWR | O_NOCTTY);
    
    if(fd < 0) {
        perror("OPEN");
        return -1;
    }

    struct termios tty;
    if((tcgetattr(fd, &tty)) < 0){
       perror("ERROR AL COPIAR CONFIGURACION");
       close(fd);
       return -1;
    }

    cfmakeraw(&tty);

    cfsetispeed(&tty, B9600);
    cfsetospeed(&tty, B9600);

    tty.c_cflag |= (CLOCAL | CREAD);
    tty.c_cflag &= ~(PARENB | CSTOPB);

    tty.c_cc[VMIN] = 0;
    tty.c_cc[VTIME] = 5;

    if((tcsetattr(fd, TCSANOW, &tty)) < 0){
        perror("ERROR AL APLICAR CONFIGURACION");
        close(fd);
        return -1;
    }

    
    return fd;
}


int SEND_COM(int fd){
    char AT_CONSOLE[100];
    
    estado = LIMPIO;
    
    if((fgets(AT_CONSOLE, sizeof(AT_CONSOLE), stdin)) == NULL){
        fprintf(stderr, "E21: ALGO FALLÓ INESPERADAENTE\n");
        return -1;
    }
    

    if(AT_CONSOLE[0] == '\n'){
        fprintf(stderr, "E22: CADENA DE TEXTO VACÍA\n");
        return 1;
    } 
    
    if(MOD_CONSOLE(AT_CONSOLE, sizeof(AT_CONSOLE)) < 0){
        fprintf(stderr, "EP23: ALGO FALLÓ AL MODIFICAR CADENA DE TXT\n");
        return -1;
    }

    int tam = strlen(AT_CONSOLE);

    if((write(fd, AT_CONSOLE, tam)) < tam){
        perror("WRITE");
        return -1;
    }

    tcdrain(fd);
    return 0;
}


int MOD_CONSOLE(char *AT_CONSOLE, size_t str_size){
    size_t texto = strcspn(AT_CONSOLE, "\n");

    if(str_size <= (texto + 2)) return -1;

    AT_CONSOLE[texto] = '\r';
    AT_CONSOLE[texto + 1] = '\n';
    AT_CONSOLE[texto + 2] = '\00';

    return 0;
}




int RECE_DATA(int fd)
{
    char buff[256];

        ssize_t n = read(fd, buff, sizeof(buff));

        if(n > 0){
            for(ssize_t i = 0; i < n; i++){
                if(buff[i] == '\r') continue;

                if(estado == PROMPT){
                    putchar('\n');
                    estado = LIMPIO;
                }
                
                if(estado == LIMPIO){
                    printf("[LORA 1] > ");
                    estado = MENSAJE;
                }
                
                putchar(buff[i]);
                
                if(buff[i] == '\n') estado = LIMPIO;
            }
            
            fflush(stdout);
        }
        
        else if (n < 0){
            perror("ERROR RECE DATA");
            return -1;
        }
    return 0;
}

