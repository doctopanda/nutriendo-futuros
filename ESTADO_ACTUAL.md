# NUTRIENDO FUTUROS — Estado actual y continuidad

Corte de desarrollo: 2026-12-03 (Hermosillo).
Referencia de código: [ed81ca3](https://github.com/doctopanda/nutriendo-futuros/commit/ed81ca381e60d1669a9363ff48888f687624744a).

## Cambios registrados
- Listado de folios y acceso directo al expediente autorizado.
- Panorama epidemiológico privado por AGEB y clasificación nutricional.
- Sugerencia territorial mediante cartografía local.
- Correcciones de controles y consistencia entre folio y expediente.

## Reglas de continuidad
- GitHub es la fuente de referencia del código; la base institucional es la fuente de datos.
- Mantener control de versiones, evidencia de pruebas, responsables, criterios de aceptación y estrategia de reversión.
- Conservar folios únicos por distrito y auditoría de captura.
- No publicar expedientes, identificadores personales, coordenadas domiciliarias, credenciales, datos operativos no autorizados ni resultados detallados de auditorías de seguridad en este repositorio público.
- No confundir un commit publicado con un despliegue comprobado ni una revisión de código con una certificación funcional.

## Siguiente ciclo de trabajo
- [ ] Verificar inicio de sesión y listado de folios con cuentas de prueba.
- [ ] Verificar detalle clínico y expediente nominal según autorización y jurisdicción.
- [ ] Verificar vinculación territorial y tratamiento de domicilios incompletos.
- [ ] Contrastar indicadores del panorama con la fuente autorizada.
- [ ] Verificar registro de consultas y eventos de auditoría.
- [ ] Ejecutar pruebas de escritorio y móvil.
- [ ] Registrar resultado y nueva referencia de código.

## Traspaso entre conversaciones
Al iniciar una nueva conversación, leer este archivo y los commits recientes; consultar el estado autorizado de la base en modo solo lectura antes de modificar. Conservar evidencia privada por separado. Actualizar este documento al cerrar cada ciclo sin exponer información sensible.

Estado: revisión inicial realizada; certificación funcional y de seguridad integral pendiente.
