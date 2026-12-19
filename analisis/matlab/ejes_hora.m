function ejes_hora(ax, dia0, paso_h)
%EJES_HORA Etiqueta el eje x en formato HH:MM (o dd/mm HH:MM).
%
%   ejes_hora(ax, dia0, paso_h)
%
%   El eje x debe estar en HORAS contadas desde dia0 (datenum de la
%   medianoche del primer dia), es decir: x = (t - dia0)*24.
%   paso_h es la separacion entre marcas en horas (ej.: 0.5, 1, 2).
%   Se usa este eje en horas porque algunas versiones de Octave dibujan
%   los datenum con poca resolucion; en MATLAB funciona igual.

if nargin < 3
    paso_h = 1;
end
xl = get(ax, 'XLim');
xt = (ceil(xl(1)/paso_h):floor(xl(2)/paso_h)) * paso_h;
lab = cell(size(xt));
varios_dias = (xl(2) - xl(1)) > 20 || floor(xl(2)/24) ~= floor(xl(1)/24);
for i = 1:numel(xt)
    if varios_dias
        lab{i} = datestr(dia0 + xt(i)/24, 'dd/mm HH:MM');
    else
        lab{i} = datestr(dia0 + xt(i)/24, 'HH:MM');
    end
end
set(ax, 'XTick', xt, 'XTickLabel', lab);
end
