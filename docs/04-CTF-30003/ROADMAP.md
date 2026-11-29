# Roadmap — CTF (puerto 30003)

Lista **única** de pendientes del mundo CTF. Cómo funciona cada pieza está en
[`index.md`](index.md) y en el
[README de `wetlands_ctf_bots`](../../server/mods/wetlands_ctf_bots/README.md).
Las prioridades transversales viven en el [`ROADMAP.md`](../../ROADMAP.md) de la raíz.

Última revisión: **2026-11-29**.

Convención: `[ ]` pendiente · `[~]` en curso · `[x]` hecho (se mueve a
«Hecho recientemente» y luego se borra; el detalle queda en git).

---

## Diagnóstico de los bots (logs del 28 y 29 de noviembre)

Muestra: 1.353 golpes cuerpo a cuerpo de 7 jugadores a bots, antes de la fase 1.

| Observación | Dato |
|---|---|
| Bots apilados | 157 de 332 pares golpeados a la vez estaban a 1,5 nodos o menos (47 %); hubo pilas de 5 |
| Ganan por montón | Un jugador bajó de 300 a 104 de vida en 8 s con 5 bots en el mismo punto |
| Peleas en las bases | Las zonas más calientes coinciden con las bases (reaparición a 3–7 nodos de la bandera) |
| Bot que no cae | Un bot quieto recibió golpes durante 2 min en una base (probablemente un compañero: sin fuego amigo) |
| Lag | Picos de 1,6–2,9 s al cambiar de mapa; sin errores ni caídas atribuibles a los bots |
| Punto ciego | El daño de los bots a jugadores no quedaba en el log: desde la fase 1 se registra |

Cómo revisar una sesión:

```bash
docker logs --since=24h luanti-ctf-server 2>&1 | grep '\[wetlands_ctf_bots\]'
```

Salen el despliegue (rol y arma de cada bot), cada jugador eliminado por un bot y un
`resumen` cada 5 min y al terminar la partida (tiros, aciertos, daño, bajas por rol,
banderas, reubicaciones por atasco).

---

## 1. Verificar en el juego

- [ ] Fase 1 con jugadores reales: dificultad de la pistola (Fácil ganable por un niño).
- [ ] La pistola se ve bien en la mano del bot (posición y rotación).
- [ ] Los defensores se quedan cuidando su bandera y los escoltas/protectores acompañan.
- [ ] Los bots toman banderas (`banderas_tomadas_por_bots` en el `resumen`).
- [ ] `savanna_ravine`: en prueba local los bots se quedan en la quebrada (39 reubicaciones en 5 min,
      contra 2 en 2,5 min en `plain_battle`). Arreglar la navegación o sacarlo de `MAPAS_BOTS`.
- [ ] Revisar el `resumen` del log tras una sesión y ajustar `desvio`, `cd_tiro` y `tiro`.

## 2. Decisiones pendientes

- [ ] Daño de la pistola de los bots (hoy 40 / 60 / 80 % de la real: 8 / 12 / 16).
- [ ] ¿Limitar cuántos bots pueden disparar a un mismo jugador a la vez?
- [ ] ¿Rifle para defensores en Difícil?

## 3. Deuda técnica y limpieza

### Fase 2 — arreglos (en este orden)

- [ ] Separación entre bots: empujarse si hay un compañero a menos de 1,5 nodos.
- [ ] Defensores: no perseguir a quien no ven; ir a la última posición conocida.
- [ ] Vida visible en el nombre (`[Bot] Pudú ■■■■□`).
- [ ] No reaparecer encima de un enemigo que está en la base.
- [ ] Calcular la lista de enemigos una vez por ciclo y escalonar `_pensar_t`.

## 4. Contenido y experiencia

### Fase 3 — juego más inteligente (opcional)

- [ ] Retirarse a la base con menos de 25 % de vida y recuperarse.
- [ ] Paso lateral después de disparar.
- [ ] Órdenes a los compañeros: `/bots seguir | defender | atacar`.
- [ ] Atacantes por rutas distintas.

---

## Hecho recientemente

| Fecha | Qué |
|---|---|
| 2026-11-29 | Fase 1: pistola visible, puntería con error y reacción, cargador y recarga, opción en `/bots` |
| 2026-11-29 | Roles: rivales atacan, defienden y protegen; compañeros escoltan y defienden la bandera |
| 2026-11-29 | Ajuste tras jugar: más atacantes rivales (los bots no tomaban banderas) y pistola en la mitad de cada equipo |
| 2026-11-29 | Resumen de combate en el log |
