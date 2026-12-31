import Testing

@testable import SnapFlare

@Suite("AboutInfo")
struct AboutInfoTests {
    @Test("the version and the build come from the Info.plist")
    func readsBoth() {
        let info = AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "7",
        ])

        #expect(info.version == "0.1.0")
        #expect(info.build == "7")
        #expect(info.numbers?.version == "0.1.0")
        #expect(info.numbers?.build == "7")
    }

    @Test("the source commit comes from the custom key the build script writes")
    func commit() {
        let info = AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "1",
            "SnapFlareGitCommit": "8e56dd5-dirty",
        ])
        #expect(info.commit == "8e56dd5-dirty")
        // A build that did not record a commit (a scratch copy, a bare executable) has none.
        #expect(AboutInfo(infoDictionary: nil).commit == nil)
        #expect(
            AboutInfo(infoDictionary: ["CFBundleVersion": "1"]).commit == nil)
        #expect(
            AboutInfo(infoDictionary: ["SnapFlareGitCommit": ""]).commit == nil)
        #expect(
            AboutInfo(infoDictionary: ["SnapFlareGitCommit": 7]).commit == nil)
    }

    @Test("a bare executable has no Info.plist, so the version is unknown")
    func noInfoPlist() {
        let info = AboutInfo(infoDictionary: nil)

        #expect(info.version == nil)
        #expect(info.build == nil)
        #expect(info.numbers == nil)
    }

    @Test("the version is unknown unless both numbers are there")
    func needsBoth() {
        #expect(AboutInfo(infoDictionary: ["CFBundleShortVersionString": "0.1.0"]).numbers == nil)
        #expect(AboutInfo(infoDictionary: ["CFBundleVersion": "7"]).numbers == nil)
    }

    @Test("an empty number, or one that is not text, is missing")
    func unusableValues() {
        let empty = AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": "", "CFBundleVersion": "7",
        ])
        let notText = AboutInfo(infoDictionary: [
            "CFBundleShortVersionString": 1, "CFBundleVersion": ["7"],
        ])

        #expect(empty.numbers == nil)
        #expect(notText.numbers == nil)
    }
}
