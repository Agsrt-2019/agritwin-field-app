#!/usr/bin/env python3
"""Generate the AgriTwin English overlay from QField's English catalogue."""
from copy import deepcopy
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "i18n/qfield_en.ts"
OUTPUT = ROOT / "agritwin/i18n/agritwin_en.ts"
EXCEPTIONS = {
    ("QfAbout", "Powered by QField"),
    ("QfAbout", "Support QField"),
}


def matches(source: str) -> bool:
    return any(term in source for term in ("QFieldCloud", "QField", "OPENGIS", "opengis.ch"))


def translated(text: str) -> str:
    return (text.replace("QFieldCloud", "AgriTwin field server")
            .replace("QField", "AgriTwin")
            .replace("OPENGIS.ch", "AGSRT")
            .replace("opengis.ch", "AGSRT"))


def make_catalog() -> bytes:
    source_tree = ET.parse(SOURCE)
    source_root = source_tree.getroot()
    try:
        existing_root = ET.parse(OUTPUT).getroot()
    except FileNotFoundError:
        existing_root = ET.Element("TS", {"version": source_root.get("version", "2.1"), "language": "en_US"})

    handmade = {}
    handmade_messages = {}
    for context in existing_root.findall("context"):
        name = context.findtext("name", "")
        for message in context.findall("message"):
            key = (name, message.findtext("source", ""), message.findtext("comment", ""))
            if matches(key[1]):
                handmade_messages[key] = deepcopy(message)
            translation = message.find("translation")
            if translation is not None and (translation.text or len(translation)):
                handmade[key] = deepcopy(translation)

    result = ET.Element("TS", {"version": source_root.get("version", "2.1"), "language": "en_US"})
    written_keys = set()
    for source_context in source_root.findall("context"):
        name = source_context.findtext("name", "")
        selected = []
        for message in source_context.findall("message"):
            source_text = message.findtext("source", "")
            if not matches(source_text):
                continue
            key = (name, source_text, message.findtext("comment", ""))
            written_keys.add(key)
            copied = deepcopy(message)
            translation = copied.find("translation")
            if translation is not None:
                manual = handmade.get(key)
                if manual is not None:
                    copied.remove(translation)
                    manual_translation = deepcopy(manual)
                    if (name, source_text) not in EXCEPTIONS:
                        manual_translation.attrib.pop("type", None)
                    copied.append(manual_translation)
                elif (name, source_text) not in EXCEPTIONS:
                    translation.attrib.pop("type", None)
                    if not (translation.text or "").strip() and not len(translation):
                        translation.text = translated(source_text)
                    for node in translation.iter():
                        if node.text:
                            node.text = translated(node.text)
                        elif node.tag == "numerusform":
                            node.text = translated(source_text)
                        if node.tail:
                            node.tail = translated(node.tail)
            selected.append(copied)
        if selected:
            context = ET.SubElement(result, "context")
            ET.SubElement(context, "name").text = name
            context.extend(selected)

    result_contexts = {context.findtext("name", ""): context for context in result.findall("context")}
    for key, old_message in handmade_messages.items():
        if key in written_keys:
            continue
        context = result_contexts.get(key[0])
        if context is None:
            context = ET.SubElement(result, "context")
            ET.SubElement(context, "name").text = key[0]
            result_contexts[key[0]] = context
        copied = deepcopy(old_message)
        translation = copied.find("translation")
        if translation is not None and (key[0], key[1]) not in EXCEPTIONS:
            translation.attrib.pop("type", None)
        context.append(copied)

    ET.indent(result, space="    ")
    return b"<?xml version='1.0' encoding='utf-8'?>\n" + ET.tostring(result, encoding="utf-8")


def main() -> None:
    OUTPUT.write_bytes(make_catalog())


if __name__ == "__main__":
    main()
