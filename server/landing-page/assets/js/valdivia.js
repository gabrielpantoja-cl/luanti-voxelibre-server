(() => {
    const menuButton = document.querySelector("#menu-button");
    const menu = document.querySelector("#site-menu");
    const feedback = document.querySelector("#copy-feedback");

    if (menuButton && menu) {
        menuButton.addEventListener("click", () => {
            const open = menu.classList.toggle("is-open");
            menuButton.setAttribute("aria-expanded", String(open));
        });

        menu.querySelectorAll("a").forEach((link) => link.addEventListener("click", () => {
            menu.classList.remove("is-open");
            menuButton.setAttribute("aria-expanded", "false");
        }));
    }

    // La dirección del servidor es la de esta página: el HTML versionado no la
    // escribe, así cada dominio que sirve la landing muestra el propio.
    const host = window.location.hostname;
    if (host) {
        document.querySelectorAll("[data-host]").forEach((el) => { el.textContent = host; });
    }

    document.querySelectorAll("[data-copy], [data-copy-host]").forEach((button) => {
        button.addEventListener("click", async () => {
            const value = button.hasAttribute("data-copy-host") ? host : button.dataset.copy;
            try {
                await navigator.clipboard.writeText(value);
                if (feedback) feedback.textContent = `Copiado: ${value}`;
            } catch {
                if (feedback) feedback.textContent = "No se pudo copiar automáticamente; selecciona el texto manualmente.";
            }
        });
    });
})();
