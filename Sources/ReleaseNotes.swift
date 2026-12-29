import Foundation

enum ReleaseNotes {
    static func text(from feed: Data, page: URL) -> String? {
        // GitHub serves UTF-8 Atom. Reject DTDs before either parser can expand entities.
        guard feed.count <= 1_048_576,
              let xml = String(data: feed, encoding: .utf8),
              !xml.utf8.contains(0), !xml.contains("<!DOCTYPE"),
              let root = (try? XMLDocument(xmlString: xml, options: .nodeLoadExternalEntitiesNever))?.rootElement(),
              root.localName == "feed", [nil, "http://www.w3.org/2005/Atom"].contains(root.uri) else { return nil }

        let url = page.absoluteString.utf8
        let entries = elements(in: root, named: "entry").filter { entry in
            elements(in: entry, named: "link").contains {
                $0.attribute(forName: "href")?.stringValue?.utf8.elementsEqual(url) == true
            }
        }
        guard entries.count == 1 else { return nil }
        let contents = elements(in: entries[0], named: "content")
        guard contents.count == 1, let content = contents.first,
              content.attribute(forName: "src") == nil,
              content.children?.contains(where: { $0.kind == .element }) != true,
              let html = content.stringValue,
              html.range(of: "<!DOCTYPE", options: .caseInsensitive) == nil,
              let document = try? XMLDocument(xmlString: "<html><body>\(html)</body></html>",
                                              options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever]),
              let body = document.rootElement()?.children?.first(where: { $0.localName == "body" }) else { return nil }

        var output = ""
        var lineBreaks = 0
        var afterBullet = false
        func append(_ text: String) {
            guard !text.isEmpty else { return }
            if !output.isEmpty, lineBreaks > 0 { output += String(repeating: "\n", count: lineBreaks) }
            lineBreaks = 0
            output += text
            afterBullet = false
        }
        func breakLines(_ count: Int) {
            guard !afterBullet else { return }
            if output.last == " " { output.removeLast() }
            lineBreaks = max(lineBreaks, count)
        }
        func render(_ node: XMLNode) {
            if node.kind == .text {
                var text = (node.stringValue ?? "").replacingOccurrences(of: #"[ \t\r\n\f]+"#, with: " ", options: .regularExpression)
                if output.isEmpty || lineBreaks > 0 || output.last == " " {
                    if text.first == " " { text.removeFirst() }
                }
                append(text)
                return
            }
            guard node.kind == .element else { return }
            switch node.localName {
            case "script", "style": return
            case "br": breakLines(min(2, lineBreaks + 1))
            case "pre":
                breakLines(2)
                append((node.stringValue ?? "").trimmingCharacters(in: .newlines))
                breakLines(2)
            case "li":
                breakLines(1)
                append("• ")
                afterBullet = true
                node.children?.forEach(render)
                afterBullet = false
                breakLines(1)
            case "p", "div", "blockquote", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6":
                breakLines(2)
                node.children?.forEach(render)
                breakLines(2)
            default:
                node.children?.forEach(render)
            }
        }
        render(body)
        let result = output.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24_000)
        return result.isEmpty ? nil : String(result)
    }

    private static func elements(in parent: XMLElement, named name: String) -> [XMLElement] {
        parent.elements(forLocalName: name, uri: parent.uri)
    }
}
