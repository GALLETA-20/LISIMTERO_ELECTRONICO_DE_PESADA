// reg_datos_v3.c - cada linea que llega por LoRa se guarda en MariaDB al instante
//
// Compilar:
//   gcc -c LR03.c -o LR03.o
//   objcopy --redefine-sym main=lr03_main LR03.o
//   gcc -Wall reg_datos_v3.c LR03.o -o reg_datos_v3 -lgpiod $(mariadb_config --cflags --libs)
//
// Ejecutar:  sudo LISI_PASS='tu_clave' ./reg_datos_v3 [/dev/ttyS2] [datos_celda.txt]

#include <stdio.h>
#include <stdlib.h>
#include <stdbool.h>
#include <string.h>
#include <unistd.h>
#include <poll.h>
#include <signal.h>
#include <time.h>
#include <gpiod.h>
#include <mysql.h>

#define GPIO_CHIP    "gpiochip0"
#define GPIO_LINEA   260
#define UART_DEF     "/dev/ttyS2"
#define ARCHIVO_DEF  "datos_celda.txt"
#define ARCHIVO_CERO "cero.txt"

#define DB_HOST "localhost"
#define DB_USER "lisi"
#define DB_NAME "lisimetro"

#define CUENTAS_POR_G 42.30
#define CERO_DEF      213370.0
#define FALLO         99999L

int uart_init(const char *ruta);

static volatile sig_atomic_t salir = 0;
static void on_signal(int s){ (void)s; salir = 1; }

static double cero = CERO_DEF;
static MYSQL *db = NULL;

static void cargar_cero(void){
    double c; long long t;
    FILE *f = fopen(ARCHIVO_CERO, "r");
    if(f){ if(fscanf(f, "%lf %lld", &c, &t) == 2) cero = c; fclose(f); }
    printf("CERO: %.1f cuentas\n", cero);
}

static bool db_conectar(void){
    const char *pass = getenv("LISI_PASS");
    if(db) mysql_close(db);
    db = mysql_init(NULL);
    if(!db) return false;
    unsigned int to = 5;
    mysql_options(db, MYSQL_OPT_CONNECT_TIMEOUT, &to);
    if(!mysql_real_connect(db, DB_HOST, DB_USER, pass ? pass : "", DB_NAME, 0, NULL, 0)){
        fprintf(stderr, "MariaDB: %s\n", mysql_error(db));
        return false;
    }
    mysql_set_character_set(db, "utf8mb4");
    return true;
}

/* campo -> texto SQL: NULL si el sensor reporto fallo */
static void campo(char *out, size_t n, long v, double div, const char *fmt){
    if(v == FALLO) snprintf(out, n, "NULL");
    else           snprintf(out, n, fmt, v / div);
}

/* celda,termopar,tBME,humedad,presion[,dispersion[,lluvia]] ; celda = signo + 8 digitos */
static bool procesar(const char *s, time_t t){
    long v[7]; int n = 0;
    const char *p = s;
    if((*p != '+' && *p != '-') || strspn(p + 1, "0123456789") != 8) return false;
    for(;;){
        char *fin;
        if(n == 7 || *p == '\0') return false;
        v[n] = strtol(p, &fin, 10);
        if(fin == p) return false;
        n++;
        if(*fin == '\0') break;
        if(*fin != ',') return false;
        p = fin + 1;
    }
    if(n < 5) return false;

    double g = (v[0] - cero) / CUENTAS_POR_G;
    char hora[32], tc[16], tb[16], hu[16], pr[16], di[16], ll[16];
    struct tm tm; localtime_r(&t, &tm);
    strftime(hora, sizeof hora, "%Y-%m-%d %H:%M:%S", &tm);
    campo(tc, sizeof tc, v[1], 100.0, "%.2f");
    campo(tb, sizeof tb, v[2], 100.0, "%.2f");
    campo(hu, sizeof hu, v[3], 100.0, "%.2f");
    campo(pr, sizeof pr, v[4], 100.0, "%.2f");   /* Pa -> hPa */
    if(n > 5) snprintf(di, sizeof di, "%ld", v[5]); else snprintf(di, sizeof di, "NULL");
    if(n > 6 && v[6] != FALLO) snprintf(ll, sizeof ll, "%ld", v[6]); else snprintf(ll, sizeof ll, "NULL");

    char q[400];
    snprintf(q, sizeof q,
        "INSERT INTO lecturas (hora,peso_g,temp_tc,temp_bme,humedad,presion_hpa,adc,dispersion,vuelcos)"
        " VALUES ('%s',%.1f,%s,%s,%s,%s,%ld,%s,%s)", hora, g, tc, tb, hu, pr, v[0], di, ll);

    if(!db || mysql_ping(db) != 0) db_conectar();   /* reconecta si se cayo */
    if(db && mysql_query(db, q) == 0)
        printf(">>> %s  %.1f g  tc=%s bme=%s hum=%s pres=%s  [guardado]\n", hora, g, tc, tb, hu, pr);
    else
        fprintf(stderr, "NO GUARDADO (%s): %s\n", db ? mysql_error(db) : "sin conexion", s);
    return true;
}

static void guardar_linea(FILE *f, const char *linea){
    time_t t = time(NULL);
    char hora[32]; struct tm tm; localtime_r(&t, &tm);
    strftime(hora, sizeof hora, "%Y-%m-%d %H:%M:%S", &tm);
    fprintf(f, "%s,%s\n", hora, linea); fflush(f);          /* respaldo crudo */
    if(!procesar(linea, t)) fprintf(stderr, "linea descartada: %s\n", linea);
}

int main(int argc, char *argv[]){
    const char *ruta    = (argc > 1) ? argv[1] : UART_DEF;
    const char *archivo = (argc > 2) ? argv[2] : ARCHIVO_DEF;

    signal(SIGINT, on_signal); signal(SIGTERM, on_signal);
    setvbuf(stdout, NULL, _IOLBF, 0);
    cargar_cero();

    if(!db_conectar()) fprintf(stderr, "Sigo sin base de datos: reintentara en cada linea.\n");
    else printf("MariaDB conectada\n");

    FILE *f = fopen(archivo, "a");
    if(!f){ perror("fopen"); return 1; }

    struct gpiod_chip *chip = gpiod_chip_open_by_name(GPIO_CHIP);
    if(!chip){ perror("gpiod_chip_open_by_name"); fclose(f); return 1; }
    struct gpiod_line *line = gpiod_chip_get_line(chip, GPIO_LINEA);
    if(!line){ perror("gpiod_chip_get_line"); gpiod_chip_close(chip); fclose(f); return 1; }
    if(gpiod_line_request_output(line, "main_lora", 1) < 0){
        perror("gpiod_line_request_output"); gpiod_chip_close(chip); fclose(f); return 1;
    }
    printf("GPIO %d en ALTO\n", GPIO_LINEA);
    usleep(500000);

    int fd = uart_init(ruta);
    if(fd < 0){ gpiod_line_release(line); gpiod_chip_close(chip); fclose(f); return 1; }
    printf("REGISTRANDO %s -> MariaDB (%s) y %s  (Ctrl+C para salir)\n", ruta, DB_NAME, archivo);

    struct pollfd pfd = { .fd = fd, .events = POLLIN };
    char linea[128]; size_t n = 0;

    while(!salir){
        int r = poll(&pfd, 1, 1000);
        if(r < 0){ if(salir) break; perror("poll"); break; }
        if(r == 0) continue;
        if(pfd.revents & (POLLERR | POLLHUP | POLLNVAL)){
            fprintf(stderr, "ERROR EN EL DISPOSITIVO O DESCONECTADO\n"); break;
        }
        if(pfd.revents & POLLIN){
            char buf[64];
            ssize_t k = read(fd, buf, sizeof buf);
            if(k < 0){ perror("read"); break; }
            for(ssize_t i = 0; i < k; i++){
                char c = buf[i];
                if(c == '\n'){
                    if(n > 0){ linea[n] = '\0'; guardar_linea(f, linea); n = 0; }
                } else if(c != '\r'){
                    if(n < sizeof linea - 1) linea[n++] = c;
                }
            }
        }
    }
    close(fd);
    gpiod_line_release(line); gpiod_chip_close(chip);
    if(db) mysql_close(db);
    fclose(f);
    printf("\nCerrado.\n");
    return 0;
}
