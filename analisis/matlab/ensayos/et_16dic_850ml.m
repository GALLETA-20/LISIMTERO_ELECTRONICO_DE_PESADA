%% EVAPOTRANSPIRACION  Balance de agua del lisimetro de pesada
%  Calcula la evapotranspiracion (ET) de la planta a partir de los datos
%  exportados de MariaDB (tabla lecturas):
%
%     ET [mm] = ( R - D - (M_fin - M_ini) ) / (rho_w * A) * 1000
%
%  R: riego manual aplicado (kg), D: agua drenada medida por el balancin
%  (kg; 1 mL = 1 g), M: masa del conjunto balde-suelo-planta (kg),
%  A: area de la superficie del balde (m^2). No se mide lluvia.
%  Con D = 0,30 m: A = 0,0707 m^2, por lo que 1 mm de ET = 70,7 g de agua.
%
%  Salidas: ET del intervalo, ET acumulada, ET por hora y por dia (CSV y
%  graficas).
%  Requiere: leer_export_mariadb.m, ejes_hora.m

clear; close all; clc;
addpath(fullfile('..'));   % funciones auxiliares de analisis/matlab

%% ---------------- CONFIGURACION ----------------
% Uno o varios archivos exportados (DBeaver o cliente mariadb); si son
% varios se unen y se eliminan los id repetidos.
archivo     = fullfile('..', '..', '..', 'datos', 'ensayos', 'riego_16dic_850ml.csv');
D_balde     = 0.30;                      % diametro del balde (m)
A           = pi * (D_balde/2)^2;        % area (m^2)
fuente_masa = 'peso_g';                  % 'peso_g' (columna en gramos) o 'adc' (usa k de calibracion.mat)
desfase_h   = 0;                         % si la columna hora esta en UTC, usar -5 (hora de Lima)
max_vuelcos_trama = 2;                   % maximo fisico de vuelcos entre dos tramas (~10 s)
ml_por_vuelco = 1.54;                    % mL por vuelco (0,28 mm x 55 cm^2), si no existe ml_acum
prom_min    = 10;                        % promedio movil para la masa (min)
disp_max    = 5000;                      % cuentas: lecturas con mayor dispersion se descartan
                                         % (carga en movimiento: riego, manipulacion)

% Intervalo de analisis (hora local; la columna hora de MariaDB ya esta en
% hora de Lima, por eso desfase_h = 0)
t_ini = datenum('2026-12-16 13:36:30', 'yyyy-mm-dd HH:MM:SS');
t_fin = datenum('2026-12-16 21:27:00', 'yyyy-mm-dd HH:MM:SS');

% Riegos manuales dentro del intervalo: {fecha y hora aproximada, volumen en mL}
% Si no se conoce el volumen, poner NaN: se estima con el salto de masa.
riegos = { '2026-12-16 13:45:30', 297; '2026-12-16 13:54:00', 553 };   % total aplicado: 850 mL
% Ejemplo ensayo 16/12:  riegos = { '2026-12-16 HH:MM:00', 750 };

% Manipulaciones del operador (solo para marcarlas en las graficas):
% {inicio, fin, descripcion}
eventos = { '2026-12-16 19:56:00', '2026-12-16 20:34:00', 'Perturbaciones' };

busqueda_riego_min = 2;                 % se busca el salto real +/- estos minutos

%% ---------------- LECTURA ----------------
E = leer_export_mariadb(archivo);
t = E.t + desfase_h/24;
switch fuente_masa
    case 'peso_g'
        m_g = E.peso_g;
    case 'adc'
        C = load('calibracion.mat');
        m_g = (E.adc - C.N0) / C.k * 1000;
        fprintf('Masa calculada desde el ADC con k = %.0f cuentas/kg\n', C.k);
end
if isfield(E, 'ml_acum')
    dren_acum = E.ml_acum;
elseif isfield(E, 'vuelcos')
    dren_acum = E.vuelcos * ml_por_vuelco;
else
    dren_acum = zeros(size(t));
    warning('No hay columna ml_acum ni vuelcos: se asume drenaje nulo.');
end

w = t >= t_ini & t <= t_fin & ~isnan(m_g);
if isfield(E, 'dispersion')
    mov = E.dispersion > disp_max;
    fprintf('Lecturas descartadas por dispersion > %d cuentas (carga en movimiento): %d\n', disp_max, sum(mov & w));
    for j = find(mov & w)'
        fprintf('   %s  peso = %.1f g, dispersion = %d\n', datestr(t(j), 'dd/mm HH:MM:SS'), m_g(j), E.dispersion(j));
    end
    w = w & ~mov;
end
t = t(w); m_g = m_g(w); dren_acum = dren_acum(w);
campos_amb = {'temp_bme', 'humedad', 'temp_tc'};
for j = 1:numel(campos_amb)
    if isfield(E, campos_amb{j})
        tmp = E.(campos_amb{j}); AMB.(campos_amb{j}) = tmp(w);
    else
        AMB.(campos_amb{j}) = nan(size(t));
    end
end
dt_s = median(diff(t)) * 86400;
fprintf('Intervalo: %s a %s, %d registros, muestreo %.0f s\n', datestr(t(1)), datestr(t(end)), numel(t), dt_s);

% Drenaje: se suman solo incrementos positivos (el contador se reinicia
% cuando el sensor se apaga)
inc = [0; diff(dren_acum)];
inc(isnan(inc) | inc < 0) = 0;
% Saltos de mas de max_vuelcos_trama vuelcos en una sola trama (reinicio del
% contador del SEN0575) no son fisicos: se cuentan como un solo vuelco
anom = inc > max_vuelcos_trama * ml_por_vuelco + 0.01;
if any(anom)
    fprintf('Saltos anomalos del contador de drenaje: %d (%.1f mL descontados)\n', sum(anom), sum(inc(anom)) - sum(anom) * ml_por_vuelco);
    inc(anom) = ml_por_vuelco;
end
D_acum = cumsum(inc);                           % mL = g desde t_ini

n_mov = max(1, round(prom_min*60 / dt_s));

%% ---------------- RIEGOS ----------------
R_acum = zeros(size(t));
i_riegos = [];
fprintf('\nRiegos:\n');
if isempty(riegos)
    fprintf('  ninguno dentro del intervalo (R = 0)\n');
end
for j = 1:size(riegos,1)
    tr = datenum(riegos{j,1}, 'yyyy-mm-dd HH:MM:SS');
    cerca = find(abs(t - tr) <= busqueda_riego_min/1440);
    if isempty(cerca)
        warning('No hay datos cerca del riego %s', riegos{j,1});
        continue;
    end
    [~, im] = max(diff(m_g(cerca)));          % mayor subida de masa
    ir = cerca(im + 1);
    antes   = t >= t(ir) - 6/1440 & t < t(ir) - 1/1440;   % 1 a 6 min antes
    despues = t >  t(ir) + 1/1440 & t <= t(ir) + 6/1440;   % 1 a 6 min despues
    salto_g = median(m_g(despues)) - median(m_g(antes));
    fprintf('  masa antes (mediana) = %.1f g, despues = %.1f g\n', median(m_g(antes)), median(m_g(despues)));
    vol = riegos{j,2};
    if isnan(vol)
        vol = salto_g + (D_acum(find(despues, 1, 'last')) - D_acum(ir));
        origen = 'estimado con el salto de masa';
    else
        origen = 'dato';
    end
    R_acum(ir:end) = R_acum(ir:end) + vol;
    i_riegos(end+1) = ir;
    fprintf('  %s -> salto real a las %s: %+.0f g; R = %.0f mL (%s)\n', riegos{j,1}, ...
            datestr(t(ir), 'HH:MM:SS'), salto_g, vol, origen);
end

% Masa filtrada (mediana y promedio movil) por tramos, sin mezclar los
% datos de antes y despues de cada riego
cortes = [1; find(diff(R_acum) > 0) + 1; numel(t) + 1];
m_f = nan(size(m_g));
for j = 1:numel(cortes) - 1
    r = cortes(j):cortes(j+1) - 1;
    nv = max(1, min(n_mov, numel(r)));
    m_f(r) = movmean(movmedian(m_g(r), max(1, min(round(nv/2), numel(r)))), nv);
end

%% ---------------- BALANCE ----------------
% Masas inicial y final: promedio de los primeros/ultimos prom_min minutos
i0 = t <= t(1) + prom_min/1440;
i1 = t >= t(end) - prom_min/1440;
if ~isempty(i_riegos)
    i0 = i0 & t < t(min(i_riegos)) - 0.5/1440;
    i1 = i1 & t > t(max(i_riegos)) + 1/1440;
end
M_ini = mean(m_g(i0)); M_fin = mean(m_g(i1));
R_tot = R_acum(end); D_tot = D_acum(end) - mean(D_acum(i0));
ET_g  = R_tot - D_tot - (M_fin - M_ini);
ET_mm = ET_g / (1000 * A);

fprintf('\n=========== BALANCE DE AGUA ===========\n');
fprintf('Area del balde: %.4f m^2 (1 mm = %.1f g)\n', A, 1000*A);
fprintf('M_ini = %.1f g | M_fin = %.1f g | dM = %+.1f g\n', M_ini, M_fin, M_fin - M_ini);
fprintf('Riego R = %.1f g | Drenaje D = %.1f g\n', R_tot, D_tot);
fprintf('ET = %.1f g = %.2f mm en %.1f h\n', ET_g, ET_mm, (t(end)-t(1))*24);

% ET acumulada en el tiempo
ET_acum_mm = (m_f(1) - m_f + R_acum - D_acum) / (1000 * A);

% ET por hora y por dia
h_ini = ceil(t(1)*24) / 24; h_fin = floor(t(end)*24) / 24;
th = (h_ini:1/24:h_fin)';
ETh = interp1(t, ET_acum_mm, th);
ET_hora = diff(ETh);
T_hora = nan(size(ET_hora)); HR_hora = T_hora;
for j = 1:numel(ET_hora)
    q = t >= th(j) & t < th(j+1);
    T_hora(j) = mean(AMB.temp_bme(q)); HR_hora(j) = mean(AMB.humedad(q));
end
d_ini = ceil(t(1)); d_fin = floor(t(end));
td = (d_ini:1:d_fin)';
if numel(td) >= 2
    ETd = interp1(t, ET_acum_mm, td);
    ET_dia = diff(ETd);
    fprintf('\nET diaria (dias completos):\n');
    for j = 1:numel(ET_dia)
        fprintf('  %s: %.2f mm\n', datestr(td(j), 'dd/mm/yyyy'), ET_dia(j));
    end
else
    ET_dia = [];
end

fid = fopen('et_horaria.csv', 'w');
fprintf(fid, 'hora_inicio,ET_mm,T_bme_C,HR_pct\n');
for j = 1:numel(ET_hora)
    fprintf(fid, '%s,%.4f,%.2f,%.1f\n', datestr(th(j), 'yyyy-mm-dd HH:MM'), ET_hora(j), T_hora(j), HR_hora(j));
end
fclose(fid);
save('evapotranspiracion.mat', 'ET_g', 'ET_mm', 'M_ini', 'M_fin', 'R_tot', 'D_tot', 'A', 'ET_hora', 'th', 'ET_dia', 'td', '-mat');

%% ---------------- GRAFICAS ----------------
dia0 = floor(t(1)); x = (t - dia0) * 24; xh = (th(1:end-1) - dia0) * 24 + 0.5;
pasos = [0.5 1 2 3 4 6 12 24 48];
paso = pasos(find(pasos >= (x(end) - x(1)) / 8, 1));
if isempty(paso), paso = 96; end

f1 = figure('Name', 'Masa y drenaje', 'Color', 'w', 'Position', [50 50 1000 560]);
a1 = subplot(2,1,1); hold on; grid on; box on;
plot(x, m_g/1000, '.', 'Color', [0.7 0.7 0.7], 'MarkerSize', 4);
plot(x, m_f/1000, '-', 'Color', [0.10 0.45 0.80], 'LineWidth', 1.4);
ylabel('Masa (kg)'); title('Masa del lisímetro');
yl1 = get(a1, 'YLim');
for j = 1:size(eventos,1)
    xe = (datenum(eventos{j,1}, 'yyyy-mm-dd HH:MM:SS') - dia0)*24;
    xf = (datenum(eventos{j,2}, 'yyyy-mm-dd HH:MM:SS') - dia0)*24;
    patch([xe xf xf xe], [yl1(1) yl1(1) yl1(2) yl1(2)], [1 0.85 0.6], 'EdgeColor', 'none', 'FaceAlpha', 0.5);
    text(xf, yl1(2) - 0.08*diff(yl1), ['  ' eventos{j,3}], 'FontSize', 8);
end
for j = 1:size(riegos,1)
    xr = (datenum(riegos{j,1}, 'yyyy-mm-dd HH:MM:SS') - dia0)*24;
    plot([xr xr], yl1, 'g--', 'LineWidth', 1.2);
    text(xr, yl1(1) + 0.08*diff(yl1), '  Riego', 'Color', [0 0.5 0], 'FontSize', 8);
end
set(a1, 'YLim', yl1);
a2 = subplot(2,1,2); hold on; grid on; box on;
plot(x, D_acum, '-', 'Color', [0.85 0.2 0.2], 'LineWidth', 1.4);
plot(x, R_acum, '-', 'Color', [0.2 0.6 0.2], 'LineWidth', 1.4);
ylabel('Volumen acumulado (mL)'); xlabel('Fecha y hora');
legend({'Drenaje medido', 'Riego aplicado'}, 'Location', 'northwest');
set(a1, 'XLim', [x(1) x(end)]); set(a2, 'XLim', [x(1) x(end)]);
ejes_hora(a1, dia0, paso); ejes_hora(a2, dia0, paso);
print(f1, '-dpng', '-r200', 'fig_et_masa_drenaje.png');

f2 = figure('Name', 'ET', 'Color', 'w', 'Position', [80 80 1000 560]);
b1 = subplot(2,1,1); hold on; grid on; box on;
plot(x, ET_acum_mm, '-', 'Color', [0.10 0.45 0.80], 'LineWidth', 1.5);
ylabel('ET acumulada (mm)');
title(sprintf('Evapotranspiración: %.2f mm (%.0f g) en el intervalo', ET_mm, ET_g));
b2 = subplot(2,1,2); hold on; grid on; box on;
bar(xh, ET_hora, 0.9, 'FaceColor', [0.4 0.7 0.4]);
ylabel('ET horaria (mm/h)'); xlabel('Fecha y hora');
set(b1, 'XLim', [x(1) x(end)]); set(b2, 'XLim', [x(1) x(end)]);
ejes_hora(b1, dia0, paso); ejes_hora(b2, dia0, paso);
print(f2, '-dpng', '-r200', 'fig_et_acumulada.png');

f3 = figure('Name', 'ET y ambiente', 'Color', 'w', 'Position', [110 110 1000 420]);
subplot(1,2,1); hold on; grid on; box on;
plot(T_hora, ET_hora, 'o', 'Color', [0.85 0.2 0.2], 'MarkerFaceColor', [0.85 0.2 0.2]);
xlabel('T aire BME280 (°C)'); ylabel('ET horaria (mm/h)'); title('ET horaria frente a temperatura');
subplot(1,2,2); hold on; grid on; box on;
plot(HR_hora, ET_hora, 's', 'Color', [0.10 0.45 0.80], 'MarkerFaceColor', [0.10 0.45 0.80]);
xlabel('Humedad relativa (%)'); ylabel('ET horaria (mm/h)'); title('ET horaria frente a humedad');
print(f3, '-dpng', '-r200', 'fig_et_ambiente.png');
