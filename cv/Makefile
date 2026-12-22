# dossier: docx -> LaTeX -> PDF (pandoc + tectonic)
SRC=Menzies_FY_2026_dossier.docx
dossier.pdf: dossier.tex classeval.tex funding.tex pubsummary.tex summarystats.tex summarypage2.tex
	tectonic dossier.tex

# build, then show in Skim (auto-reloads on rebuild)
view: dossier.pdf
	open -a Skim dossier.pdf
# dossier.tex is now the SOURCE (hand-edited: 2026 papers, students).
# `make import-docx` re-imports the Word file and OVERWRITES those edits.
import-docx: $(SRC) dossier.lua preamble.tex
	pandoc $(SRC) -s -N -t latex --lua-filter=dossier.lua -H preamble.tex --extract-media=. \
	  -V documentclass=extarticle -V fontsize=10pt -V geometry:margin=1in -V linestretch=1 \
	  -V colorlinks=true -V linkcolor=black -V urlcolor=black -o dossier.tex
	sed -i '' -e '/^New items for the current year are marked in red\./d' \
	  -e '/^  B\. IMPACT$$/d' \
	  -e 's/^Here the text of my successful ACM Fellow nomination\.$$/\\clearpage\\subsection{Impact: the text of my successful ACM Fellow nomination}/' dossier.tex
	sips -s format png media/image2.tiff --out media/image2.png >/dev/null
