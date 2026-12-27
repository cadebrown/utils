#!/bin/sh
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export HOME="$work"
cat >proof.typ <<'TYP'
#set page(width: 210mm, height: 40mm, margin: 8mm)
#set text(size: 32pt)
Proof of concept
TYP
typst compile proof.typ proof.pdf
gs -q -dSAFER -dBATCH -dNOPAUSE -sDEVICE=pnggray -r200 -sOutputFile=page.png proof.pdf
tesseract page.png stdout -l eng --psm 7 >readback.txt
grep -Fq 'Proof of concept' readback.txt
echo 'Typst PDF rendering and English OCR passed'
