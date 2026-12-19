%% DERIVA_CERO  Deriva de cero de la celda de carga del lisimetro
%  Analiza el registro nocturno datos_celda_cp.txt (carga permanente, sin
%  masas de prueba ni riego):
%    - descarta tramas corruptas y detecta eventos (saltos bruscos)
%    - calcula media, desviacion estandar, pico a pico y tendencia lineal
%      en la ventana nocturna (deriva de cero)
%    - convierte a gramos con k de calibracion.mat y a mm de lamina de agua
%    - relaciona la lectura con la temperatura de la celda (termopar)
%
%  Ejecutar antes calibracion_histeresis.m (genera calibracion.mat).
%  Requiere: leer_lisimetro.m, ejes_hora.m

clear; close all; clc;

%% ---------------- CONFIGURACION ----------------
archivo      = fullfile('..', '..', 'datos', 'deriva_cero', 'deriva_cero.txt');
umbral_evento = 5000;                       % cuentas: salto que se considera evento
t_ini = datenum('2026-12-13 20:26:00', 'yyyy-mm-dd HH:MM:SS');   % ventana nocturna
t_fin = datenum('2026-12-14 06:00:00', 'yyyy-mm-dd HH:MM:SS');
t_dia_fin_margen_min = 1;                   % minutos antes del primer evento que cierran el tramo diurno
ventana_movil_min = 10;                     % promedio movil para la grafica (min)
D_balde = 0.30;                             % diametro del balde (m)
A = pi * (D_balde/2)^2;                     % area de evaporacion (m^2)

if exist('calibracion.mat', 'file') == 2
    C = load('calibracion.mat');
    k = C.k;
    fprintf('k = %.0f cuentas/kg (de calibracion.mat)\n', k);
else
    k = 42305;
    warning('No se encontro calibracion.mat; se usa k = %.0f cuentas/kg', k);
end
g_cuenta = 1000 / k;

%% ---------------- LECTURA Y EVENTOS ----------------
D = leer_lisimetro(archivo);
dt_s = diff(D.t) * 86400;
fprintf('Periodo de muestreo mediano: %.1f s; huecos > 60 s: %d\n', median(dt_s), sum(dt_s > 60));

i_ev = find(abs(diff(D.adc)) > umbral_evento) + 1;
fprintf('\nEventos detectados (saltos > %d cuentas):\n', umbral_evento);
for j = 1:numel(i_ev)
    fprintf('  %s : %+d cuentas (%+.0f g), T = %.2f -> %.2f °C\n', datestr(D.t(i_ev(j)), 'dd/mm HH:MM:SS'), ...
            D.adc(i_ev(j)) - D.adc(i_ev(j)-1), (D.adc(i_ev(j)) - D.adc(i_ev(j)-1))*g_cuenta, ...
            D.Ttc(i_ev(j)-1), D.Ttc(i_ev(j)));
end

%% ---------------- VENTANA NOCTURNA ----------------
w = D.t >= t_ini & D.t < t_fin;
tw = D.t(w); Nw = D.adc(w); Tw = D.Ttc(w);
hw = (tw - tw(1)) * 24;                         % horas desde el inicio
N_ref = mean(Nw);
dm = (Nw - N_ref) * g_cuenta;                   % desviacion en gramos
p  = polyfit(hw, dm, 1);                        % g/h
pT = polyfit(Tw, dm, 1);                        % g/°C
r_T = corrcoef(Tw, dm); r_T = r_T(1,2);
dur_h = hw(end);
deriva_total = p(1) * dur_h;
n_mov = max(1, round(ventana_movil_min*60 / median(dt_s)));
dm_mov = movmean(dm, n_mov);

fprintf('\n=========== DERIVA DE CERO (ventana nocturna) ===========\n');
fprintf('Ventana: %s a %s (%.2f h, %d muestras)\n', datestr(tw(1)), datestr(tw(end)), dur_h, numel(tw));
fprintf('Media: %.0f cuentas | desv. est.: %.1f cuentas = %.2f g\n', N_ref, std(Nw), std(dm));
fprintf('Pico a pico: %.0f cuentas = %.1f g | p-p del promedio movil de %d min: %.1f g\n', ...
        max(Nw)-min(Nw), (max(Nw)-min(Nw))*g_cuenta, ventana_movil_min, max(dm_mov)-min(dm_mov));
fprintf('Tendencia: %+.3f g/h -> %+.2f g en %.1f h (%+.4f mm de lamina, A = %.4f m^2)\n', ...
        p(1), deriva_total, dur_h, deriva_total/(1000*A), A);
fprintf('Temperatura del termopar: %.2f a %.2f °C | pendiente %+.2f g/°C, r = %.2f\n', ...
        min(Tw), max(Tw), pT(1), r_T);
fprintf('Resolucion equivalente (1 desv. est.): %.3f mm de lamina\n', std(dm)/(1000*A));

% Tramo diurno (desde el fin de la ventana hasta antes del primer evento)
if ~isempty(i_ev)
    t_lim = D.t(i_ev(1)) - t_dia_fin_margen_min/1440;
else
    t_lim = D.t(end);
end
d = D.t >= t_fin & D.t < t_lim;
if sum(d) > 10
    hd = (D.t(d) - D.t(find(d,1))) * 24;
    dmd = (D.adc(d) - N_ref) * g_cuenta;
    pd = polyfit(hd, dmd, 1);
    pdT = polyfit(D.Ttc(d), dmd, 1);
    rd = corrcoef(D.Ttc(d), dmd); rd = rd(1,2);
    fprintf('\nTramo diurno %s a %s: tendencia %+.2f g/h, %+.2f g/°C (r = %.2f), T %.2f a %.2f °C\n', ...
            datestr(D.t(find(d,1)), 'HH:MM'), datestr(t_lim, 'HH:MM'), pd(1), pdT(1), rd, min(D.Ttc(d)), max(D.Ttc(d)));
    fprintf('  (si la planta estaba en el balde, este tramo incluye evapotranspiracion real)\n');
else
    pd = [NaN NaN]; pdT = [NaN NaN]; rd = NaN;
end

save('deriva_cero.mat', 'N_ref', 'p', 'pT', 'r_T', 'dur_h', 'deriva_total', 'dm', 'pd', 'pdT', 'rd', 'A', 'k', '-mat');

%% ---------------- GRAFICAS ----------------
dia0 = floor(D.t(1));
x  = (D.t - dia0) * 24;
xw = (tw - dia0) * 24;

% Figura 1: registro completo
f1 = figure('Name', 'Registro completo', 'Color', 'w', 'Position', [50 50 1000 560]);
a1 = subplot(3,1,[1 2]); hold on; grid on; box on;
yl = [min(D.adc) max(D.adc)]/1000 + [-2 2];
fill([xw(1) xw(end) xw(end) xw(1)], [yl(1) yl(1) yl(2) yl(2)], [0.88 0.93 1.0], 'EdgeColor', 'none');
plot(x, D.adc/1000, '.', 'Color', [0.10 0.45 0.80], 'MarkerSize', 4);
for j = 1:numel(i_ev)
    plot(x(i_ev(j))*[1 1], yl, 'r--');
    text(x(i_ev(j)), yl(2) - 1, ['  ' datestr(D.t(i_ev(j)), 'HH:MM')], 'Color', 'r', 'FontSize', 8);
end
ylim(yl); ylabel('Código ADC (\times10^3 cuentas)');
title('Registro de cero: zona azul = ventana nocturna analizada; líneas rojas = eventos');
a2 = subplot(3,1,3); hold on; grid on; box on;
plot(x, D.Ttc, '-', 'Color', [0.85 0.2 0.2]);
ylabel('T termopar (°C)'); xlabel('Fecha y hora');
xl = [min(x) max(x)]; set(a1, 'XLim', xl); set(a2, 'XLim', xl);
ejes_hora(a1, dia0, 2); ejes_hora(a2, dia0, 2);
print(f1, '-dpng', '-r200', 'fig_cero_registro.png');

% Figura 2: deriva en la ventana nocturna
f2 = figure('Name', 'Deriva de cero', 'Color', 'w', 'Position', [80 80 1000 520]);
b1 = subplot(3,1,[1 2]); hold on; grid on; box on;
plot(xw, dm, '.', 'Color', [0.7 0.7 0.7], 'MarkerSize', 5);
plot(xw, dm_mov, '-', 'Color', [0.10 0.45 0.80], 'LineWidth', 1.5);
plot(xw, polyval(p, hw), 'k--', 'LineWidth', 1.2);
ylabel('Desviación respecto a la media (g)');
legend({'Lecturas', sprintf('Promedio móvil %d min', ventana_movil_min), ...
        sprintf('Tendencia %+.3f g/h', p(1))}, 'Location', 'southwest');
title(sprintf('Deriva de cero nocturna: \\sigma = %.2f g, deriva = %+.2f g en %.1f h', std(dm), deriva_total, dur_h));
b2 = subplot(3,1,3); hold on; grid on; box on;
plot(xw, Tw, '-', 'Color', [0.85 0.2 0.2]);
ylabel('T termopar (°C)'); xlabel('Fecha y hora');
set(b1, 'XLim', [xw(1) xw(end)]); set(b2, 'XLim', [xw(1) xw(end)]);
ejes_hora(b1, dia0, 1); ejes_hora(b2, dia0, 1);
print(f2, '-dpng', '-r200', 'fig_cero_deriva.png');

% Figura 3: lectura frente a temperatura e histograma
f3 = figure('Name', 'Temperatura e histograma', 'Color', 'w', 'Position', [110 110 1000 420]);
subplot(1,2,1); hold on; grid on; box on;
plot(Tw, dm, '.', 'Color', [0.10 0.45 0.80], 'MarkerSize', 5);
TT = linspace(min(Tw), max(Tw), 10);
plot(TT, polyval(pT, TT), 'k-', 'LineWidth', 1.2);
leg = {sprintf('Noche: %+.2f g/°C (r = %.2f)', pT(1), r_T), 'Ajuste noche'};
if sum(d) > 10
    plot(D.Ttc(d), dmd, '.', 'Color', [0.9 0.6 0.0], 'MarkerSize', 5);
    TT2 = linspace(min(D.Ttc(d)), max(D.Ttc(d)), 10);
    plot(TT2, polyval(pdT, TT2), '-', 'Color', [0.6 0.3 0.0], 'LineWidth', 1.2);
    leg = [leg, {sprintf('Mañana: %+.2f g/°C (r = %.2f)', pdT(1), rd), 'Ajuste mañana'}];
end
xlabel('T termopar (°C)'); ylabel('Desviación (g)');
legend(leg, 'Location', 'southwest');
title('Lectura de cero frente a la temperatura de la celda');
subplot(1,2,2); hold on; grid on; box on;
[cnt, cen] = hist(dm, 30);
bar(cen, cnt, 1, 'FaceColor', [0.55 0.7 0.9]);
xg = linspace(min(dm), max(dm), 100);
plot(xg, numel(dm)*(cen(2)-cen(1)) * exp(-(xg - mean(dm)).^2/(2*var(dm)))/(std(dm)*sqrt(2*pi)), 'r-', 'LineWidth', 1.2);
xlabel('Desviación (g)'); ylabel('Número de muestras');
title(sprintf('Distribución nocturna (\\sigma = %.2f g)', std(dm)));
print(f3, '-dpng', '-r200', 'fig_cero_temperatura.png');
