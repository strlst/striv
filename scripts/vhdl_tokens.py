#!/usr/bin/env python3
"""striv: VHDL token tools for the code style (see docs/notes/code-style.md).

  vhdl_tokens.py same <a.vhd> <b.vhd>   exit 0 if both files are the same VHDL:
                                        equal token streams, ignoring layout, comments,
                                        letter case (VHDL is case-insensitive outside
                                        character and string literals) and parentheses
                                        around a whole if/elsif condition
  vhdl_tokens.py tidy <file.vhd>...     rewrite in place: reserved words in lower case,
                                        "if (cond) then" -> "if cond then", a blank
                                        between a reserved word and "(" (not after
                                        process/port/generic/map/all...) and after a
                                        comma, tabs expanded, trailing blanks removed,
                                        one newline at the end
  vhdl_tokens.py mask <in> <out> <map>  work around a GHDL formatter bug (seen in 6.0.0): it
  vhdl_tokens.py unmask <file> <map>    fails on a case choice that names a constant
                                        array, e.g. "when ZERO =>". mask replaces such
                                        choices by unique literals, unmask puts the
                                        names back after formatting
"""
import json
import re
import sys

KEYWORDS = set("""abs access after alias all and architecture array assert assume
assume_guarantee attribute begin block body buffer bus case component configuration
constant context cover default disconnect downto else elsif end entity exit fairness
file for force function generate generic group guarded if impure in inertial inout is
label library linkage literal loop map mod nand new next nor not null of on open or
others out package parameter port postponed procedure process property protected pure
range record register reject release rem report restrict restrict_guarantee return rol
ror select sequence severity shared signal sla sll sra srl strong subtype then to
transport type unaffected units until use variable vmode vprop vunit wait when while
with xnor xor""".split())

TOKEN = re.compile(r"""
    (?P<ws>\s+)
  | (?P<comment>--[^\n]*|/\*.*?\*/)
  | (?P<string>(?:[0-9]*[bBoOxXdD]|[0-9]*[sSuU][bBoOxX])?"(?:[^"\n]|"")*")
  | (?P<ext>\\(?:[^\\\n]|\\\\)*\\)
  | (?P<word>[A-Za-z0-9_][A-Za-z0-9_.\#]*)
  | (?P<op>\*\*|:=|/=|>=|<=|=>|<>|<<|>>|\?\?|\?/=|\?<=|\?>=|\?=|\?<|\?>)
  | (?P<char>.)
""", re.S | re.X)


def tokens(text):
    """Yield (kind, text, start, end); character literals get kind 'charlit'."""
    pos, prev = 0, None
    while pos < len(text):
        # 'x' is a character literal unless the tick follows a name or ')' (attribute, qualified expr.)
        if text[pos] == "'" and text[pos + 2:pos + 3] == "'" and prev not in ("word", "ext", ")", "]"):
            yield "charlit", text[pos:pos + 3], pos, pos + 3
            pos, prev = pos + 3, "charlit"
            continue
        m = TOKEN.match(text, pos)
        kind = m.lastgroup
        yield kind, m.group(), pos, m.end()
        pos = m.end()
        if kind not in ("ws", "comment"):
            prev = m.group() if kind == "char" else kind


def strip_condition_parens(toks):
    """Drop parentheses that enclose the whole condition of an if / elsif.
    toks: list of [kind, text]; a removed token becomes blank or empty "ws"."""
    sig = [i for i, t in enumerate(toks) if t[0] not in ("ws", "comment")]
    low = lambda i: toks[i][1].lower() if toks[i][0] == "word" else toks[i][1]
    for n, i in enumerate(sig):
        if low(i) not in ("if", "elsif") or (n > 0 and low(sig[n - 1]) == "end"):
            continue
        # the condition ends at the next "then" / "generate" outside parentheses
        depth, end = 0, None
        for m in range(n + 1, len(sig)):
            t = low(sig[m])
            depth += (t == "(") - (t == ")")
            if depth == 0 and t in ("then", "generate"):
                end = m
                break
        if end is None:
            continue
        first, last = n + 1, end - 1
        while last > first and low(sig[first]) == "(" and low(sig[last]) == ")":
            # does the first parenthesis close at the last token?
            depth, closes_at = 0, None
            for m in range(first, last + 1):
                t = low(sig[m])
                depth += (t == "(") - (t == ")")
                if depth == 0:
                    closes_at = m
                    break
            if closes_at != last:
                break
            a, b = sig[first], sig[last]
            # keep exactly one blank where the parenthesis was
            if toks[a + 1][0] == "ws" and "\n" not in toks[a + 1][1]:
                toks[a + 1] = ["ws", ""]
            if toks[b - 1][0] == "ws" and "\n" not in toks[b - 1][1]:
                toks[b - 1] = ["ws", ""]
            toks[a] = ["ws", "" if toks[a - 1][0] == "ws" else " "]
            toks[b] = ["ws", "" if toks[b + 1][0] == "ws" else " "]
            first, last = first + 1, last - 1
    return toks


def canon(path):
    toks = [[k, t] for k, t, _, _ in tokens(open(path, encoding="latin-1").read())]
    out = []
    for kind, tok in strip_condition_parens(toks):
        if kind in ("ws", "comment"):
            continue
        out.append(tok if kind in ("string", "charlit", "ext") else tok.lower())
    return out


# reserved words that are followed directly by "(" by convention
NO_BLANK = {"process", "port", "generic", "map", "all", "others", "open", "range", "array", "null", "is", "end"}


def tidy(path):
    text = open(path, encoding="latin-1").read()
    toks = strip_condition_parens([[k, t] for k, t, _, _ in tokens(text)])
    out = []
    for i, (kind, tok) in enumerate(toks):
        nxt = next((t for _, t in toks[i + 1:] if t), "\n")
        if kind == "word" and tok.lower() in KEYWORDS:
            tok = tok.lower()
            if nxt == "(" and tok not in NO_BLANK:
                tok += " "
        elif tok == "," and not nxt[0].isspace():
            tok += " "
        out.append(tok)
    lines = []
    for line in "".join(out).replace("\r\n", "\n").split("\n"):
        line = line.expandtabs(4).rstrip()
        lines.append(line)
    new = "\n".join(lines).rstrip("\n") + "\n"
    if new != text:
        open(path, "w", encoding="latin-1").write(new)


def mask(src, dst, mapfile):
    text = open(src, encoding="latin-1").read()
    consts = set(re.findall(r"(?im)^\s*constant\s+(\w+)\s*:\s*std_logic_vector\s*\(\s*31\s+downto\s+0\s*\)", text))
    mapping = {}

    def repl(m):
        if m.group(2) not in consts:
            return m.group(0)
        lit = 'x"5A5A%04X"' % len(mapping)
        mapping[lit] = m.group(2)
        return m.group(1) + lit + m.group(3)

    text = re.sub(r"(?i)(\bwhen\s+)(\w+)(\s*=>)", repl, text)
    open(dst, "w", encoding="latin-1").write(text)
    json.dump(mapping, open(mapfile, "w"))
    return 0 if mapping else 1


def unmask(path, mapfile):
    text = open(path, encoding="latin-1").read()
    for lit, name in json.load(open(mapfile)).items():
        text = text.replace(lit, name)
    open(path, "w", encoding="latin-1").write(text)


def main():
    if len(sys.argv) == 5 and sys.argv[1] == "mask":
        return mask(*sys.argv[2:])
    if len(sys.argv) == 4 and sys.argv[1] == "unmask":
        unmask(*sys.argv[2:])
        return 0
    if len(sys.argv) == 4 and sys.argv[1] == "same":
        a, b = canon(sys.argv[2]), canon(sys.argv[3])
        if a == b:
            return 0
        i = next((k for k, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
        print(f"{sys.argv[2]} and {sys.argv[3]} differ at token {i}: "
              f"{' '.join(a[i:i + 6])!r} / {' '.join(b[i:i + 6])!r}")
        return 1
    if len(sys.argv) >= 3 and sys.argv[1] == "tidy":
        for f in sys.argv[2:]:
            tidy(f)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
