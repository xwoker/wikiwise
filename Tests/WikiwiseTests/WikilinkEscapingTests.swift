import XCTest
import JavaScriptCore

/// Tests for the markdown → HTML compile pipeline in `build.js`.
///
/// These load the *actual shipped* `Sources/Wikiwise/Resources/build.js`
/// into a JSContext — the same way `Compiler.swift` does at runtime — so a
/// passing test proves the real compiler behaves correctly, not a copy.
final class WikilinkEscapingTests: XCTestCase {

    /// A JSContext with markdown-it + build.js loaded, mirroring Compiler.loadScripts().
    private func makeContext() throws -> JSContext {
        let resources = try Self.resourcesDir()
        let context = JSContext()!

        var jsError: String?
        context.exceptionHandler = { _, exception in
            jsError = exception?.toString() ?? "unknown JS exception"
        }
        // build.js calls log() in a few places; stub it so nothing throws.
        let logStub: @convention(block) (String) -> Void = { _ in }
        context.setObject(logStub, forKeyedSubscript: "log" as NSString)

        let markdownIt = try String(contentsOf: resources.appendingPathComponent("markdown-it.min.js"), encoding: .utf8)
        let buildJS = try String(contentsOf: resources.appendingPathComponent("build.js"), encoding: .utf8)
        context.evaluateScript(markdownIt)
        context.evaluateScript(buildJS)

        if let jsError { XCTFail("JS load error: \(jsError)") }
        return context
    }

    /// Render a markdown source through the real pipeline and return the HTML.
    private func render(_ source: String, knownSlugs: [String: Bool], in context: JSContext) -> String {
        context.setObject(source, forKeyedSubscript: "__src" as NSString)
        let slugsJSON = String(data: try! JSONSerialization.data(withJSONObject: knownSlugs), encoding: .utf8)!
        context.setObject(slugsJSON, forKeyedSubscript: "__slugs" as NSString)
        let result = context.evaluateScript(
            "renderPageBody(__src, JSON.parse(__slugs), 'home').html"
        )
        return result?.toString() ?? ""
    }

    /// Regression test for TristanH/wikiwise#14:
    /// a wikilink label containing `&` was rendered as the literal text
    /// `&amp;` because the label (already escaped by markdown-it) was escaped
    /// a second time (`&amp;` → `&amp;amp;`).
    func testWikilinkAmpersandIsSingleEscaped() throws {
        let context = try makeContext()
        let html = render(
            "See [[Tools & Tips]] for more.",
            knownSlugs: ["tools-&-tips": true],
            in: context
        )

        // The browser renders "&amp;" as "&" and "&amp;amp;" as the literal
        // "&amp;". The bug produced the latter.
        XCTAssertFalse(
            html.contains("&amp;amp;"),
            "Ampersand was double-escaped (the #14 bug). HTML: \(html)"
        )
        XCTAssertTrue(
            html.contains("Tools &amp; Tips"),
            "Expected single-escaped label 'Tools &amp; Tips'. HTML: \(html)"
        )
    }

    /// The piped-label form `[[slug|Display & Text]]` must also be single-escaped.
    func testPipedWikilinkLabelAmpersandIsSingleEscaped() throws {
        let context = try makeContext()
        let html = render(
            "See [[faq|FAQ & Help]].",
            knownSlugs: ["faq": true],
            in: context
        )

        XCTAssertFalse(html.contains("&amp;amp;"), "Double-escaped piped label. HTML: \(html)")
        XCTAssertTrue(html.contains("FAQ &amp; Help"), "Expected 'FAQ &amp; Help'. HTML: \(html)")
    }

    /// Plain body text with an ampersand stays single-escaped (sanity check
    /// that the fix didn't change normal markdown-it behavior).
    func testPlainTextAmpersandIsSingleEscaped() throws {
        let context = try makeContext()
        let html = render("Salt & pepper.", knownSlugs: [:], in: context)
        XCTAssertFalse(html.contains("&amp;amp;"))
        XCTAssertTrue(html.contains("Salt &amp; pepper."))
    }

    // MARK: - Helpers

    /// Locate Sources/Wikiwise/Resources relative to this test file.
    private static func resourcesDir() throws -> URL {
        // #filePath = <root>/Tests/WikiwiseTests/WikilinkEscapingTests.swift
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // WikiwiseTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // <root>
        let resources = root
            .appendingPathComponent("Sources/Wikiwise/Resources")
        guard FileManager.default.fileExists(atPath: resources.appendingPathComponent("build.js").path) else {
            throw XCTSkip("Could not locate build.js at \(resources.path)")
        }
        return resources
    }
}
