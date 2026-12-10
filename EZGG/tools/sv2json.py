"""Convert a WoW SavedVariables .lua file to JSON.

Usage: python sv2json.py <SavedVariables.lua> [out.json]

Handles the subset of Lua that WoW writes: `Name = <table>` assignments,
nested tables with ["key"] = value / [123] = value / positional values,
strings, numbers, true/false/nil.
"""
import json
import re
import sys

TOKEN = re.compile(
    r'\s*(?:'
    r'(?P<comment>--[^\n]*)'
    r'|(?P<str>"(?:[^"\\]|\\.)*")'
    r'|(?P<num>-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?|\.\d+))'
    r'|(?P<name>[A-Za-z_][A-Za-z0-9_]*)'
    r'|(?P<sym>[{}\[\]=,;])'
    r')', re.S)

ESC = {'n': '\n', 't': '\t', 'r': '\r', '\\': '\\', '"': '"', "'": "'", '\n': '\n', 'a': '\a', 'b': '\b', 'f': '\f', 'v': '\v'}


def unescape(s):
    out, i = [], 0
    while i < len(s):
        ch = s[i]
        if ch == '\\' and i + 1 < len(s):
            nxt = s[i + 1]
            if nxt.isdigit():
                m = re.match(r'\d{1,3}', s[i + 1:])
                out.append(chr(int(m.group())))
                i += 1 + len(m.group())
                continue
            out.append(ESC.get(nxt, nxt))
            i += 2
            continue
        out.append(ch)
        i += 1
    return ''.join(out)


def tokenize(text):
    pos, toks = 0, []
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m or m.end() == pos:
            if text[pos:].strip() == '':
                break
            raise ValueError(f'unexpected input at {pos}: {text[pos:pos + 40]!r}')
        pos = m.end()
        kind = m.lastgroup
        if kind == 'comment':
            continue
        val = m.group(kind)
        if kind == 'str':
            toks.append(('str', unescape(val[1:-1])))
        elif kind == 'num':
            toks.append(('num', int(val, 16) if val.lower().startswith(('0x', '-0x')) else (float(val) if any(c in val for c in '.eE') else int(val))))
        elif kind == 'name':
            toks.append(('name', val))
        else:
            toks.append(('sym', val))
    return toks


class Parser:
    def __init__(self, toks):
        self.t, self.i = toks, 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else (None, None)

    def take(self, kind=None, val=None):
        tok = self.peek()
        if (kind and tok[0] != kind) or (val is not None and tok[1] != val):
            raise ValueError(f'expected {kind} {val!r}, got {tok!r} at token {self.i}')
        self.i += 1
        return tok

    def value(self):
        kind, val = self.peek()
        if kind == 'sym' and val == '{':
            return self.table()
        self.i += 1
        if kind in ('str', 'num'):
            return val
        if kind == 'name':
            return {'true': True, 'false': False, 'nil': None}.get(val, val)
        raise ValueError(f'unexpected {val!r}')

    def table(self):
        self.take('sym', '{')
        keyed, positional = {}, []
        while self.peek() != ('sym', '}'):
            kind, val = self.peek()
            if kind == 'sym' and val == '[':
                self.take()
                key = self.value()
                self.take('sym', ']')
                self.take('sym', '=')
                keyed[key] = self.value()
            elif kind == 'name' and self.i + 1 < len(self.t) and self.t[self.i + 1] == ('sym', '='):
                self.i += 2
                keyed[val] = self.value()
            else:
                positional.append(self.value())
            if self.peek()[0] == 'sym' and self.peek()[1] in (',', ';'):
                self.take()
        self.take('sym', '}')
        for idx, v in enumerate(positional, 1):
            keyed.setdefault(idx, v)
        # Pure arrays 1..n become JSON lists
        if keyed and all(isinstance(k, int) for k in keyed) and sorted(keyed) == list(range(1, len(keyed) + 1)):
            return [keyed[k] for k in range(1, len(keyed) + 1)]
        return {str(k): v for k, v in keyed.items()}

    def chunk(self):
        out = {}
        while self.peek()[0] is not None:
            _, name = self.take('name')
            self.take('sym', '=')
            out[name] = self.value()
        return out


def main():
    src = sys.argv[1]
    with open(src, encoding='utf-8', errors='replace') as f:
        data = Parser(tokenize(f.read())).chunk()
    text = json.dumps(data, indent=1, ensure_ascii=False)
    if len(sys.argv) > 2:
        with open(sys.argv[2], 'w', encoding='utf-8') as f:
            f.write(text)
    else:
        print(text)


if __name__ == '__main__':
    main()
