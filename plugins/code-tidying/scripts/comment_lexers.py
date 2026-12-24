from pygments.lexer import RegexLexer, include, inherit
from pygments.lexers.data import YamlLexer
from pygments.token import Comment, String, Text

JQ_STATES = {
    "root": [
        (r"#(?:\\[\s\S]|[^\\\n])*", Comment.Single),
        (r'"', String, "string"),
        (r'[^#"()]+', Text),
        (r"[()]", Text),
    ],
    "string": [
        (r"\\\(", String.Interpol, "interpolation"),
        (r"\\[\s\S]", String.Escape),
        (r'"', String, "#pop"),
        (r'[^"\\]+', String),
    ],
    "interpolation": [
        (r"\(", Text, "#push"),
        (r"\)", Text, "#pop"),
        include("root"),
    ],
}

CLOUD_CONFIG_STATES = {"root": [(r"\A#cloud-config[ \t]*$", Comment.Preproc), inherit]}


class JqLexer(RegexLexer):
    name = "jq"
    tokens = JQ_STATES


CloudConfigLexer = type(
    "CloudConfigLexer", (YamlLexer,), {"tokens": CLOUD_CONFIG_STATES}
)
