---
name: check-server
description: "Revisar estado, logs y salud de los servidores en el VPS (solo lectura). Usar cuando Gabriel pregunte \"¿está arriba el server?\", \"no puedo entrar\", \"revisa los logs\" o \"quién está conectado\"."
argument-hint: "[original|valdivia|67|ctf|plano|mundo6]"
---

# Estado del servidor: $ARGUMENTS (sin argumento, todos)

Solo lectura: no reiniciar, no editar, no `chown`. `<VPS_USER>`/`<VPS_IP>` salen de `.env`.

Contenedores: `luanti-voxelibre-server` (30000), `luanti-valdivia-server` (30001),
`luanti-67-server` (30002), `luanti-ctf-server` (30003), `luanti-plano-server` (30004), `luanti-mundo6-server` (30005),
`luanti-voxelibre-backup`, `wetlands-contact-relay` y `luanti-discord-notifier{,-valdivia,-67,-ctf,-plano,-mundo6}`.

```bash
ssh <VPS_USER>@<VPS_IP> "cd /home/<VPS_USER>/luanti-voxelibre-server && docker compose ps -a; df -h /home"
ssh <VPS_USER>@<VPS_IP> "for c in luanti-voxelibre-server luanti-valdivia-server luanti-67-server luanti-ctf-server luanti-plano-server luanti-mundo6-server; do echo \"== \$c\"; docker logs --since=10m \$c 2>&1 | grep -iE 'error|warning|fatal' | tail -10; echo '-- jugadores'; docker logs --since=30m \$c 2>&1 | grep -iE 'joins|leaves' | tail -5; done"
```

Siempre con `--since`. Informar por mundo: arriba o caído, errores, jugadores recientes; y
disco. Proponer el arreglo sin aplicarlo.
