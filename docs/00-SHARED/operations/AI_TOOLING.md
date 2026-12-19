# Herramientas de IA en este repositorio

Claude Code es el motor principal; opencode, de respaldo. Todo lo de `.claude/` está versionado
(salvo `settings.local.json`).

## Dónde vive cada cosa

| Capa | Archivo | Cuándo se carga |
|---|---|---|
| Siempre | `AGENTS.md` (vía `CLAUDE.md`), menos de 200 líneas | Toda sesión |
| Siempre, local | `AGENTS.local.md` (no versionado) | Toda sesión en ese equipo |
| Por ruta | `.claude/rules/*.md` con `paths:` | Al leer o editar un archivo que calza |
| Bajo demanda | `.claude/skills/<n>/SKILL.md` | Cuando calza la descripción, o con `/<n>` |
| Contexto aislado | `.claude/agents/<n>.md` | Al delegar |
| Determinista | `.claude/settings.json`, `.claude/hooks/` | Siempre |
| Memoria de agente | `.claude/agent-memory/<agente>/` (versionada: el repo es público) | Al usar el agente |

**Reglas:** `lua-style`, `voxelibre-compat`, `mod-structure`, `config-conf`, `mineclonia`,
`valdivia`.

**Skills:** `deploy` y `activar-mod` (solo a pedido, con `/`), `check-server`, `new-mod`,
`validar-mod`, `add-music`, `add-skin`.

**Agentes:** `lua-mod-expert`, `wetlands-npc-expert` (heredan el modelo), `vps-ops` y
`landing-page` (`sonnet`, para cuidar cuota).

## Hooks

Lanzados por `.claude/hooks/run.sh` (`python` en Windows, `python3` en Linux).

| Evento | Script | Efecto |
|---|---|---|
| Inicio de sesión | `inicio_sesion.py` | Hora de Chile, estado de Git (fetch de 5 s), aviso de junctions, regenera agentes de opencode |
| Editar `.lua` | `luac_check.py` | Devuelve errores de sintaxis |
| Editar `.conf` o `world.mt` | `conf_check.py` | Comentarios inline y `default_privs` |
| `git commit` | `guardia_commit.py` | Deniega secretos, `.env`, `*.sqlite`, datos de mundos, tokens, IPs públicas y rutas privadas |
| Comandos `ssh` | `guardia_vps.py` | Deniega `chown` peligroso, `reset --hard`, `clean -f`, `rm -rf`; confirma `sqlite3` sin `compose stop` |

Probar: `echo '<json>' | bash .claude/hooks/run.sh <script.py>`. Los guardias miran texto: son
una red de seguridad, no un sandbox.

## MCP

`.mcp.json` (formato Claude Code): `context7` y `playwright`, sin credenciales. El de
playwright usa `cmd /c npx` (Windows); en Linux agregarlo con
`claude mcp add --scope local playwright -- npx -y @playwright/mcp@latest`. Los servidores con
credenciales van en scope local (`MCP_SERVERS.md`). opencode declara los suyos en
`opencode.json`.

## opencode

Lee `.claude/skills` por sí mismo, pero no los agentes (descarta los que traen `tools` o
`color`). `.opencode/agents/` es una copia generada y gitignored:
`python scripts/opencode_agents.py`.

## Cómo agregar algo

- **Regla:** `.claude/rules/<nombre>.md` con `paths:`; corta, remite a `docs/`.
- **Skill:** `.claude/skills/<nombre>/SKILL.md`, menos de 500 líneas; `name`, `description`
  (entre comillas si lleva `:`), `argument-hint`, `disable-model-invocation: true` si tiene
  efectos externos (así no se puede precargar en un agente).
- **Agente:** `.claude/agents/<nombre>.md` con `name`, `description`, `tools` mínimas; luego
  correr `opencode_agents.py`.
- **Hook o permiso:** `.claude/settings.json`; probar un caso que bloquea y otro que pasa. No
  juntar reglas de un solo uso en `settings.local.json`.
