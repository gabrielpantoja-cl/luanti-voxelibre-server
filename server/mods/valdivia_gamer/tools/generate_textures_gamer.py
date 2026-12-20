"""
Texturas 16x16 nuevas de valdivia_gamer: maquinas arcade, tablero de records y
postes de carrera. (Las de la consola y la pantalla HUD salen de
generate_textures.py, heredado de wetlands_snes.)

Ejecutar desde la carpeta del mod:
    python tools/generate_textures_gamer.py
"""

import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "textures")
P = "valdivia_gamer_"

BLACK = (18, 18, 24, 255)
SCREEN = (10, 14, 30, 255)
WHITE = (240, 240, 240, 255)
GRAY = (120, 120, 130, 255)
GOLD = (240, 200, 60, 255)
GOLD_D = (170, 120, 20, 255)
WOOD = (110, 72, 40, 255)
WOOD_D = (80, 50, 28, 255)
CLAUDIO = (217, 119, 87, 255)   # naranjo de Claude

# variante -> (color principal, color oscuro, color de acento)
VARIANTS = {
    "claudio": ((217, 119, 87, 255), (150, 70, 45, 255), (255, 220, 120, 255)),
    "azul":    ((50, 100, 210, 255), (25, 50, 120, 255), (120, 230, 255, 255)),
    "rosa":    ((225, 90, 170, 255), (140, 40, 100, 255), (255, 240, 120, 255)),
}


def new():
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def save(img, name):
    img.save(os.path.join(OUT, P + name))
    print("  " + P + name)


def claudio_sprite(d, x, y, color):
    """Claudio de frente, 6x4 pixeles: cuerpo, DOS ojos y cuatro patas.
    (En el juego corre de perfil y por eso ahi tiene un solo ojo; en la
    pantalla de la maquina mira al jugador.)"""
    d.rectangle([x, y, x + 5, y + 2], fill=color)
    d.point((x + 1, y + 1), fill=BLACK)
    d.point((x + 4, y + 1), fill=BLACK)
    for lx in (x, x + 2, x + 3, x + 5):
        d.point((lx, y + 3), fill=color)


def maq(vid, main, dark, accent):
    # lateral: color con franja oscura
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=main)
    d.rectangle([0, 0, 1, 15], fill=dark)
    d.rectangle([14, 0, 15, 15], fill=dark)
    d.line([4, 3, 11, 3], fill=accent)
    d.line([4, 12, 11, 12], fill=accent)
    save(img, "maq_%s_side.png" % vid)

    # techo / marquesina vista desde arriba
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=dark)
    d.rectangle([2, 2, 13, 13], fill=main)
    save(img, "maq_%s_top.png" % vid)

    # frente inferior: panel con joystick y botones
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=main)
    d.rectangle([1, 1, 14, 7], fill=BLACK)
    d.ellipse([3, 2, 6, 5], fill=(200, 30, 30, 255))      # bola del joystick
    d.line([4, 5, 4, 6], fill=GRAY)
    for i, c in enumerate([(240, 200, 40, 255), (40, 200, 90, 255), (60, 140, 255, 255)]):
        d.ellipse([8 + i * 2, 3, 9 + i * 2, 4], fill=c)
    d.rectangle([5, 10, 10, 13], fill=dark)                # ranura de monedas
    d.line([7, 11, 7, 12], fill=accent)
    d.line([8, 11, 8, 12], fill=accent)
    save(img, "maq_%s_panel.png" % vid)

    # frente superior: pantalla con Claudio saltando entre plataformas
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=main)
    d.rectangle([1, 1, 14, 3], fill=dark)                  # marquesina
    d.line([3, 2, 12, 2], fill=accent)
    d.rectangle([1, 5, 14, 15], fill=SCREEN)
    d.rectangle([2, 13, 6, 14], fill=GRAY)                 # plataformas
    d.rectangle([10, 11, 13, 12], fill=GRAY)
    claudio_sprite(d, 4, 7, CLAUDIO)
    save(img, "maq_%s_screen.png" % vid)

    # icono de inventario: maquina entera en miniatura
    img, d = new()
    d.rectangle([4, 0, 11, 15], fill=main)
    d.rectangle([4, 0, 11, 1], fill=dark)
    d.rectangle([5, 3, 10, 7], fill=SCREEN)
    d.point((7, 5), fill=CLAUDIO)
    d.point((8, 5), fill=CLAUDIO)
    d.rectangle([3, 9, 12, 10], fill=dark)                 # panel
    d.point((5, 9), fill=(200, 30, 30, 255))
    d.point((9, 9), fill=accent)
    d.rectangle([7, 12, 8, 13], fill=dark)
    save(img, "maq_%s_inv.png" % vid)


def maq_back():
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=(40, 40, 48, 255))
    for y in (4, 7, 10):
        d.line([4, y, 11, y], fill=(25, 25, 30, 255))      # rejilla de ventilacion
    save(img, "maq_back.png")


def tablero():
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=WOOD_D)
    d.rectangle([1, 1, 14, 14], fill=BLACK)
    # trofeo
    d.rectangle([5, 3, 10, 7], fill=GOLD)
    d.point((4, 4), fill=GOLD)
    d.point((11, 4), fill=GOLD)
    d.rectangle([7, 8, 8, 9], fill=GOLD_D)
    d.rectangle([5, 10, 10, 11], fill=GOLD_D)
    # lineas de puntajes
    d.line([3, 13, 7, 13], fill=WHITE)
    d.line([9, 13, 12, 13], fill=CLAUDIO)
    save(img, "tablero_front.png")

    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=WOOD)
    d.line([0, 5, 15, 5], fill=WOOD_D)
    d.line([0, 11, 15, 11], fill=WOOD_D)
    save(img, "tablero_side.png")


def postes():
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=(200, 200, 205, 255))
    save(img, "poste_top.png")

    # largada: bandera verde a cuadros
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=(60, 180, 70, 255))
    for y in range(2, 8, 2):
        for x in range(2, 14, 2):
            if (x + y) % 4 == 0:
                d.rectangle([x, y, x + 1, y + 1], fill=WHITE)
    d.rectangle([7, 9, 8, 15], fill=(200, 200, 205, 255))
    save(img, "poste_largada.png")

    # checkpoint: celeste con flecha
    img, d = new()
    d.rectangle([0, 0, 15, 15], fill=(40, 170, 220, 255))
    d.polygon([(4, 2), (11, 5), (4, 8)], fill=WHITE)
    d.rectangle([7, 9, 8, 15], fill=(200, 200, 205, 255))
    save(img, "poste_checkpoint.png")

    # meta: blanco y negro a cuadros
    img, d = new()
    for y in range(0, 16, 2):
        for x in range(0, 16, 2):
            d.rectangle([x, y, x + 1, y + 1], fill=WHITE if (x + y) % 4 == 0 else BLACK)
    save(img, "poste_meta.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for vid, (main, dark, accent) in VARIANTS.items():
        maq(vid, main, dark, accent)
    maq_back()
    tablero()
    postes()
