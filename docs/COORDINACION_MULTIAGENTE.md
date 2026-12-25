# Coordinación multiagente y aislamiento de worktrees (issue 112)

Complementa las reglas de `AGENTS.md`; no autoriza despliegues ni cambios de producción. Con tareas pequeñas o dependientes, se trabaja en secuencia.

1. Antes de repartir: comprobar ramas y PR abiertas que toquen la misma zona y separar bloques independientes.
2. Una persona o agente coordina e integra. Cada escritor trabaja en su propia rama (`app/mr-…`) y su propio `git worktree`, desde `origin/main`.
3. Reparto explícito de superficies. Las migraciones usan un prefijo de fecha distinto por rama.
4. Los documentos compartidos (BLUEPRINT, BACKLOG, CHANGELOG) los escribe solo quien integra, con lo que informa cada rama.
5. No usar `git stash` sin etiqueta: la pila es común a todos los worktrees.
6. Cada rama abre su PR y pasa la CI; no se duplica la CI en local. La integración la revisa y fusiona el coordinador.

## Piloto: macrosprint del 25/12/2026

Cuatro ramas en paralelo desde `b72a548`, cada una en su worktree: `app/mr-024-029-034-circuito`, `app/mr-031-045-materiales`, `app/mr-063-correo` y `app/mr-041-046-ux`.

Evidencia: las PR de esas ramas y sus ejecuciones de CI. Limitación: el resultado de la integración y de la revisión se anota en la issue al cerrarlas, no aquí.
