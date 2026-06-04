import XCTest
@testable import Wikiwise

/// Tests for the auto-refresh decision that keeps an existing wiki's
/// site/build.js in sync with the bundled compiler when a newer
/// `wikiwise-build-version` ships.
final class BuildJSRefreshTests: XCTestCase {

    private func script(version: Int?) -> String {
        let header = version.map { "// wikiwise-build-version: \($0)\n" } ?? ""
        return header + "var md = markdownit({});\n// ... compiler body ...\n"
    }

    func testParsesVersion() {
        XCTAssertEqual(Compiler.buildVersion(of: script(version: 2)), 2)
        XCTAssertEqual(Compiler.buildVersion(of: script(version: 17)), 17)
    }

    func testMissingVersionParsesAsZero() {
        XCTAssertEqual(Compiler.buildVersion(of: script(version: nil)), 0)
    }

    func testRefreshesWhenBundledIsNewer() {
        XCTAssertTrue(
            Compiler.shouldRefreshBuildJS(bundled: script(version: 2), existing: script(version: 1))
        )
    }

    func testRefreshesWhenWikiCopyPredatesVersioning() {
        // Existing copy has no version marker (version 0) → always stale.
        XCTAssertTrue(
            Compiler.shouldRefreshBuildJS(bundled: script(version: 2), existing: script(version: nil))
        )
    }

    func testDoesNotRefreshWhenVersionsMatch() {
        XCTAssertFalse(
            Compiler.shouldRefreshBuildJS(bundled: script(version: 2), existing: script(version: 2))
        )
    }

    func testDoesNotRefreshWhenWikiCopyIsNewer() {
        // A user who bumped their own copy past the bundle keeps their version.
        XCTAssertFalse(
            Compiler.shouldRefreshBuildJS(bundled: script(version: 2), existing: script(version: 3))
        )
    }

    func testNoRefreshWhenNoExistingCopy() {
        // No site/build.js → loader falls back to the bundle, nothing to refresh.
        XCTAssertFalse(
            Compiler.shouldRefreshBuildJS(bundled: script(version: 2), existing: nil)
        )
    }
}
