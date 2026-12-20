"""Corre las pruebas headless del mod sobre LuaJIT 2.1 (el motor de Luanti),
no sobre el Lua 5.5 de scoop: asi se detecta sintaxis o funciones que en el
servidor no existen (table.unpack, goto con otra semantica, //, etc.).

    pip install lupa
    python tools/run_luajit.py            # las 3 pruebas
    python tools/run_luajit.py sim_carrera.lua
"""

import os
import pathlib
import sys

from lupa import luajit21

ROOT = pathlib.Path(__file__).resolve().parent.parent
TESTS = ["test_core.lua", "sim_carrera.lua", "sim_carga.lua", "sim_uso.lua"]


class Exit(Exception):
    pass


def run(name: str) -> int:
    lua = luajit21.LuaRuntime(unpack_returned_tuples=True)
    codes = []

    def _exit(code=0):
        codes.append(0 if code is True else (1 if code is False else int(code or 0)))
        raise Exit()

    lua.globals().os.exit = _exit
    # Lo que las pruebas usan de Lua 5.2+ (Luanti no lo tiene; el mod tampoco).
    lua.execute("table.unpack = table.unpack or unpack")
    try:
        lua.execute(f'dofile("tools/{name}")')
    except Exit:
        pass
    except Exception as e:  # error de Lua
        print(f"ERROR {name}: {e}")
        return 1
    return codes[0] if codes else 0


def main() -> int:
    os.chdir(ROOT)
    names = sys.argv[1:] or TESTS
    bad = 0
    for name in names:
        print(f"== {name} (LuaJIT 2.1)")
        sys.stdout.flush()
        if run(name) != 0:
            bad += 1
    print("TODO OK en LuaJIT" if bad == 0 else f"{bad} prueba(s) fallaron en LuaJIT")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
