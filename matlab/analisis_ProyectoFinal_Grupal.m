function g=analisis_ProyectoFinal_Grupal(carpeta,ids,graficas)
% ANALISIS_PROYECTOFINAL_GRUPAL  Resumen y ajustes de la cohorte Dual-PPG.
% g=analisis_ProyectoFinal_Grupal();             % todos los CSV individuales v3
% g=analisis_ProyectoFinal_Grupal('datos/resultados_v3');
% ids={'P2_CADAA_SUJ01','P2_CADAA_SUJ02','P2_CADAA_SUJ03','P2_CADAA_SUJ04'};
% g=analisis_ProyectoFinal_Grupal([],ids);       % exige estos IDs exactamente
% g=analisis_ProyectoFinal_Grupal([],[],false);  % solo CSV
%
% Admite los *_individual.csv juntos o en subcarpetas de primer nivel.
% Guarda grupo/DualPPG_grupo.csv y figuras independientes solo en PNG.
% Tipo conserva las filas individuales y distingue RESUMEN, CAMBIO_PAREADO,
% MODELO_GRUPAL, RESIDUO_GRUPAL y COHORTE. Para cada ETAPA, Incluida_grupo
% indica su uso en las ocho regresiones y Motivo_grupo explica la selección.
% Los ajustes usan UNA observación por sujeto y etapa, nunca cada latido
% como una lectura de presión. Son ajustes descriptivos sobre los mismos
% datos. No se asume independencia entre las etapas de una misma persona.
if nargin<1, carpeta=[]; end
if nargin<2, ids={}; end
if nargin<3 || isempty(graficas), graficas=true; end
validateattributes(graficas,{'numeric','logical'},{'scalar','binary'});
[carpeta,archivos]=buscarArchivos(carpeta,ids);
n=numel(archivos); datos=cell(1,n); nombres=cell(1,n); E=struct([]);
limites=nan(n,2);
for i=1:n
    [d,e]=leerIndividual(archivos{i});
    if any(strcmpi(nombres(1:i-1),e(1).ID_Sujeto))
        error('P5:Duplicado','Dos archivos del sujeto %s. Conserva una sola versión.',e(1).ID_Sujeto);
    end
    nombres{i}=e(1).ID_Sujeto; datos{i}=d; limites(i,:)=d.criterios;
    if i==1, E=e; else, E=[E e]; end %#ok<AGROW>
end
if any(any(limites~=limites(1,:)))
    warning('P5:Criterios','Distintos criterios de pares entre sujetos. Revisa Min_pares y Fraccion_min.');
end
g.ids=nombres; g.N=n; g.archivos=archivos; g.etapas=E;
g.etapa=[E.Etapa]'; g.sujeto=kron((1:n)',ones(3,1));
g.util=[E.Usar_en_ajustes]'==1;
g.variables={'dPTT','PAT','PWV','SBP','DBP','FC_baumanometro','FC_ECG','R_a_oreja'};
g.unidades={'ms','ms','m/s','mmHg','mmHg','lpm','lpm','ms'};
g.V=[[E.dPTT_media_ms]' [E.PAT_media_ms]' [E.PWV_media_m_s]' ...
     [E.SBP_mmHg]' [E.DBP_mmHg]' [E.FC_baumanometro_lpm]' [E.FC_ECG_lpm]' [E.R_a_oreja_media_ms]'];
% La misma muestra para comparar PAT y dPTT frente a ambas presiones.
x=g.V(:,[1 2 4 5]); g.ok=g.util & all(isfinite(x) & x>0,2) & x(:,3)>x(:,4);
g.M=sum(g.ok); g.N_ajuste=numel(unique(g.sujeto(g.ok)));
g.motivo={E.Estado}';
g.motivo(g.util & ~g.ok)=repmat({'DATOS_INCOMPLETOS_O_INVALIDOS'},sum(g.util & ~g.ok),1);
g.directorio=fullfile(carpeta,'grupo');
if ~isfolder(g.directorio)
    [bien,msg]=mkdir(g.directorio); if ~bien, error('P5:Disco','%s',msg); end
end
g.salida=fullfile(g.directorio,'DualPPG_grupo.csv');
[g,registros]=describir(g);
[g,modelos]=ajustes(g);
g.registros=[registros modelos];
guardarGrupo(g,datos);
imprimirGrupo(g,datos);
g.figuras={};
if graficas, g.figuras=figurasGrupo(g); end
fprintf('Salida grupal en %s\n',g.directorio);
end

function imprimirGrupo(g,datos)
fprintf('\nDual-PPG | N = %d sujetos | %d de %d etapas en los modelos | %d sujetos aportan datos\n', ...
    g.N,g.M,3*g.N,g.N_ajuste);
for i=1:g.N
    fprintf('%s | %d avisos individuales\n',g.ids{i},datos{i}.avisos);
    for j=(3*i-2):(3*i)
        e=g.etapas(j);
        fprintf('  E%d | %d/%d pares | %d no positivos | %s\n',e.Etapa,e.Pares_validos,e.R_detectados,e.dPTT_no_positivo,g.motivo{j});
    end
end
for j=1:3
    fprintf('E%d  media +/- DE entre sujetos\n',j);
    for k=[2 1 3 4 5]
        v=g.resumen(j,k);
        fprintf('  %-5s %7.2f +/- %6.2f %s  (n=%d)\n',v.Variable,v.Media,v.DE,v.Unidad,v.N_sujetos);
    end
end
for k=1:8
    m=g.modelos(k);
    fprintf('%s ~ %-4s %-6s | M %d | R2 %.3f | RMSE %.2f mmHg | %s\n', ...
        m.Presion,m.Predictor,m.Modelo,m.Pares,m.R2,m.RMSE_ajuste_mmHg,m.Estado);
end
fprintf('El RMSE describe el ajuste a los datos observados. Consulte AVISO y las etapas excluidas.\n');
end

function [raiz,arch]=buscarArchivos(raiz,ids)
base=fileparts(mfilename('fullpath'));
if isempty(raiz)
    rutas={fullfile(pwd,'datos','resultados_v3'),fullfile(pwd,'resultados_v3'), ...
        fullfile(base,'datos','resultados_v3'),fullfile(base,'resultados_v3'),pwd};
else
    rutas={char(raiz)};
end
arch={}; nombres={};
for r=1:numel(rutas)
    raiz=rutas{r}; if ~isfolder(raiz), continue; end
    d=dir(raiz); sub={raiz};
    for j=1:numel(d)
        if d(j).isdir && ~any(strcmpi(d(j).name,{'.','..','grupo'}))
            sub{end+1}=fullfile(raiz,d(j).name); %#ok<AGROW>
        end
    end
    for j=1:numel(sub)
        f=dir(fullfile(sub{j},'*_individual.csv'));
        for i=1:numel(f)
            if f(i).isdir, continue; end
            arch{end+1}=fullfile(sub{j},f(i).name); %#ok<AGROW>
            nombres{end+1}=f(i).name(1:end-numel('_individual.csv')); %#ok<AGROW>
        end
    end
    if ~isempty(arch), break; end
end
if isempty(arch), error('P5:Archivos','Faltan los *_individual.csv. Ejecuta primero el individual v3 o indica su carpeta.'); end
if isempty(ids)
    [~,k]=sort(nombres); arch=arch(k);
else
    if ischar(ids) || isstring(ids), ids=cellstr(ids); end
    if ~iscellstr(ids), error('P5:IDs','Se espera una lista de identificadores.'); end
    idx=zeros(1,numel(ids));
    for j=1:numel(ids)
        k=find(strcmpi(nombres,ids{j}));
        if numel(k)~=1, error('P5:IDs','Se esperaba un CSV de %s y se encontraron %d.',ids{j},numel(k)); end
        idx(j)=k;
    end
    arch=arch(idx);
end
end

function [d,E]=leerIndividual(ruta)
t=strrep(fileread(ruta),char([239 187 191]),'');
if ~isempty(t) && double(t(1))==65279, t=t(2:end); end
L=regexp(strtrim(t),'\r\n|\n|\r','split');
col=strsplit(L{1},','); [~,nombre]=fileparts(ruta); id=nombre(1:end-numel('_individual'));
if numel(unique(col))~=numel(col), error('P5:Columnas','Cabecera duplicada en %s.',ruta); end
req={'Version','ID_Sujeto','Tipo','Etapa','Ventana','Desde40_s','Hasta40_s','Usar_en_ajustes', ...
    'Estado','R_detectados','Pares_validos','dPTT_no_positivo','Sin_par','dPTT_media_ms','PAT_media_ms', ...
    'PWV_media_m_s','SBP_mmHg','DBP_mmHg','FC_baumanometro_lpm','FC_ECG_lpm','R_a_oreja_media_ms', ...
    'Min_pares','Fraccion_min','Ejemplo_tR_s'};
if ~all(ismember(req,col)), error('P5:Esquema','CSV incompleto o de otra versión en %s.',ruta); end
% El escritor v3 no produce saltos dentro de una celda. Se respetan comas
% y comillas en los mensajes y se conservan los tokens de texto originales.
A=cell(numel(L)-1,numel(col));
for i=2:numel(L)
    l=L{i}; coma=(l==',');
    if any(l=='"'), coma=coma & mod(cumsum(l=='"'),2)==0; end
    limites=[0 find(coma) numel(l)+1];
    if numel(limites)~=numel(col)+1, error('P5:Formato','Número de columnas incorrecto en %s, fila %d.',ruta,i); end
    if any(l=='"')
        for h=1:numel(col), A{i-1,h}=l(limites(h)+1:limites(h+1)-1); end
    else
        A(i-1,:)=strsplit(l,',','CollapseDelimiters',false);
    end
end
if ~all(strcmp(A(:,strcmp(col,'Version')),'DualPPG_v3')) || ~all(strcmpi(A(:,strcmp(col,'ID_Sujeto')),id)) ...
        || ~all(strcmp(A(:,strcmp(col,'Ventana')),'ULT40'))
    error('P5:Version','Revisa versión, nombre, ID o ventana de %s.',ruta);
end
tipo=A(:,strcmp(col,'Tipo')); et=find(strcmp(tipo,'ETAPA')); su=find(strcmp(tipo,'SUJETO'));
if numel(et)~=3 || numel(su)~=1 || sum(strcmp(tipo,'MODELO'))~=8 || sum(strcmp(tipo,'RESIDUO'))~=24 || ...
        sum(strcmp(tipo,'CAMBIO'))~=2 || sum(strcmp(tipo,'CALIDAD'))~=3
    error('P5:Incompleto','Faltan filas o hay filas duplicadas en %s. Genera otra vez el CSV v3.',ruta);
end
[num,idx]=sort(str2double(A(et,strcmp(col,'Etapa')))); et=et(idx);
if ~isequal(num(:),[1;2;3]), error('P5:Etapas','Se requiere una fila de cada etapa en %s.',ruta); end
d.campos=col; d.A=A; d.filasEtapa=et; d.avisos=sum(strcmp(tipo,'AVISO'));
d.criterios=[str2double(A{su,strcmp(col,'Min_pares')}) str2double(A{su,strcmp(col,'Fraccion_min')})];
for j=1:3
    e=struct();
    for k=1:find(strcmp(col,'Ejemplo_tR_s'),1)
        v=A{et(j),k};
        if ~any(strcmp(col{k},{'Version','ID_Sujeto','Tipo','Ventana','Estado'})), v=str2double(v); end
        e.(col{k})=v;
    end
    if ~isfinite(e.Desde40_s+e.Hasta40_s) || abs(e.Hasta40_s-e.Desde40_s-40)>1e-5 || ...
            ~ismember(e.Usar_en_ajustes,[0 1]) || e.Usar_en_ajustes~=strcmp(e.Estado,'UTIL') || ...
            e.Pares_validos+e.dPTT_no_positivo+e.Sin_par~=e.R_detectados
        error('P5:Etapas','Inconsistencia de tiempo, estado o conteos en %s, etapa %d.',id,j);
    end
    E(j)=e; %#ok<AGROW>
end
if sum(strcmp(tipo,'LATIDO'))~=sum([E.R_detectados])
    error('P5:Conteos','Cantidad de filas LATIDO incoherente en %s.',ruta);
end
end

function x=nueva(tipo,id,j)
x=struct('Version','DualPPG_v3','ID_Sujeto',id,'Tipo',tipo,'Etapa',j,'Ventana','ULT40');
end

function [g,R]=describir(g)
% DE muestral (n-1) entre personas. Un sujeto aporta a lo sumo una media
% por etapa. La DE queda en NaN si hay menos de dos aportaciones.
x=nueva('COHORTE','',[]); x.N_sujetos=g.N; x.N_sujetos_ajuste=g.N_ajuste;
x.Etapas_posibles=3*g.N; x.Etapas_utiles=sum(g.util); x.Pares=g.M;
x.IDs=strjoin(g.ids,' | '); R={x};
Y=g.V; Y(~isfinite(Y))=NaN;
% Las referencias externas conservan su valor aun cuando falle la PPG.
Y(~g.util,[1 2 3 7 8])=NaN;
g.descriptivos=Y;
for k=1:size(Y,2)
    fuente='ETAPAS_UTILES';
    if ismember(k,[4 5 6]), fuente='BITACORA_DISPONIBLE'; end
    X=reshape(Y(:,k),3,g.N).';
    for j=1:3
        z=resumenVariable(g,'RESUMEN',j,k,fuente,X(:,j));
        g.resumen(j,k)=z; R{end+1}=z; %#ok<AGROW>
        if j>1
            % Se resta dentro de cada persona antes de promediar.
            z=resumenVariable(g,'CAMBIO_PAREADO',j,k,fuente,X(:,j)-X(:,1));
            z.Contraste=sprintf('E%d-E1',j);
            g.cambios(j-1,k)=z; R{end+1}=z; %#ok<AGROW>
        end
    end
end
end

function z=resumenVariable(g,tipo,j,k,fuente,v)
z=nueva(tipo,'',j); z.Variable=g.variables{k}; z.Unidad=g.unidades{k};
z.Fuente=fuente; idx=isfinite(v); y=v(idx); z.N_sujetos=numel(y);
z.Media=NaN; z.DE=NaN; z.IDs='';
if ~isempty(y), z.Media=mean(y); z.IDs=strjoin(g.ids(idx),' | '); end
if numel(y)>1, z.DE=std(y,0); end
end

function [g,R]=ajustes(g)
% Mínimos cuadrados con intercepto. ln es logaritmo natural del tiempo
% expresado en ms. RMSE=sqrt(SSE/M). No se imputa ninguna observación.
R={}; P={}; formas={'lineal','ln'}; ind=find(g.ok);
g.estimada=nan(3*g.N,8); g.residuo=g.estimada;
for k=1:8
    ix=1+floor((k-1)/4); iy=4+mod(floor((k-1)/2),2); fm=1+mod(k-1,2);
    a=g.V(ind,ix); y=g.V(ind,iy); if fm==2, a=log(a); end
    m=nueva('MODELO_GRUPAL','',[]);
    m.Presion=g.variables{iy}; m.Predictor=g.variables{ix}; m.Modelo=formas{fm};
    m.N_sujetos=g.N_ajuste; m.Pares=g.M; m.Pendiente=NaN; m.Intercepto_mmHg=NaN;
    m.R2=NaN; m.RMSE_ajuste_mmHg=NaN; m.Ajustado=false; m.Estado='INSUFICIENTE';
    % Regla interna para no llamar grupal a un ajuste de una sola persona
    % o a una recta determinada exactamente por solo dos observaciones.
    if g.N_ajuste<2
        m.Estado='MENOS_DE_DOS_SUJETOS';
    elseif g.M<3
        m.Estado='MENOS_DE_TRES_PUNTOS';
    elseif max(a)-min(a)<=max(1e-9,64*eps(max(abs(a))))
        m.Estado='PREDICTOR_CONSTANTE';
    else
        u=a-mean(a); v=y-mean(y);
        m.Pendiente=sum(u.*v)/sum(u.^2); m.Intercepto_mmHg=mean(y)-m.Pendiente*mean(a);
        pred=m.Pendiente*a+m.Intercepto_mmHg; res=y-pred;
        m.RMSE_ajuste_mmHg=sqrt(sum(res.^2)/g.M);
        m.Estado='R2_INDEFINIDO_PA_CONSTANTE';
        if max(y)>min(y), m.R2=1-sum(res.^2)/sum(v.^2); m.Estado='AJUSTADO'; end
        m.Ajustado=true; g.estimada(ind,k)=pred; g.residuo(ind,k)=res;
    end
    g.modelos(k)=m; R{end+1}=m; %#ok<AGROW>
    for h=1:numel(g.etapa)
        z=nueva('RESIDUO_GRUPAL',g.ids{g.sujeto(h)},g.etapa(h));
        z.Presion=m.Presion; z.Predictor=m.Predictor; z.Modelo=m.Modelo;
        z.x_ms=g.V(h,ix); z.Referencia_mmHg=g.V(h,iy);
        z.Ajustada_mmHg=g.estimada(h,k); z.Residuo_mmHg=g.residuo(h,k);
        z.Incluida_grupo=g.ok(h); z.Motivo_grupo=g.motivo{h}; z.Estado=m.Estado;
        if ~g.ok(h), z.Estado='FUERA_DEL_AJUSTE'; end
        P{end+1}=z; %#ok<AGROW>
    end
end
R=[R P];
end

function guardarGrupo(g,datos)
ruta=g.salida; R=g.registros;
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
% Añadir los datos fuente completos bajo la misma cabecera. Se conservan
% las cadenas ya entrecomilladas, la precisión y los campos de cada Tipo.
base=numel(tit);
for j=1:numel(datos)
    f=datos{j}.campos; tit=[tit f(~ismember(f,tit))]; %#ok<AGROW>
end
lineas{1}=strjoin(tit,',');
sufijo=repmat(',',1,numel(tit)-base);
for h=2:numel(lineas), lineas{h}=[lineas{h} sufijo]; end
plantilla=repmat({''},1,numel(tit));
incl=find(strcmp(tit,'Incluida_grupo')); mot=find(strcmp(tit,'Motivo_grupo'));
for i=1:g.N
    d=datos{i}; [~,pos]=ismember(d.campos,tit);
    aux=cell(size(d.A,1),1);
    for h=1:size(d.A,1)
        filaCSV=plantilla; filaCSV(pos)=d.A(h,:);
        j=find(d.filasEtapa==h,1);
        if ~isempty(j)
            q=3*(i-1)+j;
            filaCSV{incl}=sprintf('%d',g.ok(q)); filaCSV{mot}=g.motivo{q};
        end
        aux{h}=strjoin(filaCSV,',');
    end
    lineas=[lineas; aux]; %#ok<AGROW>
end
contenido=[strjoin(lineas.',char(10)) char(10)];
[fid,msg]=fopen(ruta,'w','n','UTF-8');
if fid<0, error('P5:CSV','No se puede guardar %s. %s',ruta,msg); end
nbytes=fprintf(fid,'%s',contenido);
estado=fclose(fid);
if nbytes<=0 || estado~=0, error('P5:CSV','Revisa la escritura de %s.',ruta); end
end

% ===== Tres figuras de la cohorte para el artículo =====
function rutas=figurasGrupo(g)
nom={'fig1_etapas','fig2_regresion','fig3_residuos'};
fun={@perfiles,@dispersion,@errores}; altos=[3.35 5.14 3.38];
C=paleta(); rutas={}; ultimo=3;
if ~any([g.modelos.Ajustado]), ultimo=1; end
for k=1:ultimo
    f=[];
    try
        f=lienzo(['Grupo | ' nom{k}],7.1,altos(k));
        fun{k}(f,g,C);
        ruta=fullfile(g.directorio,['DualPPG_grupo_' nom{k} '.png']);
        guardarFigura(f,ruta,450);
        rutas{end+1}=ruta; %#ok<AGROW>
        terminarFigura(f,false);
    catch err
        if ~isempty(f) && ishghandle(f), close(f); end
        warning('P5:Figura','No se pudo guardar %s. %s',nom{k},err.message);
    end
end
end

function perfiles(f,g,C)
l=rotulos(f); tit={'PAT del dedo (ms)','ΔPTT dual (ms)','PWV dual (m/s)'}; vars=[2 1 3];
for j=1:3
    xc=.21+.29*(j-1);
    letra(l,xc,.935,C.nom{j},8.9,C.etapa(j,:),'center','bold');
end
for p=1:3
    k=vars(p); X=reshape(g.descriptivos(:,k),3,g.N).';
    mu=[g.resumen(:,k).Media]; de=[g.resumen(:,k).DE];
    [yl,yt]=escala([X(:);(mu-de)';(mu+de)'],.135,5);
    x0=.081+.314*(p-1); w=.259; xl=[.56 3.44];
    letra(l,x0+w/2,.822,tit{p},9.4,C.tinta,'center','bold');
    a=eje(f,[x0 .266 w .48],xl,yl,[],yt); guias(a,xl,yt);
    if ~any(isfinite(X(:))), sinSerie(a,xl,yl,'Sin etapas útiles',C); end
    for i=1:g.N
        % Desplazamiento horizontal fijo para separar sujetos coincidentes.
        dx=-.10+.14*((i-.5)/g.N-.5);
        trazo(a,(1:3)+dx,X(i,:),[.73 .78 .82],.72,'-');
        puntos(a,(1:3)+dx,X(i,:),'o',3.5,[.44 .54 .62],C.blanco);
    end
    for j=1:3
        xc=x0+w*(j-xl(1))/diff(xl); cc=C.etapa(j,:);
        letra(l,xc,.209,sprintf('E%d',j),8.4,cc,'center','bold');
        letra(l,xc,.139,sprintf('n=%d',g.resumen(j,k).N_sujetos),7.7,C.gris,'center','normal');
        if ~isfinite(mu(j)), continue; end
        xp=j+.135;
        if isfinite(de(j))
            extremos=mu(j)+[-1 1]*de(j);
            trazo(a,[xp xp],extremos,cc,1.18,'-');
            for y=extremos, trazo(a,xp+[-.071 .071],[y y],cc,1.08,'-'); end
        end
        puntos(a,xp,mu(j),'d',5.6,cc,cc);
    end
end
letra(l,.51,.045,'Las líneas unen etapas de una persona. Los rombos indican la media y las barras muestran ±1 DE entre sujetos.',8,C.gris,'center','normal');
end

function dispersion(f,g,C)
l=rotulos(f); guiaEtapas(l,C,.962,.041,.175);
trazo(l,[.62 .66],[.962 .962],C.linea,1.5,'-');
letra(l,.671,.962,'Lineal',8.3,C.linea,'left','bold');
trazo(l,[.783 .823],[.962 .962],C.log,1.25,'--');
letra(l,.836,.962,'Logarítmico',8.3,C.log,'left','bold');
nomX={'ΔPTT dual (ms)','PAT del dedo (ms)'}; nomY={'SBP','DBP'};
for ix=1:2
    x=g.V(g.ok,ix); etapa=g.etapa(g.ok);
    [xl,xt]=escala(x,.12,5); xx=linspace(min(x),max(x),170);
    iz=.084+(ix-1)*.485; w=.392;
    letra(l,iz+w/2,.885,nomX{ix},9.7,C.tinta,'center','bold');
    for iy=1:2
        y=g.V(g.ok,iy+3); [yl,yt]=escala(y,.15,5);
        bajo=.605-(iy-1)*.408;
        a=eje(f,[iz bajo w .238],xl,yl,xt,yt); guias(a,xl,yt);
        if iy==1, yRot=bajo+.279; else, yRot=bajo+.261; end
        letra(l,iz-.063,yRot,[nomY{iy} ' (mmHg)'],8,C.gris,'left','bold');
        for h=1:2
            m=g.modelos(4*(ix-1)+2*(iy-1)+h);
            if h==1, u=xx; cc=C.linea; est='-'; tipo='Lineal';
            else, u=log(xx); cc=C.log; est='--'; tipo='Log'; end
            txt=[tipo '   ·   sin ajuste'];
            if m.Ajustado
                trazo(a,xx,m.Pendiente*u+m.Intercepto_mmHg,cc,1.5-.25*(h-1),est);
                txt=sprintf('%s    R² %s    RMSE %.2f mmHg',tipo,numero(m.R2,'%.3f'),m.RMSE_ajuste_mmHg);
            end
            letra(l,iz+w/2,bajo-.077-.036*(h-1),txt,8,cc,'center','normal');
        end
        for j=1:3
            m=etapa==j;
            if any(m), puntos(a,x(m),y(m),C.simbolo{j},5.9,C.blanco,C.etapa(j,:)); end
        end
    end
end
texto=sprintf('Cada punto representa una etapa de un sujeto.   M = %d de %d etapas   ·   %d participantes en el ajuste',g.M,3*g.N,g.N_ajuste);
letra(l,.504,.023,texto,8.2,C.gris,'center','normal');
end

function errores(f,g,C)
l=rotulos(f); guiaEtapas(l,C,.947,.165,.246);
nom={'SBP','DBP'}; rot={'ΔPTT  ·  lineal','ΔPTT  ·  ln','PAT  ·  lineal','PAT  ·  ln'};
d=max(.1,max(abs(g.residuo(isfinite(g.residuo)))));
[xl,xt]=escala([-d d],.08,7); yl=[.46 4.54]; bajo=.203; alto=.558;
for iy=1:2
    iz=.178+.421*(iy-1); w=.365;
    letra(l,iz+w/2,.827,nom{iy},9.7,C.tinta,'center','bold');
    a=eje(f,[iz bajo w alto],xl,yl,xt,[]);
    for t=xt
        if abs(t)<1e-9, trazo(a,[0 0],yl,C.gris,1,'-');
        else, trazo(a,[t t],yl,[.88 .90 .92],.5,'-'); end
    end
    for h=[1.5 2.5 3.5], trazo(a,xl,[h h],C.guia,.5,'-'); end
    idx=[1 2 5 6]+2*(iy-1);
    for z=1:4
        y=5-z; k=idx(z);
        if iy==1, letra(l,.157,bajo+alto*(y-yl(1))/diff(yl),rot{z},8.5,C.tinta,'right','normal'); end
        if ~g.modelos(k).Ajustado, letra(a,0,y,'Sin ajuste',8,C.gris,'center','normal'); continue; end
        for j=1:3
            m=g.ok & g.etapa==j;
            if ~any(m), continue; end
            h=y+.25*(2-j)+.16*((g.sujeto(m)-.5)/g.N-.5);
            puntos(a,g.residuo(m,k),h,C.simbolo{j},4.3,C.etapa(j,:),C.etapa(j,:));
        end
    end
end
letra(l,.564,.082,'Residuo = presión de referencia − presión ajustada (mmHg)',8.7,C.tinta,'center','bold');
letra(l,.56,.034,'A la izquierda de cero el modelo sobreestima la presión. A la derecha la subestima.',8,C.gris,'center','normal');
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

