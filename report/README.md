# Rendering the article

`index.qmd` is the source for both versions of the article. `render_report.sh` builds the web page with Quarto, then prints that page to PDF with Microsoft Edge or Google Chrome, so the two always match.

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

This writes two files:

- `docs/index.html`, the web page
- `docs/moving-through-elementary-school.pdf`, the PDF

It uses the saved results in `output/`, so you don't need to rerun the analysis after a text edit. If the results change, run the analysis scripts first (see the [main README](../README.md)).

GitHub Pages serves the `docs/` folder, so pushing a new render to `main` updates the live page.

## What you need

- [Quarto](https://quarto.org)
- R with `readr`, `dplyr`, `tidyr`, `knitr`, and `rmarkdown`
- Microsoft Edge or Google Chrome

## Files

| File | What it does |
|---|---|
| `index.qmd` | Text, tables, and figures |
| `styles.scss` | Colors, font, and layout. The `@page` and `@media print` sections apply only to the PDF |
| `conceptual_map.svg` | Figure 1 |
| `fonts/` | The Figtree font and its license |
| `_quarto.yml` | Sends the output to `docs/` |
| `../render_report.sh` | Runs both steps |

## If something goes wrong

- **`knitr` or another package is "not available," but you have it installed.** Quarto is using a different version of R. Set `QUARTO_R` and `R_LIBS_USER` as shown above. To find your library path, run `.libPaths()` in RStudio.
- **"No Edge or Chrome found."** Set `BROWSER_PATH` to the browser's program file, then render again.
- **"The PDF was not created."** Close the PDF if it is open in another program, then render again.

## Reuse it for another report

1. Copy `render_report.sh` into the new project's main folder. Copy `styles.scss`, `fonts/`, and `_quarto.yml` into its `report/` folder.
2. Copy the settings between the `---` lines at the top of `index.qmd` into the new `report/index.qmd`, and change the title, subtitle, and date.
3. In `render_report.sh`, change the PDF file name.
4. In `styles.scss`, change the footer text in the `@page` section. The brand colors are at the top of the file.
5. If you want the web page to link to the PDF, copy the `pdf-link` block near the top of `index.qmd` and update the file name.
