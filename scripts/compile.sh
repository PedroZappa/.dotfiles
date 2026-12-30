#!/bin/sh
# This script is based on LukeSmithxyz compiler script:
#	https://github.com/LukeSmithxyz/voidrice/blob/master/.local/bin/compiler

# Description :
#	This script will compile or run another finishing operation on a document.
#
# Usage Suggestion :
#	Have this script run via neovim. 
#	(Check /nvim/lua/zedro/core/mappings.lua)
#
# Notes : 
# Compiles .tex. groff (.mom, .ms), .rmd, .md, .org.  Opens .sent files as sent
# presentations. Runs scripts based on extension or shebang.
#
# Note that .tex files which you wish to compile with XeLaTeX should have the
# string "xelatex" somewhere in a comment/command in the first 5 lines.

###
# Variable Assignement
###

# Get full path to file
file=$(readlink -f "$1")
# Get the directory of the file
dir=${file%/*}
# Get the file name without the extension
base="${file%.*}"
# Get the file extension
ext="${file##*.}"

# Enter the directory of file, if it fails exit
cd "$dir" || exit 1

# .tex file handler
#	Determines target file for compilation
#	Sets pdflatex as compilation command
#	If xelatex is found in first 5 lines, use xelatex
#	Finally runs the command to compile .tex file
#		If file contained "addbibresource" run biber to process bibliography
#			and  then run the command again to compile .tex file
textype() { \
	textarget="$(getcomproot "$file" || echo "$file")"
	echo "$textarget"
	command="pdflatex"
	( head -n5 "$textarget" | grep -qi 'xelatex' ) && command="xelatex"
	$command --output-directory="${textarget%/*}" "${textarget%.*}"
		grep -qi addbibresource "$textarget" &&
		biber --input-directory "${textarget%/*}" "${textarget%.*}" &&
		$command --output-directory="${textarget%/*}" "${textarget%.*}" &&
		$command --output-directory="${textarget%/*}" "${textarget%.*}"
}

# Run a shebang interpreter without evaluating arbitrary shebang text.
run_shebang() {
    line="$(sed -n '1s/^#![[:space:]]*//p' "$1")"
    set -- $line
    [ $# -gt 0 ] || return 1
    case $1 in
        */env)
            [ $# -ge 2 ] || return 1
            cmd=$2
            ;;
        /*) cmd=$1 ;;
        *) return 1 ;;
    esac
    case $cmd in
        *[!A-Za-z0-9._/-]*) return 1 ;;
    esac
    case $cmd in
        /*) [ -x "$cmd" ] || return 1 ;;
        *) cmd="$(command -v "$cmd" 2>/dev/null)" || return 1 ;;
    esac
    "$cmd" "$file"
}

# Compiling files by extension
case "$ext" in
	# Keep these cases in alphabetical order.
	[0-9]) preconv "$file" | refer -PS -e | groff -mandoc -T pdf > "$base".pdf ;;
	c) ccw "$file" -o "$base" && "$base" ;;
	cpp) g++ "$file" -o "$base" && "$base" ;;
	cs) mcs "$file" && mono "$base".exe ;;
	go) go run "$file" ;;
	h) printf 'compile: header install requires an explicit make command\n' >&2; exit 1 ;;
	java) javac -d classes "$file" && java -cp classes "${1%.*}" ;;
	m) octave "$file" ;;
	md)	if  [ -x "$(command -v lowdown)" ]; then
			lowdown --parse-no-intraemph "$file" -Tms | groff -mpdfmark -ms -kept -T pdf > "$base".pdf
		elif [ -x "$(command -v groffdown)" ]; then
			groffdown -i "$file" | groff -T pdf > "$base".pdf
		else
			pandoc -t ms --highlight-style=kate -s -o "$base".pdf "$file"
		fi ; ;;
	mom) preconv "$file" | refer -PS -e | groff -mom -kept -T pdf > "$base".pdf ;;
	ms) preconv "$file" | refer -PS -e | groff -me -ms -kept -T pdf > "$base".pdf ;;
	org) emacs "$file" --batch -u "$USER" -f org-latex-export-to-pdf ;;
	py) python "$file" ;;
	[rR]md) Rscript -e "rmarkdown::render('$file', quiet=TRUE)" ;;
	rs) cargo build ;;
	sass) sassc -a "$file" "$base".css ;;
	scad) openscad -o "$base".stl "$file" ;;
	sent) setsid -f sent "$file" 2>/dev/null ;;
	tex) textype "$file" ;;
	*) run_shebang "$file" || { printf 'compile: no safe interpreter for %s\n' "$file" >&2; exit 1; } ;;
esac
