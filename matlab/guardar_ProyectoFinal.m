function [archivo,calidad] = guardar_ProyectoFinal(puerto,nombre,modo)
% GUARDAR_PROYECTOFINAL  Piloto y registro Dual-PPG con el ESP32.
% Abre este archivo en MATLAB R2019b o posterior y pulsa Ejecutar.
%   P  Piloto real de 10 segundos. Se revisan las tres señales.
%   S  Toma completa de 8 min 20 s. Al final se abre la bitácora.
% Los resultados se guardan en la carpeta datos, junto a este archivo.
% También se conservan las llamadas con puerto, nombre sin extensión y modo:
%   guardar_ProyectoFinal('COM7','Piloto_01','P')
%   guardar_ProyectoFinal('COM7','P2_AARC_SUJ01','S')
%
% Cierra el monitor serie de Arduino. Ctrl+C interrumpe la adquisición.
% El firmware debe devolver # QC con nueve campos y luego % FIN CAPTURA.

archivo = '';
calidad = [];
if nargin == 0
    [puerto,nombre,modo] = elegirToma();
    if isempty(modo), return; end
elseif nargin ~= 3
    error('P2:Uso','Pulsa Ejecutar o indica puerto, nombre y modo P o S.');
end
p = configurarEtapas(modo);
puerto = strtrim(char(puerto));
nombre = strtrim(char(nombre));
if isempty(puerto) || ~isrow(puerto)
    error('P2:Puerto','Indica el puerto serie del ESP32.');
end
if ~isrow(nombre) || isempty(regexp(nombre,'^[A-Za-z0-9_-]+$','once')) || ...
        strcmpi(nombre,'Bitacora_P2_Sujetos')
    error('P2:Nombre','Usa un nombre válido, sin extensión ni ruta.');
end
idValido = ~isempty(regexp(nombre,'^P2_[A-Za-z0-9]+_SUJ0[1-6]$','once'));
if strcmp(p.modo,'S') && ~idValido
    warning('P2:Nombre','Para la bitácora usa P2_ALU_SUJ01 hasta P2_ALU_SUJ06. Se conservará el nombre indicado.');
end
carpeta = fullfile(fileparts(mfilename('fullpath')),'datos');
if ~isfolder(carpeta)
    [ok,msg] = mkdir(carpeta);
    if ~ok, error('P2:Disco','No se pudo crear la carpeta datos. %s',msg); end
end
base = fullfile(carpeta,nombre);
parcial = [base '.serie.parcial'];
sufijos = {'.csv','.serie.parcial','_control.mat','_eventos.csv', ...
           '_registro.png','_detalle.png','_calidad.mat','_calidad.csv'};
for k=1:numel(sufijos)
    if isfile([base sufijos{k}])
        error('P2:Existe','Ya existe una toma con ese nombre. Elige otro para conservarla.');
    end
end

% Primero se protege el registro crudo. El análisis se hace con el puerto cerrado.
[D,control,agenda] = capturar(puerto,parcial,p);
archivo = guardarDatos(base,D,control,p,agenda);
delete(parcial);
fprintf('\nCSV sin filtrar guardado en %s\n',archivo);
try
    [calidad,r] = analizarSenales(D,p,control,agenda);
    calidad.id = nombre;
    mostrarCalidad(calidad,p);
    try
        guardarResumen(base,calidad);
    catch err
        warning('P2:Resumen','El CSV está guardado. No se pudo guardar el resumen. %s',err.message);
    end
    try
        mostrarGraficas(base,D,calidad,r,p);
    catch err
        warning('P2:Grafica','El CSV está guardado. No se completaron las figuras. %s',err.message);
    end
catch err
    warning('P2:Calidad','El CSV está guardado. Falló la revisión de las señales. %s',err.message);
end

if strcmp(p.modo,'S') && idValido
    try
        registrarBitacora(carpeta,nombre);
    catch err
        warning('P2:Bitacora','La captura está guardada. No se actualizó la bitácora. %s',err.message);
    end
end
end

function [puerto,nombre,modo] = elegirToma()
puerto=''; nombre=''; modo='';
piloto='P - Piloto (10 s)';
toma='S - Toma completa (8 min 20 s)';
opcion=questdlg('Elige el tipo de captura con el ESP32.', ...
    'Dual-PPG y ECG',piloto,toma,'Cancelar',piloto);
if isempty(opcion) || strcmp(opcion,'Cancelar'), return; end
% No se usa serialportlist('available'): abre cada puerto y puede tardar casi un minuto.
a=inputdlg({'Puerto serie del ESP32 (ejemplo COM7)'},'Dual-PPG',[1 40],{getpref('DualPPG','puerto','COM7')});
if isempty(a) || isempty(strtrim(a{1})), return; end
puerto=strtrim(a{1});
setpref('DualPPG','puerto',puerto);
if opcion(1)=='P'
    nombre=['Piloto_' datestr(now,'yyyymmdd_HHMMSS')];
else
    while true
        a=inputdlg({'ID del sujeto sin extensión (ejemplo P2_AARC_SUJ01)'}, ...
            'Toma completa',[1 50],{nombre});
        if isempty(a), return; end
        nombre=strtrim(a{1});
        if ~isempty(regexp(nombre,'^P2_[A-Za-z0-9]+_SUJ0[1-6]$','once')), break; end
        uiwait(warndlg('Escribe P2, tu clave y SUJ01 a SUJ06 separados por guiones bajos.','Revisa el ID'));
    end
end
modo=opcion(1);
end

% ===== Captura por USB y cierre del puerto =====
function [D,control,a] = capturar(puerto,parcial,p)
fprintf('Cierra el monitor serie del IDE. Puerto %s a 460800 baudios.\n',puerto);
fprintf('ECG GPIO34 | Oreja derecha 18/19/26 | Índice derecho 21/22/27 (SDA/SCL/INT).\n');
fprintf('Usa el montaje revisado por el laboratorio y la laptop a batería, desconectada de la red.\n');
fprintf('Espalda apoyada, pies en el suelo y brazo derecho quieto a la altura del corazón.\n');
if strcmp(p.modo,'S')
    fprintf('Prepara manguito izquierdo, banco, ejercitador y bitácora. Los avisos NO activan el manguito.\n');
    fprintf('Anota las tres lecturas en papel. Al terminar se abrirá la bitácora.\n');
else
    fprintf('Piloto de 10 s para comprobar comunicación, niveles de luz y forma de las señales.\n');
end
placa = serialport(puerto,460800,'Timeout',3,'DataBits',8,'Parity','none','StopBits',1,'FlowControl','none');
pause(2.5); % Espera el arranque por USB antes de iniciar el reloj.
input('Presiona ENTER cuando todo esté preparado. ','s');
flush(placa,'input');
datos = zeros((p.total+15)*p.fs,5);
[a,~,~] = avanzarEtapa([],p,[]);
s = []; aviso=0; preliminar=0; ultimoPC=0; envioX=NaN;
vIR=[NaN NaN]; tIR=[0 0]; alertaIR=false(1,2); % vigilancia de los dos PPG
if strcmp(p.modo,'P'), cada=2; else, cada=10; end
a.pc = nan(size(p.seg));
fid = fopen(parcial,'wb');
if fid<0, error('P2:Disco','No se puede crear la trama parcial.'); end
seguro = onCleanup(@() emergencia(placa,fid));
fprintf('Etapa 0. Duración nominal %d s. Ctrl+C interrumpe la toma.\n',p.total);
reloj = tic;
write(placa,uint8('S'),'uint8');
while isempty(s) || ~s.fin
    pc = toc(reloj);
    if (isempty(s) || ~s.cab) && pc>8
        error('P2:Cabecera','Sin cabecera. Revisa puerto y firmware. Parcial en %s.',parcial);
    elseif ~isempty(s) && s.cab && isnan(envioX) && pc-ultimoPC>3
        error('P2:Silencio','Más de 3 s sin muestras. Se conserva %s.',parcial);
    elseif (~isnan(envioX) && pc-envioX>8) || pc>p.total+25
        error('P2:Cierre','Falta el cierre de la toma. Se conserva %s.',parcial);
    end
    n = min(double(placa.NumBytesAvailable),16384);
    if n==0, pause(0.003); continue; end
    bytes = uint8(read(placa,n,'uint8'));
    if fwrite(fid,bytes,'uint8')~=numel(bytes)
        error('P2:Disco','Escritura incompleta de la trama.');
    end
    [s,x] = leerBloque(s,bytes,p.cab);
    if s.fin && ~a.fin, error('P2:Fin','La placa terminó antes de recibir X.'); end
    if isempty(x), continue; end
    ultimoPC=toc(reloj);
    datos(s.n-size(x,1)+1:s.n,:) = x;
    [a,cmd,j] = avanzarEtapa(a,p,x);
    t = x(end,1)*1e-6;
    % Aviso inmediato si un PPG deja de actualizarse (INT atascada, cable o I2C).
    nomIR = {'oreja','dedo'};
    for c=1:2
        k = find(diff([vIR(c); x(:,3+c)])~=0,1,'last');
        if ~isempty(k), tIR(c) = x(k,1)*1e-6; end
        vIR(c) = x(end,3+c);
        if t-tIR(c)>1 && ~alertaIR(c)
            alertaIR(c) = true;
            fprintf('\n*** ALERTA t=%.1f s: el PPG de %s no cambia desde t=%.1f s. Revisa cable, alimentación e INT. Esta toma no servirá para dPTT. ***\n',t,nomIR{c},tIR(c));
            beep;
        end
    end
    if j>0
        % Un byte ASCII por orden. No se envía P ni un salto de línea.
        if cmd~=' ', write(placa,uint8(cmd),'uint8'); end
        a.pc(j)=toc(reloj);
        if cmd=='X', envioX=a.pc(j); end
        fprintf('\n[%8.3f s] %s\n',t,p.mensaje{j});
        if strcmp(p.modo,'S'), beep; end
    end
    if a.fin || a.espera, continue; end
    i = a.siguiente;
    faltan = a.inicio+p.seg(i)-t;
    if strcmp(p.modo,'S') && faltan>0 && faltan<=5 && preliminar~=i
        fprintf('  Faltan %.1f s para el siguiente aviso. Mantén la maniobra hasta la indicación.\n',faltan);
        preliminar=i;
    end
    if t>=aviso
        fprintf('%7.2f s | etapa %d | IR oreja %5.1f%%, dedo %5.1f%% | próximo aviso en %.1f s\n', ...
            t,x(end,2),100*x(end,4)/262143,100*x(end,5)/262143,max(0,faltan));
        aviso=(floor(t/cada)+1)*cada;
    end
end
if ~isempty(s.resto) || ~a.fin || ~s.cab || isempty(s.qc)
    error('P2:Trama','Trama sin cerrar. Se conserva %s.',parcial);
end
if fclose(fid)~=0, error('P2:Disco','El sistema no pudo cerrar la trama.'); end
clear seguro placa
D=datos(1:s.n,:);
control=s.qc;
end

function emergencia(placa,fid)
% El flujo normal ya cerró el descriptor y ya envió X.
try
    if isempty(fopen(fid)), return; end
catch
    return;
end
try
    write(placa,uint8('X'),'uint8');
catch
    % Puede que se haya desconectado el cable.
end
try
    fclose(fid);
catch
end
end

% ===== Etapas medidas con el reloj del ESP32 =====
function p = configurarEtapas(modo)
% El 0 de recuperación se conserva en el crudo y se excluye del análisis.
modo = upper(strtrim(char(modo)));
p.cab = 'Tiempo_us,Etapa,ECG,PPG_OREJA_IR,PPG_DEDO_IR';
p.modo = modo;
p.pines = struct('ECG',34,'oreja_SDA_SCL_INT',[18 19 26],'dedo_SDA_SCL_INT',[21 22 27]);
p.fs = 1000;
p.fsIR = 400;
p.rango = [40 75];
p.snrMin = 12;
% Los tres límites siguientes son avisos técnicos locales, no reglas del PDF.
p.tolEtapa_s = 0.25;
p.tolFrecuencia = 0.01;
p.maxPausaIR_s = 0.050;
if strcmp(modo,'P')
    p.marcas = 0;
    p.duracion = 10;
    p.fase = 1;
    p.seg = 10;
    p.cmd = 'X';
    p.mensaje = {'Fin del piloto. Mantén los sensores en su posición.'};
    p.titulo = {'Piloto'};
    p.avisosPA = [];
elseif strcmp(modo,'S')
    p.marcas = [0 1 2 0 3];
    p.duracion = [60 120 140 60 120];
    % Índice del tramo y tiempo LOCAL del evento dentro de ese tramo.
    % Un espacio es una indicación al operador. No se envía por UART.
    p.fase = [1 2 2 3 3 3 4 5 5 5];
    p.seg  = [60 80 120 20 100 140 60 75 115 120];
    p.cmd  = ['1',' ','2',' ',' ','0','3',' ',' ','X'];
    p.avisosPA = [2 5 8];
    p.mensaje = { ...
        'REPOSO. Permanece en silencio y con los pies apoyados.', ...
        'MEDIR PA 1 AHORA. Activa el equipo del brazo izquierdo. Anota SBP1, DBP1 y FC1.', ...
        'ELEVAR PIERNAS. Apoya los talones. Empiezan 20 s de estabilización.', ...
        'Comienzan los 120 s útiles de elevación. Mantén las piernas apoyadas.', ...
        'MEDIR PA 2 AHORA. Activa el equipo izquierdo. Anota SBP2, DBP2 y FC2.', ...
        'RECUPERACIÓN. Baja los pies al suelo y descansa 60 s.', ...
        'PRENSIÓN. Aprieta con la mano izquierda 75 s, Borg 5-6/10. Respira normalmente.', ...
        'SUELTA AHORA y activa de inmediato el equipo izquierdo. Anota SBP3, DBP3 y FC3.', ...
        'Fin de la ventana prevista del manguito. Mantén la postura 5 s más.', ...
        'Fin de la adquisición. Esperando los contadores de la placa.'};
    p.titulo = {'Reposo','Piernas elevadas','Prensión y recuperación'};
else
    error('P2:Modo','Elige P para el piloto o S para el protocolo.');
end
p.inicios = [0 cumsum(p.duracion(1:end-1))];
p.cuando = p.inicios(p.fase)+p.seg;
p.total = sum(p.duracion);
end

function [a,cmd,j] = avanzarEtapa(a,p,x)
% Usa Tiempo_us y espera la confirmación en Etapa, no el reloj del PC.
% Devuelve como máximo una acción. No adelanta varias fases por un atasco.
if isempty(a)
    a = struct('fase',1,'inicio',0,'espera',false,'desde',NaN, ...
        'siguiente',1,'fin',false,'reales',nan(size(p.seg)), ...
        'objetivos',nan(size(p.seg)),'marcas',nan(size(p.marcas)));
    a.marcas(1)=0;
end
cmd = ' '; j = 0;
if isempty(x), return; end
t = x(end,1)*1e-6;
marca = p.marcas(a.fase);
k = find(x(:,2)~=marca,1);
if ~isempty(k)
    if ~a.espera || a.fase>=numel(p.marcas) || any(x(k:end,2)~=p.marcas(a.fase+1))
        error('P2:Etapa','Cambio de etapa inesperado en %.3f s.',x(k,1)*1e-6);
    end
    a.fase = a.fase+1;
    a.inicio = x(k,1)*1e-6;
    a.marcas(a.fase) = a.inicio;
    a.espera = false;
end
if a.espera
    if t-a.desde>2, error('P2:SinMarca','El ESP32 no confirmó la etapa solicitada en 2 s.'); end
    return;
end
if a.fin, return; end
i = a.siguiente;
if p.fase(i)~=a.fase, error('P2:Agenda','La agenda se desfasó respecto del ESP32.'); end
objetivo = a.inicio+p.seg(i);
if t+1e-9 < objetivo, return; end
if t-objetivo>2
    error('P2:Retraso','Retraso de más de 2 s en una maniobra. Se conserva la trama parcial.');
end
cmd = p.cmd(i); j = i;
a.objetivos(i) = objetivo;
a.reales(i) = t;
a.siguiente = i+1;
if cmd=='X'
    a.fin = true;
elseif cmd~=' '
    a.espera = true;
    a.desde = t;
end
end

% ===== Recepción del CSV y de los nueve contadores de control =====
function [s,x] = leerBloque(s,bytes,cab)
% Decodifica por bloques, incluso si una fila cruza dos lecturas.
% Un bloque puede incluir a la vez el encabezado, datos, QC y el fin.
if isempty(s)
    s = struct('resto','','cab',false,'fin',false,'qc',[], ...
               'n',0,'ultimo_us',-1);
end
texto = [s.resto char(bytes(:).')];
k = find(texto==10,1,'last');
x = zeros(0,5);
if isempty(k)
    s.resto = texto;
else
    s.resto = texto(k+1:end);
end
if numel(s.resto)>1024
    error('P2:Trama','Más de 1024 bytes sin LF. Comprueba los baudios.');
end
if isempty(k), return; end
b = strrep(texto(1:k),sprintf('\r\n'),sprintf('\n'));
% Ruta habitual: todas las líneas completas son datos.
if s.cab && ~s.fin && isempty(s.qc) && all((b>='0' & b<='9') | b==',' | b==10)
    x = numeros(b);
else
    lf = find(b==10);
    inicio = 1;
    lineas = '';
    for j=1:numel(lf)
        linea = b(inicio:lf(j)-1);
        inicio = lf(j)+1;
        if ~isempty(strfind(linea,'ERROR_CRITICO')) %#ok<STREMP>
            error('P2:Placa','ESP32: %s',linea);
        elseif s.fin
            if ~isempty(linea), error('P2:Extra','Contenido después del cierre.'); end
        elseif strcmp(linea,cab)
            if s.cab, error('P2:Reinicio','La placa repitió la cabecera.'); end
            s.cab = true;
        elseif ~s.cab
            if ~isempty(linea) && linea(1)~='#'
                error('P2:Cabecera','Falta la cabecera de cinco columnas o hay datos previos.');
            end
        elseif strncmp(linea,'# QC,',5)
            if ~isempty(s.qc) || isempty(regexp(linea,'^# QC,[0-9]+(,[0-9]+){8}$','once'))
                error('P2:QC','Bloque QC repetido o dañado.');
            end
            v = sscanf(linea(6:end),'%f,');
            if numel(v)~=9 || any(~isfinite(v) | v>4294967295)
                error('P2:QC','Los nueve contadores deben ser enteros sin signo.');
            end
            s.qc = struct('duracion_us',v(1),'filas',v(2),'ticksPerdidos',v(3), ...
                'colaPerdida',v(4),'irOreja',v(5),'irDedo',v(6), ...
                'fallosOreja',v(7),'fallosDedo',v(8),'sinAlineacion',v(9));
        elseif strcmp(linea,'% FIN CAPTURA')
            if isempty(s.qc), error('P2:QC','Falta el resumen # QC antes del fin.'); end
            s.fin = true;
        elseif ~isempty(s.qc)
            error('P2:Orden','Datos inesperados después del bloque QC.');
        else
            lineas = [lineas linea char(10)]; %#ok<AGROW>
        end
    end
    if ~isempty(lineas), x = numeros(lineas); end
end
if ~isempty(x)
    if x(1,1)<=s.ultimo_us || any(diff(x(:,1))<=0)
        error('P2:Tiempo','Tiempo_us repetido o decreciente. Hay un reinicio o una trama dañada.');
    end
    s.n = s.n+size(x,1);
    s.ultimo_us = x(end,1);
end
if s.fin && (s.n==0 || s.qc.filas~=s.n || s.qc.duracion_us<s.ultimo_us)
    error('P2:Conteo','El número de filas o la duración no coincide con el QC del ESP32.');
end
end

function x = numeros(b)
% Validar por fila. sscanf por sí solo podría aceptar parte de una línea.
n = sum(b==10);
patron = '(?m)^[0-9]{1,10},[0-3],[0-9]{1,4},[0-9]{1,6},[0-9]{1,6}\n';
if numel(regexp(b,patron,'start'))~=n
    error('P2:Fila','Hay una línea incompleta o distinta del formato de cinco enteros.');
end
a = sscanf(b,'%f,%f,%f,%f,%f');
if numel(a)~=5*n, error('P2:Fila','Error de conversión de fila.'); end
x = reshape(a,5,[]).';
if any(x(:,1)>4294967295 | x(:,3)>4095 | x(:,4)>262143 | x(:,5)>262143)
    error('P2:ADC','Valor fuera del intervalo del ADC o del reloj del ESP32.');
end
end

% ===== Guardado del registro sin interpolar =====
function archivo = guardarDatos(base,D,control,p,agenda)
% Deja los datos exactamente en el orden entero de la UART.
% Los diagnósticos, avisos y comandos van fuera del CSV de la práctica.
archivo = [base '.csv'];
lateral = [base '_control.mat'];
eventos = [base '_eventos.csv'];
if isfile(archivo) || isfile(lateral) || isfile(eventos)
    error('P2:Existe','Se evitó sobrescribir una captura.');
end
if ~agenda.fin || any(isnan(agenda.marcas)) || size(D,1)~=control.filas || ...
        any(diff(D(:,1))<=0) || control.duracion_us<D(end,1)
    error('P2:Publicar','Toma incompleta. No se reemplazará por datos inventados.');
end
modo=p.modo; cuando=p.cuando; reales=agenda.reales; pines=p.pines; %#ok<NASGU>
tmp = [tempname(fileparts(base)) '.csv'];
fid = fopen(tmp,'wb');
if fid<0, error('P2:Disco','No se puede crear el CSV.'); end
c = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',p.cab);
for k=1:8192:size(D,1)
    z = D(k:min(k+8191,size(D,1)),:);
    fprintf(fid,'%d,%d,%d,%d,%d\n',z.');
end
comprobar(fid); clear c
save(lateral,'modo','control','cuando','reales','agenda','pines');
fid = fopen(eventos,'wt');
if fid<0, error('P2:Disco','No se puede crear el archivo de eventos.'); end
c = onCleanup(@() fclose(fid));
fprintf(fid,'Comando,Nominal_s,Objetivo_s,UltimaFila_s,RelojPC_s,MarcaConfirmada_s,Indicacion\n');
fprintf(fid,'S,0,0,0,0,0,Inicio en etapa 0\n');
for i=1:numel(p.cmd)
    orden=p.cmd(i); confirmado=NaN;
    if orden==' '
        orden='AVISO';
    elseif orden=='X'
        confirmado=control.duracion_us*1e-6;
    else
        confirmado=agenda.marcas(p.fase(i)+1);
    end
    fprintf(fid,'%s,%.3f,%.6f,%.6f,%.6f,%.6f,"%s"\n',orden,cuando(i), ...
        agenda.objetivos(i),reales(i),agenda.pc(i),confirmado,p.mensaje{i});
end
comprobar(fid); clear c
[ok,msg]=movefile(tmp,archivo);
if ~ok, error('P2:Disco','No se pudo terminar el CSV. %s',msg); end
end

function comprobar(fid)
[msg,codigo]=ferror(fid);
if codigo~=0, error('P2:Disco','Fallo al guardar. %s',msg); end
end

% ===== Calidad, reconstrucción y filtrado =====
function [q,r] = analizarSenales(D,p,control,agenda)
% Conserva las filas crudas y crea señales independientes a 1 kHz.
% La igualdad de dos cuentas IR no demuestra que falte una conversión.
if size(D,2)~=5 || size(D,1)<2 || any(~isfinite(D(:))) || any(D(:)~=fix(D(:))) || ...
        any(D(:)<0) || any(D(:,1)>4294967295 | D(:,2)>3 | D(:,3)>4095 | D(:,4)>262143 | D(:,5)>262143)
    error('P2:Crudo','El CSV debe contener cinco columnas enteras válidas.');
end
dt=diff(D(:,1));
if any(dt<=0), error('P2:Tiempo','Tiempo_us debe ser estrictamente creciente.'); end
t=D(:,1)*1e-6;
inicios=[1;find(diff(D(:,2))~=0)+1];
q.modo=p.modo; q.filas=size(D,1); q.orden=D(inicios,2).';
if ~isequal(q.orden,p.marcas)
    error('P2:Secuencia','Secuencia observada %s. Se esperaba %s.',mat2str(q.orden),mat2str(p.marcas));
end
q.avisos={}; q.qc=control; q.pines=p.pines;
q.fsECG=(q.filas-1)/(t(end)-t(1));
q.dtMediana_us=median(dt); q.dtMax_us=max(dt);
q.intervalosLargos=sum(dt>1500); % Marcador de jitter, no conteo de datos perdidos.
q.hzIR=[NaN NaN]; q.fin_s=t(end)+q.dtMediana_us*1e-6;
q.rieles=sum(D(:,3:5)==0 | D(:,3:5)==[4095 262143 262143],1);
if isempty(control)
    q.avisos{end+1}='Falta el QC. No se pueden verificar las conversiones ópticas ni las pérdidas internas.';
else
    q.fin_s=control.duracion_us*1e-6;
    if control.filas~=q.filas || q.fin_s<t(end) || q.fin_s<=0
        error('P2:QC','Las filas o los tiempos del CSV no corresponden al control de la placa.');
    end
    q.hzIR=[control.irOreja control.irDedo]/q.fin_s;
    if any([control.ticksPerdidos control.colaPerdida control.fallosOreja control.fallosDedo control.sinAlineacion]~=0)
        q.avisos{end+1}='El QC indica pérdida, fallo óptico o falta de alineación. Revisa los contadores.';
    end
    if any(abs(q.hzIR/p.fsIR-1)>p.tolFrecuencia)
        q.avisos{end+1}='La frecuencia óptica medida por el firmware se aparta de 400 Hz en más de 1 %.';
    end
    if abs(q.filas-p.fs*q.fin_s)>max(2,0.0002*q.filas)
        q.avisos{end+1}='Hay una diferencia entre el total de filas y la duración del reloj a 1 kHz.';
    end
end
if any(q.rieles>0)
    q.avisos{end+1}='Hay muestras en cero o en el límite superior de algún ADC.';
end
if q.intervalosLargos>0 || abs(q.fsECG/p.fs-1)>p.tolFrecuencia || t(1)>0.002 || q.fin_s-t(end)>0.002
    q.avisos{end+1}='Revisa el espaciado ECG y los extremos. Un intervalo largo por sí solo no demuestra pérdida.';
end
q.inicio_s=t(inicios).'; q.inicio_s(1)=0;
q.duraciones_s=diff([q.inicio_s q.fin_s]);
if any(abs(q.duraciones_s-p.duracion)>p.tolEtapa_s)
    q.avisos{end+1}='Alguna fase difiere más de 0.25 s de la duración programada.';
end
q.avisosPA_s=[]; q.retardoAviso_s=[];
if strcmp(p.modo,'S')
    q.avisosPA_s=q.inicio_s([2 3 5])+[80 100 75];
    if isempty(agenda)
        q.avisos{end+1}='Sin historial de avisos. Se muestran tiempos previstos del manguito.';
    else
        q.avisosPA_s=agenda.reales(p.avisosPA);
        q.retardoAviso_s=agenda.reales-agenda.objetivos;
        if any(abs(q.retardoAviso_s)>p.tolEtapa_s) || any(abs(agenda.pc-agenda.reales)>p.tolEtapa_s)
            q.avisos{end+1}='Hubo desfase de avisos o de recepción. Consulta los tiempos de eventos.';
        end
    end
    % Solo se toman los últimos 120 s útiles. En E2 excluir al menos 20 s.
    fin=[q.inicio_s(3) q.inicio_s(4) q.fin_s];
    ini=max(q.inicio_s([2 3 5])+[0 20 0],fin-120);
    q.ventanas_s=[ini(:) fin(:)];
    q.ultimos40_s=[fin(:)-40 fin(:)];
    q.manguito3_s=q.inicio_s(5)+[75 115];
    if any(fin-ini<120-0.005)
        q.avisos{end+1}='Faltan datos para completar un tramo útil de 120 s.';
    end
    if any(fin-ini<40), error('P2:Duracion','Una fase no alcanza los últimos 40 s de análisis.'); end
    codigos=[1 2 3];
else
    q.ventanas_s=[0 q.fin_s]; q.ultimos40_s=[]; q.manguito3_s=[];
    codigos=0;
end
% Rejilla común. Sin extrapolar después de la última actualización óptica.
r.t_s=(t(1):1/p.fs:t(end)).';
r.etapa=interp1(t,D(:,2),r.t_s,'nearest');
r.ecg=interp1(t,D(:,3),r.t_s,'pchip',NaN);
r.ecg=quitarHuecos(r.ecg,r.t_s,t,0.005);
q.cambiosIR_Hz=zeros(1,2); q.pausaIR_ms=zeros(1,2);
for j=1:2
    y=D(:,j+3);
    idx=[true;diff(y)~=0]; % Anexo B. La primera fila no es un flanco comprobado.
    tx=t(idx); yx=y(idx);
    q.cambiosIR_Hz(j)=(numel(tx)-1)/(t(end)-t(1));
    q.pausaIR_ms(j)=1000*max(diff([tx;t(end)]));
    u=nan(size(r.t_s));
    if numel(tx)>=4
        u=interp1(tx,yx,r.t_s,'spline',NaN);
        u=quitarHuecos(u,r.t_s,tx,p.maxPausaIR_s);
    end
    if j==1, r.oreja=u; else, r.dedo=u; end
end
if any(q.pausaIR_ms>1000*p.maxPausaIR_s)
    q.avisos{end+1}='Un IR se mantuvo igual más de 50 ms. Se excluyen los huecos prolongados.';
end
if max(D(:,3))==min(D(:,3))
    q.avisos{end+1}='El ECG es constante. Revisa la conexión del AD8232.';
end
n=numel(codigos); q.codigos=codigos;
q.SNR_dB=nan(n,3); q.SNR40_dB=nan(n,3);
q.IRmed_pct=nan(n,2); q.IRfuera_pct=nan(n,2); q.IRmin_pct=nan(n,2); q.IRmax_pct=nan(n,2);
q.filasUtiles=zeros(n,1); q.filas40=zeros(n,1);
r.tramoUtil=false(size(r.t_s)); r.ultimos40=false(size(r.t_s));
for i=1:n
    ab=q.ventanas_s(i,:);
    orig=t>=ab(1) & t<ab(2) & D(:,2)==codigos(i);
    q.filasUtiles(i)=sum(orig);
    if q.filasUtiles(i)==0, error('P2:Vacio','Tramo vacío.'); end
    dc=D(orig,4:5)*(100/262143);
    q.IRmed_pct(i,:)=median(dc,1); q.IRmin_pct(i,:)=min(dc,[],1); q.IRmax_pct(i,:)=max(dc,[],1);
    q.IRfuera_pct(i,:)=100*mean(dc<p.rango(1) | dc>p.rango(2),1);
    k=r.t_s>=ab(1) & r.t_s<ab(2) & r.etapa==codigos(i);
    r.tramoUtil=r.tramoUtil | k;
    q.SNR_dB(i,:)=medir(r,k);
    if strcmp(p.modo,'S')
        a40=q.ultimos40_s(i,1);
        k40=k & r.t_s>=a40;
        r.ultimos40=r.ultimos40 | k40;
        q.filas40(i)=sum(orig & t>=a40);
        q.SNR40_dB(i,:)=medir(r,k40);
    end
end
if any(q.IRfuera_pct(:)>0)
    q.avisos{end+1}='Parte de la señal IR sale de 40-75 % en los tramos útiles. Revisa los porcentajes.';
end
val=q.SNR_dB(:,2:3);
if strcmp(p.modo,'S'), val=[val; q.SNR40_dB(:,2:3)]; end
q.cumpleSNR=all(isfinite(val(:)) & val(:)>=p.snrMin);
if ~q.cumpleSNR
    q.avisos{end+1}='Alguna PPG tiene SNR menor de 12 dB o no se pudo evaluar.';
end
if any(~isfinite(q.SNR_dB(:,1)))
    q.avisos{end+1}='El ECG no permite calcular la SNR de algún tramo.';
end
q.sinAlertas=isempty(q.avisos);
% Filtrado solo para las gráficas y el análisis posterior, nunca para el CSV o la SNR.
r.ecgFiltrado=filtrarSenal(r.ecg,35);
r.orejaFiltrada=filtrarSenal(r.oreja,15);
r.dedoFiltrado=filtrarSenal(r.dedo,15);
end

function x = quitarHuecos(x,u,t,maximo)
mal=find(diff(t)>maximo);
for j=1:numel(mal)
    a=mal(j);
    i=max(1,floor((t(a)-u(1))*1000)+1):min(numel(u),ceil((t(a+1)-u(1))*1000)+1);
    b=i(u(i)>t(a) & u(i)<t(a+1));
    x(b)=NaN;
end
end

function v = medir(r,k)
m=[r.ecg(k) r.oreja(k) r.dedo(k)];
% Los últimos 1-3 ms pueden quedar fuera del soporte del spline.
% No se rellenan. Un hueco interno sigue invalidando la SNR de ese canal.
for j=2:3
    i=find(isfinite(m(:,j)),1,'last');
    if ~isempty(i) && size(m,1)-i<=4, m=m(1:i,:); end
end
v=calcularSNR(m);
end

function snr = calcularSNR(x)
% Welch ANTES del pasabanda. Columnas ECG, oreja y dedo a 1 kHz.
% Hann simétrica de 4 s, salto de 2 s. Frecuencias cada 0.25 Hz.
fs=1000; n=4*fs; paso=n/2;
w=0.5-0.5*cos(2*pi*(0:n-1)'/(n-1));
f=(0:n/2)'*(fs/n);
bandas=[0.5 35 40 100; 0.5 12 15 35; 0.5 12 15 35];
snr=nan(1,3);
if size(x,1)<n, return; end
for k=1:3
    v=x(:,k);
    if any(~isfinite(v)) || max(v)==min(v), continue; end
    acumulada=zeros(n/2+1,1); m=0;
    for a=1:paso:numel(v)-n+1
        tramo=v(a:a+n-1);
        X=fft((tramo-mean(tramo)).*w);
        acumulada=acumulada+abs(X(1:n/2+1)).^2;
        m=m+1;
    end
    psd=acumulada/(m*fs*sum(w.^2));
    psd(2:end-1)=2*psd(2:end-1);
    S=f>=bandas(k,1) & f<=bandas(k,2);
    N=f>=bandas(k,3) & f<=bandas(k,4);
    ps=trapz(f(S),psd(S)); pn=trapz(f(N),psd(N));
    if ps>0 && pn>0, snr(k)=10*log10(ps/pn); end
end
end

function y = filtrarSenal(x,superior)
% Butterworth pasa banda de orden total 4 a 1000 Hz por pasada.
% Son las secciones de segundo orden equivalentes a
% [z,p,k]=butter(2,[0.5 superior]/500,'bandpass'); sos=zp2sos(z,p,k);
% El orden del prototipo se duplica al transformar a pasa banda.
% Los coeficientes precalculados permiten usar MATLAB sin toolboxes.
if superior==35
    sos = [0.010156716563986831 0.020313433127973662 0.010156716563986831 1 -1.6985188674231146 0.73926217420919516
           1 -2 1 1 -1.9955605517601627 0.9955706793160346];
elseif superior==15
    sos = [0.0019483093586510156 0.0038966187173020313 0.0019483093586510156 1 -1.8751672354939093 0.88300732945896443
           1 -2 1 1 -1.9955776574746402 0.99558815583472449];
else
    error('P2:Filtro','Se admite ECG a 35 Hz o PPG a 15 Hz.');
end
y = nan(size(x));
% Conservar huecos y evitar que el filtro pase por segmentos sin datos.
lim = diff([false; isfinite(x); false]);
ini = find(lim==1); fin = find(lim==-1)-1;
for i=1:numel(ini)
    ind = ini(i):fin(i);
    if numel(ind)<30, continue; end
    u = x(ind)-mean(x(ind));
    L = min(3000,numel(u)-1);
    v = [2*u(1)-u(L+1:-1:2); u; 2*u(end)-u(end-1:-1:end-L)];
    if exist('filtfilt','file')==2 && exist('OCTAVE_VERSION','builtin')==0
        try
            v = filtfilt(sos,1,v);
        catch
            v = doblePasada(sos,v);
        end
    else
        v = doblePasada(sos,v);
    end
    y(ind) = v(L+1:end-L);
end
end

function v = doblePasada(sos,v)
% Alternativa de fase cero con reflexión e inicio en estado estacionario.
for pasada=1:2
    for j=1:size(sos,1)
        b=sos(j,1:3); a=sos(j,4:6);
        dc = sum(b)/sum(a);
        zi = [dc-b(1); b(3)-a(3)*dc]*v(1);
        v = filter(b,a,v,zi);
    end
    v=flipud(v);
end
end

function mostrarCalidad(q,p)
control=q.qc;
id=q.id;
fprintf('\n%s | %d filas | %.3f s | ECG %.2f Hz | IR oreja %.2f Hz, dedo %.2f Hz (QC)\n', ...
    id,q.filas,q.fin_s,q.fsECG,q.hzIR(1),q.hzIR(2));
fprintf('Etapas %s. Duración medida en segundos %s\n',mat2str(q.orden),mat2str(q.duraciones_s,6));
fprintf('Paso de tiempo mediano %.0f us, máximo %.0f us. Intervalos >1500 us: %d.\n', ...
    q.dtMediana_us,q.dtMax_us,q.intervalosLargos);
if ~isempty(control)
    fprintf('QC | ticks perdidos %d | cola %d | fallos oreja %d, dedo %d | sin alinear %d\n', ...
        control.ticksPerdidos,control.colaPerdida,control.fallosOreja,control.fallosDedo,control.sinAlineacion);
end
for i=1:numel(q.codigos)
    fprintf('%s | SNR en dB, ECG %.1f, oreja %.1f, dedo %.1f\n',p.titulo{i},q.SNR_dB(i,:));
    fprintf('  IR mediana %5.1f%% / %5.1f%%. Fuera de rango %6.3f%% / %6.3f%% (oreja / dedo).\n', ...
        q.IRmed_pct(i,:),q.IRfuera_pct(i,:));
    if strcmp(p.modo,'S')
        fprintf('  Últimos 40 s [%.3f, %.3f) | SNR en dB %.1f / %.1f / %.1f\n', ...
            q.ultimos40_s(i,:),q.SNR40_dB(i,:));
    end
end
if q.sinAlertas
    fprintf('Sin alertas automáticas. Revisa las ondas y confirma la colocación física.\n');
else
    for i=1:numel(q.avisos), fprintf('REVISAR | %s\n',q.avisos{i}); end
end
end

function guardarResumen(base,q)
fid=fopen([base '_calidad.csv'],'wt');
if fid<0, error('P2:Resumen','No se puede guardar el resumen. El CSV crudo está intacto.'); end
cerrar=onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,['Etapa,Desde_s,Hasta_s,Filas,Inicio40_s,Fin40_s,Filas40,' ...
    'SNR_ECG_dB,SNR_Oreja_dB,SNR_Dedo_dB,SNR40_ECG_dB,SNR40_Oreja_dB,SNR40_Dedo_dB,' ...
    'OrejaMed_pct,DedoMed_pct,OrejaFuera_pct,DedoFuera_pct,OrejaMin_pct,DedoMin_pct,' ...
    'OrejaMax_pct,DedoMax_pct,HzECG,HzIR_Oreja_QC,HzIR_Dedo_QC,SinAlertasGlobal\n']);
for i=1:numel(q.codigos)
    ult=[NaN NaN];
    if ~isempty(q.ultimos40_s), ult=q.ultimos40_s(i,:); end
    v=[q.codigos(i) q.ventanas_s(i,:) q.filasUtiles(i) ult q.filas40(i) ...
        q.SNR_dB(i,:) q.SNR40_dB(i,:) q.IRmed_pct(i,:) q.IRfuera_pct(i,:) ...
        q.IRmin_pct(i,:) q.IRmax_pct(i,:) q.fsECG q.hzIR q.sinAlertas];
    fprintf(fid,'%.9g,',v(1:end-1)); fprintf(fid,'%d\n',v(end));
end
clear cerrar
save([base '_calidad.mat'],'q');
end

% ===== Gráficas al finalizar la captura =====
function mostrarGraficas(base,D,q,r,p)
% Se dibuja solo al final para que la interfaz no frene la UART.
% La vista usa extremos por bloque para conservar picos breves al alejarse.
% El detalle usa todas las muestras de cinco segundos a 1000 Hz.
azul=[0.09 0.27 0.46]; verde=[0.01 0.48 0.43]; rojo=[0.77 0.25 0.16];
col=[azul;verde;rojo]; gris=[0.23 0.30 0.38];
if strcmp(p.modo,'P'), tipo='Piloto'; else, tipo='Protocolo'; end
estado='Sin alertas automáticas'; colorEstado=verde;
if ~q.sinAlertas, estado='Revisar alertas en MATLAB'; colorEstado=rojo; end
f=ventana([tipo ' | Registro completo']);
rotulo(f,[.087 .926 .88 .055],[tipo '   /   ' q.id],17,azul,'bold');
rotulo(f,[.087 .878 .70 .043],sprintf('%d filas    |    ECG %.2f Hz    |    IR oreja %.2f Hz    |    IR dedo %.2f Hz', ...
    q.filas,q.fsECG,q.hzIR(1),q.hzIR(2)),10,gris,'normal');
rotulo(f,[.732 .878 .25 .043],estado,10,colorEstado,'bold');
banda=axes('Parent',f,'Position',[.092 .785 .875 .079]); hold(banda,'on');
if strcmp(p.modo,'S')
    txt={'Inicio (0)','Reposo (1)','Estabilizar','Piernas (2)','Recup. (0)','Prensión y posprensión (3)'};
    t=[0 q.inicio_s(2:3) q.inicio_s(3)+20 q.inicio_s(4:5) q.fin_s];
    pal=[.90 .93 .96; .82 .90 .98; 1 .90 .72; .79 .93 .88; .90 .93 .96; .99 .86 .80];
    txt{3}='20 s';
else
    txt={'Etapa 0   /   Mantener en reposo'}; t=[0 q.fin_s]; pal=[.82 .90 .98];
end
for i=1:numel(txt)
    patch(banda,t([i i+1 i+1 i]),[0 0 1 1],pal(i,:),'EdgeColor','w');
    text(banda,mean(t(i:i+1)),0.5,txt{i},'HorizontalAlignment','center', ...
        'FontSize',9,'FontWeight','bold','Color',azul);
end
axis(banda,[0 q.fin_s 0 1]); axis(banda,'off');
labels={'ECG (cuentas)','Oreja (% ADC)','Dedo (% ADC)'};
h=gobjects(3,1);
for k=1:3
    h(k)=axes('Parent',f,'Position',[.092 .575-.22*(k-1) .875 .182]);
    ax=h(k); hold(ax,'on');
    y=D(:,k+2);
    if k==1
        lim=[0 4095];
    else
        y=100*y/262143;
        lim=[max(0,min(35,min(y)-3)) min(100,max(80,max(y)+3))];
        patch(ax,[0 q.fin_s q.fin_s 0],[40 40 75 75],[.93 .98 .95],'EdgeColor','none');
    end
    for i=1:size(q.ultimos40_s,1)
        v=q.ultimos40_s(i,:);
        patch(ax,v([1 2 2 1]),lim([1 1 2 2]),[1 .942 .795],'EdgeColor','none');
    end
    if k>1
        for z=[40 75]
            line(ax,[0 q.fin_s],[z z],'Color',verde,'LineStyle',':');
        end
    end
    [tx,vy]=extremos(D(:,1)*1e-6,y);
    plot(ax,tx,vy,'Color',col(k,:),'LineWidth',0.75);
    for z=q.inicio_s(2:end)
        line(ax,[z z],lim,'Color',[.6 .66 .71],'LineStyle',':');
    end
    for z=q.avisosPA_s
        line(ax,[z z],lim,'Color',[.67 .19 .08],'LineStyle','--','LineWidth',1.2);
    end
    xlim(ax,[0 q.fin_s]); ylim(ax,lim);
    ylabel(ax,labels{k},'FontWeight','bold','Color',col(k,:));
    estilo(ax);
    if k<3, set(ax,'XTickLabel',[]); else, xlabel(ax,'Tiempo del ESP32 (s)'); end
end
linkaxes(h,'x');
if strcmp(p.modo,'P')
    pie='Verde claro = objetivo IR de 40 a 75 % del ADC. Comprueba el pulso en la figura de detalle.';
else
    pie=sprintf('Verde = objetivo IR   |   Amarillo = últimos 40 s   |   Línea roja = aviso del manguito a %.2f, %.2f y %.2f s',q.avisosPA_s);
end
rotulo(f,[.087 .012 .89 .045],pie,10,gris,'normal');
set(f,'Visible','on'); drawnow;
exportar(f,[base '_registro.png']);

g=ventana([tipo ' | Detalle de las señales']);
rotulo(g,[.075 .924 .88 .055],[tipo '   /   Ondas en la misma escala de tiempo'],17,azul,'bold');
rotulo(g,[.075 .874 .90 .042],'ECG 0.5–35 Hz y PPG 0.5–15 Hz   |   Amplitud en cuentas filtradas   |   Tiempo en segundos desde S',10,gris,'normal');
ondas={r.ecgFiltrado,r.orejaFiltrada,r.dedoFiltrado};
tit={'ECG','Oreja','Dedo'};
n=numel(q.codigos);
ancho=(.895-.05*(n-1))/n;
for i=1:n
    if strcmp(p.modo,'P')
        ini=max(r.t_s(1),(q.fin_s-5)/2); sn=q.SNR_dB(i,:);
    else
        ini=q.ultimos40_s(i,1)+15; sn=q.SNR40_dB(i,:);
    end
    fin=min(ini+5,r.t_s(end)); idx=r.t_s>=ini & r.t_s<=fin;
    izq=.078+(ancho+.05)*(i-1);
    rotulo(g,[izq-.004 .808 ancho+.01 .05],p.titulo{i},12,azul,'bold');
    hg=gobjects(3,1);
    for k=1:3
        ax=axes('Parent',g,'Position',[izq .619-.255*(k-1) ancho .174]);
        hg(k)=ax;
        u=ondas{k};
        plot(ax,r.t_s(idx),u(idx),'LineWidth',1.15,'Color',col(k,:));
        xlim(ax,[ini fin]); estilo(ax);
        if i==1, ylabel(ax,tit{k},'FontWeight','bold','Color',col(k,:)); end
        if k==3, xlabel(ax,'Tiempo (s)'); end
        c=gris;
        if ~isfinite(sn(k)) || (k>1 && sn(k)<12), c=rojo; end
        text(ax,.018,.91,sprintf('SNR %.1f dB',sn(k)),'Units','normalized', ...
            'Color',c,'FontSize',9,'BackgroundColor','w','VerticalAlignment','top','Margin',1);
    end
    linkaxes(hg,'x');
end
if n==1
    nota='Se muestran hasta 5 s. La SNR se calcula sobre el piloto completo, antes de filtrar.';
else
    nota='Cada columna muestra 5 s de los últimos 40 s de su etapa. La SNR corresponde a esos 40 s, antes del filtro.';
end
rotulo(g,[.072 .004 .91 .035],nota,10,gris,'normal');
set(g,'Visible','on'); drawnow;
exportar(g,[base '_detalle.png']);
end

function f=ventana(titulo)
f=figure('Name',titulo,'NumberTitle','off','Color','w','Visible','off','Units','normalized', ...
    'Position',[.055 .08 .875 .81],'PaperPositionMode','auto','InvertHardcopy','off');
end

function rotulo(f,pos,t,sz,c,peso)
% Un solo eje invisible a pantalla completa. annotation es lento con varios rótulos.
ax=findobj(f,'Type','axes','Tag','rotulos');
if isempty(ax)
    ax=axes('Parent',f,'Position',[0 0 1 1],'Visible','off','Tag','rotulos','HitTest','off');
end
text(ax,pos(1),pos(2)+pos(4)/2,t,'Units','normalized','Interpreter','none','FontSize',sz, ...
    'FontWeight',peso,'Color',c,'VerticalAlignment','middle','HorizontalAlignment','left');
end

function estilo(ax)
set(ax,'Box','off','TickDir','out','FontSize',9,'XColor',[.25 .31 .39], ...
    'YColor',[.25 .31 .39],'XGrid','on','YGrid','on','GridAlpha',.12,'Layer','top');
end

function exportar(f,archivo)
try
    if exist('exportgraphics','file')==2 && exist('OCTAVE_VERSION','builtin')==0
        exportgraphics(f,archivo,'Resolution',110);
    else
        print(f,archivo,'-dpng','-r110');
    end
catch err
    warning('P2:PNG','Figura visible. Falló el guardado de %s. %s',archivo,err.message);
end
end

function [tx,v]=extremos(t,y)
paso=ceil(numel(t)/2400);
if paso<3, tx=t; v=y; return; end
n=floor(numel(y)/paso);
Y=reshape(y(1:n*paso),paso,n);
[~,a]=min(Y,[],1); [~,b]=max(Y,[],1);
ii=sort([a;b],1)+(0:n-1)*paso;
ii=[ii(:);(n*paso+1:numel(t))'];
tx=t(ii); v=y(ii);
end

% ===== Bitácora de la toma S, después de cerrar el puerto =====
function registrarBitacora(raiz,id)
ruta=fullfile(raiz,'Bitacora_P2_Sujetos.csv');
cab=['ID_Sujeto,Iniciales,Edad,Sexo,Estatura_cm,Peso_kg,Long_Brazo_cm,Long_Oreja_cm,' ...
     'SBP1,DBP1,FC1,SBP2,DBP2,FC2,SBP3,DBP3,FC3'];
personales={'Iniciales sin espacios','Edad (años)','Sexo (H o M)', ...
    'Estatura (cm)','Peso (kg)','Horquilla esternal a índice derecho (cm)', ...
    'Horquilla esternal a lóbulo derecho (cm)'};
medidas={'Reposo, SBP1 (mmHg)','Reposo, DBP1 (mmHg)','Reposo, FC1 (lpm)', ...
    'Piernas elevadas, SBP2 (mmHg)','Piernas elevadas, DBP2 (mmHg)','Piernas elevadas, FC2 (lpm)', ...
    'Tras soltar, SBP3 (mmHg)','Tras soltar, DBP3 (mmHg)','Tras soltar, FC3 (lpm)'};
etiquetas=[personales medidas];
valores=repmat({''},16,1);
while true
    a=inputdlg(personales,['Datos de ' id],repmat([1 43],7,1),valores(1:7));
    if isempty(a)
        fprintf('Bitácora cancelada. La captura se conserva.\n');
        return
    end
    b=inputdlg(medidas,'Lecturas del manguito izquierdo',repmat([1 43],9,1),valores(8:16));
    if isempty(b)
        fprintf('Bitácora cancelada. La captura se conserva.\n');
        return
    end
    valores=[a(:); b(:)];
    campos=reshape(valores,1,[]);
    campos{1}=upper(strtrim(campos{1}));
    campos{3}=upper(strtrim(campos{3}));
    aviso='';
    if isempty(regexp(campos{1},'^[A-ZÁÉÍÓÚÜÑ.]+$','once')) || ~any(strcmp(campos{3},{'H','M'}))
        aviso='Revisa las iniciales sin espacios y el sexo (H o M).';
    end
    for k=[2 4:16]
        if ~isempty(aviso), break; end
        v=str2double(strrep(strtrim(campos{k}),',','.'));
        if ~isreal(v) || ~isfinite(v) || v<=0 || (k==2 && v~=fix(v))
            aviso=['Revisa el campo ' etiquetas{k} '.'];
            break
        end
        campos{k}=sprintf('%.10g',v);
    end
    for k=[8 11 14]
        if ~isempty(aviso), break; end
        if str2double(campos{k})<=str2double(campos{k+1})
            aviso=sprintf('Revisa la presión sistólica y diastólica de la etapa %d.',1+(k-8)/3);
        end
    end
    if isempty(aviso), break; end
    uiwait(warndlg(aviso,'Bitácora'));
end
texto=cab;
if isfile(ruta), texto=strtrim(fileread(ruta)); end
lineas=regexp(texto,'\r?\n','split');
if ~strcmp(lineas{1},cab), error('P2:Cabecera','La bitácora tiene otra estructura. Se conserva sin cambios.'); end
h=0; m=0;
for k=2:numel(lineas)
    fila=strsplit(lineas{k},',','CollapseDelimiters',false);
    if numel(fila)~=17, error('P2:Campos','Revisa la fila %d de la bitácora existente.',k); end
    if strcmpi(fila{1},id), error('P2:Repetido','El ID ya está en la bitácora. No se sobrescribió.'); end
    h=h+strcmpi(fila{4},'H'); m=m+strcmpi(fila{4},'M');
end
h=h+strcmp(campos{3},'H'); m=m+strcmp(campos{3},'M');
if h>3 || m>3 || numel(lineas)>6
    warning('P2:Balance','Verifica el requisito de seis personas distintas, 3 H y 3 M.');
end
tmp=[tempname(raiz) '.csv'];
fid=fopen(tmp,'wb');
if fid<0, error('P2:Escritura','No se puede escribir la bitácora.'); end
c=onCleanup(@() fclose(fid));
fprintf(fid,'%s\n%s\n',texto,strjoin([{id} campos],','));
[msg,codigo]=ferror(fid);
if codigo~=0, error('P2:Disco','Bitácora sin cambios. %s',msg); end
clear c
[ok,msg]=movefile(tmp,ruta,'f');
if ~ok, error('P2:Disco','No se pudo actualizar la bitácora. %s',msg); end
fprintf('Bitácora actualizada. %d H y %d M. Verifica que sean personas distintas.\n',h,m);
end