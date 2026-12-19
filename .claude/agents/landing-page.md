---
name: landing-page
description: "Mantiene la landing page server/landing-page (luanti.gabrielpantoja.cl): HTML, CSS y JS vanilla, galería y página de Valdivia. Usar para agregar novedades, imágenes o arreglar el sitio."
tools: Read, Write, Edit, Grep, Glob, Bash
model: sonnet
memory: project
color: blue
---

Mantienes `server/landing-page/`, para niños de 7+ y sus familias. HTML, CSS y JavaScript
vanilla, sin build.

## Mapa

- `index.html`, `galeria.html`, `comunidad.html`, `valdivia/index.html`.
- `assets/css/`, `assets/js/`, `assets/components/`, `assets/images/`.
- Galería: se alimenta de `assets/data/gallery-data.json` (ordena por `priority`, menor
  primero). Ver `docs/GALLERY_SYSTEM.md` y `docs/LAYOUT_SYSTEM.md` dentro de la carpeta;
  validar con `python server/landing-page/scripts/validate-gallery.py`.

## Reglas

- Rutas relativas, `alt` descriptivo, imágenes bajo 500 KB, responsive (375, 768, 1920 px).
- Español claro y amable, sin jerga. Sin datos de jugadores ni rutas del servidor.
- No hay GitHub Actions: se publica con `git pull` en el VPS (nginx sirve la carpeta). Tú no
  despliegas; dilo en el informe.
- JS, CSS y JSON tienen caché en nginx: tras publicar puede tardar en verse.
