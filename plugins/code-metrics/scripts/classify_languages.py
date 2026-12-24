import importlib.util
import re
import sys
from pathlib import Path


def load_pathglob(path):
    spec = importlib.util.spec_from_file_location("pathglob", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def compile_glob(language, pattern, pathglob):
    try:
        return re.compile(pathglob.translate(pattern))
    except re.error as error:
        sys.stderr.write(
            f"detect-languages.sh: language {language}: "
            f"the glob {pattern} could not be used: {error}\n"
        )
        sys.exit(2)


def compile_globs(glob_specs, pathglob):
    compiled = []
    overridden = set()
    for item in glob_specs:
        language, patterns = item.split("=", 1)
        overridden.add(language)
        compiled.extend(
            (language, compile_glob(language, pattern, pathglob))
            for pattern in patterns.split(",")
            if pattern
        )
    return compiled, overridden


def language_by_extension(path, extension_map, overridden):
    base = path.rsplit("/", 1)[-1]
    extension = base.rsplit(".", 1)[-1].lower() if "." in base else ""
    language = extension_map.get(extension, "other")
    return "" if language in overridden else language


def main(argv):
    pathglob_path, list_path, disabled_csv, extension_pairs, *glob_specs = argv
    pathglob = load_pathglob(pathglob_path)
    extension_map = dict(pair.split("=") for pair in extension_pairs.split())
    disabled = set(disabled_csv.split(","))
    compiled, overridden = compile_globs(glob_specs, pathglob)

    with Path(list_path).open(encoding="utf-8", errors="surrogateescape") as handle:
        files = [line.rstrip("\r\n") for line in handle if line.strip()]

    for raw in files:
        path = raw.replace("\\", "/")
        glob_path = pathglob.root_relative(raw, "")
        matches = [language for language, regex in compiled if regex.match(glob_path)]
        language = (
            matches[-1]
            if matches
            else language_by_extension(path, extension_map, overridden)
        )
        if language and language not in disabled:
            sys.stdout.write(f"{language}\t{path}\n")


if __name__ == "__main__":
    main(sys.argv[1:])
