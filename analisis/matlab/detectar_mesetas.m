function M = detectar_mesetas(adc, umbral, n_min, descartar)
%DETECTAR_MESETAS Separa una serie del ADC en tramos de carga constante.
%
%   M = detectar_mesetas(adc, umbral, n_min, descartar)
%
%   adc       vector con el codigo del ADC
%   umbral    salto minimo entre muestras consecutivas que indica un
%             cambio de carga (cuentas). Ej.: 8000 cuentas ~ 0,19 kg
%   n_min     numero minimo de muestras para aceptar una meseta
%   descartar muestras que se eliminan al inicio de cada meseta
%             (transitorio de la carga al colocarla o retirarla)
%
%   M es una matriz [ini fin] con los indices de cada meseta aceptada.

adc = adc(:);
cortes = find(abs(diff(adc)) > umbral) + 1;
ini = [1; cortes];
fin = [cortes - 1; numel(adc)];
ini = ini + descartar;
ok = (fin - ini + 1) >= n_min;
M = [ini(ok) fin(ok)];
end
