const fs = require("node:fs");

function extractHtmlFragment(input) {
  const startOffset = input.match(/StartFragment:(\d+)/i);
  const endOffset = input.match(/EndFragment:(\d+)/i);

  if (startOffset && endOffset) {
    const start = Number(startOffset[1]);
    const end = Number(endOffset[1]);
    if (Number.isInteger(start) && Number.isInteger(end) && start >= 0 && end > start && end <= input.length) {
      return input.slice(start, end);
    }
  }

  const startMarker = "<!--StartFragment-->";
  const endMarker = "<!--EndFragment-->";
  const startIdx = input.indexOf(startMarker);
  const endIdx = input.indexOf(endMarker);

  if (startIdx >= 0 && endIdx > startIdx) {
    return input.slice(startIdx + startMarker.length, endIdx);
  }

  return input;
}

function cleanHtml(input) {
  let html = extractHtmlFragment(input);

  html = html.replace(/<meta[^>]*>/gi, "");

  html = html.replace(
    /<span[^>]*style="[^"]*font-weight\s*:\s*(700|bold)[^"]*"[^>]*>([\s\S]*?)<\/span>/gi,
    "<strong>$2</strong>"
  );

  html = html.replace(
    /<span[^>]*style="[^"]*font-style\s*:\s*italic[^"]*"[^>]*>([\s\S]*?)<\/span>/gi,
    "<em>$1</em>"
  );

  html = html.replace(/<\/?b[^>]*>/gi, "");
  html = html.replace(/<b[^>]*>([\s\S]*?)<\/b>/gi, "<strong>$1</strong>");

  html = html.replace(/<\/?span[^>]*>/gi, "");
  html = html.replace(/<br\s*\/?>/gi, "");

  html = html.replace(/<\/?colgroup[^>]*>/gi, "");
  html = html.replace(/<\/?col[^>]*>/gi, "");

  html = html.replace(/<td>([\s\S]*?)<\/td>/gi, (match, content) => {
    const paragraphs = [...content.matchAll(/<p[^>]*>([\s\S]*?)<\/p>/gi)].map((m) => m[1].trim());
    if (paragraphs.length > 0) {
      return `<td>${paragraphs.join("<br>")}</td>`;
    }
    return `<td>${content.trim()}</td>`;
  });

  html = html.replace(/<(\w+)([^>]*)>/gi, (match, tagName, attrs) => {
    const allowed = ["href", "alt", "title"];
    let keptAttrs = "";

    for (const attrName of allowed) {
      const re = new RegExp(attrName + "\\s*=\\s*\"([^\"]*)\"", "i");
      const m = attrs.match(re);
      if (m) {
        keptAttrs += ` ${attrName}="${m[1]}"`;
      }
    }

    return `<${tagName}${keptAttrs}>`;
  });

  html = html.replace(/<li>\s*<p>([\s\S]*?)<\/p>\s*<\/li>/gi, "<li>$1</li>");
  html = html.replace(/<(\w+)>\s*<\/\1>/gi, "");

  html = html.replace(/<(p|h[1-6])>([\s\S]*?)<\/\1>/gi, (match, tag, content) => {
    const normalized = content.replace(/\s+/g, " ").trim();
    return `<${tag}>${normalized}</${tag}>`;
  });

  html = html.replace(/<(td|th)>([\s\S]*?)<\/\1>/gi, (match, tag, inner) => {
    const cleaned = inner.replace(/<\/?p[^>]*>/gi, "").trim();
    return `<${tag}>${cleaned}</${tag}>`;
  });

  html = html.replace(/<\/p>\s*/gi, "</p>\n\n");
  html = html.replace(/<\/(h[1-6])>\s*/gi, "</$1>\n");

  html = html
    .replace(/<ul>\s*/gi, "<ul>\n")
    .replace(/<ol>\s*/gi, "<ol>\n")
    .replace(/<\/li>\s*/gi, "</li>\n")
    .replace(/\n?<li>\s*/gi, "\n    <li>")
    .replace(/<\/ul>\s*/gi, "</ul>\n\n")
    .replace(/<\/ol>\s*/gi, "</ol>\n\n");

  html = html
    .replace(/<div>\s*/gi, "<div>\n")
    .replace(/<\/div>\s*/gi, "</div>\n\n")
    .replace(/<table>\s*/gi, "    <table>\n")
    .replace(/<\/table>\s*/gi, "    </table>\n")
    .replace(/<tbody>\s*/gi, "        <tbody>")
    .replace(/<\/tbody>/gi, "\n        </tbody>\n")
    .replace(/<tr>/gi, "\n            <tr>")
    .replace(/<\/tr>/gi, "\n            </tr>")
    .replace(/<td>/gi, "\n                <td>")
    .replace(/<\/td>/gi, "</td>");

  html = html.replace(/\n{3,}/g, "\n\n");
  html = html.replace(/&lt;!--([\s\S]*?)(?:--&gt;|→)/g, "<!--$1-->");

  return html.trim() + "\n";
}

const input = fs.readFileSync(0, "utf8");
process.stdout.write(cleanHtml(input));
