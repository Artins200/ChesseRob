"""Собирает готовое место Roblox Studio: ChesseRob.rbxlx.

Скрипт читает исходники из src/ и упаковывает их в XML-формат .rbxlx,
который Roblox Studio открывает напрямую (File → Open).

Использование:  python3 tools/build_place.py
"""
import os
import uuid
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "ChesseRob.rbxlx")

# ModuleScript'ы в ReplicatedStorage (общий код: клиент и сервер)
SHARED_MODULES = [
    ("Util", "src/shared/Util.lua"),
    ("Chess", "src/shared/Chess.lua"),
    ("Elo", "src/shared/Elo.lua"),
    ("BotData", "src/shared/BotData.lua"),
    ("BotEngine", "src/shared/BotEngine.lua"),
    ("Theme", "src/client/Theme.lua"),
    ("ChessUI", "src/client/ChessUI.lua"),
]


def read_source(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
        src = fh.read()
    if "]]>" in src:
        raise SystemExit(f"{rel}: строка ']]>' ломает CDATA — переименуйте")
    return src


class Builder:
    def __init__(self):
        self.counter = 0
        self.cdata = {}  # маркер -> исходник (вставляется после сериализации XML)

    def ref(self):
        self.counter += 1
        return "RBX" + uuid.uuid4().hex.upper()

    def item(self, parent, cls, name, extra=None):
        el = ET.SubElement(parent, "Item", {"class": cls, "referent": self.ref()})
        props = ET.SubElement(el, "Properties")
        ET.SubElement(props, "string", {"name": "Name"}).text = name
        for prop in extra or []:
            props.append(prop)
        return el

    def script(self, parent, cls, name, rel):
        el = self.item(parent, cls, name)
        props = el[0]
        bool_el = ET.Element("bool", {"name": "Disabled"})
        bool_el.text = "false"
        props.append(bool_el)
        src = ET.Element("ProtectedString", {"name": "Source"})
        marker = f"@@CDATA{len(self.cdata)}@@"
        self.cdata[marker] = read_source(rel)
        src.text = marker
        props.append(src)
        return el

    def part(self, parent, name, cls, size, pos, neutral=None):
        props = []
        anchored = ET.Element("bool", {"name": "Anchored"})
        anchored.text = "true"
        props.append(anchored)
        sz = ET.Element("Vector3", {"name": "size"})
        for tag, v in zip(("X", "Y", "Z"), size):
            ET.SubElement(sz, tag).text = str(v)
        props.append(sz)
        cf = ET.Element("CoordinateFrame", {"name": "CFrame"})
        for tag, v in zip(("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"),
                          (pos[0], pos[1], pos[2], 1, 0, 0, 0, 1, 0, 0, 0, 1)):
            ET.SubElement(cf, tag).text = str(v)
        props.append(cf)
        if neutral is not None:
            n = ET.Element("bool", {"name": "Neutral"})
            n.text = "true" if neutral else "false"
            props.append(n)
        return self.item(parent, cls, name, props)


def build():
    root = ET.Element("roblox", {
        "xmlns:xmime": "http://www.w3.org/2005/XMLSchema-instance",
        "xmlns:xsi": "http://www.w3.org/2001/XMLSchema-instance",
        "xsi:noNamespaceSchemaLocation": "http://www.roblox.com/roblox.xsd",
        "version": "4",
    })
    ET.SubElement(root, "External").text = "null"
    ET.SubElement(root, "External").text = "nil"
    b = Builder()

    # Workspace: платформа и точка появления
    ws = b.item(root, "Workspace", "Workspace")
    b.part(ws, "Baseplate", "Part", (512, 20, 512), (0, -10, 0))
    b.part(ws, "SpawnLocation", "SpawnLocation", (12, 1, 12), (0, 0.5, 0), neutral=True)

    # ReplicatedStorage: модули
    rs = b.item(root, "ReplicatedStorage", "ReplicatedStorage")
    for name, rel in SHARED_MODULES:
        b.script(rs, "ModuleScript", name, rel)

    # Сервер
    sss = b.item(root, "ServerScriptService", "ServerScriptService")
    b.script(sss, "Script", "ChessServer", "src/server/ServerScript.lua")

    # Клиент: LocalScript в StarterPlayerScripts
    sp = b.item(root, "StarterPlayer", "StarterPlayer")
    sps = b.item(sp, "StarterPlayerScripts", "StarterPlayerScripts")
    b.script(sps, "LocalScript", "ChessClient", "src/client/ChessClient.lua")

    ET.indent(root, space="\t")
    xml = ET.tostring(root, encoding="unicode", xml_declaration=False)
    for marker, src in b.cdata.items():
        xml = xml.replace(marker, "<![CDATA[" + src + "]]>")
    with open(OUT, "w", encoding="utf-8") as fh:
        fh.write('<?xml version="1.0" encoding="utf-8"?>\n' + xml + "\n")
    return OUT


if __name__ == "__main__":
    path = build()
    ET.parse(path)  # проверка, что XML корректен
    print("собрано:", path, os.path.getsize(path), "байт")
