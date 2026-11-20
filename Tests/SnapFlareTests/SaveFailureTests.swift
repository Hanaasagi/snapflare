import Foundation
import Testing

@testable import SnapFlare

@Suite("SaveFailure")
struct SaveFailureTests {
    private func failure(_ error: any Error) -> SaveFailure {
        SaveFailure(
            folder: URL(fileURLWithPath: "/tmp/Shots", isDirectory: true), underlying: error)
    }

    @Test("a refused write is a permission problem, however the error is wrapped")
    func permissionProblems() {
        let wrapped = NSError(
            domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))]
        )
        let errors: [any Error] = [
            CocoaError(.fileWriteNoPermission), POSIXError(.EACCES), POSIXError(.EPERM), wrapped,
        ]

        for error in errors {
            #expect(failure(error).isPermissionDenied, "\(error)")
        }
    }

    @Test("other problems are not mistaken for a permission problem")
    func otherProblems() {
        let errors: [any Error] = [
            CocoaError(.fileWriteOutOfSpace), CocoaError(.fileNoSuchFile), POSIXError(.ENOSPC),
            ScreenshotFileWriter.Failure.noFreeName,
        ]

        for error in errors {
            #expect(!failure(error).isPermissionDenied, "\(error)")
        }
    }

    @Test("the folder is named the way Finder names it")
    func folderName() {
        #expect(failure(CocoaError(.fileNoSuchFile)).folderName == "Shots")
    }
}
