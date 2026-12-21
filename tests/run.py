"""Lance les tests Lua de l'addon hors du jeu, en Lua 5.1 comme le jeu.

    python -I tests/run.py [motif]

Chaque fichier tests/*_test.lua tourne dans un Lua 5.1 neuf (paquet lupa :
pip install lupa ; sur le poste de développement, celui de E:\\Wow\\lua_tools),
après tests/harness.lua. Avec un motif, seuls les tests dont le nom le
contient tournent. Code de sortie 1 si un test échoue : GitHub (workflow
de publication) n'envoie rien sur CurseForge dans ce cas.
"""
import pathlib
import sys

LOCAL_LUPA = pathlib.Path(r"E:\Wow\lua_tools")
if LOCAL_LUPA.is_dir():
    sys.path.insert(0, str(LOCAL_LUPA))
import lupa.lua51 as lupa  # noqa: E402

ADDON = pathlib.Path(__file__).resolve().parent.parent
TESTS = ADDON / "tests"


def run_file(path, pattern):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.globals().ADDON_ROOT = ADDON.as_posix()
    # dofile : les erreurs citent le fichier et la ligne.
    lua.globals().dofile((TESTS / "harness.lua").as_posix())
    lua.globals().dofile(path.as_posix())
    passed, failed = 0, 0
    for result in lua.globals().RunTests().values():
        if pattern and pattern not in result["name"]:
            continue
        if result["ok"]:
            passed += 1
        else:
            failed += 1
            print(f"ÉCHEC {path.name} : {result['name']}\n  {result['err']}\n")
    return passed, failed


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    pattern = sys.argv[1] if len(sys.argv) > 1 else None
    passed = failed = 0
    for path in sorted(TESTS.glob("*_test.lua")):
        p, f = run_file(path, pattern)
        passed, failed = passed + p, failed + f
    print(f"{passed} réussis, {failed} échoués")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
