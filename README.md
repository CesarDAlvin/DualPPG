# Fotopletismografía diferencial y estimación de presión arterial

Proyecto final de Instrumentación Biomédica · Universidad Veracruzana  
César Arturo del Ángel Alvino

Sistema autónomo con ESP32 que registra de forma simultánea el ECG (AD8232) y la fotopletismografía de dos sitios, el lóbulo de la oreja derecha (proximal) y la falange distal del índice derecho (distal), con dos MAX30102. De cada latido se obtienen el tiempo de llegada del pulso (PAT), el tiempo de tránsito diferencial entre los dos sitios (ΔPTT) y la velocidad de onda de pulso (PWV). Después se ajustan modelos lineales y logarítmicos de SBP y DBP frente a ΔPTT y PAT, y se comparan con las lecturas de un baumanómetro en el brazo izquierdo.

Participaron cuatro voluntarios. De las 12 etapas registradas, 11 permitieron comparar las estimaciones con la presión de referencia. La PPG del dedo de S04 dejó de actualizarse en la última etapa. Se conservan las 12 lecturas del baumanómetro y las 629 filas de latidos, incluidas las que el análisis descartó.

**Acceso restringido.** Las señales, la bitácora y los resultados contienen datos personales. El repositorio es de uso académico privado. Las cartas de consentimiento firmadas se conservan fuera de GitHub.

## Flujo de trabajo

| Paso | Archivo | Dónde corre | Entrada | Salida |
|---:|---|---|---|---|
| 1 | `Firmware_DualPPG_P2.ino` | Se carga en el ESP32 | Comandos `S`, `0`, `1`, `2`, `3`, `X` por USB | Trama CSV a 460800 baudios |
| 2 | `guardar_ProyectoFinal.m` | MATLAB | Trama del ESP32 | CSV crudo, control, eventos, calidad y bitácora en `matlab/datos/` |
| 3 | `analisis_ProyectoFinal_Indi_v3.m` | MATLAB | `<ID>.csv` y la bitácora | `<ID>_individual.csv` y hasta seis figuras por persona |
| 4 | `analisis_ProyectoFinal_Grupal.m` | MATLAB | Los `*_individual.csv` | `DualPPG_grupo.csv` y tres figuras de la cohorte |

![Secuencia del análisis](documentacion/Secuencia_Analisis.png)

## Estructura de carpetas

```text
DualPPG/
├── articulo/
│   └── figuras/
├── documentacion/
├── firmware/
└── matlab/
    └── datos/
        ├── Captura/
        │   ├── P2_CADAA_SUJ01/
        │   ├── P2_CADAA_SUJ02/
        │   ├── P2_CADAA_SUJ03/
        │   ├── P2_CADAA_SUJ04/
        │   └── Piloto/
        │       ├── Piloto A/
        │       ├── Piloto B/
        │       ├── Piloto C/
        │       └── Piloto D/
        └── resultados_v3/
            ├── grupo/
            ├── P2_CADAA_SUJ01/
            ├── P2_CADAA_SUJ02/
            ├── P2_CADAA_SUJ03/
            └── P2_CADAA_SUJ04/
```

## Contenido

Las rutas parten de `DualPPG/`. En los nombres de archivo, `<ID>` representa el identificador completo de cada participante, por ejemplo `P2_CADAA_SUJ02`.

| Carpeta | Archivos |
|---|---|
| `DualPPG/` | Este `README.md`. |
| [articulo/](articulo/) | El archivo `.tex` del reporte en formato IEEE. |
| [articulo/figuras/](articulo/figuras/) | Los diez PNG originales de MATLAB que se enumeran más abajo. |
| [documentacion/](documentacion/) | Guía de la práctica, revisión técnica, anotaciones sobre las decisiones del proyecto y los diagramas `Secuencia_Analisis.png` y `taskESP32.png`. |
| [firmware/](firmware/Firmware_DualPPG_P2.ino) | `Firmware_DualPPG_P2.ino` para el ESP32.  |
| [matlab/](matlab/) | `guardar_ProyectoFinal.m`, que escribe los registros en la carpeta `datos/` situada junto a él. |
| [matlab/datos/](matlab/datos/) | **`analisis_ProyectoFinal_Indi_v3.m` junto a los CSV de captura** y la bitácora común `Bitacora_P2_Sujetos.csv`. Por cada participante se conservan aquí `<ID>.csv`, `<ID>_eventos.csv`, `<ID>_calidad.csv` y `<ID>_control.mat`. |
| `matlab/datos/Captura/<ID>/` | Los demás archivos de la toma de ese participante: `<ID>_calidad.mat`, `<ID>_registro.png` y `<ID>_detalle.png`. |
| [matlab/datos/Captura/Piloto/](matlab/datos/Captura/Piloto/) | Los archivos de cada prueba en su propia carpeta, de `Piloto A/` a `Piloto D/`. Los pilotos quedan fuera del análisis individual y grupal. |
| [matlab/datos/resultados_v3/](matlab/datos/resultados_v3/) | **`analisis_ProyectoFinal_Grupal.m` junto a los cuatro CSV individuales**, desde `P2_CADAA_SUJ01_individual.csv` hasta `P2_CADAA_SUJ04_individual.csv`. |
| `matlab/datos/resultados_v3/<ID>/` | Gráficas del análisis de esa persona. Las de regresión y residuos se generan si hay ajuste. El diagnóstico de signo puede aparecer como sexta gráfica. |
| [matlab/datos/resultados_v3/grupo/](matlab/datos/resultados_v3/grupo/) | `DualPPG_grupo.csv` y las tres gráficas grupales de etapas, regresión y residuos. |

## Hardware

Sistema alimentado por batería, con la laptop desconectada de la red eléctrica. Las conexiones son las que fija el firmware y las que imprime `guardar_ProyectoFinal.m` al iniciar una toma.

| Señal | Módulo | Pines del ESP32 | Notas |
|---|---|---|---|
| ECG | AD8232 a 3.3 V | GPIO 34 (ADC1) | Derivación I. Muestreo a 1000 Hz con temporizador de hardware. |
| PPG oreja derecha (proximal) | MAX30102 en `Wire` | SDA 18, SCL 19, INT 26 | Corriente de LED `0x32`. Columna `PPG_OREJA_IR`. |
| PPG índice derecho (distal) | MAX30102 en `Wire1` | SDA 21, SCL 22, INT 27 | Corriente de LED `0x2A`. Columna `PPG_DEDO_IR`. |
| Referencia de presión | Baumanómetro de brazo | No se conecta | Brazo izquierdo, contralateral a los sensores. |

Configuración óptica de ambos sensores: modo SpO2, sin promediado, 400 Hz, pulso de 411 µs (18 bits), rango de 4096 nA, I²C a 400 kHz y lectura por interrupción física.

> **Ojo con la guía de la práctica.** El PDF de la guía asigna el bus `Wire` (SDA 21, SCL 22, INT 27) al sensor de la oreja y `Wire1` (SDA 18, SCL 19, INT 26) al del dedo. El firmware de este repositorio usa la asignación contraria, la de la tabla. Si se arma el montaje según el PDF, los canales `PPG_OREJA_IR` y `PPG_DEDO_IR` quedan intercambiados y el ΔPTT sale con signo invertido.

## Firmware

`firmware/Firmware_DualPPG_P2/Firmware_DualPPG_P2.ino` se carga en el ESP32 desde el IDE de Arduino.

1. Instala el núcleo ESP32 de Arduino, versión 2.x o 3.x.
2. Selecciona la placa **ESP32 Dev Module** (el modelo clásico de dos núcleos) y el puerto.
3. Abre el `.ino` desde su carpeta y súbelo.
4. **Cierra el monitor serie** antes de usar MATLAB. El puerto solo admite un programa a la vez.

Al arrancar imprime `# LISTO: ECG 1000 Hz; IR oreja y dedo 400 Hz. S/0/1/2/3/X.` Si un sensor no responde, imprime `# ERROR_CRITICO:` con los pines que debe revisar.

| Comando | Efecto |
|---|---|
| `S` | Inicia la captura en la etapa 0 y envía el encabezado. |
| `0`, `1`, `2`, `3` | Cambia la marca de la columna `Etapa`. |
| `X` | Cierra la captura. |

La trama es texto CSV a 460800 baudios con el encabezado exacto `Tiempo_us,Etapa,ECG,PPG_OREJA_IR,PPG_DEDO_IR`. Al cerrar, el firmware envía una línea `# QC,…` con nueve contadores y la marca `% FIN CAPTURA`. Los nueve campos son duración (µs), filas enviadas, ticks perdidos, pérdidas de cola, lecturas de oreja y de dedo, errores de oreja y de dedo, y filas sin alineación. MATLAB los guarda en `<ID>_control.mat`.

Estructura de tareas (FreeRTOS):

![Tareas del ESP32](documentacion/taskESP32.png)

El núcleo 0 atiende las dos tareas ópticas a 400 Hz, activadas por INT. El núcleo 1 ejecuta la tarea del ECG a 1000 Hz y la cola de ECG. El `loop` sincroniza ambas partes y envía la trama por serie.

## Captura con MATLAB

`matlab/guardar_ProyectoFinal.m` requiere MATLAB R2019b o posterior (usa `serialport`). Se abre y se pulsa **Ejecutar**. También acepta la llamada directa:

```matlab
guardar_ProyectoFinal('COM7','P2_CADAA_SUJ02','S')   % toma completa
guardar_ProyectoFinal('COM7','Piloto_01','P')        % piloto de 10 s
```

- **Modo P.** Piloto de 10 s para comprobar comunicación, niveles de luz y forma de las señales. No actualiza la bitácora.
- **Modo S.** Toma completa de 8 min 20 s con avisos sonoros y de texto. El ID debe tener la forma `P2_<clave>_SUJ01` a `SUJ06`.

El programa envía las órdenes al ESP32 con el reloj de la propia placa y espera la confirmación en la columna `Etapa` antes de avanzar.

| Tramo | Marca | Duración | Eventos |
|---:|---:|---:|---|
| 1 | 0 | 60 s | Estado inicial. Al final se envía `1`. |
| 2 | 1 | 120 s | Reposo. A los 80 s, **PA 1** (SBP1, DBP1, FC1). Al final se envía `2`. |
| 3 | 2 | 140 s | Piernas elevadas: 20 s de estabilización y 120 s útiles. A los 80 s de esa ventana, **PA 2**. Al final se envía `0`. |
| 4 | 0 | 60 s | Recuperación. Se conserva en el crudo y se excluye del análisis. Al final se envía `3`. |
| 5 | 3 | 120 s | Prensión manual. A los 75 s se suelta el ejercitador y se mide **PA 3**. A los 120 s se envía `X`. |

Los avisos de presión no activan el manguito. Las tres lecturas se anotan en papel y se capturan al terminar.

Cada toma completa deja siete archivos en `matlab/datos/`:

| Archivo | Contenido |
|---|---|
| `<ID>.csv` | Registro crudo sin filtrar. |
| `<ID>_control.mat` | Los nueve contadores del ESP32. |
| `<ID>_eventos.csv` | Una fila por orden: comando, tiempo nominal, objetivo, última fila recibida, reloj del PC, marca confirmada por el ESP32 e indicación al operador. |
| `<ID>_calidad.csv` y `<ID>_calidad.mat` | Resumen de la revisión de señales al terminar. |
| `<ID>_registro.png` | Registro completo con ventanas de 40 s y avisos de presión. |
| `<ID>_detalle.png` | Cinco segundos simultáneos de ECG y PPG de oreja y dedo. |

Si el ID es válido, al final se abre un formulario que crea o actualiza `matlab/datos/Bitacora_P2_Sujetos.csv` con las columnas `ID_Sujeto, Iniciales, Edad, Sexo, Estatura_cm, Peso_kg, Long_Brazo_cm, Long_Oreja_cm, SBP1, DBP1, FC1, SBP2, DBP2, FC2, SBP3, DBP3, FC3`. Nunca sobrescribe un ID existente y avisa si el grupo deja de tener 3 H y 3 M. `Long_Brazo_cm` es la distancia de la horquilla esternal al índice derecho, y `Long_Oreja_cm`, de la horquilla al lóbulo derecho. El análisis calcula la PWV con su diferencia.

## Cómo organizar los archivos que genera MATLAB

1. **Captura.** El guardado deja los siete archivos de cada toma completa en `matlab/datos/`. Mueve las dos gráficas y el archivo `_calidad.mat` a `Captura/<ID>/`. Deja el archivo `_control.mat` junto al CSV principal para que el análisis individual pueda consultar los contadores de captura.
2. **Análisis individual.** Desde `matlab/datos/`, el programa lee `<ID>.csv` y la bitácora. Escribe un único `<ID>_individual.csv` y las gráficas de esa persona en `resultados_v3/<ID>/`.
3. **Análisis grupal.** Mueve cada `<ID>_individual.csv` un nivel arriba, a `matlab/datos/resultados_v3/`, junto al programa grupal. Deja las gráficas en la subcarpeta de cada sujeto. El programa revisa también esas subcarpetas, por lo que cada CSV debe aparecer una sola vez. La carpeta de salida es `resultados_v3/grupo/`.

## Análisis individual

`analisis_ProyectoFinal_Indi_v3.m` debe estar **en la misma carpeta que los CSV de captura** y la bitácora (`matlab/datos/`). Busca `<ID>.csv` en `datos/` y en la carpeta actual, y también en la carpeta del programa y su subcarpeta `datos/`. La bitácora y `<ID>_control.mat` se buscan junto al CSV. Si falta `_control.mat`, el análisis continúa sin los contadores de captura. Solo admite tomas S completas (secuencia de marcas 0, 1, 2, 0, 3), no pilotos.

```matlab
s = analisis_ProyectoFinal_Indi_v3('P2_CADAA_SUJ02');               % CSV y figuras
s = analisis_ProyectoFinal_Indi_v3('P2_CADAA_SUJ02',[],false);      % solo el CSV
s = analisis_ProyectoFinal_Indi_v3;                                 % pregunta el ID o la ruta
s = analisis_ProyectoFinal_Indi_v3('P2_CADAA_SUJ02',[],true,struct('figuras',[1 3],'dpi',300));
```

El tercer argumento activa o desactiva las gráficas y el cuarto es una estructura de opciones:

| Opción | Valor por defecto | Uso |
|---|---|---|
| `polaridad` | `[0 -1 -1]` | Signo `[ECG oreja dedo]`. El ECG se detecta solo con 0. Las PPG se invierten porque el MAX30102 mide luz reflejada. |
| `minPares` | 3 | Pares válidos mínimos por etapa. |
| `fraccionMin` | 0.5 | Fracción mínima de picos R con par válido. |
| `figuras` | `1:5` | Figuras que se exportan. La 6 se añade sola si hay ΔPTT no positivo. |
| `dpi` | 450 | Resolución de los PNG. |
| `mostrar` | `false` | Deja las figuras abiertas. |
| `destino` | `<carpeta del CSV>/resultados_v3` | Carpeta de salida. |

Metodología: remuestreo spline a 1 kHz sobre las muestras ópticas reales (se elimina la retención de orden cero), SNR de Welch, filtro Butterworth de fase cero, detección del pico R y de los máximos de la primera derivada de cada PPG. Solo se usan los **últimos 40 s de cada etapa**. El criterio de calidad es SNR ≥ 12 dB en ambas PPG. La PWV se define únicamente para ΔPTT > 0.

Salidas en `resultados_v3/<ID>/`:

| Archivo | Contenido |
|---|---|
| `<ID>_individual.csv` | Una tabla rectangular. La columna `Tipo` distingue ETAPA, CALIDAD, LATIDO, CAMBIO, MODELO, RESIDUO, SUJETO y AVISO. |
| `<ID>_fig1_calidad.png` | Reconstrucción, espectros y relación señal a ruido. |
| `<ID>_fig2_fiduciales.png` | Marcas que delimitan PAT y ΔPTT. |
| `<ID>_fig3_intervalos.png` | PAT, ΔPTT y PWV por latido y etapa. |
| `<ID>_fig4_regresion.png` | Ajustes de presión. Solo si hay ajuste. |
| `<ID>_fig5_residuos.png` | Residuos de los ajustes. Solo si hay ajuste. |
| `<ID>_fig6_signo.png` | Diagnóstico temporal del signo del ΔPTT. Solo si hay pares no positivos. |

## Análisis grupal

`analisis_ProyectoFinal_Grupal.m` debe estar **en la misma carpeta que los `*_individual.csv`** que se analizan en conjunto (`matlab/datos/resultados_v3/`). También lee los CSV de las subcarpetas de primer nivel, con la excepción de `grupo/`. Si el mismo sujeto aparece dos veces, se detiene con un error de duplicado.

Sin argumentos busca, por orden, en `datos/resultados_v3` y `resultados_v3` bajo la carpeta actual de MATLAB, en las mismas rutas bajo la carpeta del programa y, por último, en la carpeta actual. Para que lo encuentre sin más, abre el archivo y pulsa **Ejecutar** (MATLAB fija entonces la carpeta del programa como actual) o indica la ruta:

```matlab
g = analisis_ProyectoFinal_Grupal();                                  % toma los CSV de la carpeta actual
g = analisis_ProyectoFinal_Grupal('datos/resultados_v3');             % indica la carpeta
ids = {'P2_CADAA_SUJ01','P2_CADAA_SUJ02','P2_CADAA_SUJ03','P2_CADAA_SUJ04'};
g = analisis_ProyectoFinal_Grupal([],ids);                            % exige estos IDs exactos
g = analisis_ProyectoFinal_Grupal([],[],false);                       % solo el CSV
```

Escribe en `resultados_v3/grupo/`:

| Archivo | Contenido |
|---|---|
| `DualPPG_grupo.csv` | Filas individuales más resúmenes y modelos de la cohorte. |
| `DualPPG_grupo_fig1_etapas.png` | Trayectorias individuales y medias por etapa. |
| `DualPPG_grupo_fig2_regresion.png` | Regresiones de las etapas útiles del grupo. |
| `DualPPG_grupo_fig3_residuos.png` | Residuos grupales por etapa y modelo. |

Los ajustes grupales usan una observación por sujeto y etapa, nunca cada latido como una lectura de presión. Son ajustes descriptivos sobre los mismos datos.

## Figuras del artículo

Los siguientes PNG son exportados por MATLAB.

| Fig. | Archivo | Contenido |
|---:|---|---|
| 1 | `P2_CADAA_SUJ02_registro.png` | Cronograma de S02, ventanas de 40 s y avisos de presión. |
| 2 | `P2_CADAA_SUJ02_detalle.png` | Fragmentos simultáneos de ECG y PPG de oreja y dedo. |
| 3 | `P2_CADAA_SUJ02_fig1_calidad.png` | Reconstrucción, espectros y relación señal a ruido. |
| 4 | `P2_CADAA_SUJ02_fig2_fiduciales.png` | Marcas que delimitan PAT y ΔPTT. |
| 5 | `P2_CADAA_SUJ02_fig3_intervalos.png` | PAT, ΔPTT y PWV por latido y etapa. |
| 6 | `P2_CADAA_SUJ02_fig4_regresion.png` | Ajustes de presión de S02. |
| 7 | `P2_CADAA_SUJ02_fig5_residuos.png` | Residuos de S02. |
| 8 | `DualPPG_grupo_fig1_etapas.png` | Trayectorias individuales y medias por etapa. |
| 9 | `DualPPG_grupo_fig2_regresion.png` | Regresiones de las 11 etapas útiles del grupo. |
| 10 | `DualPPG_grupo_fig3_residuos.png` | Residuos grupales por etapa y modelo. |

## Cómo leer el CSV grupal

Cada fila lleva una etiqueta en `Tipo`. Las celdas sin contenido en columnas que no corresponden al tipo de fila son normales.

| Etiqueta | Uso |
|---|---|
| COHORTE | Tamaño registrado y número de observaciones utilizables. |
| SUJETO, CALIDAD, AVISO | Antropometría, contadores, calidad por ventana y alertas. |
| ETAPA, LATIDO | Medias y desviaciones de cada etapa, marcas temporales, signo y motivo de descarte por ciclo. |
| CAMBIO, CAMBIO_PAREADO | Cambios por persona y media de las diferencias entre personas que aportaron ambas etapas. |
| RESUMEN | Estadísticos de etapa entre sujetos. La columna Fuente indica si procede de la bitácora o de etapas útiles. |
| MODELO, RESIDUO | Coeficientes y resultados individuales, incluido el estado de los modelos sin ajuste. |
| MODELO_GRUPAL, RESIDUO_GRUPAL | Ocho modelos con la misma selección y sus errores. Usar Incluida_grupo igual a 1 para los 11 puntos de cada regresión. |

Se usó únicamente la ventana ULT40. Primero se calculó la PWV de cada latido y después se obtuvo la media por etapa. La DE de una presión por etapa se refiere a la variación entre personas. Los 559 ciclos aceptados contribuyen a los tiempos y las velocidades. Cada lectura de presión participa una sola vez en el ajuste correspondiente.

## Reproducir el análisis desde los CSV de captura

```matlab
cd matlab/datos
for k = 1:4
    analisis_ProyectoFinal_Indi_v3(sprintf('P2_CADAA_SUJ%02d',k));
end
% Mueve cada <ID>_individual.csv de resultados_v3/<ID>/ a resultados_v3/
cd resultados_v3
analisis_ProyectoFinal_Grupal;
```
