import SwiftUI
import WebKit

enum RichSegment {
    case text(String)
    case code(String)
    case math(String, display: Bool)
}

/// Splits a message into code blocks, math, and plain text.
/// Only $$...$$ and \[...\] become display math, and \(...\) becomes inline math.
/// Single dollar signs are left alone so prices like "$5" never trigger math.
func parseRichSegments(_ input: String) -> [RichSegment] {
    var result: [RichSegment] = []
    for (index, part) in input.components(separatedBy: "```").enumerated() {
        if index % 2 == 1 {
            result.append(.code(codeBody(part)))
        } else {
            result.append(contentsOf: mathSegments(in: part))
        }
    }
    return result
}

private func codeBody(_ part: String) -> String {
    var lines = part.components(separatedBy: "\n")
    if lines.count > 1,
       let first = lines.first,
       first.range(of: "^[A-Za-z+#.-]{1,15}$", options: .regularExpression) != nil {
        lines.removeFirst()
    }
    return lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
}

private func mathSegments(in text: String) -> [RichSegment] {
    let pattern = #"\$\$(.+?)\$\$|\\\[(.+?)\\\]|\\\((.+?)\\\)"#
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
        return [.text(text)]
    }
    let ns = text as NSString
    var out: [RichSegment] = []
    var cursor = 0

    for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
        if match.range.location > cursor {
            let before = NSRange(location: cursor, length: match.range.location - cursor)
            out.append(.text(ns.substring(with: before)))
        }
        if match.range(at: 1).location != NSNotFound {
            out.append(.math(ns.substring(with: match.range(at: 1)), display: true))
        } else if match.range(at: 2).location != NSNotFound {
            out.append(.math(ns.substring(with: match.range(at: 2)), display: true))
        } else if match.range(at: 3).location != NSNotFound {
            out.append(.math(ns.substring(with: match.range(at: 3)), display: false))
        }
        cursor = match.range.location + match.range.length
    }
    if cursor < ns.length {
        out.append(.text(ns.substring(from: cursor)))
    }
    return out
}

/// Renders assistant text: code blocks, math, and highlighted plain text.
struct RichText: View {
    let text: String
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(parseRichSegments(text).enumerated()), id: \.offset) { _, segment in
                segmentView(segment)
            }
        }
    }

    @ViewBuilder
    private func segmentView(_ segment: RichSegment) -> some View {
        switch segment {
        case .code(let code):
            CodeBlock(code: code)
        case .math(let latex, let display):
            MathView(latex: latex, display: display)
        case .text(let part):
            if !part.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(styled(part))
                    .textSelection(.enabled)
            }
        }
    }

    private func styled(_ source: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var attributed = (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
        if app.settings.highlightImportant {
            for run in attributed.runs {
                if let intent = run.inlinePresentationIntent, intent.contains(.stronglyEmphasized) {
                    attributed[run.range].swiftUI.foregroundColor = .accentColor
                }
            }
        }
        return attributed
    }
}

// MARK: - Math

/// Folder of bundled KaTeX files (see the KaTeX folder in the project).
private let katexDirectory: URL? = Bundle.main.resourceURL?.appendingPathComponent("KaTeX", isDirectory: true)

struct MathView: View {
    let latex: String
    let display: Bool
    @State private var height: CGFloat = 28

    var body: some View {
        MathWebView(latex: latex, display: display, height: $height)
            .frame(height: height)
            .frame(maxWidth: .infinity, alignment: display ? .center : .leading)
    }
}

struct MathWebView: UIViewRepresentable {
    let latex: String
    let display: Bool
    @Binding var height: CGFloat
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator {
        Coordinator(height: $height)
    }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "height")
        let config = WKWebViewConfiguration()
        config.userContentController = controller

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.alwaysBounceVertical = false
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let html = mathDocument(latex: latex, display: display, dark: scheme == .dark)
        guard html != context.coordinator.lastHTML else { return }
        context.coordinator.lastHTML = html
        web.loadHTMLString(html, baseURL: katexDirectory)
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "height")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let height: Binding<CGFloat>
        var lastHTML = ""

        init(height: Binding<CGFloat>) {
            self.height = height
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard let value = (message.body as? NSNumber)?.doubleValue else { return }
            DispatchQueue.main.async {
                self.height.wrappedValue = max(24, CGFloat(value) + 8)
            }
        }
    }
}

private func mathDocument(latex: String, display: Bool, dark: Bool) -> String {
    // The LaTeX is passed as a JSON string so quotes and backslashes are safe.
    let literal = (try? JSONSerialization.data(withJSONObject: [latex]))
        .flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
    let color = dark ? "#ffffff" : "#000000"
    let size = display ? 20 : 17
    let displayFlag = display ? "true" : "false"
    return """
    <!doctype html>
    <html>
    <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <link rel="stylesheet" href="katex.min.css">
    <style>
      html, body { margin: 0; padding: 0; background: transparent; color: \(color); font-size: \(size)px; }
      #math { overflow-x: auto; overflow-y: hidden; }
    </style>
    <script src="katex.min.js"></script>
    </head>
    <body>
    <div id="math"></div>
    <script>
      var latex = \(literal)[0];
      var target = document.getElementById('math');
      try {
        katex.render(latex, target, { displayMode: \(displayFlag), throwOnError: false });
      } catch (e) {
        target.textContent = latex;
      }
      window.webkit.messageHandlers.height.postMessage(document.body.scrollHeight);
    </script>
    </body>
    </html>
    """
}
