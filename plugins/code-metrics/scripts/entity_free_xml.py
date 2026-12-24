from __future__ import annotations

from typing import NoReturn
from xml.etree.ElementTree import Element, ParseError, TreeBuilder
from xml.parsers import expat


def parse_entity_free(document: str | bytes) -> Element:
    builder = TreeBuilder()
    parser = expat.ParserCreate(namespace_separator="}")

    def refuse_declaration(name: str, *_: object) -> NoReturn:
        raise ParseError(
            f"line {parser.CurrentLineNumber} declares the XML entity {name!r}, and a "
            "report may declare none: the text it stands for can grow without limit "
            "or name a file of this machine. Write the report again with the tool "
            "that makes it; a report edited by hand to pass is not a fix"
        )

    def refuse_reference(name: str, _is_parameter: bool) -> NoReturn:
        raise ParseError(f"undefined entity &{name};: line {parser.CurrentLineNumber}")

    parser.EntityDeclHandler = refuse_declaration
    parser.SkippedEntityHandler = refuse_reference
    parser.StartElementHandler = lambda tag, attributes: builder.start(
        _qualified(tag), {_qualified(key): value for key, value in attributes.items()}
    )
    parser.EndElementHandler = lambda tag: builder.end(_qualified(tag))
    parser.CharacterDataHandler = builder.data
    try:
        parser.Parse(document, True)
    except expat.ExpatError as exc:
        raise ParseError(str(exc)) from exc
    return builder.close()


def _qualified(name: str) -> str:
    return f"{{{name}" if "}" in name else name
