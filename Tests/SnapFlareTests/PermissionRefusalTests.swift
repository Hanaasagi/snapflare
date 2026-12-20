import Foundation
import ScreenCaptureKit
import Testing

@testable import SnapFlare

@Suite("PermissionRefusal")
struct PermissionRefusalTests {
    @Test("ScreenCaptureKit's error for a capture the user has not allowed is a refusal")
    func userDeclined() {
        let error = NSError(domain: SCStreamErrorDomain, code: -3801)
        #expect(PermissionRefusal.isRefusal(error))
    }

    @Test("it is the same error when it comes as the Swift value of the framework")
    func swiftValue() {
        let error: Error = SCStreamError(.userDeclined)
        #expect(PermissionRefusal.isRefusal(error))
    }

    @Test("the code of the SDK is the one the check has")
    func codeIsTheSDKs() {
        #expect(SCStreamError.Code.userDeclined.rawValue == -3801)
    }

    @Test("another error of ScreenCaptureKit is not")
    func otherCodes() {
        for code in [-3802, -3803, -3807, -3815, -3817] {
            let error = NSError(domain: SCStreamErrorDomain, code: code)
            #expect(!PermissionRefusal.isRefusal(error), "\(code)")
        }
    }

    @Test("the same number in another domain is not")
    func otherDomains() {
        for domain in [NSCocoaErrorDomain, NSPOSIXErrorDomain, "com.apple.example"] {
            #expect(!PermissionRefusal.isRefusal(NSError(domain: domain, code: -3801)), "\(domain)")
        }
    }

    @Test("the errors of the app are not")
    func appErrors() {
        #expect(!PermissionRefusal.isRefusal(CaptureEngine.Failure.displayNotFound))
        #expect(!PermissionRefusal.isRefusal(CaptureEngine.Failure.windowNotFound))
        #expect(!PermissionRefusal.isRefusal(ClipboardWriter.Failure.writeFailed))
    }
}
