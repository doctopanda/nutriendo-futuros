# Nutriendo Futuros | Motor epidemiológico v0.1

Estado: consulta administrativa de solo lectura; no es una API ni un despliegue. No contiene resultados reales. No publicar agregados de celdas pequeñas. No conectar directamente nf_private a clientes web.

## Definiciones propuestas

- Registrados al corte: personas únicas con primera evaluación anterior al fin exclusivo del periodo. No equivale a población objetivo ni a casos nuevos del periodo.
- Evaluados: registrados con al menos una valoración dentro del periodo [desde, hasta). Se utiliza la última valoración del periodo, con desempate determinista por número de consulta, creación e identificador.
- Clasificados: evaluados con clasificación P/Z registrada DAL, DAM, DAG o Sin DAI. Se contabiliza la clasificación registrada; no se diagnostica a partir de puntajes o PBM ni se imputan faltantes. Validar definiciones institucionales antes de uso clínico.
- Desnutrición reportada: DAL + DAM + DAG entre clasificados. Denominador: clasificados. Si el denominador es cero, mostrar N/C, nunca 0%. Es proporción en la cohorte evaluada y clasificada, no prevalencia poblacional. Presentar junto al porcentaje de evaluados clasificados y faltantes.
- Integridad: expedientes marcados incompletos al momento de consulta; el estado actual no reconstruye calidad histórica. Los nulos se reportan por separado.
- Distrito: adscripción actual del expediente, no necesariamente residencia histórica. Estado: total de personas, no promedio de porcentajes distritales. Distritos sin filas deben distinguirse de ausencia de datos y no imputarse como cero sin cobertura confirmada.

## Pruebas
El script sintético usa datos ficticios: verifica deduplicación longitudinal, elección de última valoración, límites de periodo, faltantes, clasificación desconocida y denominadores. Resultado esperado documentado en el SQL. Ejecutado en PostgreSQL a través de consulta de solo lectura; también se comprobó ejecución del SQL con el esquema vigente. No se guardaron resultados nominales ni agregados reales en el repositorio.

## Pendientes
1. Validación metodológica institucional: definiciones de severidad, edades, población elegible, recuperación, abandono, referencia y metas.
2. Fuente poblacional autorizada y denominadores comparables para cobertura; no calcular con población total de forma automática.
3. RPC auditada, autorización de servidor y pruebas de acceso negativo por rol y distrito, protección de celdas pequeñas y cruces. No ampliar permisos de tablas.
4. Integración de gráficos y filtros, pruebas de escritorio/móvil, y reconciliación con fuente autorizada.
5. Fechas locales de Sonora y calendario epidemiológico oficial, municipio/AGEB validados. El filtro actual es exclusivamente periodo y distrito; no pretende implementar todavía todos los cruces.

Rollback: no se cambió la base ni producción; descartar la rama revierte la propuesta.
