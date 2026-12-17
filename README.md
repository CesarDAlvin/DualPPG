# Fotopletismografía diferencial y estimación de presión arterial

Proyecto final de Instrumentación Biomédica · Universidad Veracruzana  
César Arturo del Ángel Alvino

Participaron cuatro voluntarios. De las 12 etapas registradas, 11 permitieron comparar las estimaciones con la presión de referencia. La PPG del dedo de S04 dejó de actualizarse en la última etapa. Se conservan las 12 lecturas del baumanómetro y las 629 filas de latidos, incluidas las que el análisis descartó.

**Acceso restringido.** Las señales, la bitácora y los resultados contienen datos personales. El repositorio es de uso académico privado. Las cartas de consentimiento firmadas se conservan fuera de GitHub.

## Estructura de carpetas

```text
DualPPG/
├── articulo/
│   └── figuras/
├── documentacion/
├── firmware/
│   └── Firmware_DualPPG_P2/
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
| [documentacion/](documentacion/) | Guía de la práctica, revisión técnica y anotaciones sobre las decisiones del proyecto. |
| [firmware/Firmware_DualPPG_P2/](firmware/Firmware_DualPPG_P2/) | `Firmware_DualPPG_P2.ino` para el ESP32. |
| [matlab/](matlab/) | `guardar_ProyectoFinal.m`, que escribe los registros en `datos/`. |
| [matlab/datos/](matlab/datos/) | **`analisis_ProyectoFinal_Indi_v3.m` junto a los CSV de captura** y la bitácora común `Bitacora_P2_Sujetos.csv`. Por cada participante se conservan aquí `<ID>.csv`, `<ID>_eventos.csv`, `<ID>_calidad.csv` y `<ID>_control.mat`. |
| `matlab/datos/Captura/<ID>/` | Los demás archivos de la toma de ese participante, `<ID>_calidad.mat`, `<ID>_registro.png` y `<ID>_detalle.png`. |
| [matlab/datos/Captura/Piloto/](matlab/datos/Captura/Piloto/) | Los archivos de cada prueba en su propia carpeta, de `Piloto A/` a `Piloto D/`. Los pilotos quedan fuera del análisis grupal. |
| [matlab/datos/resultados_v3/](matlab/datos/resultados_v3/) | **`analisis_ProyectoFinal_Grupal.m` junto a los cuatro CSV individuales**, desde `P2_CADAA_SUJ01_individual.csv` hasta `P2_CADAA_SUJ04_individual.csv`. |
| `matlab/datos/resultados_v3/<ID>/` | Gráficas del análisis de esa persona. Las de regresión y residuos se generan si hay ajuste. El diagnóstico de signo puede aparecer como sexta gráfica. |
| [matlab/datos/resultados_v3/grupo/](matlab/datos/resultados_v3/grupo/) | `DualPPG_grupo.csv` y las tres gráficas grupales de etapas, regresión y residuos. |

### Cómo organizar los archivos que genera MATLAB

1. **Captura.** El guardado deja los siete archivos de cada toma completa en `matlab/datos/`. Mueve las dos gráficas y el archivo `_calidad.mat` a `Captura/<ID>/`. Deja el archivo `_control.mat` junto al CSV principal para que el análisis individual pueda consultar los contadores de captura.
2. **Análisis individual.** Desde `matlab/datos/`, el programa lee `<ID>.csv` y la bitácora. Escribe un único `<ID>_individual.csv` y las gráficas de esa persona en `resultados_v3/<ID>/`.
3. **Análisis grupal.** Mueve cada `<ID>_individual.csv` un nivel arriba, a `matlab/datos/resultados_v3/`, junto al programa grupal. Deja las gráficas en la subcarpeta de cada sujeto. El programa revisa también esas subcarpetas, por lo que cada CSV debe aparecer una sola vez. La carpeta de salida es `resultados_v3/grupo/`.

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
