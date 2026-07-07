"""
Convert a Markdown file into a single, styled, print-ready standalone HTML file.

Usage:
    python md_to_html.py <input.md> <output.html> [<title>]

Notes:
- Tables, fenced code blocks and LaTeX-style math ($$...$$ / \\(...\\)) are supported.
  Math is left for MathJax (loaded from a CDN) to render client-side, so an internet
  connection is needed when the HTML is opened / printed to PDF.
- This script only produces the HTML. Printing it to PDF is handled separately
  (see technical_note_to_pdf.bat), typically via a headless browser.
"""

import sys
import pathlib

import markdown


def convert(src_path: pathlib.Path, dst_path: pathlib.Path, title: str) -> None:
    text = src_path.read_text(encoding="utf-8")

    html_body = markdown.markdown(
        text,
        extensions=[
            "tables",
            "fenced_code",
            "toc",
            "sane_lists",
            "pymdownx.arithmatex",
        ],
        extension_configs={
            "toc": {"title": "Contents", "toc_depth": "2-3"},
            "pymdownx.arithmatex": {"generic": True},
        },
    )

    html = TEMPLATE.replace("__TITLE__", title).replace("__BODY__", html_body)
    dst_path.write_text(html, encoding="utf-8")
    print(f"Wrote {dst_path} ({len(html)} bytes)")


TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>__TITLE__</title>
<script>
window.MathJax = {
  tex: { inlineMath: [['\\(', '\\)']], displayMath: [['\\[', '\\]']] },
  options: { renderActions: { addMenu: [] } }
};
</script>
<script src="https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js"></script>
<style>
  @page { size: A4; margin: 22mm 18mm; }
  body {
    font-family: "Georgia", "Times New Roman", serif;
    color: #1a1a1a;
    line-height: 1.55;
    max-width: 860px;
    margin: 0 auto;
    padding: 2rem 1rem;
    font-size: 11.5pt;
  }
  h1, h2, h3, h4 { font-family: "Helvetica Neue", Arial, sans-serif; color: #10243e; break-after: avoid; }
  h1 { font-size: 22pt; border-bottom: 3px solid #10243e; padding-bottom: 0.3em; margin-top: 0; }
  h2 { font-size: 15pt; border-bottom: 1px solid #c9d2dc; padding-bottom: 0.2em; margin-top: 2.2em; }
  h3 { font-size: 12.5pt; margin-top: 1.6em; color: #1c3a5e; }
  h4 { font-size: 11.5pt; margin-top: 1.2em; }
  hr { border: none; border-top: 1px solid #d8dee6; margin: 1.6em 0; }
  p, li { orphans: 3; widows: 3; }
  code {
    font-family: "Consolas", "SFMono-Regular", Menlo, monospace;
    background: #f2f4f7;
    padding: 0.1em 0.35em;
    border-radius: 3px;
    font-size: 0.92em;
    color: #8a3b12;
  }
  pre {
    background: #f2f4f7;
    border: 1px solid #dde3ea;
    border-radius: 5px;
    padding: 0.8em 1em;
    overflow-x: auto;
    font-size: 0.86em;
    break-inside: avoid;
  }
  pre code { background: none; padding: 0; color: #1a1a1a; }
  table {
    border-collapse: collapse;
    width: 100%;
    margin: 1em 0 1.4em 0;
    font-size: 0.86em;
    break-inside: avoid;
  }
  th, td {
    border: 1px solid #d3dae2;
    padding: 0.4em 0.6em;
    text-align: left;
    vertical-align: top;
  }
  th { background: #eef2f6; font-family: "Helvetica Neue", Arial, sans-serif; }
  tr:nth-child(even) td { background: #fafbfc; }
  blockquote {
    border-left: 3px solid #10243e;
    margin: 1em 0;
    padding: 0.2em 1em;
    color: #444;
    background: #f7f8fa;
  }
  a { color: #1a5276; }
  .toc {
    background: #f7f8fa;
    border: 1px solid #dde3ea;
    border-radius: 6px;
    padding: 1em 1.5em;
    margin: 1.5em 0 2.5em 0;
    break-inside: avoid;
  }
  .toc > ul { margin: 0; }
  .toctitle { font-family: "Helvetica Neue", Arial, sans-serif; font-weight: bold; color: #10243e; margin-bottom: 0.4em; }
  strong { color: #10243e; }
  @media print {
    a { color: inherit; text-decoration: none; }
    .toc { break-after: page; }
  }
</style>
</head>
<body>
__BODY__
</body>
</html>
"""


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print("Usage: python md_to_html.py <input.md> <output.html> [<title>]")
        sys.exit(1)

    src = pathlib.Path(sys.argv[1])
    dst = pathlib.Path(sys.argv[2])
    doc_title = sys.argv[3] if len(sys.argv) > 3 else src.stem.replace("_", " ")

    convert(src, dst, doc_title)
