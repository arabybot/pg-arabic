"""Writes the rules for phone numbers from tools/regions.json into sql/arabic--*.sql, between the two marks.

    python3 tools/write_sql.py

The rules come from Google's libphonenumber (Apache License 2.0), cut down to the 22 Arab countries.
"""
import glob
import json
import os
import re
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
BEGIN, END = "-- <rules>\n", "-- </rules>\n"

MARKS = {c for c in range(0x0600, 0x0700) if unicodedata.category(chr(c)) == "Mn"} | {0x0640}
LETTERS = {"\u0626": "ي", "\u0624": "و"}  # with hamza
LETTERS.update(dict.fromkeys("\u0622\u0623\u0625\u0671", "ا"))
LETTERS.update(dict.fromkeys("\u0649\u06cc\u06d0", "ي"))
LETTERS.update(dict.fromkeys("\u0629\u06be\u06c1\u06d5", "ه"))
LETTERS["\u06a9"] = "ك"


def fold(text):
    """The same as arabic_normalize, with small letters. Only for the names of countries."""
    text = "".join(LETTERS.get(c, c) for c in unicodedata.normalize("NFC", text) if ord(c) not in MARKS)
    return " ".join(text.lower().split())


def text(value):
    return "'" + value.replace("'", "''") + "'"


def whole(pattern):
    # \d would depend on the locale of the database
    return text("^(?:%s)$" % pattern.replace("\\d", "[0-9]"))


def rows(regions):
    out = []
    for country, rules in regions.items():
        names = sorted({fold(name) for name in rules["names"]})
        out.append("    (%s, %s, %s,\n     %s,\n     %s,\n     %s,\n     ARRAY[%s])" % (
            text(country), text(rules["code"]), str(rules.get("trunk") == "0").lower(),
            whole(rules["any"]), whole(rules["mobile"]), whole(rules["other"]), ", ".join(map(text, names))))
    return ",\n".join(out) + "\n"


def main():
    with open(os.path.join(HERE, "regions.json"), encoding="utf-8") as f:
        regions = json.load(f)
    for name in glob.glob(os.path.join(HERE, "..", "sql", "arabic--*.sql")):
        with open(name, encoding="utf-8") as f:
            sql = f.read()
        before, rest = sql.split(BEGIN)
        with open(name, "w", encoding="utf-8") as f:
            f.write(before + BEGIN + rows(regions) + END + rest.split(END)[1])
        print("%s: %d countries" % (os.path.basename(name), len(regions)))


if __name__ == "__main__":
    main()
