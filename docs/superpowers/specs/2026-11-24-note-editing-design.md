# Edición segura de notas

Diseño aprobado en conversación el 2026-11-24.

## Objetivo y alcance

Añadir `denote-edit-note(id, old_text, new_text, expected_version, dry_run)`:
reemplazo literal único en el cuerpo de una nota localizada por identificador.
Soportar Org, Markdown YAML/TOML y texto. Una cadena nueva vacía elimina el
fragmento; una cadena original vacía se rechaza. No editar metadatos ni mover
secciones estructuralmente.

## Alternativas consideradas

Se eligió reemplazo exacto por su sencillez y porque no depende de números de
línea. Editar por encabezados requiere interpretar cada formato; reemplazar
todo el cuerpo incrementa el riesgo de pérdida accidental. Ambas opciones se
dejan fuera.

## Contrato y seguridad

`denote-get-note` añade `version`, un hash SHA-256 del contenido completo leído.
Se conserva su campo `body` actual (incluye el archivo completo) para no cambiar
lectores existentes; la herramienta de edición restringe su búsqueda al cuerpo
real posterior al front matter. La versión esperada es obligatoria.

Rechazar notas inexistentes, formatos no admitidos, front matter que no pueda
delimitarse con seguridad, versiones obsoletas, coincidencias cero o múltiples,
y buffers con cambios sin guardar. Respetar el bloqueo de escrituras existente,
también en vista previa. No usar expresiones regulares ni reemplazos globales.

Aplicar mediante el buffer de Emacs conservando undo y codificación. Comprobar
que el archivo y el buffer siguen vigentes antes de guardar; no forzar conflictos
externos. No ejecutar código de bloques. Ante fallos, no dejar una edición
parcial en el buffer.

`dry_run` es opcional y falso por defecto. Devuelve diff unificado sin cambiar
disco, buffer, undo ni versión. Una escritura exitosa devuelve identificador,
diff, versión nueva y `applied=true`; la vista previa devuelve `applied=false`
y la versión actual. Reemplazos idénticos son operaciones sin cambios.

## Decisiones de implementación delegadas

Usar las primitivas de front matter de Denote cuando permitan delimitación
segura. Mantener las capas actuales: operaciones en `denote-mcp-tools.el`,
wrapper JSON y registro en `denote-mcp.el`. No introducir nuevas dependencias
de paquetes; `diff` del sistema debe estar disponible para vista previa y diff.
Probar los cuatro formatos y el contrato JSON-RPC. No implementar aún edición
estructural ni patches de múltiples fragmentos.
