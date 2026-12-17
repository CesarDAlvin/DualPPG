function s=analisis_ProyectoFinal_Indi_v3(entrada,bitacora,graficas,opciones)
% ANALISIS_PROYECTOFINAL_INDI_V3  ECG y Dual-PPG de una sola toma S.
% s=analisis_ProyectoFinal_Indi_v3('P2_CADAA_SUJ01');
% s=analisis_ProyectoFinal_Indi_v3('P2_CADAA_SUJ02',[],false); % solo CSV
% Al ejecutar sin argumentos pregunta por el ID o por una ruta de archivo.
% Colocar datos/<ID>.csv y datos/Bitacora_P2_Sujetos.csv junto al programa.
% También admite una ruta de bitácora como segundo argumento. El control
% <ID>_control.mat se lee si existe. No se modifican los archivos de entrada.
%
% Un CSV rectangular en datos/resultados_v3/<ID>/<ID>_individual.csv.
% Tipo distingue ETAPA, CALIDAD, LATIDO, CAMBIO, MODELO, RESIDUO, SUJETO y AVISO.
% Se usan exclusivamente los últimos 40 s de cada marca, según el punto 5.3.
% En ETAPA, Desde_rel_s y Hasta_rel_s cuentan desde la marca de cada etapa.
% En LATIDO, Valido significa par dual positivo. En ETAPA, Usar_en_ajustes
% exige también calidad de la etapa. PAT_solo_dedo y dPTT_firmado son
% diagnósticos sin la condición dPTT>0. La PWV solo se define para dPTT>0.
% La práctica pide SNR >= 12 dB en ambas PPG. Los mínimos de 3 pares
% y 50 % de las R son controles internos ajustables para no interpretar
% una media basada en unos pocos latidos como representativa de la etapa.
% Configuración opcional: destino, minPares, fraccionMin,
% polaridad [ECG oreja dedo], mostrar, dpi y figuras. 6 es el diagnóstico
% temporal de signo. Se añade automáticamente si hay pares no positivos.
% Para agrupar, ejecutar analisis_ProyectoFinal_Grupal una vez por cohorte.
s=[];
if nargin<1 || isempty(entrada)
    entrada=strtrim(input('ID o ruta del CSV de la toma S: ','s'));
    if isempty(entrada), return; end
end
if nargin<2, bitacora=''; end
if nargin<3 || isempty(graficas), graficas=true; end
if nargin<4 || isempty(opciones), opciones=struct(); end
o=struct('polaridad',[0 -1 -1],'minPares',3,'figuras',1:5,'formato','png','fraccionMin',.5, ...
    'dpi',450,'mostrar',false,'destino','');
autoFig=~isfield(opciones,'figuras');
campos=fieldnames(opciones);
for i=1:numel(campos)
    if ~isfield(o,campos{i}), error('P5:Config','Opción desconocida: %s',campos{i}); end
    o.(campos{i})=opciones.(campos{i});
end
if ~isequal(size(o.polaridad),[1 3]) || ~ismember(o.polaridad(1),[-1 0 1]) || any(abs(o.polaridad(2:3))~=1)
    error('P5:Config','Usa [ECG oreja dedo] con ECG en -1/0/1 y PPG en -1/1.');
end
if ~strcmpi(char(o.formato),'png'), error('P5:Config','Esta versión solamente genera PNG. Omite formato o usa png.'); end
if ~isnumeric(o.figuras) || ~all(ismember(o.figuras(:),1:6))
    error('P5:Config','Usa números de figura de 1 a 6.');
end
validateattributes(o.fraccionMin,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
validateattributes(o.dpi,{'numeric'},{'scalar','integer','positive','finite'});
validateattributes(o.minPares,{'numeric'},{'scalar','integer','positive','finite'});
validateattributes(o.mostrar,{'logical','numeric'},{'scalar','binary'});
validateattributes(graficas,{'logical','numeric'},{'scalar','binary'});
[archivo,carpeta,id]=ubicar(entrada);
if isempty(bitacora), bitacora=fullfile(carpeta,'Bitacora_P2_Sujetos.csv'); end
ref=leerBitacora(char(bitacora),id);
fprintf('Análisis individual de %s\n',id);
D=leerCSV(archivo);
[q,r]=preparar(D,archivo);
[R,signo]=detectarR(r.ecgF,o.polaridad(1),270);
[b,sg,av]=fiduciales(r,ref.distancia_m,o,R,signo);
q.avisos=[q.avisos av];
s=resumir(id,q,b,ref,sg,o);
[s.modelos,s.predicciones]=modelar(s);
s.latidos=b; s.ejemplos=elegirEjemplos(r,b);
s.cambioValido=all([s.etapas(1:2).incluir]);
if ~s.cambioValido, s.avisos{end+1}='Cambio E2-E1 solo descriptivo por calidad insuficiente.'; end
if ~all([s.modelos.ajustado])
    s.avisos{end+1}='Hay modelos no ajustables. Se requieren tres etapas útiles, presión y variación de x.';
end
s.archivo=archivo; s.opciones=o;
if isempty(o.destino), o.destino=fullfile(carpeta,'resultados_v3'); end
s.directorio=fullfile(char(o.destino),id); crearCarpeta(s.directorio);
s.salida=fullfile(s.directorio,[id '_individual.csv']); s.tablas={s.salida}; s.figuras={};
if autoFig && any([s.etapas.nopos]>0), o.figuras(end+1)=6; end
if ~any([s.modelos.ajustado]), o.figuras=o.figuras(~ismember(o.figuras,[4 5])); end
if graficas && ~isempty(o.figuras)
    [s.figuras,av]=exportarFiguras(s.directorio,s,r,s.latidos,D,o);
    s.avisos=[s.avisos av];
end
s.registros=consolidar(s);
guardarCSV(s.salida,s.registros);
imprimir(s);
end

function crearCarpeta(ruta)
if ~isfolder(ruta)
    [ok,msg]=mkdir(ruta);
    if ~ok, error('P5:Disco','No se pudo crear %s. %s',ruta,msg); end
end
end


% ===== Archivos de entrada =====
function [archivo,carpeta,id]=ubicar(entrada)
% Acepta el ID de la toma o la ruta de su CSV crudo.
if ~(ischar(entrada) && isrow(entrada)) && ~(isstring(entrada) && isscalar(entrada))
    error('P5:Entrada','Indica el ID de una sola persona o la ruta de su CSV.');
end
[d,id,ext]=fileparts(strtrim(char(entrada)));
if isempty(regexp(id,'^[A-Za-z0-9_-]+$','once')) || (~isempty(ext) && ~strcmpi(ext,'.csv')) || ...
        ~isempty(regexpi(id,'(_individual|_resultados|_etapas|_modelos|_latidos|_residuos|_cambios|_calidad|^Bitacora_P2_Sujetos)$','once'))
    error('P5:Entrada','Indica el ID de la toma S, por ejemplo P2_AARC_SUJ01.');
end
raiz=fileparts(mfilename('fullpath'));
if isempty(d), rutas={fullfile(pwd,'datos'),pwd,fullfile(raiz,'datos'),raiz}; else, rutas={d}; end
for k=1:numel(rutas)
    carpeta=rutas{k}; archivo=fullfile(carpeta,[id '.csv']);
    if isfile(archivo), return; end
end
error('P5:Ruta','No se encontró %s.csv. Verifica el ID o indica la ruta.',id);
end

function D=leerCSV(f)
% Lectura estricta del crudo: cabecera exacta y cinco enteros por fila.
cab='Tiempo_us,Etapa,ECG,PPG_OREJA_IR,PPG_DEDO_IR';
txt=fileread(f);
txt=strrep(strrep(txt,char([239 187 191]),''),char(13),'');
if ~isempty(txt) && double(txt(1))==65279, txt=txt(2:end); end
k=find(txt==10,1);
if isempty(k) || ~strcmp(txt(1:k-1),cab)
    error('P5:Cabecera','La cabecera debe ser exactamente %s.',cab);
end
body=txt(k+1:end);
if ~isempty(body) && body(end)~=10, body(end+1)=10; end
n=sum(body==10);
v=sscanf(body,'%f,%f,%f,%f,%f');
if numel(v)~=5*n
    error('P5:Formato','El CSV tiene filas incompletas o no numéricas (%d filas, %d valores).',n,numel(v));
end
D=reshape(v,5,[]).';
if size(D,1)<2 || any(~isfinite(D(:))) || any(D(:)<0) || any(D(:)~=fix(D(:))) || ...
        any(D(:,1)>4294967295 | D(:,2)>3 | D(:,3)>4095 | D(:,4)>262143 | D(:,5)>262143)
    error('P5:Crudo','El CSV debe tener cinco columnas enteras dentro del rango del ADC.');
end
end

function ref=leerBitacora(f,id)
% La fila se busca por ID_Sujeto, nunca por número de fila.
if ~isfile(f), error('P5:Bitacora','No se encontró %s.',f); end
txt=strrep(fileread(f),char([239 187 191]),'');
if isempty(strtrim(txt)), error('P5:Bitacora','La bitácora está vacía.'); end
L=regexp(strtrim(txt),'\r\n|\n|\r','split');
if ~isempty(L{1}) && double(L{1}(1))==65279, L{1}=L{1}(2:end); end
sep=','; if any(L{1}==';'), sep=';'; elseif any(L{1}==char(9)), sep=char(9); end
col=separar(L{1},sep);
if sum(strcmpi('ID_Sujeto',col))~=1, error('P5:ID','La bitácora debe tener una columna ID_Sujeto.'); end
fila=[];
for i=2:numel(L)
    if isempty(strtrim(L{i})), continue; end
    c=separar(L{i},sep);
    if ~strcmpi(campo(c,col,'ID_Sujeto'),id), continue; end
    if ~isempty(fila), error('P5:Duplicado','El ID %s aparece más de una vez en la bitácora.',id); end
    if numel(c)~=numel(col), error('P5:Bitacora','Revisa el número de columnas de la fila de %s.',id); end
    fila=c;
end
if isempty(fila), error('P5:SinID','No hay fila para %s en %s.',id,f); end
ref.Iniciales=campo(fila,col,'Iniciales'); ref.Sexo=upper(campo(fila,col,'Sexo'));
ref.Edad=valor(fila,col,'Edad'); ref.Estatura_cm=valor(fila,col,'Estatura_cm');
ref.Peso_kg=valor(fila,col,'Peso_kg');
brazo=valor(fila,col,'Long_Brazo_cm'); oreja=valor(fila,col,'Long_Oreja_cm');
ref.Long_Brazo_cm=brazo; ref.Long_Oreja_cm=oreja;
ref.distancia_m=NaN;                       % Delta L = L_brazo - L_oreja
if brazo>oreja, ref.distancia_m=(brazo-oreja)/100; end
ref.pa=nan(3,3);                           % filas: etapa; columnas: SBP, DBP, FC
for j=1:3
    v=[valor(fila,col,sprintf('SBP%d',j)) valor(fila,col,sprintf('DBP%d',j)) valor(fila,col,sprintf('FC%d',j))];
    if v(1)<=v(2)
        warning('P5:PA','%s, etapa %d: revisa SBP y DBP. Se omite ese par.',id,j); v(1:2)=NaN;
    end
    ref.pa(j,:)=v;
end
end

function c=separar(linea,sep)
c=strsplit(linea,sep,'CollapseDelimiters',false);
for i=1:numel(c)
    v=strtrim(c{i});
    if numel(v)>1 && v(1)=='"' && v(end)=='"', v=v(2:end-1); end
    c{i}=strtrim(v);
end
end

function s=campo(c,col,n)
j=find(strcmpi(col,n),1);
if isempty(j) || j>numel(c), s=''; else, s=c{j}; end
end

function v=valor(c,col,n)
v=str2double(strrep(campo(c,col,n),',','.'));
if ~isscalar(v) || ~isreal(v) || ~isfinite(v) || v<=0, v=NaN; end
end

% ===== 5.1 Tiempo, ZOH -> spline a 1 kHz y SNR (antes de filtrar) =====
function [q,r]=preparar(D,archivo)
fs=1000; fsIR=400; esperado=[0 1 2 0 3];
t=D(:,1)*1e-6; dt=diff(D(:,1));
if any(dt<=0), error('P5:Tiempo','Tiempo_us debe ser estrictamente creciente.'); end
ini=[1;find(diff(D(:,2))~=0)+1];
q.orden=D(ini,2).';
if ~isequal(q.orden,esperado)
    error('P5:Secuencia','Etapas observadas %s; se esperaba %s (toma S completa, no piloto).',mat2str(q.orden),mat2str(esperado));
end
q.filas=size(D,1); q.avisos={}; q.fsECG=(q.filas-1)/(t(end)-t(1));
q.fin_s=t(end)+median(dt)*1e-6;
[folder,idn]=fileparts(archivo);
m=fullfile(folder,[idn '_control.mat']);
q.control=false; q.contadores=nan(1,8);
if isfile(m)                                   % contadores del ESP32 (opcional)
    mc=load(m);
    if isfield(mc,'control') && ~isempty(mc.control)
        c=mc.control;
        campos={'duracion_us','ticksPerdidos','colaPerdida','fallosOreja','fallosDedo','sinAlineacion','irOreja','irDedo'};
        if ~isstruct(c) || ~isscalar(c) || ~all(isfield(c,campos)) || ~isscalar(c.duracion_us) || ~isfinite(c.duracion_us) || c.duracion_us<=0
            q.avisos{end+1}='Archivo de control incompleto o no válido. Se usa el final del CSV.';
        else
            q.control=true;
            q.contadores=double([double(c.duracion_us) double(c.ticksPerdidos) double(c.colaPerdida) ...
                double(c.fallosOreja) double(c.fallosDedo) double(c.sinAlineacion) double(c.irOreja) double(c.irDedo)]);
            q.fin_s=max(q.fin_s,c.duracion_us*1e-6);
            if any([c.ticksPerdidos c.colaPerdida c.fallosOreja c.fallosDedo c.sinAlineacion]~=0)
                q.avisos{end+1}=sprintf(['Control global del ESP32. Ticks perdidos %d, cola %d, fallos oreja %d, ' ...
                    'fallos dedo %d, sin alineación %d. El contador no localiza la etapa.'],q.contadores(2:6));
            end
            hz=[c.irOreja c.irDedo]/(c.duracion_us*1e-6);
            if any(abs(hz/fsIR-1)>0.01)
                q.avisos{end+1}=sprintf('Frecuencia óptica medida por el ESP32: oreja %.1f Hz, dedo %.1f Hz (se esperan 400).',hz);
            end
        end
    end
end
if ~q.control
    q.avisos{end+1}='Sin contadores del ESP32 verificados. El CSV solo permite revisar la continuidad observable.';
end
% Últimos 40 s por marca. En E3 son posteriores a soltar el ejercitador.
% La coincidencia nominal con la lectura del baumanómetro en E3 es de 35 s.
fin=[t(ini(3)); t(ini(4)); q.fin_s];
q.inicios=t(ini([2 3 5])); q.inicios=q.inicios(:); q.ult40=[fin-40 fin];
if any(fin-t(ini([2 3 5]))<40-1e-9), error('P5:Duracion','Una etapa dura menos de 40 s.'); end
% Cambios observables de código óptico (Anexo B): idx=[true;diff(PPG)~=0].
nombres={'PPG_OREJA_IR','PPG_DEDO_IR'}; tx=cell(1,2); yx=cell(1,2);
% Rejilla y límites en microsegundos enteros para no perder muestras de borde.
r.us=(D(1,1):1000000/fs:D(end,1)).'; r.t_s=r.us*1e-6;
q.ult40=round(q.ult40*1e6)*1e-6;
r.etapa=interp1(t,D(:,2),r.t_s,'nearest');
r.ecg=quitarHuecos(interp1(t,D(:,3),r.t_s,'pchip',NaN),r.t_s,t,0.005);
q.pausa40=zeros(3,2); q.IRmin=nan(3,2); q.IRmax=nan(3,2); q.saturacion=zeros(3,3);
q.dtMax_us=max(dt); q.dtMin_us=min(dt); q.tramosWelch=zeros(3,1);
for c=1:2
    y=D(:,3+c); idx=[true;diff(y)~=0]; tx{c}=t(idx); yx{c}=y(idx);
    [g,k]=max(diff([tx{c};t(end)]));
    if g>1
        q.avisos{end+1}=sprintf('%s no se actualiza durante %.1f s desde t=%.1f s: posible congelamiento.',nombres{c},g,tx{c}(k));
    end
    u=nan(size(r.t_s));
    if numel(tx{c})>=4
        u=quitarHuecos(interp1(tx{c},yx{c},r.t_s,'spline',NaN),r.t_s,tx{c},0.05);
    end
    if c==1, r.oreja=u; else, r.dedo=u; end
    for j=1:3
        tw=tx{c}(tx{c}>=q.ult40(j,1) & tx{c}<q.ult40(j,2));
        q.pausa40(j,c)=max(diff([q.ult40(j,1);tw;q.ult40(j,2)]));
    end
end
r.v40=false(size(r.t_s));
q.SNR=nan(3,3); q.IRmed=nan(3,2); q.IRfuera=nan(3,2); q.hueco=false(3,1); q.rieles=false(3,1);
for j=1:3
    a=q.ult40(j,:);
    lim=round(a*1e6);
    k=r.us>=lim(1) & r.us<lim(2) & r.etapa==j;
    r.v40=r.v40|k;
    [sn,fr,px,nseg]=medir(r,k); q.SNR(j,:)=sn; q.tramosWelch(j)=nseg;
    if j==1, r.f=fr; r.psd=px; end
    w=D(:,1)>=lim(1) & D(:,1)<lim(2) & D(:,2)==j;           % filas crudas de la ventana
    if ~any(w)
        q.hueco(j)=true; q.avisos{end+1}=sprintf('E%d sin datos crudos en la ventana.',j); continue;
    end
    dc=D(w,4:5)*(100/262143);
    q.IRmin(j,:)=min(dc,[],1); q.IRmax(j,:)=max(dc,[],1);
    q.saturacion(j,:)=sum(D(w,3:5)==0 | D(w,3:5)==[4095 262143 262143],1);
    q.IRmed(j,:)=median(dc,1); q.IRfuera(j,:)=100*mean(dc<40 | dc>75,1);
    q.rieles(j)=any(any(D(w,3:5)==0 | D(w,3:5)==[4095 262143 262143]));
    q.hueco(j)=~any(w) || any(diff(t(w))>0.005) || sum(w)<0.99*40*fs;
end
if any(q.rieles), q.avisos{end+1}='Hay muestras en cero o en el tope de algún ADC dentro de una ventana de 40 s.'; end
if any(q.IRfuera(:)>0), q.avisos{end+1}='Parte de la señal IR sale del 40-75 % del rango en una ventana de 40 s.'; end
% Filtrado de fase cero solo para la detección (nunca para la SNR).
r.ecgF=filtrar(r.ecg,35); r.orejaF=filtrar(r.oreja,15); r.dedoF=filtrar(r.dedo,15);
end

function x=quitarHuecos(x,u,t,maximo)
% Invalida lo interpolado dentro de pausas largas entre muestras reales.
mal=find(diff(t)>maximo);
for j=1:numel(mal)
    a=mal(j);
    i=max(1,floor((t(a)-u(1))*1000)+1):min(numel(u),ceil((t(a+1)-u(1))*1000)+1);
    x(i(u(i)>t(a) & u(i)<t(a+1)))=NaN;
end
end

function [v,f,P,nseg]=medir(r,k)
m=[r.ecg(k) r.oreja(k) r.dedo(k)];
for j=2:3      % los últimos ms pueden quedar fuera del soporte del spline
    i=find(isfinite(m(:,j)),1,'last');
    if ~isempty(i) && size(m,1)-i<=4, m=m(1:i,:); end
end
[v,f,P,nseg]=snrWelch(m);
end

function [snr,f,psdTodo,nseg]=snrWelch(x)
% Welch con Hann de 4 s y traslape 50 %. Columnas: ECG, oreja y dedo a 1 kHz.
% PPG: [0.5 12] Hz contra [15 35] Hz. ECG: [0.5 35] Hz contra [40 100] Hz.
fs=1000; n=4*fs; paso=n/2;
w=0.5-0.5*cos(2*pi*(0:n-1)'/(n-1));
f=(0:n/2)'*(fs/n);
bandas=[0.5 35 40 100; 0.5 12 15 35; 0.5 12 15 35];
snr=nan(1,3); psdTodo=nan(n/2+1,3); nseg=0;
if size(x,1)<n, return; end
for k=1:3
    v=x(:,k);
    if any(~isfinite(v)) || max(v)==min(v), continue; end
    P=zeros(n/2+1,1); m=0;
    for a=1:paso:numel(v)-n+1
        tr=v(a:a+n-1);
        X=fft((tr-mean(tr)).*w);
        P=P+abs(X(1:n/2+1)).^2; m=m+1;
    end
    psd=P/(m*fs*sum(w.^2)); psd(2:end-1)=2*psd(2:end-1);
    psdTodo(:,k)=psd; nseg=m;
    S=f>=bandas(k,1) & f<=bandas(k,2); N=f>=bandas(k,3) & f<=bandas(k,4);
    ps=trapz(f(S),psd(S)); pn=trapz(f(N),psd(N));
    if ps>0 && pn>0, snr(k)=10*log10(ps/pn); end
end
end

function y=filtrar(x,superior)
% Butterworth pasabanda de orden 4 (0.5-superior Hz) y fase cero (adelante y
% atrás). Secciones SOS equivalentes a [z,p,k]=butter(2,[0.5 sup]/500,'bandpass').
if superior==35
    sos=[0.010156716563986831 0.020313433127973662 0.010156716563986831 1 -1.6985188674231146 0.73926217420919516
         1 -2 1 1 -1.9955605517601627 0.9955706793160346];
elseif superior==15
    sos=[0.0019483093586510156 0.0038966187173020313 0.0019483093586510156 1 -1.8751672354939093 0.88300732945896443
         1 -2 1 1 -1.9955776574746402 0.99558815583472449];
else
    error('P5:Filtro','Se admite ECG a 35 Hz o PPG a 15 Hz.');
end
y=nan(size(x));
lim=diff([false; isfinite(x); false]);
ini=find(lim==1); fin=find(lim==-1)-1;
for i=1:numel(ini)                 % cada tramo sin huecos por separado
    ind=ini(i):fin(i);
    if numel(ind)<30, continue; end
    u=x(ind)-mean(x(ind));
    L=min(3000,numel(u)-1);
    v=[2*u(1)-u(L+1:-1:2); u; 2*u(end)-u(end-1:-1:end-L)];
    for pasada=1:2
        for j=1:size(sos,1)
            bb=sos(j,1:3); aa=sos(j,4:6); dc=sum(bb)/sum(aa);
            v=filter(bb,aa,v,[dc-bb(1); bb(3)-aa(3)*dc]*v(1));
        end
        v=flipud(v);
    end
    y(ind)=v(L+1:end-L);
end
end

% ===== 5.2 Pico R y máximos de la primera derivada =====
function [b,sg,avisos]=fiduciales(r,d,o,R,sgE)
avisos={};
sg=[sgE o.polaridad(2:3)];
d1=pendiente(r.orejaF*sg(2)); d2=pendiente(r.dedoF*sg(3));
n=numel(R); b.R=R; b.tR=r.t_s(R); b.marca=r.etapa(R); b.v40=r.v40(R);
b.O=nan(n,1); b.D=nan(n,1); b.tO=nan(n,1); b.tD=nan(n,1);
b.pat=nan(n,1); b.ptt=nan(n,1); b.pwv=nan(n,1); b.par=false(n,1); b.util=false(n,1);
raz=nan(n,2);
b.patD=nan(n,1); b.oObs=nan(n,1); b.dObs=nan(n,1);
b.motivo=repmat({'FUERA_DE_ANALISIS'},n,1);
b.motivo(b.v40)=repmat({'SIN_FIDUCIAL'},sum(b.v40),1);
b.razon=raz;
if n<2, avisos{end+1}='Muy pocos picos R. Revisa el ECG.'; return; end
for j=1:n
    if ~b.v40(j), continue; end
    a=R(j)+45; z=min(numel(d1)-1,R(j)+470);
    if j<n, z=min(z,R(j+1)-15); end
    if z-a<10, continue; end
    [io,raz(j,1)]=maxAscenso(d1,a,z); [id,raz(j,2)]=maxAscenso(d2,a,z);
    % Conservar los dos candidatos, incluso al cruzar el límite de ventana.
    if isfinite(io), b.oObs(j)=r.t_s(io); end
    if isfinite(id)
        b.dObs(j)=r.t_s(id);
        if r.v40(id) && r.etapa(id)==b.marca(j) && all(isfinite(r.dedoF(R(j):id)))
            b.patD(j)=id-R(j);
        end
    end
    if ~isfinite(io) || ~isfinite(id), continue; end
    if ~r.v40(io) || ~r.v40(id) || any(r.etapa([io id])~=b.marca(j))
        b.motivo{j}='FUERA_VENTANA'; continue;
    end
    if any(~isfinite(r.orejaF(R(j):io))) || any(~isfinite(r.dedoF(R(j):id)))
        b.motivo{j}='HUECO_PPG'; continue;
    end
    b.O(j)=io; b.D(j)=id; b.tO(j)=r.t_s(io); b.tD(j)=r.t_s(id); b.par(j)=true;
    b.pat(j)=b.D(j)-b.R(j);          % PAT dedo = t_pie_dedo - t_R
    b.ptt(j)=b.D(j)-b.O(j);          % dPTT = t_pie_dedo - t_pie_oreja
    if b.ptt(j)<0, b.motivo{j}='DPTT_NEGATIVO';
    elseif b.ptt(j)==0, b.motivo{j}='DPTT_CERO'; end
    if b.ptt(j)>0
        b.util(j)=true; b.motivo{j}='OK';
        if isfinite(d), b.pwv(j)=d/(b.ptt(j)*1e-3); end   % PWV = (L_brazo-L_oreja)/dPTT
    end
end
b.razon=raz;
nom={'oreja','dedo'};
for c=1:2
    z=raz(b.v40,c); z=z(isfinite(z));
    if ~isempty(z) && median(z)<0.70
        avisos{end+1}=['Revisa la polaridad de ' nom{c} ': predomina la pendiente descendente. Prueba el signo contrario en opciones.polaridad.'];
    end
end
end

function [R,sg]=detectarR(x,sg,refrac)
% Energía local de pendientes del QRS con umbral adaptativo en bloques de 8 s.
% El instante final es el máximo del ECG filtrado alrededor de ese QRS.
x=x(:); R=zeros(0,1); v=x; v(~isfinite(v))=0;
e=[0;diff(v)].^2; u=cumsum([0;e]); N=numel(x); i=(1:N)';
pot=(u(min(N,i+38)+1)-u(max(1,i-38)))/77;
h=cumsum([0;double(~isfinite(x))]);
pot(h(min(N,i+100)+1)-h(max(1,i-100))>0)=0;
cand=find(pot(2:end-1)>=pot(1:end-2) & pot(2:end-1)>pot(3:end))+1;
umbral=inf(N,1);
for a=1:8000:N
    z=min(N,a+7999);
    tr=sort(pot(max(1,a-2000):min(N,z+2000)));
    basal=tr(max(1,round(numel(tr)*.50))); alto=tr(max(1,round(numel(tr)*.975)));
    if alto>basal, umbral(a:z)=basal+0.20*(alto-basal); end
end
cand=cand(pot(cand)>umbral(cand) & cand>65 & cand<N-65);
if isempty(cand), if sg==0, sg=1; end, return; end
[~,ord]=sort(pot(cand),'descend');           % supresión no máxima
usado=false(N,1); ok=false(numel(cand),1);
for k=1:numel(ord)
    j=ord(k); c=cand(j);
    if ~usado(c), ok(j)=true; usado(max(1,c-refrac+1):min(N,c+refrac-1))=true; end
end
cand=cand(ok);
if sg==0
    sn=zeros(size(cand));
    for k=1:numel(cand)
        y=v(cand(k)+(-62:62)); [~,pos]=max(abs(y)); sn(k)=sign(y(pos));
    end
    sg=1; if median(sn)<0, sg=-1; end
end
cR=zeros(size(cand)); v=sg*v;
for k=1:numel(cand)
    ven=cand(k)+(-62:62); [~,pos]=max(v(ven));
    if pos>1 && pos<numel(ven), cR(k)=ven(pos); end
end
cR=cR(cR>0); ok=false(size(cR)); previo=0;
for k=1:numel(cR)
    if previo==0 || cR(k)-cR(previo)>=refrac
        ok(k)=true; previo=k;
    elseif v(cR(k))>v(cR(previo))
        ok(previo)=false; ok(k)=true; previo=k;
    end
end
R=cR(ok); R=R(:);
end

function d=pendiente(x)
d=nan(size(x)); d(2:end-1)=500*(x(3:end)-x(1:end-2));
end

function [i,ratio]=maxAscenso(d,a,z)
i=NaN; ratio=NaN; y=d(a:z);
if any(~isfinite(y)), return; end
[alto,j]=max(y);
if alto<=0, return; end
ratio=alto/max(eps,-min(y));
if j>1 && j<numel(y), i=a+j-1; end
end

% ===== 5.3 Media y desviación estándar por etapa =====
function s=resumir(id,q,b,ref,sg,o)
s.id=id; s.referencia=ref; s.signos=sg; s.q=q; s.avisos=q.avisos;
if ~isfinite(ref.distancia_m), s.avisos{end+1}='PWV pendiente: se requiere Long_Brazo > Long_Oreja > 0 en la bitácora.'; end
if any(~isfinite(ref.pa(:))), s.avisos{end+1}='Faltan lecturas de presión o de FC en la bitácora.'; end
for j=1:3
    e.etapa=j; e.lim=q.ult40(j,:);
    w=b.v40 & b.marca==j; k=w & b.util;
    e.cand=sum(w); e.n=sum(k); e.nopos=sum(w & b.par & b.ptt<=0);
    e.pat=ds(b.pat(k)); e.ptt=ds(b.ptt(k)); e.pwv=ds(b.pwv(k));
    e.rOreja=ds(b.pat(k)-b.ptt(k));
    e.sinPar=e.cand-e.n-e.nopos; e.borde=sum(w & strcmp(b.motivo,'FUERA_VENTANA'));
    e.nDedo=sum(w & isfinite(b.patD)); e.patD=ds(b.patD(w));
    e.nNeg=sum(w & b.par & b.ptt<0); e.nCero=sum(w & b.par & b.ptt==0);
    e.firmado=ds(b.ptt(w & b.par)); e.mediana=NaN;
    if any(w & b.par), e.mediana=median(b.ptt(w & b.par)); end
    e.pct=100*e.n/max(e.cand,1);
    e.pa=ref.pa(j,:); e.fcECG=NaN; tr=b.tR(w);
    if numel(tr)>1, e.fcECG=60*(numel(tr)-1)/(tr(end)-tr(1)); end
    e.snr=q.SNR(j,:); e.IR=q.IRmed(j,:);
    % Estos criterios internos se conservan para que las tomas sean comparables.
    if any(q.pausa40(j,:)>1),                  e.estado='PPG_CONGELADO';
    elseif ~all(isfinite(e.snr(2:3)) & e.snr(2:3)>=12), e.estado='SNR_INSUFICIENTE';
    elseif q.hueco(j),                         e.estado='HUECO_EN_ECG';
    elseif e.n<o.minPares,                     e.estado='POCOS_PARES';
    elseif e.n<o.fraccionMin*e.cand,                     e.estado='REVISAR_EMPAREJAMIENTO';
    else,                                      e.estado='UTIL';
    end
    e.incluir=strcmp(e.estado,'UTIL');
    if ~e.incluir, s.avisos{end+1}=sprintf('Etapa %d solo descriptiva (%s).',j,e.estado); end
    if e.nopos>0, s.avisos{end+1}=sprintf('Etapa %d: %d pares con dPTT no positivo (conservados en el CSV, fuera de PWV y ajustes).',j,e.nopos); end
    s.etapas(j)=e;
end
E=s.etapas;   % cambio E2-E1: PAT, dPTT, PWV, SBP, DBP
s.cambio=[E(2).pat(1)-E(1).pat(1) E(2).ptt(1)-E(1).ptt(1) E(2).pwv(1)-E(1).pwv(1) E(2).pa(1:2)-E(1).pa(1:2)];
end

function r=ds(v)
v=v(isfinite(v)); r=[NaN NaN];
if ~isempty(v), r(1)=mean(v); end
if numel(v)>1, r(2)=std(v,0); end
end

% ===== 5.4 Regresión por mínimos cuadrados (3 pares por sujeto) =====
function [mdl,pred]=modelar(s)
M=3; A=nan(M,4);                     % columnas: dPTT, PAT, SBP, DBP
for j=1:M
    e=s.etapas(j);
    if e.incluir, A(j,:)=[e.ptt(1) e.pat(1) e.pa(1:2)]; end
end
pred=struct('etapa',(1:M)','pares',A,'yhat',nan(M,8),'residuo',nan(M,8));
pred.residuoLOO=nan(3,8);
vars={'dPTT','PAT'}; resp={'SBP','DBP'}; formas={'lineal','ln'};
for k=1:8
    ix=1+floor((k-1)/4); iy=1+mod(floor((k-1)/2),2); fm=1+mod(k-1,2);
    x=A(:,ix); y=A(:,2+iy); ok=isfinite(x) & x>0 & isfinite(y);
    m=struct('predictor',vars{ix},'respuesta',resp{iy},'forma',formas{fm},'n',sum(ok), ...
        'pendiente',NaN,'intercepto',NaN,'R2',NaN,'RMSE',NaN,'RMSE_LOO',NaN,'estado','PARES_INCOMPLETOS', ...
        'ajustado',false,'ix',ix,'iy',iy);
    if all(ok)
        z=x; if fm==2, z=log(x); end
        if max(z)-min(z)<=max(1e-9,64*eps(max(abs(z))))
            m.estado='PREDICTOR_CONSTANTE';
        else
            u=z-mean(z); v=y-mean(y);
            m.pendiente=sum(u.*v)/sum(u.^2); m.intercepto=mean(y)-m.pendiente*mean(z);
            yh=m.pendiente*z+m.intercepto; res=y-yh;
            m.RMSE=sqrt(sum(res.^2)/M);            % RMSE con N=3
            % Sensibilidad opcional. Cada exclusión ajusta dos puntos con
            % dos coeficientes. No se usa como validación ni para elegir modelo.
            for j=1:3
                h=find((1:3)~=j); dz=z(h(2))-z(h(1));
                if abs(dz)<=max(1e-9,64*eps(max(abs(z)))), continue; end
                yh2=y(h(1))+(z(j)-z(h(1)))*(y(h(2))-y(h(1)))/dz;
                pred.residuoLOO(j,k)=y(j)-yh2;
            end
            m.RMSE_LOO=sqrt(mean(pred.residuoLOO(:,k).^2));
            m.estado='R2_INDEFINIDO_PA_CONSTANTE';
            if sum(v.^2)>0, m.R2=1-sum(res.^2)/sum(v.^2); m.estado='AJUSTADO'; end
            pred.yhat(:,k)=yh; pred.residuo(:,k)=res; m.ajustado=true;
        end
    end
    if k==1, mdl=repmat(m,1,8); else, mdl(k)=m; end
end
end


% ===== Trazabilidad de los ejemplos y exportación de tablas =====
function sel=elegirEjemplos(r,b)
% Minimiza la suma de distancias absolutas a las medianas PAT y dPTT,
% escaladas con su desviación absoluta mediana (mínimo 1 ms).
% Requiere 80 ms previos y 500 ms posteriores dentro de la misma ventana.
% Si hay empate, elige el primer latido en orden temporal.
sel=nan(1,3);
for j=1:3
    v=find(b.util & b.marca==j & b.v40);
    if isempty(v), continue; end
    X=[b.pat(v) b.ptt(v)];
    d=abs(X-median(X,1)); p=sum(d./max(1,median(d,1)),2);
    for i=1:numel(v)
        h=b.R(v(i))+(-80:500);
        if h(1)<1 || h(end)>numel(r.t_s) || ~all(r.v40(h) & r.etapa(h)==j) || ...
                ~all(isfinite(r.ecgF(h)) & isfinite(r.orejaF(h)) & isfinite(r.dedoF(h)))
            p(i)=Inf;
        end
    end
    [mejor,k]=min(p);
    if isfinite(mejor), sel(j)=v(k); end
end
end

% ===== Un esquema común para las seis tablas previas, metadatos y avisos =====
function x=fila(s,tipo,j)
x=struct('Version','DualPPG_v3','ID_Sujeto',s.id,'Tipo',tipo,'Etapa',j,'Ventana','ULT40');
end

function R=consolidar(s)
% Los campos vacíos son ajenos al tipo de fila. NaN significa no calculable.
R={}; Q={}; L={}; C={}; M={}; P={}; A={};
E=s.etapas; q=s.q; b=s.latidos; pred=s.predicciones;
for j=1:3
    e=E(j);
    x=fila(s,'ETAPA',j);
    x.Desde40_s=e.lim(1); x.Hasta40_s=e.lim(2);
    x.R_detectados=e.cand; x.Pares_validos=e.n; x.Porcentaje_validos=e.pct;
    x.PAT_media_ms=e.pat(1); x.PAT_DE_ms=e.pat(2);
    x.dPTT_media_ms=e.ptt(1); x.dPTT_DE_ms=e.ptt(2);
    x.PWV_media_m_s=e.pwv(1); x.PWV_DE_m_s=e.pwv(2);
    x.SBP_mmHg=e.pa(1); x.DBP_mmHg=e.pa(2); x.FC_baumanometro_lpm=e.pa(3); x.FC_ECG_lpm=e.fcECG;
    x.SNR_ECG_dB=e.snr(1); x.SNR_Oreja_dB=e.snr(2); x.SNR_Dedo_dB=e.snr(3);
    x.IR_Oreja_pct=e.IR(1); x.IR_Dedo_pct=e.IR(2); x.Diferencia_distancias_m=s.referencia.distancia_m;
    x.Usar_en_ajustes=e.incluir; x.Estado=e.estado;
    x.R_a_oreja_media_ms=e.rOreja(1); x.R_a_oreja_DE_ms=e.rOreja(2);
    x.Sin_par=e.sinPar; x.Fuera_ventana=e.borde; x.dPTT_no_positivo=e.nopos;
    x.dPTT_negativo=e.nNeg; x.dPTT_cero=e.nCero;
    x.dPTT_firmado_media_ms=e.firmado(1); x.dPTT_firmado_DE_ms=e.firmado(2);
    x.dPTT_firmado_mediana_ms=e.mediana; x.n_PAT_solo_dedo=e.nDedo;
    x.PAT_solo_dedo_media_ms=e.patD(1); x.PAT_solo_dedo_DE_ms=e.patD(2);
    x.Inicio_etapa_s=q.inicios(j); x.Desde_rel_s=e.lim(1)-q.inicios(j); x.Hasta_rel_s=e.lim(2)-q.inicios(j);
    x.Ejemplo_tR_s=NaN;
    if isfinite(s.ejemplos(j)), x.Ejemplo_tR_s=b.tR(s.ejemplos(j)); end
    R{end+1}=x; %#ok<AGROW>
    x=fila(s,'CALIDAD',j);
    x.Control_ESP32_disponible=q.control; x.Filas_registro=q.filas; x.Fs_ECG_Hz=q.fsECG;
    x.dt_min_registro_us=q.dtMin_us; x.dt_max_registro_us=q.dtMax_us;
    x.Segmentos_Welch=q.tramosWelch(j);
    x.SNR_ECG_dB=e.snr(1); x.SNR_Oreja_dB=e.snr(2); x.SNR_Dedo_dB=e.snr(3);
    x.Ambas_PPG_ge_12dB=all(e.snr(2:3)>=12);
    x.IR_min_oreja_pct=q.IRmin(j,1); x.IR_min_dedo_pct=q.IRmin(j,2);
    x.IR_max_oreja_pct=q.IRmax(j,1); x.IR_max_dedo_pct=q.IRmax(j,2);
    x.IR_fuera_oreja_pct=q.IRfuera(j,1); x.IR_fuera_dedo_pct=q.IRfuera(j,2);
    x.Cero_o_tope_ECG=q.saturacion(j,1); x.Cero_o_tope_oreja=q.saturacion(j,2); x.Cero_o_tope_dedo=q.saturacion(j,3);
    x.Pausa_max_oreja_ms=q.pausa40(j,1)*1000; x.Pausa_max_dedo_ms=q.pausa40(j,2)*1000;
    x.Hueco_ECG=q.hueco(j); x.Signo_ECG=s.signos(1); x.Signo_oreja=s.signos(2); x.Signo_dedo=s.signos(3);
    x.Riel_ADC=q.rieles(j);
    Q{end+1}=x; %#ok<AGROW>
    for h=find(b.v40 & b.marca==j).'
        x=fila(s,'LATIDO',j);
        x.tR_s=b.tR(h); x.tOreja_s=b.tO(h); x.tDedo_s=b.tD(h);
        x.PAT_ms=b.pat(h); x.dPTT_ms=b.ptt(h); x.PWV_m_s=b.pwv(h);
        x.Valido=b.util(h); x.Motivo=b.motivo{h}; x.Ejemplo_fig2=(s.ejemplos(j)==h);
        x.Razon_pendientes_oreja=b.razon(h,1); x.Razon_pendientes_dedo=b.razon(h,2);
        x.Indice_R_1k=b.R(h); x.Indice_oreja_1k=b.O(h); x.Indice_dedo_1k=b.D(h);
        x.Par_completo=b.par(h); x.PAT_solo_dedo_ms=b.patD(h);
        x.tOreja_candidata_s=b.oObs(h); x.tDedo_candidata_s=b.dObs(h);
        L{end+1}=x; %#ok<AGROW>
    end
    if j>1
        x=fila(s,'CAMBIO',j); x.Contraste=sprintf('E%d-E1',j);
        x.PAT_ms=e.pat(1)-E(1).pat(1); x.dPTT_ms=e.ptt(1)-E(1).ptt(1); x.PWV_m_s=e.pwv(1)-E(1).pwv(1);
        x.SBP_mmHg=e.pa(1)-E(1).pa(1); x.DBP_mmHg=e.pa(2)-E(1).pa(2);
        x.R_a_oreja_ms=e.rOreja(1)-E(1).rOreja(1);
        x.Ambas_etapas_utiles=E(1).incluir && e.incluir;
        C{end+1}=x; %#ok<AGROW>
    end
end
for h=1:8
    m=s.modelos(h);
    x=fila(s,'MODELO',[]);
    x.Presion=m.respuesta; x.Predictor_ms=m.predictor; x.Predictor=m.predictor;
    x.Modelo=m.forma; x.Pares=m.n; x.Pendiente=m.pendiente; x.Intercepto_mmHg=m.intercepto;
    x.R2=m.R2; x.RMSE_ajuste_mmHg=m.RMSE; x.RMSE_omitir_etapa_mmHg=m.RMSE_LOO;
    x.Ajustado=m.ajustado; x.Estado=m.estado;
    M{end+1}=x; %#ok<AGROW>
    for j=1:3
        x=fila(s,'RESIDUO',j);
        x.Presion=m.respuesta; x.Predictor=m.predictor; x.Modelo=m.forma;
        x.x_ms=pred.pares(j,m.ix); x.Referencia_mmHg=E(j).pa(m.iy);
        x.Ajustada_mmHg=pred.yhat(j,h); x.Residuo_mmHg=pred.residuo(j,h);
        x.Residuo_omitir_etapa_mmHg=pred.residuoLOO(j,h); x.Estado=m.estado;
        P{end+1}=x; %#ok<AGROW>
    end
end
for h=1:numel(s.avisos)
    x=fila(s,'AVISO',[]); x.Mensaje=s.avisos{h};
    A{end+1}=x; %#ok<AGROW>
end
x=fila(s,'SUJETO',[]); r=s.referencia;
x.Iniciales=r.Iniciales; x.Edad=r.Edad; x.Sexo=r.Sexo; x.Estatura_cm=r.Estatura_cm; x.Peso_kg=r.Peso_kg;
x.Long_Brazo_cm=r.Long_Brazo_cm; x.Long_Oreja_cm=r.Long_Oreja_cm;
x.Fin_registro_s=s.q.fin_s; x.Secuencia=mat2str(s.q.orden);
x.Min_pares=s.opciones.minPares; x.Fraccion_min=s.opciones.fraccionMin;
campos={'duracion_us','ticksPerdidos','colaPerdida','fallosOreja','fallosDedo','sinAlineacion','irOreja','irDedo'};
for j=1:numel(campos), x.(campos{j})=s.q.contadores(j); end
R=[R Q C M P {x} A L];
end

function guardarCSV(ruta,R)
% Una sola cabecera. Una fila por registro, sin tablas incrustadas.
% Se construye en memoria para no generar seis archivos intermedios.
n=numel(R); tit={}; mapa=struct(); lineas=cell(n+1,1);
for j=1:n
    z=R{j}; f=fieldnames(z); clave=z.Tipo;
    if ~isfield(mapa,clave)
        idx=zeros(1,numel(f));
        for k=1:numel(f)
            a=find(strcmp(tit,f{k}),1);
            if isempty(a), tit{end+1}=f{k}; a=numel(tit); end %#ok<AGROW>
            idx(k)=a;
        end
        mapa.(clave)=struct('indices',idx,'campos',{f});
    elseif ~isequal(mapa.(clave).campos,f)
        error('P5:Esquema','Campos inconsistentes en %s.',clave);
    end
end
lineas{1}=strjoin(tit,',');
vacia=repmat({''},1,numel(tit));
for j=1:n
    z=R{j}; vals=struct2cell(z); filaCSV=vacia; idx=mapa.(z.Tipo).indices;
    for k=1:numel(vals)
        v=vals{k};
        if isempty(v), continue; end
        if ischar(v)
            v=strrep(strrep(v,char(10),' '),char(13),' ');
            if any(v==',') || any(v=='"'), v=['"' strrep(v,'"','""') '"']; end
        elseif (isnumeric(v) || islogical(v)) && isscalar(v)
            v=sprintf('%.15g',double(v));
        else
            error('P5:CSV','Se esperaba texto o un escalar en %s.',tit{idx(k)});
        end
        filaCSV{idx(k)}=v;
    end
    lineas{j+1}=strjoin(filaCSV,',');
end
contenido=[strjoin(lineas.',char(10)) char(10)];
[fid,msg]=fopen(ruta,'w','n','UTF-8');
if fid<0, error('P5:CSV','No se puede guardar %s. %s',ruta,msg); end
nbytes=fprintf(fid,'%s',contenido);
estado=fclose(fid);
if nbytes<=0 || estado~=0, error('P5:CSV','Revisa la escritura de %s.',ruta); end
end

% ===== Figuras PNG independientes, dimensionadas para doble columna =====
function [rutas,avisos]=exportarFiguras(carpeta,s,r,b,D,o)
nom={'fig1_calidad','fig2_fiduciales','fig3_intervalos','fig4_regresion','fig5_residuos','fig6_signo'};
fun={@figCalidad,@figFiduciales,@figIntervalos,@figRegresion,@figResiduos,@figSigno};
altos=[3.55 2.82 3.22 4.26 2.5 2.94]; rutas={}; avisos={};

C=paleta();
for j=1:3
    if ~s.etapas(j).incluir, C.nom{j}=[C.nom{j} '*']; end
end
for k=unique(o.figuras(:).','stable')
    f=[];
    try
        f=lienzo([s.id ' | ' nom{k}],7.1,altos(k));
        fun{k}(f,s,r,b,D,C);
        ruta=fullfile(carpeta,[s.id '_' nom{k} '.png']);
        guardarFigura(f,ruta,o.dpi);
        rutas{end+1}=ruta; %#ok<AGROW>
        terminarFigura(f,o.mostrar);
    catch err
        avisos{end+1}=sprintf('No se pudo dibujar %s. %s',nom{k},err.message); %#ok<AGROW>
        if ~isempty(f) && ishghandle(f), close(f); end
    end
end
end

function C=paleta()
C.tinta=[.07 .16 .25]; C.gris=[.29 .36 .43]; C.guia=[.80 .84 .87];
C.blanco=[1 1 1]; C.onda=[C.tinta; .00 .39 .65; .77 .30 .05];
C.etapa=[.13 .32 .57; .00 .47 .40; .59 .26 .51];
C.simbolo={'o','s','^'}; C.nom={'E1  Reposo','E2  Piernas','E3  Posprensión'};
C.linea=[.10 .22 .35]; C.log=[.83 .36 .06];
end

function f=lienzo(nombre,w,h)
f=figure('Name',nombre,'Color','w','NumberTitle','off','Visible','off', ...
    'Units','inches','Position',[.5 .5 w h],'PaperUnits','inches','PaperSize',[w h], ...
    'PaperPosition',[0 0 w h],'PaperPositionMode','manual','InvertHardcopy','off');
end

function guardarFigura(f,ruta,dpi)
drawnow;
print(f,ruta,'-dpng',sprintf('-r%d',dpi));
end

function terminarFigura(f,mostrar)
if mostrar, set(f,'Visible','on'); else, close(f); end
end

function a=eje(f,pos,xl,yl,xt,yt)
% Los márgenes de los ejes se fijan en fracciones del lienzo impreso.
a=axes('Parent',f,'Units','normalized','Position',pos,'Color','none', ...
    'Box','off','TickDir','out','TickLength',[.016 .016],'FontName','Arial', ...
    'FontSize',8,'LineWidth',.55,'XColor',[.30 .36 .43],'YColor',[.30 .36 .43], ...
    'XLim',xl,'YLim',yl,'XTick',xt,'YTick',yt,'NextPlot','add');
if isempty(yt), set(a,'YColor','none'); end
if isempty(xt), set(a,'XColor','none'); end
if isempty(xt) && isempty(yt), set(a,'Visible','off'); end
end

function l=rotulos(f)
l=eje(f,[0 0 1 1],[0 1],[0 1],[],[]);
end

function trazo(a,x,y,c,w,estilo)
plot(a,x,y,'LineStyle',estilo,'Color',c,'LineWidth',w,'Marker','none');
end

function puntos(a,x,y,mk,tam,borde,relleno)
plot(a,x,y,'LineStyle','none','Marker',mk,'MarkerSize',tam,'MarkerEdgeColor',borde, ...
    'MarkerFaceColor',relleno,'LineWidth',.8);
end

function zona(a,x,y,c)
patch('Parent',a,'XData',x,'YData',y,'FaceColor',c,'EdgeColor','none');
end

function letra(a,x,y,txt,tam,c,al,peso)
text(a,x,y,txt,'FontSize',tam,'FontName','Arial','Color',c,'HorizontalAlignment',al, ...
    'VerticalAlignment','middle','FontWeight',peso,'Interpreter','none','Clipping','off');
end

function guiaEtapas(l,C,y,x,dx)
for j=1:3
    h=x+(j-1)*dx;
    puntos(l,h,y,C.simbolo{j},5,C.etapa(j,:),C.etapa(j,:));
    letra(l,h+.015,y,C.nom{j},8.2,C.tinta,'left','normal');
end
end

function [lim,ticks]=escala(v,margen,n)
% Límites robustos ante series constantes, faltantes o sin ajuste.
v=v(isfinite(v));
if isempty(v), v=[0 1]; end
lo=min(v(:)); hi=max(v(:)); d=hi-lo;
if d<1e-8, d=max(1,abs(lo)*.10); lo=lo-d/2; hi=hi+d/2; end
lim=[lo-margen*d hi+margen*d]; paso=diff(lim)/n;
base=10^floor(log10(paso)); serie=[1 2 2.5 5 10]*base;
paso=serie(find(serie>=paso-1e-10,1));
ticks=(ceil(lim(1)/paso):floor(lim(2)/paso))*paso;
end

function guias(a,xl,yt)
for t=yt(:).', trazo(a,xl,[t t],[.88 .90 .92],.48,'-'); end
end

function sinSerie(a,xl,yl,txt,C)
letra(a,mean(xl),mean(yl),txt,8,C.gris,'center','normal');
end

function t=numero(v,fmt)
if isfinite(v), t=sprintf(fmt,v); else, t='s/d'; end
end

% 5.1 | De los códigos retenidos a la señal interpolada y a la PSD.
function figCalidad(f,s,r,b,D,C)
l=rotulos(f); j=s.ejemplos(1); q=s.q;
letra(l,.067,.954,'A   PPG del dedo reconstruida · E1',9.3,C.tinta,'left','bold');
letra(l,.566,.954,'B   Espectro de las PPG · E1',9.3,C.tinta,'left','bold');
p=[.076 .433 .385 .365]; u=[.566 .433 .405 .365];
if isfinite(j), t0=b.tD(j)-.020; else, t0=mean(q.ult40(1,:)); end
t=D(:,1)*1e-6; y=D(:,5); cambios=[true;diff(y)~=0];
w=t>=t0-.0015 & t<=t0+.0415; k=r.t_s>=t0-1e-8 & r.t_s<=t0+.04000001;
if any(w) && any(isfinite(r.dedo(k)))
    xl=[-1 41]; centro=round(median(y(w)));
    [yl,yt]=escala([y(w);r.dedo(k)]-centro,.09,5);
    a=eje(f,p,xl,yl,0:10:40,yt); guias(a,xl,yt);
    % Repetir abscisas y ordenadas para dibujar la retención de orden cero.
    tx=1000*(t(w)-t0); vy=y(w)-centro;
    tx=reshape([tx.';tx.'],[],1); vy=reshape([vy.';vy.'],[],1);
    trazo(a,tx(2:end),vy(1:end-1),[.56 .61 .67],1.15,'-');
    trazo(a,(r.t_s(k)-t0)*1e3,r.dedo(k)-centro,C.onda(3,:),1.05,'-');
    h=w & cambios & t>=t0 & t<=t0+.04;
    puntos(a,1000*(t(h)-t0),y(h)-centro,'o',3.6,C.onda(3,:),C.blanco);
    letra(l,.269,.312,sprintf('Tiempo (ms)   ·   IR respecto a %d cuentas',centro),8,C.gris,'center','normal');
else
    letra(l,.27,.60,'Sin segmento óptico válido',8,C.gris,'center','normal');
end
trazo(l,[.075 .104],[.862 .862],[.56 .61 .67],1.4,'-');
letra(l,.112,.862,'ZOH',8,C.gris,'left','normal');
puntos(l,.193,.862,'o',3.8,C.onda(3,:),C.blanco);
letra(l,.206,.862,'Cambio IR',8,C.gris,'left','normal');
trazo(l,[.322 .351],[.862 .862],C.onda(3,:),1.2,'-');
letra(l,.359,.862,'Spline',8,C.gris,'left','normal');
sel=r.f>=.5 & r.f<=40; P=r.psd(sel,2:3); P(P<=0)=NaN; P=10*log10(P);
[yl,yt]=escala(P,.12,5); yl(2)=yl(2)+.12*diff(yl);
a=eje(f,u,[0 40],yl,0:10:40,yt);
zona(a,[.5 12 12 .5],yl([1 1 2 2]),[.88 .95 .93]);
zona(a,[15 35 35 15],yl([1 1 2 2]),[.97 .93 .89]);
guias(a,[0 40],yt);
for z=1:2
    trazo(a,r.f(sel),P(:,z),C.onda(z+1,:),.88,'-');
    tx=.568+.125*(z-1); trazo(l,[tx tx+.028],[.862 .862],C.onda(z+1,:),1.35,'-');
end
letra(l,.604,.862,'Oreja',8,C.gris,'left','normal');
letra(l,.728,.862,'Dedo',8,C.gris,'left','normal');
letra(l,.971,.862,'Welch · 4 s · 50 %',7.8,C.gris,'right','normal');
letra(a,6.25,yl(2)-.075*diff(yl),'Señal',7.8,[0 .34 .28],'center','bold');
letra(a,25,yl(2)-.075*diff(yl),'Ruido',7.8,[.53 .27 .07],'center','bold');
if ~any(isfinite(P(:))), sinSerie(a,[0 40],yl,'Sin PSD válida',C); end
letra(l,.769,.312,'Frecuencia (Hz)   ·   PSD en dB ref. 1 cuenta²/Hz',8,C.gris,'center','normal');
trazo(l,[.025 .975],[.257 .257],C.guia,.7,'-');
letra(l,.028,.203,'SNR (dB)',8.5,C.tinta,'left','bold');
letra(l,.028,.132,'ECG  /  Oreja  /  Dedo',8,C.gris,'left','normal');
for z=1:3
    xc=.353+(z-1)*.244;
    letra(l,xc,.203,C.nom{z},8.5,C.etapa(z,:),'center','bold');
    sn=q.SNR(z,:); txt=[numero(sn(1),'%.1f') '   /   ' numero(sn(2),'%.1f') '   /   ' numero(sn(3),'%.1f')];
    letra(l,xc,.132,txt,8.5,C.tinta,'center','normal');
end
letra(l,.028,.049,'Umbral de 12 dB por PPG antes del filtrado. ECG de referencia. El asterisco indica una etapa descriptiva.',8,C.gris,'left','normal');
end

% 5.2 | Un pulso real por etapa, con tiempo relativo al mismo pico R.
function figFiduciales(f,s,r,b,~,C)
l=rotulos(f);
Y={r.ecgF*s.signos(1),r.orejaF*s.signos(2),r.dedoF*s.signos(3)};
nombres={'ECG','Oreja','Dedo'}; off=[3.20 1.83 .46]; xl=[-80 500]; yl=[-1.35 4.48];
for j=1:3
    x0=.096+(j-1)*.301; w=.274; pos=[x0 .196 w .682];
    letra(l,x0+w/2,.938,C.nom{j},9.7,C.etapa(j,:),'center','bold');
    a=eje(f,pos,xl,yl,0:100:500,[]);
    if j==1
        for c=1:3
            y0=pos(2)+pos(4)*(off(c)+.52-yl(1))/diff(yl);
            letra(l,.078,y0,nombres{c},8.4,C.onda(c,:),'right','bold');
        end
    end
    h=s.ejemplos(j);
    if ~isfinite(h), sinSerie(a,xl,yl,'Sin ciclo completo',C); continue; end
    t=-80:500; ii=b.R(h)+t;
    marcas=[0 b.O(h)-b.R(h) b.D(h)-b.R(h)];
    for c=1:3
        trazo(a,[marcas(c) marcas(c)],[-1.15 off(c)+1.05],[.61 .66 .70],.7,':');
    end
    for c=1:3
        y=Y{c}(ii); y=(y-min(y))/max(eps,max(y)-min(y))+off(c);
        trazo(a,t,y,C.onda(c,:),1.1,'-');
        puntos(a,marcas(c),y(t==marcas(c)),'o',4.5,C.onda(c,:),C.blanco);
    end
    for c=1:2
        ho=-.02-(c-1)*.86; xx=marcas([c 3]);
        trazo(a,xx,[ho ho],C.tinta,1.05,'-');
        for xt=xx, trazo(a,[xt xt],ho+[-.11 .11],C.tinta,.9,'-'); end
        if c==1, txt=sprintf('PAT  %.0f ms',b.pat(h));
        else, txt=sprintf('ΔPTT  %.0f ms',b.ptt(h)); end
        if xx(2)<=265
            letra(a,xx(2)+18,ho,txt,7.9,C.tinta,'left','bold');
        else
            letra(a,mean(xx),ho-.27,txt,7.5,C.tinta,'center','bold');
        end
    end
end
nota='Tiempo desde el pico R (ms)   ·   Amplitud normalizada por canal';
if ~all([s.etapas.incluir]), nota=[nota '   ·   * Solo descriptivo']; end
letra(l,.531,.047,nota,8.2,C.gris,'center','normal');
end

% 5.3 | Apilar empates sin alterar el valor del intervalo ni ocultar puntos.
function figIntervalos(f,s,~,b,~,C)
l=rotulos(f); nombres={'PAT del dedo (ms)','ΔPTT dual (ms)','PWV dual (m/s)'};
vars={'pat','ptt','pwv'}; uds={'ms','ms','m/s'}; yl=[.53 3.53];
alto=.615; bajo=.215;
for k=1:3
    x0=.183+(k-1)*.276; w=.236; x0c=x0+w/2;
    vals=b.(vars{k}); banco=vals(b.util & b.v40);
    for j=1:3
        v=s.etapas(j).(vars{k});
        banco=[banco(:); v(1)-v(2); v(1)+v(2)]; %#ok<AGROW>
    end
    [xl,xt]=escala(banco,.08,5.3);
    a=eje(f,[x0 bajo w alto],xl,yl,xt,[]);
    letra(l,x0c,.944,nombres{k},9.5,C.tinta,'center','bold');
    txt=['E2 − E1    ' numero(s.cambio(k),'%+.2f') ' ' uds{k}];
    if ~s.cambioValido, txt=[txt ' *']; end
    letra(l,x0c,.873,txt,8.3,C.gris,'center','normal');
    for t=xt, trazo(a,[t t],yl,[.87 .90 .92],.52,'-'); end
    for y=[1.5 2.5], trazo(a,xl,[y y],C.guia,.54,'-'); end
    for j=1:3
        h=b.util & b.v40 & b.marca==j; v=vals(h); v=sort(v(isfinite(v)));
        y=4-j; c=C.etapa(j,:); yc=bajo+alto*(y-yl(1))/diff(yl);
        if k==1
            letra(l,.012,yc+.028,C.nom{j},8.5,c,'left','bold');
            etiqueta=sprintf('n = %d',s.etapas(j).n);
            if ~s.etapas(j).incluir, etiqueta=[etiqueta ' *']; end
            letra(l,.012,yc-.043,etiqueta,8.1,C.gris,'left','normal');
        end
        if isempty(v), letra(a,mean(xl),y,'Sin datos',8,C.gris,'center','normal'); continue; end
        ini=[1;find(diff(v(:))~=0)+1;numel(v)+1];
        dy=min(.065,.49/max(1,max(diff(ini))-1)); yy=zeros(size(v));
        for z=1:numel(ini)-1
            idx=ini(z):ini(z+1)-1;
            yy(idx)=y+.105+dy*((1:numel(idx))-(numel(idx)+1)/2);
        end
        color=.81*c+.19;
        % Ajustar tamaño al espacio disponible, sobre todo para la PWV.
        sep=diff(unique(v));
        tam=min(2.35,dy*34);
        if ~isempty(sep), tam=min(tam,.85*min(sep)*w*7.1*72/diff(xl)-.75); end
        puntos(a,v,yy,'o',max(1.05,tam),color,color);
        d=s.etapas(j).(vars{k}); h0=y-.265;
        if isfinite(d(2))
            extremos=d(1)+[-1 1]*d(2);
            trazo(a,extremos,[h0 h0],C.tinta,1.1,'-');
            for xx=extremos, trazo(a,[xx xx],h0+[-.054 .054],C.tinta,.85,'-'); end
        end
        puntos(a,d(1),h0,'d',4.1,C.tinta,C.blanco);
    end
end
puntos(l,.189,.050,'o',2.8,C.gris,C.gris);
letra(l,.205,.050,'Un latido',8.2,C.gris,'left','normal');
trazo(l,[.362 .413],[.05 .05],C.tinta,1.05,'-'); puntos(l,.3875,.05,'d',4,C.tinta,C.blanco);
letra(l,.427,.05,'Media ± 1 DE',8.2,C.gris,'left','normal');
if all([s.etapas.incluir])
    nota=['ΔL = ' numero(s.referencia.distancia_m,'%.2f') ' m    ·    40 s por etapa'];
else
    nota='* Solo descriptivo';
end
letra(l,.982,.05,nota,8.2,C.gris,'right','normal');
end

% 5.4 | No extrapolar las curvas. Las barras indican dispersión entre
% latidos de cada predictor, no incertidumbre de la lectura del baumanómetro.
function figRegresion(f,s,~,~,~,C)
l=rotulos(f); E=s.etapas; A=s.predicciones.pares;
nomX={'ΔPTT dual (ms)','PAT del dedo (ms)'}; nomY={'SBP (mmHg)','DBP (mmHg)'};
desv1=vertcat(E.ptt); desv2=vertcat(E.pat);
sd=[desv1(:,2) desv2(:,2)];  % solo columnas DE, nunca la media del PAT
guiaEtapas(l,C,.956,.045,.174);
trazo(l,[.637 .677],[.956 .956],C.linea,1.55,'-');
letra(l,.686,.956,'Lineal',8.2,C.tinta,'left','normal');
trazo(l,[.795 .837],[.956 .956],C.log,1.25,'--');
letra(l,.845,.956,'Logarítmico',8.2,C.tinta,'left','normal');
for ix=1:2
    x=A(:,ix); dx=sd(:,ix); dx(~isfinite(dx))=0;
    [xl,xt]=escala([x-dx;x+dx],.09,5);
    iz=.091+.477*(ix-1); w=.391;
    letra(l,iz+w/2,.868,nomX{ix},9.6,C.tinta,'center','bold');
    for iy=1:2
        y=A(:,iy+2); [yl,yt]=escala(y,.21,5);
        if diff(yl)>=8 && diff(yl)<=14, yt=ceil(yl(1)/2)*2:2:floor(yl(2)/2)*2; end
        bajo=.553-(iy-1)*.397;
        a=eje(f,[iz bajo w .264],xl,yl,xt,yt); guias(a,xl,yt);
        if ix==1, letra(l,.018,bajo+.316,nomY{iy},8.2,C.gris,'left','bold'); end
        mm=s.modelos([s.modelos.ix]==ix & [s.modelos.iy]==iy);
        if ~any(isfinite(x) & isfinite(y)), sinSerie(a,xl,yl,'Sin pares utilizables',C); continue; end
        for j=1:3
            if ~isfinite(x(j)) || ~isfinite(y(j)) || dx(j)<=0, continue; end
            p=x(j)+[-1 1]*dx(j); c=.69*C.etapa(j,:)+.31;
            trazo(a,p,[y(j) y(j)],c,.95,'-');
            for t=p, trazo(a,[t t],y(j)+[-.024 .024]*diff(yl),c,.9,'-'); end
        end
        if any([mm.ajustado])
            xx=linspace(min(x),max(x),200);
            if mm(1).ajustado, trazo(a,xx,mm(1).pendiente*xx+mm(1).intercepto,C.linea,1.65,'-'); end
            if mm(2).ajustado, trazo(a,xx,mm(2).pendiente*log(xx)+mm(2).intercepto,C.log,1.05,'--'); end
        else
            letra(a,mean(xl),yl(2)-.08*diff(yl),'Sin ajuste',8,C.gris,'center','normal');
        end
        for j=1:3
            if isfinite(x(j)) && isfinite(y(j))
                puntos(a,x(j),y(j),C.simbolo{j},6.5,C.blanco,C.etapa(j,:));
            end
        end
    end
end
letra(l,.506,.037,'Cada punto representa una etapa. Las barras horizontales muestran ±1 DE del predictor entre latidos.',8.2,C.gris,'center','normal');
end

% 5.4 | Cuatro filas por respuesta y tres residuos por fila, a la misma escala.
function figResiduos(f,s,~,~,~,C)
l=rotulos(f); R=s.predicciones.residuo; ytit={'SBP','DBP'};
rot={'ΔPTT  ·  lineal','ΔPTT  ·  ln','PAT  ·  lineal','PAT  ·  ln'};
guiaEtapas(l,C,.942,.206,.247);
val=abs(R(isfinite(R))); if isempty(val), val=1; end
d=max(max(val),.1); paso=10^floor(log10(d)); opciones=[.25 .5 1 2 2.5 5 10]*paso;
paso=opciones(find(opciones>=d/3.1,1)); lim=ceil(d/paso)*paso;
xl=1.12*[-lim lim]; xt=(-round(lim/paso):round(lim/paso))*paso;
yl=[.49 4.51]; alto=.538; bajo=.232;
for iy=1:2
    iz=.177+(iy-1)*.423; w=.374;
    letra(l,iz+w/2,.82,ytit{iy},9.7,C.tinta,'center','bold');
    a=eje(f,[iz bajo w alto],xl,yl,xt,[]);
    for t=xt
        if abs(t)<1e-9, trazo(a,[0 0],yl,C.gris,1,'-');
        else, trazo(a,[t t],yl,[.87 .90 .92],.5,'-'); end
    end
    for y=[1.5 2.5 3.5], trazo(a,xl,[y y],C.guia,.5,'-'); end
    indices=[1 2 5 6]+2*(iy-1);
    for z=1:4
        y=5-z; k=indices(z);
        if iy==1
            yc=bajo+alto*(y-yl(1))/diff(yl);
            letra(l,.155,yc,rot{z},8.3,C.tinta,'right','normal');
        end
        if ~s.modelos(k).ajustado
            letra(a,mean(xl),y,'Sin ajuste',8,C.gris,'center','normal'); continue;
        end
        for j=1:3
            puntos(a,R(j,k),y+.25*(2-j),C.simbolo{j},4.4,C.etapa(j,:),C.etapa(j,:));
        end
    end
end
letra(l,.57,.054,'Residuo = presión de referencia − presión ajustada (mmHg)',8.6,C.gris,'center','normal');
end

% Diagnóstico sin selección por signo. Cada marca es un par completo.
function figSigno(f,s,~,b,~,C)
l=rotulos(f); pool=b.ptt(b.v40 & b.par); [yl,yt]=escala([pool(:);0],.12,5);
letra(l,.5,.945,'Diferencia temporal con signo por latido (ms)',10,C.tinta,'center','bold');
for j=1:3
    x0=.079+.311*(j-1); w=.269; e=s.etapas(j); m=b.v40 & b.par & b.marca==j;
    ytick=yt; if j>1, ytick=[]; end
    a=eje(f,[x0 .293 w .46],[0 40],yl,0:10:40,ytick);
    guias(a,[0 40],yt); trazo(a,[0 40],[0 0],C.tinta,.9,'-');
    for tipo=1:2
        if tipo==1, idx=m & b.ptt>0; mk='o'; cc=C.etapa(2,:);
        else, idx=m & b.ptt<=0; mk='s'; cc=C.log; end
        if any(idx), puntos(a,b.tR(idx)-e.lim(1),b.ptt(idx),mk,3.4,cc,cc); end
    end
    if ~any(m), sinSerie(a,[0 40],yl,'Sin pares completos',C); end
    letra(l,x0+w/2,.835,C.nom{j},9,C.tinta,'center','bold');
    letra(l,x0+w/2,.15,sprintf('%d positivos  /  %d no positivos',e.n,e.nopos),7.8,C.tinta,'center','normal');
end
letra(l,.518,.05,'Tiempo en la ventana (s)     ·     Círculo = positivo     ·     Cuadrado = cero o negativo     ·     * Solo descriptivo',7.9,C.gris,'center','normal');
end

function imprimir(s)
q=s.q;
fprintf('E3 | últimos 40 s, de %.3f a %.3f s desde la marca de E3.\n',q.ult40(3,:)-q.inicios(3));
fprintf('ECG %.2f Hz | etapas %s | SNR 40 s (ECG/oreja/dedo) en dB:\n',q.fsECG,mat2str(q.orden));
for j=1:3
    e=s.etapas(j);
    fprintf('E%d | %d/%d pares (%.1f %%) | PAT %.2f +/- %.2f ms | dPTT %.2f +/- %.2f ms | PWV %.2f +/- %.2f m/s | SNR %.1f/%.1f/%.1f | %s\n', ...
        j,e.n,e.cand,e.pct,e.pat,e.ptt,e.pwv,e.snr,e.estado);
    fprintf('   Negativos %d | ceros %d | sin par %d | media firmada %.2f ms | PAT solo dedo %.2f ms (n=%d)\n', ...
        e.nNeg,e.nCero,e.sinPar,e.firmado(1),e.patD(1),e.nDedo);
end

if ~s.cambioValido, fprintf('Cambio solo descriptivo. '); end
fprintf('E2 - E1 | PAT %+.2f ms | dPTT %+.2f ms | PWV %+.2f m/s | SBP %+g | DBP %+g mmHg\n',s.cambio);
for m=s.modelos
    if m.ajustado
        fprintf('  %s ~ %-4s %-6s | R2 %.3f | RMSE %.2f mmHg\n',m.respuesta,m.predictor,m.forma,m.R2,m.RMSE);
    end
end
for j=1:numel(s.avisos), fprintf('REVISAR | %s\n',s.avisos{j}); end
fprintf('Carpeta de resultados: %s\n',s.directorio);
end
