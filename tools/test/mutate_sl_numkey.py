#!/usr/bin/env python3
"""Mutation battery for the SL-T-n fix (number keys written with %.17g).

Each mutant applies one plausible wrong edit to src/StateLedgerXML.lua, runs the test runner and
must FAIL it (killed). Every anchor must match exactly once. The file is restored at the end.
Usage: python3 tools/test/mutate_sl_numkey.py   (from the repo root)
"""
import subprocess, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "src" / "StateLedgerXML.lua"
KEYLINE = '            keyStr = numberToString(k)\n'

MUTANTS = [
    ("revert to tostring(k)", KEYLINE, '            keyStr = tostring(k)\n'),
    ("key digits 14", 'return string.format("%.17g", n)', 'return string.format("%.14g", n)'),
    ("key digits 15", 'return string.format("%.17g", n)', 'return string.format("%.15g", n)'),
    ("key digits 16", 'return string.format("%.17g", n)', 'return string.format("%.16g", n)'),
    ("number branch tests the wrong type", 'if keyType == "number" then\n            keyStr = numberToString(k)', 'if keyType == "string" then\n            keyStr = numberToString(k)'),
    ("string keys lose their text", 'elseif keyType == "string" then\n            keyStr = k', 'elseif keyType == "string" then\n            keyStr = nil'),
    ("format the value not the key", KEYLINE, '            keyStr = numberToString(v)\n'),
    ("format the loop index", KEYLINE, '            keyStr = numberToString(index)\n'),
    ("key type tag swapped", 'keyType == "number" and "n" or "s"', 'keyType == "number" and "s" or "n"'),
    ("reader keeps key as string", 'key = tonumber(kStr)', 'key = kStr'),
    ("non-finite key becomes 0", KEYLINE, '            keyStr = numberToString(k) or "0"\n'),
    ("non-finite key written as tostring", KEYLINE, '            keyStr = numberToString(k) or tostring(k)\n'),
    ("non-finite key skipped without a warning", '            and keyStr ~= nil\n', '            and (keyStr ~= nil or keyType == "number")\n'),
    ("value path uses tostring", 'local s = numberToString(v)', 'local s = tostring(v)'),
    ("reader drops negative keys", 'key = tonumber(kStr)', 'key = tonumber(kStr); if key ~= nil and key < 0 then key = nil end'),
    ("writer skips fractional number keys", 'xml:setString(ePath .. "#k", keyStr)', 'xml:setString(ePath .. "#k", (keyType == "number" and k % 1 ~= 0) and "0" or keyStr)'),
    ("value warning shows the 14 digit key", 'basePath, keyStr)', 'basePath, tostring(k))'),
]

def run():
    r = subprocess.run(["node", "tools/test/run-tests.mjs"], cwd=ROOT, capture_output=True, text=True)
    return r.returncode, r.stdout

if subprocess.run(["git", "diff", "--quiet", "--", "src"], cwd=ROOT).returncode != 0:
    sys.exit("src has uncommitted changes: commit or stash them first (the script restores src from memory)")
orig = SRC.read_text()
rc, _ = run()
if rc != 0:
    sys.exit("baseline suite is not green")
survived = []
try:
    for name, anchor, repl in MUTANTS:
        n = orig.count(anchor)
        if n != 1:
            sys.exit(f"anchor for '{name}' matches {n} times (must be 1)")
        SRC.write_text(orig.replace(anchor, repl))
        rc, out = run()
        killed = rc != 0
        print(("KILLED  " if killed else "SURVIVED"), name)
        if not killed:
            survived.append(name)
finally:
    SRC.write_text(orig)
print(f"\n{len(MUTANTS) - len(survived)}/{len(MUTANTS)} killed")
sys.exit(1 if survived else 0)
