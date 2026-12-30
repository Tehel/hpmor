#!/bin/sh

# pdf
sudo apt install texlive-xetex latexmk

# ebook
# pandoc runs in docker, see ebook/2epub.sh
sudo apt install texlive-extra-utils poppler-utils optipng
