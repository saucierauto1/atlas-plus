#!/usr/bin/env python3
"""Run the Gifted Hive decision logic from atlas.lua against mock hives.

Usage: python3 tools/test_gifted.py   (needs ./tools/luau, see tools/check.sh)
"""
import os, subprocess, sys, tempfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(root, "atlas.lua"), encoding="utf-8").read()
start = src.index("\t\t-- ===== Gifted Hive (Atlas+) =====")
end = src.index("\t\tHandle = function(progression)\n", start)
mocks = open(os.path.join(root, "tools", "gifted_mocks.lua"), encoding="utf-8").read()
harness = mocks.replace("--@@METHODS@@", src[start:end])

with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as f:
    f.write(harness)
luau = os.path.join(root, "tools", "bin", "luau")
sys.exit(subprocess.call([luau, f.name]))
