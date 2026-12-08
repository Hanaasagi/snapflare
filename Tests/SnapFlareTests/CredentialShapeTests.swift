import Testing

@testable import SnapFlare

/// Whether the characters of a text are those of a credential (ADR-029), and what looks like one
/// and is not. Every string here is made up.
struct CredentialShapeTests {
    @Test(
        "What a program makes of a secret is one: it mixes kinds of characters and has no blank",
        arguments: [
            "Xk9#mP2$vL8@qR4z", "aB3$kL9!mN2#pQ7x", "Tr0ub4dor&3xYz9Qw",
            "ghp_16C7e42F292c6912E7710c838347Ae178B4a", "sk-live-4eC39HqLyjWDarjtT1zdp7dc",
            "AKIAIOSFODNN7EXAMPLE", "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
            "9f8e7d6c5b4a39281706f5e4d3c2b1a0", "AbCdEfGh!IjKlMnOp", "k8Jd92LmXp3Qw-n4Vb7",
            "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9P",
        ])
    func credentials(_ text: String) {
        #expect(CredentialShape.looksLikeCredential(text), "\(text)")
    }

    @Test(
        "A day, a version, an amount, a phone and an address of mail or of the web are not secrets",
        arguments: [
            "2026-12-02", "2026-12-02T14:35:08Z", "02/12/2026 14:35:08", "v2.14.1", "2.0.1-rc1",
            "2.14.1-rc1.build.20261202123456", "USD1,234,567,890.00", "1.288,00€",
            "USD$123456789.00", "+86-138-0013-8000", "emily.parker2026@example.com",
            "https://example.com/a/b?c=1", "api.example.com",
        ])
    func notSecretsOfAnotherKind(_ text: String) {
        #expect(!CredentialShape.looksLikeCredential(text), "\(text)")
    }

    @Test(
        "The ids and numbers that are well known are not secrets, though they look like one",
        arguments: [
            "7c9e6679-7425-40de-944b-e07fc1f90ae7", "3F2504E0-4F89-11D3-9A0C-0305E82C3301",
            "00-4bf92f3577b34da6-01", "0123456789abcdef0123-5e8f0a1b2c3d", "TRC-9F3A-72B1-0C44",
            "ORD-2026120112345678901", "00:1A:2B:3C:4D:5E", "2001:db8:85a3::8a2e:370:7334",
        ])
    func wellKnownIdentifiers(_ text: String) {
        #expect(!CredentialShape.looksLikeCredential(text), "\(text)")
    }

    @Test("An id that the recognizer misread in a place or two is still an id")
    func aMisreadUUID() {
        // "e07fc1f90ae7" read as "€07tc190ae7", and "5e8f0a1b2c3d" as "5e8f0alb2c3dx".
        #expect(!CredentialShape.looksLikeCredential("7c9e6679-7425-40de-944b-€07tc190ae7"))
        #expect(!CredentialShape.looksLikeCredential("3f2b8c9a-1d4e-4a7b-9c6d-5e8f0alb2c3dx"))
    }

    @Test("A key and its value that were read as one word are not a secret")
    func aLabelAndItsValue() {
        #expect(!CredentialShape.looksLikeCredential("Commit:a3f9c2e4b1d8f7a2"))
        #expect(!CredentialShape.looksLikeCredential("Version：v2.14.1-rc1"))
        #expect(!CredentialShape.looksLikeCredential("mailto:someone@example.com"))
        #expect(!CredentialShape.looksLikeCredential("order=6620901891554782"))
        #expect(!CredentialShape.looksLikeCredential("x-request-id=abc123def456ghi"))
        #expect(!CredentialShape.looksLikeCredential("Content-Type:application/json"))
        // An equals sign in the middle of a credential, or at the end of one, is not a key.
        #expect(CredentialShape.looksLikeCredential("Xk9#mP2$vL8@qR4z=Tb5"))
        #expect(CredentialShape.looksLikeCredential("dGVzdC1zZWNyZXQtdmFsdWU9Xk9="))
    }

    @Test(
        "What a person or a program called a thing is not a secret, though it has the same marks",
        arguments: [
            "Annual_Report_2026.pdf", "screenshot20261208123456.png", "api.eu-west-2.example.com",
            "com.example.myapp2", "www.example.com/a?b=1", "/var/log/nginx/error2.log",
            "~/Library/Logs/app2.log", "America/Argentina/ComodRivadavia",
            "application/json;charset=utf-8", "application/vnd.api.v2+json",
            "feature/login-redesign-v2", "release-2026.12.08-r2",
            "TLS_AES_256_GCM_SHA384", "claude-3-5-sonnet-20241022", "organization-settings-v2",
            "NSLocalizedDescription2", "kube-system/coredns-5d78c9869d",
            "Organization-Settings-Page",
        ])
    func namesOfThings(_ text: String) {
        #expect(!CredentialShape.looksLikeCredential(text), "\(text)")
    }

    @Test("A sentence of another script is not a secret, whatever it has in it that is a number")
    func aSentenceOfAnotherScript() {
        // "三" and "十" are numbers to Unicode, "，" is a mark: two kinds and 17 characters.
        #expect(!CredentialShape.looksLikeCredential("会议改到下午三点，请提前十分钟到场"))
        #expect(!CredentialShape.looksLikeCredential("Xk9#mP2$vL8@qR4z，密码"))
    }

    @Test(
        "Short, long, blank, plain and one-kind texts are not secrets",
        arguments: [
            "Xk9#mP2$vL8", String(repeating: "aB3$", count: 33),
            "Xk9# mP2$vL8@qR4z", "correct horse battery", "2026120212345678", "13800001234",
            "37.7749,-122.4194", "1,234,567,890,123,456", "Hamburg", "abcdefghijklmnopqrstuvwxyz",
            "ABCDEFGH1234", "a3f9c2e4b1d8", "AbCdEfGhIjKlMnOpQr", "#DesignTeam2026", "",
            "rgba(255,255,255,0.5)", "Xk9(mP2)vL8[qR4z]", "a1B2c3D4e5F6g7;h8",
        ])
    func notCredentials(_ text: String) {
        #expect(!CredentialShape.looksLikeCredential(text), "\(text)")
    }

    @Test("A password of a policy is a secret from 12 characters: it has all four kinds")
    func aPasswordOfAPolicy() {
        #expect(CredentialShape.looksLikeCredential("Tr0ub4dor&3xYz9"))
        #expect(CredentialShape.looksLikeCredential("Welcome2024!"))
        // 11 characters. A sign that no policy lists. No capital, no small letter, no digit.
        #expect(!CredentialShape.looksLikeCredential("Welcome24!x"))
        #expect(!CredentialShape.looksLikeCredential("Tr0ub4dor+3xYz9"))
        #expect(!CredentialShape.looksLikeCredential("MacBookPro18,3"))
        #expect(!CredentialShape.looksLikeCredential("tr0ub4dor&3xyz9"))
        #expect(!CredentialShape.looksLikeCredential("TR0UB4DOR&3XYZ9"))
        #expect(!CredentialShape.looksLikeCredential("Trouble&DorxYzA"))
    }

    @Test(
        "A bracket, a comma or a semicolon is code or data, whatever else the text has",
        arguments: Array("()[]{}<>,;"))
    func structureIsNoCredential(mark: Character) {
        #expect(CredentialShape.looksLikeCredential("a1B2c3D4e5F6g7-h8"))
        #expect(!CredentialShape.looksLikeCredential("a1B2c3D4e5F6g7\(mark)h8"))
    }

    @Test("Two kinds of characters are a secret when they have digits and are 16 or more long")
    func twoKinds() {
        // 15 characters: no. 16: yes. Letters without a digit never are.
        #expect(!CredentialShape.looksLikeCredential("a3f9c2e4b1d8f7a"))
        #expect(CredentialShape.looksLikeCredential("a3f9c2e4b1d8f7a2"))
        #expect(!CredentialShape.looksLikeCredential("abcdefghijklmnopqrstuvwxyz"))
    }

    @Test("The blanks around a text do not matter")
    func trimmed() {
        #expect(CredentialShape.looksLikeCredential("  Xk9#mP2$vL8@qR4z \n"))
    }
}
