# Rendering the article

`index.qmd` is the article and `summary.qmd` is its plain-language summary. `render_report.sh` builds each one as a web page with Quarto, then prints that page to PDF, so the two always match.

## Render it

From the main project folder, in Git Bash (or a Mac or Linux terminal):

```bash
bash render_report.sh
```

If your computer has more than one version of R, tell Quarto which one has the packages before you render. This article was built with R 4.1.1 on Windows:

```bash
export QUARTO_R="C:/Program Files/R/R-4.1.1/bin"
export R_LIBS_USER="$USERPROFILE/Documents/R/win-library/4.1"
bash render_report.sh
```

This writes four files:

- `docs/index.html` and `docs/moving-through-elementary-school.pdf`, the article
- `docs/summary.html` and `docs/moving-through-elementary-school-summary.pdf`, the summary

To render only one, name it: `bash render_report.sh index` or `bash render_report.sh summary`.

It uses the saved results in `output/`, so you don't need to rerun the analysis after a text edit. If the results change, run the analysis scripts first (see the [main README](../README.md)).

## How the PDFs are made

The script opens each finished web page in Microsoft Edge or Google Chrome, without showing a window, and prints it to PDF. The print layout (page size, margins, footer, and page numbers) is in `styles.scss`.

## Publish

GitHub Pages serves the `docs/` folder, so pushing a new render to `main` updates the live pages and PDFs. Each new PDF adds to the size of the repo, so render when you are ready to publish, not after every small edit.

## What you need

- [Quarto](https://quarto.org)
- R with `readr`, `dplyr`, `tidyr`, `ggplot2`, `knitr`, and `rmarkdown`
- Microsoft Edge or Google Chrome

## Files

| File | What it does |
|---|---|
| `index.qmd` | The article: text, tables, and figures |
| `summary.qmd` | The plain-language summary and its chart |
| `styles.scss` | Colors, font, and layout. The `@page` and `@media print` sections apply only to the PDF |
| `conceptual_map.svg` | Figure 1 |
| `fonts/` | The Figtree font and its license |
| `_quarto.yml` | Sends the output to `docs/` |
| `../render_report.sh` | Renders the web pages and PDFs |

## If something goes wrong

- **`knitr` or another package is "not available," but you have it installed.** Quarto is using a different version of R. Set `QUARTO_R` and `R_LIBS_USER` as shown above. To find your library path, run `.libPaths()` in RStudio.
- **"No Edge or Chrome found."** Set `BROWSER_PATH` to the browser's program file, then render again.
- **"The PDF was not created."** Close the PDF if it is open in another program, then render again.

## Reuse it for another report

1. Copy `render_report.sh` into the new project's main folder. Copy `styles.scss`, `fonts/`, and `_quarto.yml` into its `report/` folder.
2. Copy the settings between the `---` lines at the top of `index.qmd` into the new `report/index.qmd`, and change the title, subtitle, and date.
3. In `render_report.sh`, change the page names (`index` and `summary`) to match your `.qmd` files, and the PDF names in `pdf_name`. Update the links near the top of each `.qmd` file too.
4. In `styles.scss`, change the footer text in the `@page` section. The brand colors are at the top of the file.
