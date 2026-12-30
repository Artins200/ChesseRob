"""Запускает все тесты на Lua (через lupa): движок, боты, серверная логика.

Использование:  python3 tools/run_tests.py
Нужен пакет lupa (pip install lupa).
"""
import os
import sys

import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)


def run(runtime, path):
    print(f"\n=== {path} ===")
    with open(path, encoding="utf-8") as fh:
        runtime.execute(fh.read())


def main():
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    run(L, "tools/bootstrap.lua")
    for test in ["tools/test_bots.lua", "tools/test_server.lua", "tools/test_client.lua"]:
        try:
            run(L, test)
        except lupa.LuaError as exc:
            print(f"ОШИБКА в {test}: {exc}")
            return 1
    print("\nВСЕ ТЕСТЫ ПРОЙДЕНЫ")
    return 0


if __name__ == "__main__":
    sys.exit(main())
