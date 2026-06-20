import Foundation
import XCTest
@testable import MacMouseOptimizerCore

final class AppSettingsPersistenceTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        try super.tearDownWithError()
    }

    func testLoadReturnsNilWhenArchiveFileDoesNotExist() throws {
        let store = AppSettingsFileStore(fileURL: temporaryDirectory.appendingPathComponent("settings.json"))

        XCTAssertNil(try store.load())
    }

    func testSaveWritesArchiveThatCanBeLoaded() throws {
        let store = AppSettingsFileStore(fileURL: temporaryDirectory.appendingPathComponent("settings.json"))
        let archive = AppSettingsArchive(
            mouseSpeed: 3.10,
            scrollSpeed: 1.20,
            scrollGain: 1.80,
            skinSize: 56,
            naturalScrollEnabled: false,
            mouseTrailEnabled: true,
            cursorSkinEnabled: true,
            scrollBoostEnabled: true,
            cursorSkinImageDataByRole: [
                CursorSkinRole.normal.rawValue: Data([0x01, 0x02, 0x03])
            ]
        )

        try store.save(archive)

        XCTAssertEqual(try store.load(), archive)
    }

    func testSaveWritesCursorSmokeSettingsThatCanBeLoaded() throws {
        let store = AppSettingsFileStore(fileURL: temporaryDirectory.appendingPathComponent("settings.json"))
        let archive = AppSettingsArchive(
            mouseSpeed: 3.10,
            scrollSpeed: 1.20,
            scrollGain: 1.80,
            skinSize: 56,
            naturalScrollEnabled: false,
            mouseTrailEnabled: true,
            cursorSkinEnabled: true,
            scrollBoostEnabled: true,
            cursorSkinImageDataByRole: [
                CursorSkinRole.normal.rawValue: Data([0x01, 0x02, 0x03])
            ],
            cursorSmokeEnabled: true,
            cursorSmokeImageData: Data([0x44, 0x55]),
            cursorSmokeEmitterPoint: CursorSmokeEmitterPoint(x: 0.25, y: 0.75),
            cursorSmokeIdleEnabled: true,
            trailInitialOpacity: 0.62,
            trailFadeRate: 1.70,
            smokeInitialOpacity: 0.74,
            smokeFadeRate: 2.10
        )

        try store.save(archive)

        let loadedArchive = try XCTUnwrap(store.load())
        XCTAssertEqual(loadedArchive, archive)
        XCTAssertTrue(loadedArchive.cursorSmokeEnabled)
        XCTAssertEqual(loadedArchive.cursorSmokeImageData, Data([0x44, 0x55]))
        XCTAssertEqual(loadedArchive.cursorSmokeEmitterPoint, CursorSmokeEmitterPoint(x: 0.25, y: 0.75))
        XCTAssertTrue(loadedArchive.cursorSmokeIdleEnabled)
        XCTAssertEqual(loadedArchive.trailInitialOpacity, 0.62)
        XCTAssertEqual(loadedArchive.trailFadeRate, 1.70)
        XCTAssertEqual(loadedArchive.smokeInitialOpacity, 0.74)
        XCTAssertEqual(loadedArchive.smokeFadeRate, 2.10)
    }

    func testSaveWritesCursorAssistSettingThatCanBeLoaded() throws {
        let store = AppSettingsFileStore(fileURL: temporaryDirectory.appendingPathComponent("settings.json"))
        let archive = AppSettingsArchive(
            mouseSpeed: 3.10,
            scrollSpeed: 1.20,
            scrollGain: 1.80,
            skinSize: 56,
            naturalScrollEnabled: false,
            mouseTrailEnabled: true,
            cursorSkinEnabled: true,
            scrollBoostEnabled: true,
            cursorSkinImageDataByRole: [:],
            cursorAssistEnabled: true
        )

        try store.save(archive)

        let loadedArchive = try XCTUnwrap(store.load())
        XCTAssertEqual(loadedArchive, archive)
        XCTAssertTrue(loadedArchive.cursorAssistEnabled)
    }

    func testSaveWritesActiveBuiltInCursorSkinPresetIDWithoutReplacingCustomImages() throws {
        let store = AppSettingsFileStore(fileURL: temporaryDirectory.appendingPathComponent("settings.json"))
        let customNormalImageData = Data([0x01, 0x02, 0x03])
        let customSmokeImageData = Data([0x04, 0x05, 0x06])
        let archive = AppSettingsArchive(
            mouseSpeed: 3.10,
            scrollSpeed: 1.20,
            scrollGain: 1.80,
            skinSize: 56,
            naturalScrollEnabled: false,
            mouseTrailEnabled: true,
            cursorSkinEnabled: true,
            activeBuiltInCursorSkinPresetID: BuiltInCursorSkinLibrary.falcon9.id,
            scrollBoostEnabled: true,
            cursorSkinImageDataByRole: [
                CursorSkinRole.normal.rawValue: customNormalImageData
            ],
            cursorSmokeEnabled: true,
            cursorSmokeImageData: customSmokeImageData,
            cursorSmokeEmitterPoint: CursorSmokeEmitterPoint(x: 0.20, y: 0.80)
        )

        try store.save(archive)

        let loadedArchive = try XCTUnwrap(store.load())
        XCTAssertEqual(loadedArchive.activeBuiltInCursorSkinPresetID, BuiltInCursorSkinLibrary.falcon9.id)
        XCTAssertEqual(loadedArchive.cursorSkinImageDataByRole[CursorSkinRole.normal.rawValue], customNormalImageData)
        XCTAssertEqual(loadedArchive.cursorSmokeImageData, customSmokeImageData)
        XCTAssertEqual(loadedArchive.cursorSmokeEmitterPoint, CursorSmokeEmitterPoint(x: 0.20, y: 0.80))
    }

    func testLoadTreatsMissingCursorEffectSettingsAsDisabled() throws {
        let fileURL = temporaryDirectory.appendingPathComponent("settings.json")
        let store = AppSettingsFileStore(fileURL: fileURL)
        let oldArchiveJSON = """
        {
          "schemaVersion" : 1,
          "mouseSpeed" : 3.1,
          "scrollSpeed" : 1.2,
          "scrollGain" : 1.8,
          "skinSize" : 56,
          "naturalScrollEnabled" : false,
          "mouseTrailEnabled" : true,
          "cursorSkinEnabled" : true,
          "scrollBoostEnabled" : true,
          "cursorSkinImageDataByRole" : {}
        }
        """
        try oldArchiveJSON.data(using: .utf8)?.write(to: fileURL, options: .atomic)

        let loadedArchive = try XCTUnwrap(store.load())

        XCTAssertFalse(loadedArchive.cursorSmokeEnabled)
        XCTAssertNil(loadedArchive.cursorSmokeImageData)
        XCTAssertNil(loadedArchive.cursorSmokeEmitterPoint)
        XCTAssertFalse(loadedArchive.cursorSmokeIdleEnabled)
        XCTAssertFalse(loadedArchive.cursorAssistEnabled)
        XCTAssertNil(loadedArchive.activeBuiltInCursorSkinPresetID)
        XCTAssertEqual(loadedArchive.trailInitialOpacity, AppSettingsArchive.defaultTrailInitialOpacity)
        XCTAssertEqual(loadedArchive.trailFadeRate, AppSettingsArchive.defaultTrailFadeRate)
        XCTAssertEqual(loadedArchive.smokeInitialOpacity, AppSettingsArchive.defaultSmokeInitialOpacity)
        XCTAssertEqual(loadedArchive.smokeFadeRate, AppSettingsArchive.defaultSmokeFadeRate)
    }

    func testSaveReplacesPreviousArchiveContent() throws {
        let fileURL = temporaryDirectory.appendingPathComponent("settings.json")
        let store = AppSettingsFileStore(fileURL: fileURL)
        let firstArchive = AppSettingsArchive(
            mouseSpeed: 1.00,
            scrollSpeed: 0.50,
            scrollGain: 1.10,
            skinSize: 32,
            naturalScrollEnabled: true,
            mouseTrailEnabled: true,
            cursorSkinEnabled: true,
            scrollBoostEnabled: false,
            cursorSkinImageDataByRole: [
                CursorSkinRole.normal.rawValue: Data([0xAA])
            ]
        )
        let latestArchive = AppSettingsArchive(
            mouseSpeed: 4.20,
            scrollSpeed: 1.70,
            scrollGain: 2.20,
            skinSize: 72,
            naturalScrollEnabled: false,
            mouseTrailEnabled: false,
            cursorSkinEnabled: false,
            scrollBoostEnabled: true,
            cursorSkinImageDataByRole: [
                CursorSkinRole.link.rawValue: Data([0xBB, 0xCC])
            ]
        )

        try store.save(firstArchive)
        try store.save(latestArchive)

        let loadedArchive = try XCTUnwrap(store.load())
        XCTAssertEqual(loadedArchive, latestArchive)
        XCTAssertNil(loadedArchive.cursorSkinImageDataByRole[CursorSkinRole.normal.rawValue])
        XCTAssertEqual(loadedArchive.cursorSkinImageDataByRole[CursorSkinRole.link.rawValue], Data([0xBB, 0xCC]))
        XCTAssertEqual(
            FileManager.default.subpaths(atPath: temporaryDirectory.path),
            ["settings.json"]
        )
    }
}
