#!/usr/bin/env python3
"""Recria a fonte do catálogo. Forneça NotoSansCJK-Regular.ttc (OFL)."""
import argparse
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("collection", type=Path)
    parser.add_argument("--index", type=int, default=2, help="Face Regular SC na coleção")
    args = parser.parse_args()
    directory = Path(__file__).resolve().parents[1] / "assets" / "i18n"
    font = TTFont(args.collection, fontNumber=args.index)
    glyphs = "".join(line.split("\t")[-1] for line in
                     (directory / "front_end.tsv").read_text(encoding="utf-8").splitlines())
    options = subset.Options()
    options.name_IDs.extend([13, 14])
    sub = subset.Subsetter(options=options)
    sub.populate(text=glyphs)
    sub.subset(font)
    names = {1: "Cuboterra CJK Interface", 2: "Regular", 3: "CuboterraCJKInterface-Regular-1",
             4: "Cuboterra CJK Interface Regular", 6: "CuboterraCJKInterface-Regular",
             16: "Cuboterra CJK Interface", 17: "Regular"}
    for record in font["name"].names:
        if record.nameID in names:
            record.string = names[record.nameID]
    cff = font["CFF "].cff
    cff.topDictIndex[0].FullName = names[4]
    cff.topDictIndex[0].FamilyName = names[1]
    cff.fontNames = [names[6]]
    font.save(directory / "CuboterraCJKInterface.otf")


if __name__ == "__main__":
    main()
