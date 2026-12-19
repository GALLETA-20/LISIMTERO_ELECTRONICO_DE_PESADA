function E = leer_export_mariadb(archivo)
%LEER_EXPORT_MARIADB Lee el archivo exportado de la tabla lecturas.
%
%   E = leer_export_mariadb('lecturas.csv')
%   E = leer_export_mariadb({'parte1.csv', 'parte2.csv'})   % une varios
%
%   Si se pasan varios archivos, se unen y se eliminan los registros
%   repetidos (mismo id), conservando el del primer archivo de la lista.
%
%   Acepta las dos formas de exportar:
%     - cliente mariadb (-B):  2026-12-15 10:33:05   (separador tab o coma)
%     - DBeaver (CSV):         12/15/26 10:33        (con BOM y filas vacias)
%   La primera fila debe tener los nombres de las columnas. Los valores
%   NULL o vacios se convierten en NaN.
%
%   Si la hora no trae segundos (DBeaver), los registros de un mismo
%   minuto se reparten uniformemente dentro de ese minuto, en el orden
%   del archivo, para que el tiempo sea creciente.
%
%   Cada columna queda como un campo del struct E con el mismo nombre
%   (E.peso_g, E.adc, E.ml_acum, ...). E.t contiene la hora como datenum.

if iscell(archivo)
    E = leer_export_mariadb(archivo{1});
    for f = 2:numel(archivo)
        E2 = leer_export_mariadb(archivo{f});
        campos = intersect(fieldnames(E), fieldnames(E2));
        for c = 1:numel(campos)
            E.(campos{c}) = [E.(campos{c}); E2.(campos{c})];
        end
        quitar = setdiff(fieldnames(E), campos);
        for c = 1:numel(quitar)
            E = rmfield(E, quitar{c});
        end
    end
    if isfield(E, 'id')
        [~, iu] = unique(E.id, 'first');
    else
        [~, iu] = unique(E.t, 'first');
    end
    [~, io] = sort(E.t(iu));
    iu = iu(io);
    campos = fieldnames(E);
    for c = 1:numel(campos)
        E.(campos{c}) = E.(campos{c})(iu);
    end
    fprintf('Union: %d registros, desde %s hasta %s\n', numel(E.t), ...
            datestr(E.t(1), 'dd/mm/yyyy HH:MM:SS'), datestr(E.t(end), 'dd/mm/yyyy HH:MM:SS'));
    return;
end

txt = fileread(archivo);
txt = strrep(txt, '"', '');                  % DBeaver puede entrecomillar
if numel(txt) >= 3 && all(double(txt(1:3)) == [239 187 191])
    txt = txt(4:end);                        % BOM UTF-8 leido como bytes
elseif ~isempty(txt) && double(txt(1)) == 65279
    txt = txt(2:end);                        % BOM UTF-8 leido como caracter
end
lin = regexp(txt, '\r?\n', 'split');
if any(lin{1} == sprintf('\t'))
    sep = sprintf('\t');
else
    sep = ',';
end
cab = strtrim(strsplit(lin{1}, sep));
cab = regexprep(cab, '[^A-Za-z0-9_]', '_');
i_hora = find(strcmpi(cab, 'hora'));
if isempty(i_hora)
    error('No se encontro la columna "hora" en el encabezado.');
end

n = numel(lin) - 1;
F = nan(n, 6);                               % fecha: a, b, c, H, M, S
X = nan(n, numel(cab));
for i = 1:n
    L = strtrim(lin{i+1});
    if isempty(L) || all(L == sep)
        continue;
    end
    p = strsplit(L, sep, 'CollapseDelimiters', false);
    if numel(p) ~= numel(cab)
        continue;
    end
    v = sscanf(regexprep(p{i_hora}, '[-/:]', ' '), '%d');
    if numel(v) == 5
        v(6) = 0;                            % sin segundos
    end
    if numel(v) ~= 6
        continue;
    end
    F(i,:) = v(:)';
    X(i,:) = str2double(p);
end

ok = ~isnan(F(:,1));
F = F(ok,:); X = X(ok,:);

% Orden de la fecha: aaaa-mm-dd o mm/dd/aa (o dd/mm/aa si el primer
% numero supera 12 en algun registro)
if any(F(:,1) > 31)
    anio = F(:,1); mes = F(:,2); dia = F(:,3);
elseif any(F(:,1) > 12)
    dia = F(:,1); mes = F(:,2); anio = F(:,3);
else
    mes = F(:,1); dia = F(:,2); anio = F(:,3);
end
anio(anio < 100) = anio(anio < 100) + 2000;
t = datenum(anio, mes, dia, F(:,4), F(:,5), F(:,6));

% Repartir los registros de un mismo minuto si no hay segundos
if all(F(:,6) == 0)
    [u, ~, g] = unique(t);
    for j = 1:numel(u)
        q = find(g == j);
        t(q) = u(j) + ((1:numel(q))' - 0.5) / numel(q) / 1440;
    end
    fprintf('Aviso: la hora no tiene segundos; se repartieron los registros dentro de cada minuto.\n');
end

[E.t, idx] = sort(t);
X = X(idx,:);
for j = 1:numel(cab)
    if j ~= i_hora
        E.(cab{j}) = X(:,j);
    end
end
fprintf('%s: %d registros, desde %s hasta %s\n', archivo, numel(E.t), ...
        datestr(E.t(1), 'dd/mm/yyyy HH:MM'), datestr(E.t(end), 'dd/mm/yyyy HH:MM'));
end
