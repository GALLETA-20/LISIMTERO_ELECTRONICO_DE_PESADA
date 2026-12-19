function D = leer_lisimetro(archivo)
%LEER_LISIMETRO Lee un archivo .txt registrado por la estacion receptora.
%
%   D = leer_lisimetro('pesos.txt')
%
%   Formatos aceptados (una trama por linea):
%     3 campos: aaaa-mm-dd HH:MM:SS,+NNNNNNNN,+TTTTT
%               (fecha, codigo ADC de la celda, T termopar x100)
%     6 campos: aaaa-mm-dd HH:MM:SS,+NNNNNNNN,+TTTTT,+BBBBB,HHHHH,PPPPPP
%               (... , T BME280 x100, HR x100, presion hPa x100)
%
%   Las lineas corruptas (caracteres extranos recibidos por LoRa) o con un
%   numero de campos distinto se descartan y se informan por consola.
%   El resultado se ordena por fecha.
%
%   Campos de salida:
%     D.t      fecha y hora (datenum)
%     D.adc    codigo del NAU7802 (cuentas)
%     D.Ttc    temperatura del termopar (°C)
%     D.Tbme   temperatura del BME280 (°C)   (NaN si no existe)
%     D.HR     humedad relativa (%)          (NaN si no existe)
%     D.P      presion (hPa)                 (NaN si no existe)
%     D.malas  numero de lineas descartadas

txt = fileread(archivo);
lineas = regexp(txt, '\r?\n', 'split');
n = numel(lineas);

t = nan(n,1); adc = nan(n,1); Ttc = nan(n,1);
Tbme = nan(n,1); HR = nan(n,1); P = nan(n,1);
malas = 0;
patFecha = '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$';
patNum   = '^[+-]?\d+$';

for i = 1:n
    L = strtrim(lineas{i});
    if isempty(L)
        continue;
    end
    p = strsplit(L, ',', 'CollapseDelimiters', false);
    nc = numel(p);
    if ~(nc == 3 || nc == 6) || isempty(regexp(p{1}, patFecha, 'once'))
        malas = malas + 1;
        continue;
    end
    valido = true;
    for k = 2:nc
        if isempty(regexp(p{k}, patNum, 'once'))
            valido = false;
        end
    end
    if ~valido
        malas = malas + 1;
        continue;
    end
    v = sscanf(p{1}, '%d-%d-%d %d:%d:%d');
    t(i)   = datenum(v(1), v(2), v(3), v(4), v(5), v(6));
    adc(i) = str2double(p{2});
    Ttc(i) = str2double(p{3}) / 100;
    if nc == 6
        Tbme(i) = str2double(p{4}) / 100;
        HR(i)   = str2double(p{5}) / 100;
        P(i)    = str2double(p{6}) / 100;
    end
end

ok = ~isnan(t);
[D.t, idx] = sort(t(ok));
tmp = adc(ok);  D.adc  = tmp(idx);
tmp = Ttc(ok);  D.Ttc  = tmp(idx);
tmp = Tbme(ok); D.Tbme = tmp(idx);
tmp = HR(ok);   D.HR   = tmp(idx);
tmp = P(ok);    D.P    = tmp(idx);
D.malas = malas;

fprintf('%s: %d tramas validas, %d lineas descartadas.\n', archivo, numel(D.t), malas);
end
