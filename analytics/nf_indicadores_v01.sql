-- NF indicadores v0.1 | consulta administrativa privada, solo lectura.
-- No ejecutar desde navegador ni conceder acceso directo a nf_private.
-- Periodo [desde,hasta); para el piloto usar solo clasificación registrada, no inferir diagnóstico.
-- No publicar resultados; este archivo no incluye datos clínicos reales.
WITH parametros AS (SELECT date '2026-01-01' AS desde,date '2027-01-01' AS hasta),
pacientes_fuente AS (SELECT id,distrito_id,primera_evaluacion,datos_incompletos FROM nf_private.pacientes),
seguimientos_fuente AS (SELECT id,paciente_id,fecha_valoracion,numero_consulta,creado_en,cedula FROM nf_private.seguimientos)
, ultimo AS (
 SELECT DISTINCT ON (s.paciente_id) s.paciente_id,s.fecha_valoracion,
 upper(trim(s.cedula->>'clasificacion_pz')) AS clase
 FROM seguimientos_fuente s CROSS JOIN parametros q
 WHERE s.fecha_valoracion >= q.desde AND s.fecha_valoracion < q.hasta
 ORDER BY s.paciente_id,s.fecha_valoracion DESC,s.numero_consulta DESC NULLS LAST,s.creado_en DESC NULLS LAST,s.id DESC
), cohorte AS (
 SELECT p.id,p.distrito_id,p.datos_incompletos,u.paciente_id IS NOT NULL AS evaluado,u.clase
 FROM pacientes_fuente p LEFT JOIN ultimo u ON u.paciente_id=p.id
 CROSS JOIN parametros q
 WHERE p.primera_evaluacion < q.hasta
), conteos AS (
 SELECT distrito_id, grouping(distrito_id) AS estatal,
 count(*) AS registrados_al_corte,
 count(*) FILTER (WHERE evaluado) AS evaluados,
 count(*) FILTER (WHERE evaluado AND clase IN ('DAL','DAM','DAG','SIN DAI')) AS clasificados,
 count(*) FILTER (WHERE evaluado AND clase IN ('DAL','DAM','DAG')) AS desnutricion_reportada,
 count(*) FILTER (WHERE evaluado AND clase='DAL') AS dal,
 count(*) FILTER (WHERE evaluado AND clase='DAM') AS dam,
 count(*) FILTER (WHERE evaluado AND clase='DAG') AS dag,
 count(*) FILTER (WHERE evaluado AND (clase IS NULL OR clase NOT IN ('DAL','DAM','DAG','SIN DAI'))) AS evaluados_sin_clasificacion,
 count(*) FILTER (WHERE datos_incompletos IS TRUE) AS expedientes_incompletos,
 count(*) FILTER (WHERE datos_incompletos IS NULL) AS calidad_desconocida
 FROM cohorte GROUP BY GROUPING SETS ((distrito_id),())
)
SELECT CASE WHEN estatal=1 THEN 'ESTATAL' ELSE 'DS'||distrito_id::text END AS ambito,
 registrados_al_corte,evaluados,clasificados,desnutricion_reportada,dal,dam,dag,
 evaluados_sin_clasificacion,expedientes_incompletos,calidad_desconocida,
 round(100.0*desnutricion_reportada/nullif(clasificados,0),2) AS pct_desnutricion_entre_clasificados,
 round(100.0*clasificados/nullif(evaluados,0),2) AS pct_evaluados_clasificados
FROM conteos ORDER BY estatal DESC,distrito_id NULLS LAST;
