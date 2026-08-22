import XCTest

final class BuildAppSigningTests: XCTestCase {
    func testBuildScriptDoesNotCreateOrTrustSigningCredentials() throws {
        let scriptPath = "scripts/build_app.sh"
        let script = try String(contentsOfFile: scriptPath, encoding: .utf8)

        XCTAssertTrue(script.contains("CODE_SIGN_IDENTITY"))
        XCTAssertTrue(script.contains("SIGNING_IDENTITY"))
        XCTAssertFalse(script.contains("security create-keychain"))
        XCTAssertFalse(script.contains("security add-trusted-cert"))
        XCTAssertFalse(script.contains("security import"))
        XCTAssertFalse(script.contains("LOCAL_SIGNING_KEYCHAIN_PASSWORD"))
        XCTAssertFalse(script.contains("codesign --force --deep --sign - \"$STAGED_APP\""))
    }
}
