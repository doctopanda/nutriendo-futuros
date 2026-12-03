# NF Next Gen · Laboratorio v0.2

Descargar `index.html` (Download raw file en GitHub) y abrirlo en un navegador. No requiere servidor, instalación, credenciales ni red. Todos los expedientes, mediciones, afiliaciones y relaciones territoriales son ficticios y no son un catálogo oficial.

Incluye ocho filtros, KPIs, distribución por clasificación, cascada, tendencia mensual de personas únicas, distrito, referencias, lista y evolución de puntajes Z registrados. No incorpora curvas de referencia OMS ni algoritmo de diagnóstico. La edad es fija para la simulación. La mediana mide emisión a recepción registrada, no atención clínica. No se inventan metas ni cobertura poblacional.

Pruebas: nueve comprobaciones de funciones de cálculo ejecutadas en el entorno de desarrollo. Para repetir sobre el archivo descargado, colocar `test.mjs` junto a `index.html` y ejecutar `node test.mjs` (Node.js; no requiere paquetes). La ejecución del archivo test.mjs en Node y las pruebas DOM de escritorio/móvil siguen pendientes; no se afirma certificación de navegador. Probar filtros, cambio de distrito/municipio, rangos inválidos, lista vacía, navegación a detalle, contraste y teclado.

Siguiente: validar metodología y catálogos institucionales, conectar exclusivamente RPC autorizada y auditada por rol, controlar celdas pequeñas, y probar con sesiones de prueba en entorno aislado. No publicar datos reales, ni enlazar esta simulación con producción.
