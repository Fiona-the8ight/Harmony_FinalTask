#!/usr/bin/env python3
"""Export the three page-limited deliverables from Markdown to print-ready PDFs.

Uses only the Python standard library and a locally installed Chrome/Edge.
Mermaid diagrams in docs/03 are replaced by equivalent inline SVG for printing.
"""
from __future__ import annotations

import html
import re
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
OUT = DOCS / "pdf"

PRINT_CSS = r"""
@page { size: A4 portrait; margin: 11mm 12mm 10mm 12mm; }
* { box-sizing: border-box; }
html { color: #211a17; background: #fff; }
body { margin: 0; font-family: "Microsoft YaHei", "Noto Sans CJK SC", sans-serif;
  font-size: 9.15pt; line-height: 1.43; text-align: justify; }
h1 { margin: 0 0 7px; color: #9b4431; font-size: 18pt; line-height: 1.22; letter-spacing: .2px; }
h2 { margin: 9px 0 4px; padding-bottom: 2px; color: #873b2b; font-size: 11.3pt;
  line-height: 1.28; border-bottom: 1px solid #e8c9bd; break-after: avoid; }
p { margin: 3px 0 4px; orphans: 2; widows: 2; }
strong { color: #5f2e22; font-weight: 700; }
code { font-family: Consolas, "Microsoft YaHei", monospace; font-size: .91em;
  color: #7f3526; background: #faeee9; border-radius: 3px; padding: 0 2px; }
table { width: 100%; margin: 4px 0 6px; border-collapse: collapse; table-layout: fixed;
  font-size: .94em; line-height: 1.38; }
thead { display: table-header-group; }
th { background: #f7e4dc; color: #642d21; text-align: left; font-weight: 700; }
th, td { padding: 3px 6px; border: 1px solid #dfcfc7; vertical-align: top;
  overflow-wrap: anywhere; }
tbody tr:nth-child(even) { background: #fdf9f7; }
tr { break-inside: avoid; }
ul, ol { margin: 3px 0 5px; padding-left: 20px; }
li { margin: 2px 0; }
pre { margin: 5px 0; padding: 7px 9px; white-space: pre-wrap; background: #fbf4f0;
  border: 1px solid #ead5cb; border-radius: 4px; font-size: 8pt; line-height: 1.38; }
.diagram { margin: 4px 0 6px; padding: 4px 6px; border: 1px solid #ead8cf;
  border-radius: 6px; background: #fffdfb; break-inside: avoid; }
.diagram svg { display: block; width: 100%; height: auto; }
.landscape { font-size: 8.45pt; line-height: 1.31; }
.landscape h1 { font-size: 16.5pt; margin-bottom: 4px; }
.landscape h2 { font-size: 10.3pt; margin: 5px 0 2px; padding-bottom: 1px; }
.landscape p { margin: 2px 0 3px; }
.landscape table { margin: 3px 0; font-size: .95em; line-height: 1.25; }
.landscape th, .landscape td { padding: 2px 5px; }
.landscape ul { margin: 2px 0 3px; padding-left: 18px; }
.landscape li { margin: 1px 0; }
.landscape .diagram { margin: 2px 0 3px; padding: 2px 4px; }
.landscape .diagram svg { height: 116px; max-height: none; }
"""


def inline(text: str) -> str:
    parts = text.split("`")
    rendered = []
    for i, part in enumerate(parts):
        escaped = html.escape(part, quote=False)
        escaped = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", escaped)
        rendered.append(f"<code>{escaped}</code>" if i % 2 else escaped)
    return "".join(rendered)


def table_html(lines: list[str]) -> str:
    rows = []
    for line in lines:
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        rows.append(cells)
    head, body = rows[0], rows[2:]
    out = ["<table><thead><tr>"]
    out += [f"<th>{inline(cell)}</th>" for cell in head]
    out += ["</tr></thead><tbody>"]
    for row in body:
        out += ["<tr>", *[f"<td>{inline(cell)}</td>" for cell in row], "</tr>"]
    out.append("</tbody></table>")
    return "".join(out)


SVG_STYLE = """<style>
.bx{fill:#fff8f4;stroke:#b5503a;stroke-width:1.4;rx:6}.b2{fill:#edf5f1;stroke:#2d7357}.b3{fill:#fdf1dc;stroke:#a96a21}.b4{fill:#f7f1fa;stroke:#755586}.ln{fill:none;stroke:#6f625d;stroke-width:1.45}.tx{font-family:'Microsoft YaHei',sans-serif;font-size:12px;fill:#34251f}.tt{font-weight:700}.sm{font-size:10.5px;fill:#6f625d}.ar{fill:#6f625d}
</style>"""

DIAGRAM_ARCH = f"""<div class="diagram"><svg viewBox="0 0 1200 154" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="药渐康应用架构图">{SVG_STYLE}
<defs><marker id="ah1" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0,0 L7,3.5 L0,7 Z" class="ar"/></marker></defs>
<rect x="2" y="29" width="70" height="40" rx="6" class="bx"/><text x="37" y="53" text-anchor="middle" class="tx tt">用户</text>
<rect x="98" y="16" width="180" height="67" rx="6" class="bx"/><text x="188" y="35" text-anchor="middle" class="tx tt">pages/Index.ets</text><text x="188" y="52" text-anchor="middle" class="tx">ArkUI 今日 / 药单 / 加药 / 设置</text><text x="188" y="68" text-anchor="middle" class="tx sm">声明式界面 · 状态管理 V1</text>
<rect x="316" y="16" width="166" height="67" rx="6" class="bx"/><text x="399" y="36" text-anchor="middle" class="tx tt">AgentService</text><text x="399" y="53" text-anchor="middle" class="tx">编排 / 追问 / 路由</text><text x="399" y="69" text-anchor="middle" class="tx sm">只把确认结果交给 UI</text>
<rect x="548" y="0" width="310" height="30" rx="6" class="bx"/><text x="703" y="19" text-anchor="middle" class="tx"><tspan class="tt">DeepSeekService</tspan>　在线意图 / 库外参考 / 自由问答</text>
<rect x="548" y="35" width="310" height="30" rx="6" class="b2"/><text x="703" y="54" text-anchor="middle" class="tx"><tspan class="tt">LocalParser</tspan>　无 Key / 异常时规则解析兜底</text>
<rect x="548" y="70" width="310" height="32" rx="6" class="b3"/><text x="703" y="90" text-anchor="middle" class="tx"><tspan class="tt">DrugGuideRepository</tspan>　认药 · 剂型/频次 · 重复成分</text>
<path d="M72 49 H96" class="ln" marker-end="url(#ah1)"/><path d="M278 49 H314" class="ln" marker-end="url(#ah1)"/>
<path d="M482 37 L546 15" class="ln" marker-end="url(#ah1)"/><path d="M482 49 H546" class="ln" marker-end="url(#ah1)"/><path d="M482 62 L546 84" class="ln" marker-end="url(#ah1)"/>
<path d="M188 83 V112 H982" class="ln"/>
<path d="M188 112 V123" class="ln" marker-end="url(#ah1)"/><path d="M400 112 V123" class="ln" marker-end="url(#ah1)"/><path d="M590 112 V123" class="ln" marker-end="url(#ah1)"/>
<rect x="100" y="124" width="176" height="29" rx="6" class="bx"/><text x="188" y="136" text-anchor="middle" class="tx tt">StorageService</text><text x="188" y="148" text-anchor="middle" class="tx sm">Preferences 单一事实源</text>
<rect x="294" y="124" width="156" height="29" rx="6" class="bx"/><text x="372" y="136" text-anchor="middle" class="tx tt">NotificationService</text><text x="372" y="148" text-anchor="middle" class="tx sm">授权 / 代理提醒 / 降级</text>
<rect x="468" y="124" width="174" height="29" rx="6" class="bx"/><text x="555" y="136" text-anchor="middle" class="tx tt">FormService</text><text x="555" y="148" text-anchor="middle" class="tx sm">卡片注册 / 快照 / 更新</text>
<rect x="700" y="124" width="498" height="29" rx="6" class="b2"/><text x="949" y="136" text-anchor="middle" class="tx tt">MedicationWidget ↔ EntryFormAbility</text><text x="949" y="148" text-anchor="middle" class="tx sm">FormLink 事件 · 桌面一键打卡 · 主应用/卡片双向同步</text>
<path d="M642 133 H698" class="ln" marker-end="url(#ah1)"/><path d="M700 145 H644" class="ln" marker-end="url(#ah1)"/>
</svg></div>"""

DIAGRAM_AGENT = f"""<div class="diagram"><svg viewBox="0 0 1000 102" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Agent 意图到工具调用和结果呈现链路">{SVG_STYLE}
<defs><marker id="ah2" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0,0 L7,3.5 L0,7 Z" class="ar"/></marker></defs>
<rect x="2" y="32" width="72" height="38" rx="6" class="bx"/><text x="38" y="55" text-anchor="middle" class="tx tt">口述 / 问句</text>
<rect x="96" y="32" width="90" height="38" rx="6" class="b3"/><text x="141" y="55" text-anchor="middle" class="tx tt">在线可用？</text>
<rect x="215" y="2" width="170" height="34" rx="6" class="bx"/><text x="300" y="17" text-anchor="middle" class="tx tt">DeepSeek · JSON</text><text x="300" y="30" text-anchor="middle" class="tx sm">意图抽取 / 库外参考 / 自由问答</text>
<rect x="215" y="64" width="170" height="34" rx="6" class="b2"/><text x="300" y="79" text-anchor="middle" class="tx tt">LocalParser</text><text x="300" y="92" text-anchor="middle" class="tx sm">无 Key、超时或异常时</text>
<rect x="414" y="24" width="190" height="54" rx="6" class="bx"/><text x="509" y="42" text-anchor="middle" class="tx tt">本地确定性工具</text><text x="509" y="56" text-anchor="middle" class="tx sm">认药 · 剂型/剂量 · 频次/时段</text><text x="509" y="69" text-anchor="middle" class="tx sm">重复成分 · 已有药检查</text>
<rect x="632" y="32" width="78" height="38" rx="6" class="b3"/><text x="671" y="55" text-anchor="middle" class="tx tt">校验 / 路由</text>
<rect x="746" y="0" width="252" height="27" rx="6" class="b2"/><text x="872" y="18" text-anchor="middle" class="tx"><tspan class="tt">缺字段</tspan> → 只追问一项 → 再校验</text>
<rect x="746" y="35" width="252" height="27" rx="6" class="b3"/><text x="872" y="53" text-anchor="middle" class="tx"><tspan class="tt">不一致 / 风险</tspan> → 对比卡或风险卡（不落库）</text>
<rect x="746" y="70" width="252" height="32" rx="6" class="bx"/><text x="872" y="82" text-anchor="middle" class="tx"><tspan class="tt">通过</tspan> → 确认卡（库外药须核对药盒）</text><text x="872" y="96" text-anchor="middle" class="tx sm">用户确认 → 写药单 / Preferences / 提醒 / 卡片</text>
<path d="M74 51 H94" class="ln" marker-end="url(#ah2)"/><path d="M186 43 L213 21" class="ln" marker-end="url(#ah2)"/><path d="M186 59 L213 80" class="ln" marker-end="url(#ah2)"/>
<path d="M385 19 L412 42" class="ln" marker-end="url(#ah2)"/><path d="M385 81 L412 61" class="ln" marker-end="url(#ah2)"/><path d="M604 51 H630" class="ln" marker-end="url(#ah2)"/>
<path d="M710 43 L744 17" class="ln" marker-end="url(#ah2)"/><path d="M710 51 H744" class="ln" marker-end="url(#ah2)"/><path d="M710 59 L744 84" class="ln" marker-end="url(#ah2)"/>
</svg></div>"""


def markdown_to_html(markdown: str) -> str:
    lines = markdown.splitlines()
    out: list[str] = []
    i = 0
    diagram_index = 0
    while i < len(lines):
        line = lines[i].strip()
        if not line:
            i += 1
            continue
        if line.startswith("```"):
            lang = line[3:].strip()
            i += 1
            block = []
            while i < len(lines) and not lines[i].strip().startswith("```"):
                block.append(lines[i])
                i += 1
            i += 1
            if lang == "mermaid":
                out.append(DIAGRAM_ARCH if diagram_index == 0 else DIAGRAM_AGENT)
                diagram_index += 1
            else:
                out.append("<pre>" + html.escape("\n".join(block)) + "</pre>")
            continue
        if line.startswith("|") and i + 1 < len(lines) and re.match(r"^\s*\|[\s:|-]+\|\s*$", lines[i + 1]):
            table_lines = [line]
            i += 1
            while i < len(lines) and lines[i].strip().startswith("|"):
                table_lines.append(lines[i].strip())
                i += 1
            out.append(table_html(table_lines))
            continue
        heading = re.match(r"^(#{1,3})\s+(.*)$", line)
        if heading:
            level = len(heading.group(1))
            out.append(f"<h{level}>{inline(heading.group(2))}</h{level}>")
            i += 1
            continue
        if line.startswith("- "):
            items = []
            while i < len(lines) and lines[i].strip().startswith("- "):
                items.append(f"<li>{inline(lines[i].strip()[2:])}</li>")
                i += 1
            out.append("<ul>" + "".join(items) + "</ul>")
            continue
        if re.match(r"^\d+\.\s+", line):
            items = []
            while i < len(lines) and re.match(r"^\d+\.\s+", lines[i].strip()):
                text = re.sub(r"^\d+\.\s+", "", lines[i].strip())
                items.append(f"<li>{inline(text)}</li>")
                i += 1
            out.append("<ol>" + "".join(items) + "</ol>")
            continue
        para = [line]
        i += 1
        while i < len(lines):
            nxt = lines[i].strip()
            if not nxt or nxt.startswith(("#", "|", "```", "- ")) or re.match(r"^\d+\.\s+", nxt):
                break
            para.append(nxt)
            i += 1
        out.append("<p>" + inline(" ".join(para)) + "</p>")
    return "\n".join(out)


DOCUMENTS = [
    ("01-选题论证.md", "01-选题论证.pdf", False),
    ("02-需求文档.md", "02-需求文档.pdf", False),
    ("03-技术实现说明.md", "03-技术实现说明.pdf", True),
]


def find_browser() -> Path:
    candidates = [
        Path(r"C:\Program Files\Google\Chrome\Application\chrome.exe"),
        Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"),
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate
    raise RuntimeError("Chrome or Edge was not found")


def export_one(browser: Path, source: Path, target: Path, landscape: bool) -> None:
    body = markdown_to_html(source.read_text(encoding="utf-8"))
    page_css = PRINT_CSS.replace("@page { size: A4 portrait;", "@page { size: A4 landscape;") if landscape else PRINT_CSS
    title = re.search(r"^#\s+(.+)$", source.read_text(encoding="utf-8"), re.M).group(1)
    document = f"""<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>{html.escape(title)}</title><style>{page_css}</style></head><body class="{'landscape' if landscape else ''}">{body}</body></html>"""
    with tempfile.TemporaryDirectory(prefix="yaojiankang-pdf-") as temp:
        temp_path = Path(temp)
        html_path = temp_path / (source.stem + ".html")
        html_path.write_text(document, encoding="utf-8")
        pdf_path = temp_path / target.name
        cmd = [
            str(browser), "--headless=new", "--disable-gpu", "--no-sandbox", "--disable-extensions",
            "--disable-background-networking", "--allow-file-access-from-files", "--no-pdf-header-footer",
            f"--user-data-dir={temp_path / 'profile'}", f"--print-to-pdf={pdf_path}", html_path.as_uri(),
        ]
        result = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60)
        if result.returncode != 0 or not pdf_path.exists():
            raise RuntimeError(f"PDF export failed for {source.name}: {result.stderr[-1000:]}")
        target.write_bytes(pdf_path.read_bytes())


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    browser = find_browser()
    for source_name, target_name, landscape in DOCUMENTS:
        source = DOCS / source_name
        target = OUT / target_name
        export_one(browser, source, target, landscape)
        print(f"exported {target.relative_to(ROOT)} ({target.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
