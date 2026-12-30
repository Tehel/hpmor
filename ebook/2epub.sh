#!/bin/bash
# Build ebook/output/hpmor.epub
# Needs docker (for pandoc), xelatex, latexpand and pdftoppm; optipng is optional.

set -euo pipefail

cd "$(dirname "$0")/.."

# pinned: older versions (e.g. the ones packaged by Ubuntu) fail on \iftoggle
PANDOC_IMAGE="pandoc/core:3.14"
tmp="ebook/tmp"
output="ebook/output"

for cmd in docker xelatex latexpand pdftoppm; do
  if ! command -v "$cmd" > /dev/null; then
    echo "error: $cmd not found, see install_requirements.sh" >&2
    exit 1
  fi
done

pandoc() {
  docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/data" -w /data "$PANDOC_IMAGE" "$@"
}

rm -rf "$tmp"
mkdir -p "$tmp" "$output"

title=$(grep "pdftitle=" hp-header.tex | awk -F '[{}]' '{print $2}')
author=$(grep "pdfauthor=" hp-header.tex | awk -F '[{}]' '{print $2}')

# ╔═╗╦╔═╗╔╦╗╦ ╦╦═╗╔═╗╔═╗
# ╠═╝║║   ║ ║ ║╠╦╝║╣ ╚═╗
# ╩  ╩╚═╝ ╩ ╚═╝╩╚═╚═╝╚═╝
echo "1. pictures: pdf to optimized png"
# the cover is the title page, compiled alone
cat > "$tmp/cover.tex" << 'EOF'
\RequirePackage{hp-book}
\begin{document}
\input{hpmor-title}
\input{hp-intro}
\end{document}
EOF
# the title page mentions the number of the last chapter, which is not compiled here
last_chapter=$(grep -B1 'label{last:chapter}' hpmor.tex | grep -o '[0-9]\{3\}')
echo "\\newlabel{last:chapter}{{$last_chapter}{1}{}{}{}}" > "$tmp/cover.aux"
# like make_pdfs.sh, tolerate non-fatal LaTeX errors as long as there is a pdf
TEXFONTS="./fonts//:" xelatex -interaction=nonstopmode -output-directory="$tmp" "$tmp/cover.tex" > "$tmp/cover.build.log" || true
if [ ! -s "$tmp/cover.pdf" ]; then
  tail -n 30 "$tmp/cover.build.log" >&2
  exit 1
fi
for file in "$tmp/cover.pdf" "bubble.pdf" "Deathly_Hallows_Sign.pdf"; do 	# convert pdf to png
  png="$tmp/$(basename "$file" .pdf)"
  pdftoppm -png -singlefile "$file" "$png"
  if command -v optipng > /dev/null; then optipng -quiet -o7 "$png.png"; fi
done

# ╔╦╗╔═╗═╗ ╦  ╔╦╗╔═╗╔╦╗╦╔═╗
#  ║ ║╣ ╔╩╦╝  ║║║║ ║ ║║║╠╣ 
#  ╩ ╚═╝╩ ╚═  ╩ ╩╚═╝═╩╝╩╚  
echo "2. modify hpmor_epub.tex"
# pandoc does not load hp-book.sty: give it the definitions it needs
cat > "$tmp/preamble.tex" << 'EOF'
\newtoggle{embedepigraphs}
\toggletrue{embedepigraphs}
\input{hp-format}
\input{hp-markup}
EOF
sed "2r $tmp/preamble.tex" hpmor.tex > "$tmp/hpmor_epub.tex"
sed -i '/\\\input{hp-contents}/d' "$tmp/hpmor_epub.tex"

# ╔╦╗╔═╗  ╔═╗╦  ╔═╗╔╦╗╔╦╗╔═╗╔╗╔
#  ║ ║ ║  ╠╣ ║  ╠═╣ ║  ║ ║╣ ║║║
#  ╩ ╚═╝  ╚  ╩═╝╩ ╩ ╩  ╩ ╚═╝╝╚╝
echo "3. to flatten.tex"
# convert multiple tex files to one flatten.tex
latexpand "$tmp/hpmor_epub.tex" -o "$tmp/hpmor_flatten.tex"

# ╔╦╗╔═╗╔╦╗╦╔═╗
# ║║║║ ║ ║║║╠╣ 
# ╩ ╩╚═╝═╩╝╩╚  
echo "4. modif flatten.tex"
sed -i '/\\begin{headlines}/d ; /\\end{headlines}/d' "$tmp/hpmor_flatten.tex"		# - \headlines (can't generate epub)
sed -i 's/\.pdf/\.png/g' "$tmp/hpmor_flatten.tex"

# Cant find a way to add directly font or class name in span… ⇒ hack: add color → class
sed -i 's/{Parseltongue.ttf}#1}/{Parseltongue.ttf}\\textcolor{YellowOrange}{#1}}/g' "$tmp/hpmor_flatten.tex"
sed -i 's/{gabriele-bad.ttf}#1}/{gabriele-bad.ttf}\\textcolor{YellowGreen}{#1}}/g' "$tmp/hpmor_flatten.tex"
sed -i 's/\\textcolor{blue}{\\Huge{\\underline{\\textcolor{red}{#1}}}}/\\textcolor{red}{#1}/g' "$tmp/hpmor_flatten.tex"

sed -i 's/\\vskip .1\\baselineskip plus .1\\baselineskip minus .1\\baselineskip//g' "$tmp/hpmor_flatten.tex"
sed -i 's/\\vskip 1\\baselineskip plus 1\\baselineskip minus 1\\baselineskip//g' "$tmp/hpmor_flatten.tex"
sed -i 's/\\vskip 0pt plus 2//g' "$tmp/hpmor_flatten.tex"

sed -i 's/\\begin{align\*}//g ; s/\\end{align\*}//g ; s/ }&\\hbox{/ }\\hbox{/g' "$tmp/hpmor_flatten.tex"

sed -i 's/\\vskip\\footskip//g' "$tmp/hpmor_flatten.tex"		# pandoc doesn't know \footskip

sed -i 's/\\hplettrineextrapara//g' "$tmp/hpmor_flatten.tex"

sed -i '/^\\def{\\ifnum\\prevgraf/,/^\\fi}/d;' "$tmp/hpmor_flatten.tex"

# ╔╦╗╔═╗  ╦ ╦╔╦╗╔╦╗╦  
#  ║ ║ ║  ╠═╣ ║ ║║║║  
#  ╩ ╚═╝  ╩ ╩ ╩ ╩ ╩╩═╝
echo "5. to html"
pandoc -s "$tmp/hpmor_flatten.tex" -o "$tmp/hpmor.html" -f latex+latex_macros --metadata title="$title"

# ╔╦╗╔═╗╔╦╗╦╔═╗
# ║║║║ ║ ║║║╠╣ 
# ╩ ╩╚═╝═╩╝╩╚  
echo "6. modif hpmor.html"
sed -i 's/<span style=\"color: YellowOrange\">/<span class=\"parsel\">/g' "$tmp/hpmor.html"
sed -i 's/<span style=\"color: YellowGreen\">/<span class=\"headline\">/g' "$tmp/hpmor.html"
sed -i 's/<span style=\"color: red\">/<span class=\"mcgonagallboard\">/g' "$tmp/hpmor.html"

sed -i '/<p>‘ ‘ ‘ ‘ ‘̇ ‘  ‘ ‘ ‘ ‘<\/p>/,/bubble.png/d' "$tmp/hpmor.html"

# ╔╦╗╔═╗  ╔═╗╔═╗╦ ╦╔╗ 
#  ║ ║ ║  ║╣ ╠═╝║ ║╠╩╗
#  ╩ ╚═╝  ╚═╝╩  ╚═╝╚═╝
echo "7. to epub"
pandoc -s "$tmp/hpmor.html" -o "$output/hpmor.epub" --metadata title="$title" --metadata author="$author" --metadata lang=fr --epub-cover-image="$tmp/cover.png" --resource-path=".:$tmp" --split-level=2 --epub-embed-font="./fonts/automobile_contest/Automobile Contest.ttf" --epub-embed-font="./fonts/graphe/Graphe_Alpha_alt.ttf" --epub-embed-font="./fonts/Parseltongue/Parseltongue.ttf" --epub-embed-font="./fonts/graphe/Graphe_Alpha_alt.ttf" --epub-embed-font="./fonts/gabriele_bad_ah/gabriele-bad.ttf" -c "./ebook/2epub.css"

# ╔╦╗╔═╗╦  ╔═╗╔╦╗╔═╗  ╔╦╗╔╦╗╔═╗  ╔═╗╦╦  ╔═╗╔═╗
#  ║║║╣ ║  ║╣  ║ ║╣    ║ ║║║╠═╝  ╠╣ ║║  ║╣ ╚═╗
# ═╩╝╚═╝╩═╝╚═╝ ╩ ╚═╝   ╩ ╩ ╩╩    ╚  ╩╩═╝╚═╝╚═╝
echo "8. cleanup"
rm -rf "$tmp"
echo "done: $output/hpmor.epub"


# TODO:
# pourquoi lettrine a class dans span et pas parsel ??????? et pourquoi lettrinepara ne semble pas passer ?
# Essayer avec otf plutot que ttf ?
# Il y a encore quelques « plus 1» et peut-être d’autres…
# Quid des notes de bas de pages ?
