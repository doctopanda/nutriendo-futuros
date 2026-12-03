# 🌱 Nutriendo Futuros · Mapa Sonora v9

Este **repositorio público** alberga el mapa territorial, catálogos no nominales y desde el 3 de noviembre de 2026 la **interfaz institucional v5.5** (HTML/JS). La publicación del código de cliente **NO publica ni contiene** bases de pacientes, historiales, contraseñas ni referencias nominales: esos registros permanecen en Supabase con control de acceso de servidor. El código del navegador, incluido el valor público `sb_publishable_…`, es accesible para cualquiera; la seguridad debe descansar en Auth, permisos SQL y RPCs, nunca en ocultar el HTML.

## Rendimiento v9.2
- **1 Canvas compartido** para dibujar las escuelas; se eliminaron cientos de instancias de renderizado redundantes.
- Los marcadores CCT se crean sólo la primera vez que se activa cada distrito y se **reutilizan** al alternar las casillas.
- Las capas regionales se mantienen en memoria y se regeneran sólo cuando cambia el GeoJSON fuente.
- Las unidades CLUES no se redibujan por cambios exclusivos en escuelas/regionalización.
- **Siguiente paso recomendado:** sacar CCT, CLUES y polígonos del HTML y servir archivos geoespaciales públicos optimizados por distrito desde GitHub Pages/CDN. Los expedientes y referencias nominales siguen exclusivamente en Supabase privado, con RLS.

## Mapa público
- [Abrir mapa (GitHub Pages)](https://doctopanda.github.io/nutriendo-futuros/) una vez que GitHub Pages esté habilitado.
- `index.html`: **v9.2 multidistrital optimizado**, permite seleccionar uno, varios o los seis Distritos de Salud, o limpiarlos todos.
- **1,256 preescolares CCT** con coordenadas, procesados del archivo `concentrado_escuelas.xls` proporcionado para el proyecto; aparecen al activar la capa escolar en distritos seleccionados.
- **73 unidades médicas** de CLUES provenientes de la cartografía previa, actualmente disponibles para Hermosillo, Nogales y San Luis Río Colorado.
- Regionalización distrital por colores: basada en adscripción de 72 municipios y geometría municipal cuando esté disponible. Puede importarse GeoJSON oficial desde [Datos Abiertos de Sonora](https://datos.sonora.gob.mx/dataset/).
- Regionalización IMSS-Bienestar: 10 regiones operativas nominales; sus límites geográficos se dibujan **únicamente** al importar GeoJSON oficial validado. No se generan límites ficticios.
- `respaldos/mapa_desnutricion_ultra_v7_2_respaldo.html`: **respaldo íntegro** de la última versión buena original v7.2.
- Los archivos anteriores de apoyo v8 son históricos; `index.html` es el visor v9 vigente.

## Visor institucional publicado · v5.5 (3-nov-2026)
- **[Abrir visor + mapa](https://doctopanda.github.io/nutriendo-futuros/visor/)**. Código fuente: [`visor/index.html`](visor/index.html).
- La interfaz ofrece acceso institucional, panorama, captura, visor de folios, seguimiento, referencias y generación de formatos PDF, directorios y seguridad. La pestaña **Visor y mapa** incrusta el mapa público de `index.html`.
- **No hay bases nominales, contraseñas ni secretos de servicio en este repositorio.** Los datos clínicos se solicitan mediante funciones RPC de Supabase bajo un usuario autenticado y permisos verificables.
- El **mapa público v9.2** permanece independiente y estático. En esta entrega, la capa cartográfica todavía no consume ni actualiza automáticamente indicadores desde Supabase. Las agregaciones `nf_agregados_autorizados` se publicarán únicamente después de revisión de privacidad y umbral mínimo por celda.
- **Estado: piloto técnico. NO capturar datos reales de menores** hasta completar pruebas de acceso de extremo a extremo por los cuatro roles, revisión de funciones SECURITY DEFINER, autorización institucional/jurídica, revisión de protección de datos y validación de catálogos CLUES. La interfaz no sustituye estas verificaciones.

## Backend privado · RBAC y auditoría
El código del navegador se publica, pero la información clínica se almacena exclusivamente en el proyecto Supabase NUTRIENDOFUTUROS. En el proyecto Supabase NFS se implementaron los cuatro roles: `admin_maestro`, `admin_estatal`, `supervisor_distrital`, `promotor_salud`.
- Las funciones que devuelven identificación y contacto están restringidas por validaciones de rol y jurisdicción en Supabase; se deben probar específicamente los perfiles `admin_maestro` y `admin_estatal` antes del uso real.
- `supervisor_distrital` y `promotor_salud` consultan folios de su distrito sin identidad nominal.
- Las solicitudes de contacto de promotores/supervisores son resueltas por el Administrador Estatal; la respuesta operativa no incluye teléfonos o domicilios.
- Los supervisores solicitan altas de promotores por su distrito; las cuentas requieren aprobación y correo verificado en Supabase Auth.
- Tablas privadas sin acceso directo del rol `authenticated`; RPCs con autorización de servidor y auditoría.
- La interfaz v5.5 se aloja en GitHub Pages, pero el acceso a datos depende de Supabase Auth y de cada RPC. Falta terminar las pruebas autenticadas de extremo a extremo.

## Estado operativo y verificación (3-nov-2026)
- GitHub Pages desplegó con éxito el commit `26f87b3`, que añadió el visor integrado. La conexión autenticada desde navegador todavía requiere prueba manual.
- Supabase proyecto `neoihelwsuitgoeowrbc`, activo; **2 perfiles**, **0 expedientes de pacientes**, **0 agregados públicos** al corte de la verificación.
- Las tablas de datos clínicos están en `nf_private`; el acceso de navegador se canaliza por RPC autorizados y auditables.
- El Security Advisor advierte de funciones `SECURITY DEFINER` ejecutables por usuarios autenticados y protección contra contraseñas filtradas deshabilitada. Las primeras deben auditarse individualmente, y la protección de contraseñas debe activarse antes de producción.
- Las actualizaciones de interfaz y mapa se publican con commits en GitHub. Las actualizaciones de datos, perfiles y permisos **no** se realizan mediante GitHub: se gestionan en Supabase.

Revisar legislación aplicable de datos personales y expediente clínico, las autorizaciones de la unidad jurídica y del responsable de datos personales antes del tratamiento de datos reales.

## Fuentes
- [Portal de Datos Abiertos Sonora: geometrías municipales](https://datos.sonora.gob.mx/dataset/)
- [Secretaría de Salud Sonora: diez regiones operativas IMSS-Bienestar](https://salud.sonora.gob.mx/acerca-de/acciones/salud/gobernador-durazo-fortalece-atencion-medica-en-todo-el-estado-con-entrega-de-231-vehiculos-y-ambulancias-de-imss-bienestar)
- Cartografía v7.2 y catálogo de preescolares proporcionados para esta estrategia.

Última actualización del mapa: 16 de octubre de 2026. Visor institucional incorporado: 3 de noviembre de 2026.

## Piloto de campo · validación en sitio (18-nov-2026)
- **Estado técnico aplicado:** captura de nuevos ingresos sin revisión estatal previa, conservando autenticación, consentimiento, identidad mínima y detección de duplicados. La validación **operativa** queda marcada como `SITIO`.
- **Auditoría de captura:** antes de guardar se advierten los campos pendientes. Se permite continuar y se registra `datos_incompletos`, la lista `campos_faltantes` y el histórico en `nf_private.auditoria_datos`.
- **Folios:** siguen siendo consecutivos, transaccionales y únicos por distrito (`NF-DS1-00000001`, etc.). Se añadió captura habilitada para Supervisor Distrital activo de su propio distrito.
- **Evidencia:** pruebas de alta y preauditoría con datos sintéticos, revertidas sin pacientes de prueba persistentes. Despliegue de la carátula completado por GitHub Pages.
- [Protocolo del piloto y controles pendientes](docs/PILOTO_CAMPO_VALIDACION_EN_SITIO_2026-11-18.md) · [Migración SQL versionada](supabase/migracion_piloto_campo_validacion_sitio_20261118.sql).

El cambio técnico **no reemplaza** autorización institucional, protección de datos ni la comprobación integral de acceso en navegador antes del tratamiento de expedientes reales de menores.

## Gestión de accesos (17-nov-2026)
- [Bandeja administrativa de solicitudes](https://doctopanda.github.io/nutriendo-futuros/accesos/) · archivo [accesos/index.html](accesos/index.html).
- Usa Supabase Auth y los RPC `nfs_listar_altas_pendientes()` y `nfs_aprobar_alta(uuid)`, con verificación de Maestro/Estatal activo del lado del servidor.
- La aprobación valida correo confirmado, rol solicitado de promotor/supervisor y distrito 1 a 6; actualiza `nfs_usuarios`, sincroniza `nf_private.perfiles` mediante triggers existentes y escribe evento `nfs_alta_aprobada` en auditoría.
- El mecanismo anterior `nf_listar_solicitudes_alta` consulta otra tabla y **no** se debe usar para registros de `nfs_usuarios`.
- No se publican contraseñas ni claves de servicio. Falta prueba funcional en navegador con una cuenta administrativa y otra solicitante antes de declarar el flujo validado de extremo a extremo.

## Panel de calidad y folios georreferenciados (18-nov-2026)
- [Abrir panel institucional de calidad y mapa de folios](https://doctopanda.github.io/nutriendo-futuros/calidad/).
- En Supabase se incorporaron RPC `nf_completar_faltantes` y `nf_folios_para_mapa`, con controles de rol y distrito.
- La edición se limita a campos realmente faltantes; toda corrección registra motivo, usuario y cambios para consulta administrativa.
- Los marcadores solo aparecen si la CLUES coincide con un hospital de referencia verificado y con coordenadas válidas; los demás folios permanecen visibles sin ubicación puntual.
- Panel en fase de piloto técnico: falta prueba interactiva con usuarios por rol, validación de extremo a extremo y confirmación del despliegue de Pages.

### Integración 18-nov-2026 · pendientes clicables y mapa privado
- Desde el visor institucional, el indicador «N pendientes» abre un editor modal sin cerrar sesión. Los campos que requieren otro proceso (datos clínicos/catálogos) aparecen bloqueados con explicación.
- La capa privada de folios se activa y desactiva en el mapa incrustado del visor, exclusivamente mediante RPC autenticada `nf_folios_para_mapa`; no modifica el mapa público ni expone domicilios de pacientes.
- La capa se borra al cerrar sesión. Marcadores solo para unidades institucionales con coordenadas verificadas; los folios restantes se listan sin ubicación puntual.
- El módulo `/calidad/` conserva auditoría y corrección, pero su mapa redundante se ocultó.
- Pendiente validación E2E con los roles, y vincular CLUES públicas a un catálogo georreferenciado verificado; sin esto puede haber cero marcadores aun existiendo folios.

## SWARM · 3 de diciembre de 2026
- Buscador local de folios en la capa privada; máximo de 200 por consulta indicado expresamente, no equivale al padrón completo.
- Las respuestas de auditoría y corrección se invalidan al cerrar sesión o abandonar el visor; el modal se limpia sin conservar campos.
- Panorama territorial: descarga directa de capas públicas INEGI urbana/rural de Sonora (periodo confirmado por operador, validación GeoJSON y alternativa de importación local). No se envían coordenadas ni folios de pacientes.
- Pruebas de sintaxis JS realizadas; descarga real no comprobada por bloqueo de DNS del entorno. Pruebas autenticadas y despliegue de Pages pendientes de verificación.
