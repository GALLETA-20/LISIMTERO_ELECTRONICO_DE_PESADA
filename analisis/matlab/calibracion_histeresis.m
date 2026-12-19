%% CALIBRACION_HISTERESIS  Caracterizacion de la celda de carga del lisimetro
%  Analiza la prueba de carga y descarga registrada en pesos.txt:
%    - separa los tramos de carga constante (mesetas)
%    - calcula la sensibilidad k (cuentas/kg) con la pesa de 6 kg
%    - ajusta la recta codigo-masa por minimos cuadrados
%    - evalua histeresis (descarga - carga), repetibilidad y retorno a cero
%    - muestra la relacion entre el codigo del ADC, la masa y la temperatura
%  Guarda k y el cero en calibracion.mat para usarlos en deriva_cero.m y
%  evapotranspiracion.m.
%
%  Secuencia de la prueba (14/12/2026):
%    cero -> pesa 6 kg -> (se retira la pesa) B1 625 mL -> +B2 625 mL ->
%    +B3 1,5 L -> +B4 3,03 L -> +B5 3,03 L -> +pesa 6 kg ->
%    se retira en orden inverso hasta volver a cero.
%
%  Requiere: leer_lisimetro.m y detectar_mesetas.m en la misma carpeta.

clear; close all; clc;

%% ---------------- CONFIGURACION ----------------
archivo      = fullfile('..', '..', 'datos', 'calibracion', 'pesos_calibracion.txt');
umbral_salto = 8000;     % cuentas: salto que indica un cambio de carga
n_min        = 5;        % muestras minimas por meseta
descartar    = 1;        % muestras de transitorio descartadas por meseta
cap_celda    = 100;      % capacidad nominal de la celda (kg)

% Masas de referencia (kg). Los valores de las botellas son NOMINALES
% (volumen de agua). Si se pesaron en una balanza, reemplazar aqui por la
% masa real (agua + envase + tapa).
m_pesa = 6.000;
m_B = [0.625 0.625 1.500 3.030 3.030];     % B1..B5

% Masa acumulada esperada en cada meseta, en el orden de la prueba
m_seq = [0, m_pesa, ...                                   % cero, pesa sola
         cumsum(m_B), sum(m_B) + m_pesa, ...              % carga
         sum(m_B), sum(m_B(1:4)), sum(m_B(1:3)), ...      % descarga
         sum(m_B(1:2)), m_B(1), 0];
etiq  = {'Cero','Pesa 6 kg','B1','+B2','+B3','+B4','+B5','+Pesa', ...
         '-Pesa','-B5','-B4','-B3','-B2','-B1 (cero)'};
i_sub = [1 3 4 5 6 7 8];        % rama de carga (sin la pesa sola)
i_baj = [8 9 10 11 12 13 14];   % rama de descarga

metodo_k = 'pesa';   % 'pesa' (recomendado) o 'ajuste' (recta con masas nominales)

% Puntos excluidos del valor maximo de histeresis. En la descarga, el
% retiro de 8,81 -> 5,78 kg pesa lo mismo que la PRIMERA botella de 3,03 L
% (B4) y no la ultima (B5): se retiro en otro orden y la meseta de 5,78 kg
% de bajada no contiene las mismas botellas que la de subida.
% Dejar vacio ([]) para no excluir ninguno.
m_excluir_hist = 5.78;

%% ---------------- LECTURA Y MESETAS ----------------
D = leer_lisimetro(archivo);
M = detectar_mesetas(D.adc, umbral_salto, n_min, descartar);
nm = size(M,1);
fprintf('Mesetas detectadas: %d (esperadas: %d)\n', nm, numel(m_seq));
if nm ~= numel(m_seq)
    error(['El numero de mesetas no coincide con la secuencia de masas. ', ...
           'Revise umbral_salto, n_min o la secuencia m_seq.']);
end

N = zeros(nm,1); sN = N; nN = N; T = N; Tb = N; t0 = N; t1 = N;
for j = 1:nm
    r = M(j,1):M(j,2);
    N(j)  = mean(D.adc(r));
    sN(j) = std(D.adc(r));
    nN(j) = numel(r);
    T(j)  = mean(D.Ttc(r));
    Tb(j) = mean(D.Tbme(r));
    t0(j) = D.t(r(1)); t1(j) = D.t(r(end));
end
m_seq = m_seq(:);

%% ---------------- SENSIBILIDAD ----------------
% 1) Con la pesa de 6 kg: tres transiciones puras de la pesa
dP = [N(2) - N(1);     % pesa colocada sobre el cero
      N(8) - N(7);     % pesa colocada sobre 8,81 kg
      N(8) - N(9)];    % pesa retirada desde 14,81 kg
k_pesa  = mean(dP) / m_pesa;
uk_pesa = std(dP) / m_pesa / sqrt(numel(dP));

% 2) Recta por minimos cuadrados con las masas nominales
p_ls  = polyfit(m_seq, N, 1);
k_ls  = p_ls(1);  N0_ls = p_ls(2);
res_ls = N - polyval(p_ls, m_seq);
R2 = 1 - sum(res_ls.^2) / sum((N - mean(N)).^2);

if strcmp(metodo_k, 'pesa')
    k  = k_pesa;
    N0 = mean(N([1 14]));
else
    k  = k_ls;
    N0 = N0_ls;
end
g_por_cuenta = 1000 / k;

% Masa de cada botella estimada con k de la pesa
mB_est = zeros(5,1);
mB_est(1) = (N(3) - N(1)) / k_pesa;            % B1 respecto del cero
mB_est(2) = (N(4) - N(3)) / k_pesa;
mB_est(3) = (N(5) - N(4)) / k_pesa;
mB_est(4) = (N(6) - N(5)) / k_pesa;
mB_est(5) = (N(7) - N(6)) / k_pesa;

%% ---------------- HISTERESIS, REPETIBILIDAD, CERO ----------------
m_comun = m_seq(i_sub(1:end-1));            % 0 ... 8,81 kg
N_sub = N(i_sub(1:end-1));
N_baj = flipud(N(i_baj(2:end)));            % mismas masas, en descarga
hist_g = (N_baj - N_sub) * g_por_cuenta;    % descarga - carga (g)
FS = max(m_seq);
hist_max_todo = max(abs(hist_g));
usar = true(size(hist_g));
for j = 1:numel(m_excluir_hist)
    usar = usar & abs(m_comun - m_excluir_hist(j)) > 1e-6;
end
hist_max = max(abs(hist_g(usar)));
dT_hist = flipud(T(i_baj(2:end))) - T(i_sub(1:end-1));   % T descarga - T carga
p_hT = polyfit(dT_hist(usar), hist_g(usar), 1);

rep_g = sN * g_por_cuenta;                  % desviacion estandar por meseta (g)
rep_pool = sqrt(sum((nN - 1) .* rep_g.^2) / sum(nN - 1));
rep_pesa = std(dP) / k_pesa * 1000;         % 3 aplicaciones de la pesa (g)
lin_pesa = (dP(2) - dP(1)) / k_pesa * 1000; % misma pesa a 0 y a 8,81 kg (g)

cero_ret = (N(14) - N(1)) * g_por_cuenta;   % retorno a cero (g)
dT_cero  = T(14) - T(1);

%% ---------------- RESULTADOS EN CONSOLA ----------------
fprintf('\n=========== CALIBRACION DE LA CELDA ===========\n');
fprintf('%-12s %9s %11s %8s %7s %8s %8s\n', 'Meseta', 'm (kg)', 'N medio', 'sN', 'n', 'T_tc', 'T_bme');
for j = 1:nm
    fprintf('%-12s %9.3f %11.0f %8.0f %7d %8.2f %8.2f\n', etiq{j}, m_seq(j), N(j), sN(j), nN(j), T(j), Tb(j));
end
fprintf('\nk con la pesa de 6 kg     : %.0f cuentas/kg (u = %.0f) -> %.4f g/cuenta\n', k_pesa, uk_pesa, 1000/k_pesa);
fprintf('  incrementos de la pesa  : %.0f / %.0f / %.0f cuentas\n', dP);
fprintf('k por ajuste (nominales)  : %.0f cuentas/kg, N0 = %.0f, R^2 = %.6f\n', k_ls, N0_ls, R2);
fprintf('k teorica (2 mV/V, G=128) : 42950 cuentas/kg\n');
fprintf('Metodo usado              : %s -> k = %.0f cuentas/kg, N0 = %.0f\n', metodo_k, k, N0);
fprintf('\nMasa estimada de las botellas (con k de la pesa):\n');
for j = 1:5
    fprintf('  B%d: nominal %.3f kg -> estimada %.3f kg (dif. %+.0f g)\n', j, m_B(j), mB_est(j), (mB_est(j)-m_B(j))*1000);
end
fprintf('\nHisteresis (descarga - carga):\n');
for j = 1:numel(m_comun)
    fprintf('  %6.3f kg: %+7.1f g\n', m_comun(j), hist_g(j));
end
fprintf('  maxima (todos los puntos): %.1f g\n', hist_max_todo);
fprintf('  maxima (sin puntos excluidos): %.1f g = %.3f %% de la carga maxima (%.2f kg) = %.4f %% F.S. (%d kg)\n', ...
        hist_max, hist_max/(FS*1000)*100, FS, hist_max/(cap_celda*1000)*100, cap_celda);
fprintf('  pendiente histeresis vs cambio de temperatura: %.1f g/°C\n', p_hT(1));
fprintf('Repetibilidad (desv. est. dentro de cada meseta): %.1f a %.1f g; combinada %.1f g\n', min(rep_g), max(rep_g), rep_pool);
fprintf('Repetibilidad de la pesa de 6 kg (3 aplicaciones): %.1f g\n', rep_pesa);
fprintf('Pesa a 8,81 kg vs a 0 kg (indicador de no linealidad): %+.1f g\n', lin_pesa);
fprintf('Retorno a cero: %+.1f g con un cambio de %+.2f °C en el termopar\n', cero_ret, dT_cero);

save('calibracion.mat', 'k', 'N0', 'k_pesa', 'k_ls', 'N0_ls', 'R2', 'm_seq', 'N', 'sN', 'T', 'Tb', ...
     'hist_g', 'hist_max', 'hist_max_todo', 'dT_hist', 'p_hT', 'rep_g', 'rep_pool', 'rep_pesa', 'lin_pesa', 'cero_ret', 'mB_est', 'metodo_k', '-mat');

% Tabla de resultados en CSV
fid = fopen('resultados_calibracion.csv', 'w');
fprintf(fid, 'meseta,masa_kg,N_medio,desv_cuentas,desv_g,n,T_tc_C,T_bme_C,masa_calc_kg,error_g\n');
for j = 1:nm
    mc = (N(j) - N0) / k;
    fprintf(fid, '%s,%.3f,%.1f,%.1f,%.2f,%d,%.2f,%.2f,%.4f,%.1f\n', etiq{j}, m_seq(j), N(j), sN(j), rep_g(j), ...
            nN(j), T(j), Tb(j), mc, (mc - m_seq(j))*1000);
end
fclose(fid);

%% ---------------- GRAFICAS ----------------
col_s = [0.10 0.45 0.80]; col_b = [0.85 0.33 0.10]; col_p = [0.20 0.60 0.20];
fprintf('\nNumeracion de mesetas en las graficas:\n');
for j = 1:nm
    fprintf('  %2d = %s\n', j, etiq{j});
end

% Figura 1: registro completo (ADC arriba, temperatura abajo)
dia0 = floor(D.t(1));
x = (D.t - dia0) * 24;                       % horas desde la medianoche
f1 = figure('Name', 'Registro de la prueba', 'Color', 'w', 'Position', [50 50 1000 560]);
a1 = subplot(3,1,[1 2]); hold on; grid on; box on;
plot(x, D.adc/1000, '.', 'Color', [0.6 0.6 0.6], 'MarkerSize', 6);
for j = 1:nm
    r = M(j,1):M(j,2);
    plot(x(r), D.adc(r)/1000, '.', 'Color', col_s, 'MarkerSize', 8);
    text(mean(x(r)), N(j)/1000 + 35, num2str(j), 'FontSize', 9, 'FontWeight', 'bold', ...
         'HorizontalAlignment', 'center');
end
ylabel('Código ADC (\times10^3 cuentas)');
title(['Prueba de carga y descarga (' datestr(dia0, 'dd/mm/yyyy') ')']);
a2 = subplot(3,1,3); hold on; grid on; box on;
plot(x, D.Ttc, '-', 'Color', [0.85 0.2 0.2], 'LineWidth', 1.2);
plot(x, D.Tbme, '-', 'Color', [0.9 0.6 0.0], 'LineWidth', 1.0);
ylabel('T (°C)'); xlabel('Hora');
legend({'Termopar (celda)', 'BME280 (aire)'}, 'Location', 'northwest');
xl = [min(x) max(x)];
set(a1, 'XLim', xl); set(a2, 'XLim', xl);
ejes_hora(a1, dia0, 0.25); ejes_hora(a2, dia0, 0.25);
print(f1, '-dpng', '-r200', 'fig_cal_registro.png');

% Figura 2: curva de calibracion y residuos del ajuste
f2 = figure('Name', 'Curva de calibracion', 'Color', 'w', 'Position', [80 80 1000 460]);
subplot(1,2,1); hold on; grid on; box on;
mm = linspace(0, FS, 50);
plot(mm, (N0_ls + k_ls*mm)/1000, 'k-', 'LineWidth', 1.2);
plot(mm, (mean(N([1 14])) + k_pesa*mm)/1000, 'k--', 'LineWidth', 1.0);
plot(m_seq(i_sub), N(i_sub)/1000, 'o', 'Color', col_s, 'MarkerFaceColor', col_s, 'MarkerSize', 7);
plot(m_seq(i_baj), N(i_baj)/1000, 's', 'Color', col_b, 'MarkerSize', 9, 'LineWidth', 1.5);
plot(m_seq(2), N(2)/1000, 'd', 'Color', col_p, 'MarkerFaceColor', col_p, 'MarkerSize', 7);
xlabel('Masa de referencia (kg)'); ylabel('Código ADC (\times10^3 cuentas)');
legend({sprintf('Ajuste: %.0f cuentas/kg', k_ls), sprintf('Pesa 6 kg: %.0f cuentas/kg', k_pesa), ...
        'Carga', 'Descarga', 'Pesa sola'}, 'Location', 'northwest');
title(sprintf('Código frente a masa (R^2 = %.5f)', R2));
subplot(1,2,2); hold on; grid on; box on;
res_g = res_ls / k_ls * 1000;
plot(m_seq(i_sub), res_g(i_sub), 'o-', 'Color', col_s, 'MarkerFaceColor', col_s);
plot(m_seq(i_baj), res_g(i_baj), 's--', 'Color', col_b, 'LineWidth', 1.2);
plot(m_seq(2), res_g(2), 'd', 'Color', col_p, 'MarkerFaceColor', col_p);
plot([0 FS], [0 0], 'k:');
xlabel('Masa de referencia (kg)'); ylabel('Residuo del ajuste (g)');
legend({'Carga', 'Descarga', 'Pesa sola'}, 'Location', 'southwest');
title('Residuos (masas nominales de las botellas)');
print(f2, '-dpng', '-r200', 'fig_cal_curva.png');

% Figura 3: histeresis y repetibilidad
f3 = figure('Name', 'Histeresis y repetibilidad', 'Color', 'w', 'Position', [110 110 1000 420]);
subplot(1,2,1); hold on; grid on; box on;
bar(1:numel(m_comun), hist_g, 0.6, 'FaceColor', [0.55 0.55 0.85]);
if any(~usar)
    bar(find(~usar), hist_g(~usar), 0.6, 'FaceColor', [0.85 0.85 0.85]);
end
set(gca, 'XTick', 1:numel(m_comun), 'XTickLabel', cellstr(num2str(m_comun, '%.3f')));
xlabel('Masa (kg)'); ylabel('Descarga - carga (g)');
title(sprintf('Histéresis (máx. %.1f g sin el punto en gris)', hist_max));
subplot(1,2,2); hold on; grid on; box on;
bar(1:nm, rep_g, 0.6, 'FaceColor', [0.4 0.7 0.4]);
plot([0.5 nm+0.5], [rep_pool rep_pool], 'r--', 'LineWidth', 1.2);
set(gca, 'XTick', 1:nm, 'XLim', [0.3 nm+0.7]);
xlabel('Número de meseta'); ylabel('Desviación estándar (g)');
title(sprintf('Repetibilidad por meseta (combinada %.1f g)', rep_pool));
print(f3, '-dpng', '-r200', 'fig_cal_histeresis.png');

% Figura 4: codigo del ADC, masa y temperatura
f4 = figure('Name', 'ADC, masa y temperatura', 'Color', 'w', 'Position', [140 140 1000 420]);
subplot(1,2,1); hold on; grid on; box on;
scatter(m_seq, N/1000, 70, T, 'filled');
colormap(jet); cb = colorbar; ylabel(cb, 'T termopar (°C)');
xlabel('Masa de referencia (kg)'); ylabel('Código ADC (\times10^3 cuentas)');
title('Código frente a masa (color: temperatura de la celda)');
subplot(1,2,2); hold on; grid on; box on;
plot(dT_hist(usar), hist_g(usar), 'o', 'Color', col_s, 'MarkerFaceColor', col_s, 'MarkerSize', 7);
if any(~usar)
    plot(dT_hist(~usar), hist_g(~usar), 'x', 'Color', [0.5 0.5 0.5], 'MarkerSize', 10, 'LineWidth', 1.5);
end
xx = linspace(min(dT_hist), max(dT_hist), 10);
plot(xx, polyval(p_hT, xx), 'k--');
for j = 1:numel(m_comun)
    text(dT_hist(j) + 0.05, hist_g(j) + 1.5*(-1)^j, sprintf('%.2f kg', m_comun(j)), 'FontSize', 8);
end
xlabel('T descarga - T carga (°C)'); ylabel('Descarga - carga (g)');
title(sprintf('Diferencia de lectura frente a \\DeltaT (%.1f g/°C)', p_hT(1)));
print(f4, '-dpng', '-r200', 'fig_cal_temperatura.png');

fprintf('\nResultados guardados en calibracion.mat y resultados_calibracion.csv\n');
