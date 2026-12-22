"""Met des prix frais dans la dernière version publiée de l'addon.

    python -I .github/daily_prices.py --addons . --source <url/ | dossier>
        --date AAAAMMJJ [--max-age 6]

Lancé chaque jour par .github/workflows/prices.yml, sur les fichiers du tag de
la dernière version publiée : le code ne change pas, seuls les prix, la
version des toc (« 1.1.0-prix.20261223 ») et le texte de version changent.

Les prix viennent des fichiers v1/live que le collecteur publie chaque heure
(server/lib/live_prices.dart), déjà dans le format de Prix.lua. Le Prix.lua de
la version publiée sert de modèle : ses hôtels, son hôtel d'office par faction
et ses dates sont remplacés ; le reste (marchands, seuils de compétence,
équipements) ne change qu'avec les versions de l'addon.

Ce qui vient du serveur devient un fichier Lua que le jeu exécute : tout ce
qui n'a pas exactement la forme attendue est refusé. Au moindre problème
(prix trop vieux, hôtel d'office absent, moitié des objets disparue, autre
format), rien n'est écrit et le code de sortie est 1.
"""
import argparse
import concurrent.futures
import datetime
import gzip
import json
import os
import pathlib
import re
import sys
import time
import urllib.request

LOCAL_LUPA = pathlib.Path(r"E:\Wow\lua_tools")
if LOCAL_LUPA.is_dir():
    sys.path.insert(0, str(LOCAL_LUPA))

MAIN = "ForeverAuction"
# Région -> dossier de ses fichiers sur le serveur, addon de prix.
REGIONS = {"eu": ("", "ForeverAuction_PrixEU"), "us": ("us/", "ForeverAuction_PrixUS")}
FACTIONS = ("Alliance", "Horde", "Neutral")

ENTRY = r"[0-9a-z]+:[0-9a-z]+:[0-9a-z]+(?::[0-9a-z]*){0,2}"
ITEMS = re.compile(rf"{ENTRY}(?:,{ENTRY})*")
RULESET = re.compile(r"[^\W_][\w '\-]{0,39}")
VERSION = re.compile(r"^## Version:[ \t]*(\d+\.\d+\.\d+)[ \t]*(\r?)$", re.M)
MONTHS = ("January", "February", "March", "April", "May", "June", "July", "August",
          "September", "October", "November", "December")


class Refused(Exception):
    """Prix ou fichiers refusés : rien n'est publié."""


def reader(source):
    """Lecture d'un fichier JSON du serveur, ou d'un dossier pour les essais."""
    if not source.startswith("https://"):
        root = pathlib.Path(source)
        return lambda path: json.loads((root / path).read_bytes())

    def read(path):
        for attempt in range(3):
            try:
                with urllib.request.urlopen(source.rstrip("/") + "/" + path, timeout=30) as response:
                    body = response.read()
                break
            except OSError as error:
                # 404 compris : le fichier peut être en cours de remplacement.
                if attempt == 2:
                    raise Refused(f"{path} : {error}") from error
                time.sleep(5)
        # Le serveur envoie toujours ses fichiers compressés.
        return json.loads(gzip.decompress(body) if body[:2] == b"\x1f\x8b" else body)

    return read


def whole(value, name):
    if type(value) is not int or value <= 0:
        raise Refused(f"{name} : nombre attendu, reçu {value!r}")
    return value


def read_region(read, region):
    """Index et hôtels d'une région, vérifiés."""
    folder = REGIONS[region][0]
    index = read(f"{folder}v1/live/index.json")
    if index["region"] != region:
        raise Refused(f"index de la région {index['region']!r}, pas {region}")
    houses = {}
    for key, info in index["houses"].items():
        if not re.fullmatch(r"\d{1,6}", key):
            raise Refused(f"numéro d'hôtel {key!r}")
        if info["faction"] not in FACTIONS:
            raise Refused(f"hôtel {key} : faction {info['faction']!r}")
        if info["ruleset"] is not None and not RULESET.fullmatch(info["ruleset"]):
            raise Refused(f"hôtel {key} : ruleset {info['ruleset']!r}")
        houses[int(key)] = {"faction": info["faction"], "ruleset": info["ruleset"]}

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        files = dict(zip(houses, pool.map(lambda id: read(f"{folder}v1/live/{id}.json"), houses)))
    for id, file in files.items():
        if file["house"] != id:
            raise Refused(f"hôtel {id} : fichier de l'hôtel {file['house']!r}")
        if not isinstance(file["items"], str) or not ITEMS.fullmatch(file["items"]):
            raise Refused(f"hôtel {id} : prix illisibles")
        houses[id]["items"] = file["items"]
        houses[id]["asOf"] = whole(file["asOf"], f"hôtel {id}, asOf")

    defaults = index["defaults"]
    for faction, id in defaults.items():
        if faction not in FACTIONS or id not in houses:
            raise Refused(f"hôtel d'office {faction!r} = {id!r} absent")
    return {
        "format": whole(index["items"], "format"),
        "regionId": whole(index["regionId"], "regionId"),
        "generatedAt": whole(index["generatedAt"], "generatedAt"),
        "houses": dict(sorted(houses.items())),
        "defaults": defaults,
    }


def replace_once(pattern, new, text, what):
    text, count = re.subn(pattern, lambda _: new, text, flags=re.M | re.S)
    if count != 1:
        raise Refused(f"modèle Prix.lua : {what} trouvé {count} fois")
    return text


def fill(template, data, region):
    """Prix.lua de la version publiée, avec les hôtels de [data]."""
    stamp = datetime.datetime.fromtimestamp(data["generatedAt"], datetime.timezone.utc)
    houses = "".join(
        f'        [{id}] = {{ faction = "{h["faction"]}", '
        f'ruleset = {"nil" if h["ruleset"] is None else chr(34) + h["ruleset"] + chr(34)}, '
        f'asOf = {h["asOf"]}, items = "{h["items"]}" }},\n'
        for id, h in data["houses"].items())
    defaults = "".join(f"        {f} = {data['defaults'][f]},\n" for f in FACTIONS if f in data["defaults"])
    text = replace_once(r"^-- Prix de l'addon [^\n]*$",
                        f"-- Prix de l'addon Forever Auction (région {region}), mis à jour chaque jour "
                        "par .github/daily_prices.py", template, "titre")
    text = replace_once(r"^-- le [^\n]*$", f"-- le {stamp:%Y-%m-%dT%H:%M:%SZ} : ne pas modifier à la main.",
                        text, "date")
    text = replace_once(r"^    generatedAt = \d+,$", f"    generatedAt = {data['generatedAt']},", text, "generatedAt")
    text = replace_once(r"^    houses = \{\n.*?^    \},$", f"    houses = {{\n{houses}    }},", text, "houses")
    return replace_once(r"^    defaults = \{\n.*?^    \},$", f"    defaults = {{\n{defaults}    }},", text, "defaults")


def load_lua(text):
    """Table des prix, lue par un vrai Lua 5.1 comme celui du jeu."""
    import lupa.lua51 as lupa

    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("ForeverAuction = {}")
    lua.execute(text)
    return lua.globals().ForeverAuction.data


def count_items(houses):
    return sum(items.count(",") + 1 for items in houses if items)


def check(old_text, new_text, data, region, now, max_age):
    """Compare le nouveau fichier à celui de la version publiée."""
    old, new = load_lua(old_text), load_lua(new_text)
    if new.region != region or new.regionId != data["regionId"]:
        raise Refused(f"région {new.region} ({data['regionId']}) dans le modèle {region}")
    if old.format != data["format"]:
        raise Refused(f"prix au format {data['format']}, la version publiée lit le format {old.format}")
    missing = [f for f in old.defaults.keys() if new.defaults[f] is None]
    if missing:
        raise Refused(f"plus d'hôtel d'office pour {', '.join(missing)}")
    newest = max(h["asOf"] for h in data["houses"].values())
    if not -3600 <= now - newest <= max_age * 3600:
        raise Refused(f"derniers prix vieux de {(now - newest) / 3600:.1f} h ({max_age} h au plus)")
    if newest < max(h.asOf for h in old.houses.values()):
        raise Refused("prix plus vieux que ceux de la version publiée")
    before = count_items(h["items"] for h in old.houses.values())
    after = count_items(h["items"] for h in new.houses.values())
    if after * 2 < before:
        raise Refused(f"{after} prix au lieu de {before}")
    if list(new.houses.keys()) and {id: h["items"] for id, h in new.houses.items()} != {
            id: h["items"] for id, h in data["houses"].items()}:
        raise Refused("Prix.lua relu différent des prix reçus")
    for key in old.keys():
        if key not in ("houses", "defaults", "generatedAt", "rules", "gearTypes", "gearStats") and old[key] != new[key]:
            raise Refused(f"{key} a changé")
    return (f"{region} : {len(data['houses'])} hôtels, {after} prix (version publiée : {before}), "
            f"les plus récents ont {(now - newest) / 60:.0f} min")


def run(addons, source, date, max_age=6, now=None):
    now = time.time() if now is None else now
    day = datetime.datetime.strptime(date, "%Y%m%d")
    read = reader(source)
    # Octets relus tels quels : les fins de ligne du dépôt ne changent pas.
    files, lines = {}, []
    for region, (_, addon) in REGIONS.items():
        path = addons / addon / "Prix.lua"
        old = path.read_bytes().decode("utf-8").replace("\r\n", "\n")
        try:
            data = read_region(read, region)
        except (KeyError, TypeError, AttributeError, ValueError, OSError) as error:
            raise Refused(f"{region} : fichier du serveur inattendu ({error!r})") from error
        if not data["houses"]:
            raise Refused(f"{region} : aucun hôtel")
        new = fill(old, data, region)
        lines.append(check(old, new, data, region, now, max_age))
        files[path] = new

    versions = set()
    for addon in (MAIN, *(a for _, a in REGIONS.values())):
        path = addons / addon / f"{addon}.toc"
        text = path.read_bytes().decode("utf-8")
        found = VERSION.findall(text)
        if len(found) != 1:
            raise Refused(f"{path.name} : version x.y.z introuvable")
        versions.add(found[0][0])
        files[path] = VERSION.sub(rf"## Version: \1-prix.{date}\2", text)
    if len(versions) != 1:
        raise Refused(f"versions différentes dans les toc : {', '.join(sorted(versions))}")
    base = versions.pop()

    path = addons / "CHANGELOG.md"
    title, _, rest = path.read_bytes().decode("utf-8").replace("\r\n", "\n").partition("\n")
    files[path] = (f"{title}\n\n## {base}-prix.{date}\n\n"
                   f"Daily price update: auction house prices of {day.day} {MONTHS[day.month - 1]} {day.year} for the "
                   f"Europe and Americas regions. Same addon as {base}.\n{rest}")

    # Tout est vérifié : écriture.
    for path, text in files.items():
        path.write_bytes(text.encode("utf-8"))
    return f"{base}-prix.{date}", lines


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser()
    parser.add_argument("--addons", type=pathlib.Path, required=True)
    parser.add_argument("--source", required=True)
    parser.add_argument("--date", required=True)
    parser.add_argument("--max-age", type=float, default=6)
    args = parser.parse_args()
    try:
        version, lines = run(args.addons, args.source, args.date, args.max_age)
    except Refused as error:
        print(f"Rien n'est publié : {error}")
        sys.exit(1)
    print("\n".join(lines))
    print(f"Version {version}")
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(f"**{version}**\n\n" + "".join(f"- {line}\n" for line in lines))


if __name__ == "__main__":
    main()
