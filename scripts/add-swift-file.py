#!/usr/bin/env python3
"""Register a new .swift file in FarmaciaApp.xcodeproj/project.pbxproj next to an existing sibling file.

usage: scripts/add-swift-file.py <sibling.swift> <NewFile.swift> [<NewFile2.swift> ...]
The new file must already exist in the same folder as the sibling (the group and the target are copied from it).
"""
import random, re, sys

PBX = "FarmaciaApp.xcodeproj/project.pbxproj"

def uid(text):
    while True:
        u = "%016X%08X" % (random.getrandbits(64), random.getrandbits(32))
        if u not in text:
            return u

def main(sibling, news):
    text = open(PBX).read()
    lines = text.split("\n")
    ref = re.search(r"^\t\t(\w{16,24}) /\* %s \*/ = \{isa = PBXFileReference" % re.escape(sibling), text, re.M)
    bf = re.search(r"^\t\t(\w{16,24}) /\* %s in Sources \*/ = \{isa = PBXBuildFile" % re.escape(sibling), text, re.M)
    if not ref or not bf:
        sys.exit("sibling %s not found in the project" % sibling)
    for new in news:
        if re.search(r"/\* %s \*/" % re.escape(new), text):
            print("already registered:", new); continue
        fr, bu = uid(text), uid(text)
        out = []
        for l in text.split("\n"):
            out.append(l)
            if l.startswith("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile" % (bf.group(1), sibling)):
                out.append("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };" % (bu, new, fr, new))
            elif l.startswith("\t\t%s /* %s */ = {isa = PBXFileReference" % (ref.group(1), sibling)):
                out.append("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = %s; sourceTree = \"<group>\"; };" % (fr, new, new))
            elif l.strip() == "%s /* %s */," % (ref.group(1), sibling):
                out.append(l.replace(ref.group(1), fr).replace(sibling, new))
            elif l.strip() == "%s /* %s in Sources */," % (bf.group(1), sibling):
                out.append(l.replace(bf.group(1), bu).replace(sibling, new))
        text = "\n".join(out)
        print("registered:", new)
    open(PBX, "w").write(text)

if __name__ == "__main__":
    if len(sys.argv) < 3: sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
