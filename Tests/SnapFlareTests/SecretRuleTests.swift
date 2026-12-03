import Testing

@testable import SnapFlare

struct SecretRuleTests {
    private func found(_ text: String) -> [String] {
        SecretRule.matches(in: text).texts(in: text)
    }

    /// Tokens in the forms real ones have, made up here from pieces: no line of the source is
    /// one of them, so that nothing that scans sources for secrets takes the tests for a leak.
    private enum Fake {
        static let githubClassic = "gh" + "p_" + "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        static let githubOauth = "gh" + "o_" + "a8Kd93LmQz71XvB02nHcT5RwYe46JuPoS1gA"
        static let githubFineGrained =
            "github_" + "pat_"
            + "11ABCDEFG0abcdefghijkl_0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJ"
        static let awsKeyId = "AKIA" + "IOSFODNN7EXAMPLE"
        static let awsSessionKeyId = "ASIA" + "IOSFODNN7EXAMPLE"
        static let googleKey = "AIza" + "SyA1b2C3d4E5f6G7h8I9j0K1l2M3n4O5p6Q"
        static let slackBot = "xox" + "b-123456789012-1234567890123-AbCdEfGhIjKlMnOpQrStUvWx"
        static let stripeLive = "sk_" + "live_" + "0123456789abcdefghijklmn"
        static let stripeRestricted = "rk_" + "test_" + "0123456789abcdefghijklmn"
        static let openAI = "sk-" + "proj-" + "Qm81xKd93LmQz71XvB02nHcT5RwYe46JuPoS1gAbCdEf"
        static let anthropic = "sk-" + "ant-api03-" + "Qm81xKd93LmQz71XvB02nHcT5RwYe46JuPoS1gAbCdEf"
        /// Keys that begin with `sk-` or `sk_` and are not the OpenAI or the Stripe form: many
        /// services name a secret key so, and write it with 16 to 30 characters, or a UUID.
        static let dashLive = "sk-" + "live-" + "51Hh3k2eZvKYlo2CQ9m"
        static let dashShort = "sk-" + "1234567890abcdef"
        static let underscore = "sk_" + "Qm81xKd93LmQz71XvB02nH"
        static let withAUUID = "sk-" + "550e8400-e29b-41d4-a716-446655440000"
        static let npm = "npm" + "_Q8KD93LMQZ71XVB02NHCT5RWYE46JUPOS1GA"
        static let gitlab = "glp" + "at-Qm81xKd93LmQz71XvB02"
        static let huggingFace = "hf" + "_Qm81xKd93LmQz71XvB02nHcT5RwYe46JuP"
        static let sendGrid = "SG" + ".Qm81xKd93LmQz71XvB02nH." + "cT5RwYe46JuPoS1gAbCdEfGhIjKlMn"
        static let jsonWebToken =
            "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9"
            + ".eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIn0"
            + ".SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        /// The secret key that the documentation of AWS shows as an example.
        static let awsSecretKey = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
        /// A line of the base 64 of a key.
        static let base64Line = "MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQC7VJTUt9Us8cKj"

        static let withABeginning = [
            githubClassic, githubOauth, githubFineGrained, awsKeyId, awsSessionKeyId, googleKey,
            slackBot, stripeLive, stripeRestricted, openAI, anthropic, dashLive, dashShort,
            underscore, withAUUID, npm, gitlab, huggingFace, sendGrid,
        ]
    }

    // MARK: A beginning the service gives

    @Test(
        "A token with the beginning its service gives it is found, and only the token",
        arguments: Fake.withABeginning)
    func knownBeginnings(_ token: String) {
        #expect(found("copy \(token) to the file") == [token])
    }

    @Test("The same token is found at the start and at the end of a text")
    func atTheEnds() {
        #expect(found(Fake.githubClassic) == [Fake.githubClassic])
        #expect(found("key: " + Fake.awsKeyId) == [Fake.awsKeyId])
    }

    @Test(
        "A beginning on its own, or with too little after it, is not a token",
        arguments: [
            "ghp_", "ghp_abc", "AKIA123", "AKIAIOSFODNN7", "sk-learn", "sk-short", "hf_hub",
            "xoxb-1", "npm_install", "glpat-x", "pk_live_not_a_secret_key", "SG.x.y",
        ])
    func tooLittle(_ text: String) {
        #expect(found("run \(text) now").isEmpty)
    }

    @Test(
        "A name that begins with sk- or sk_ and is not made like a key is not one",
        arguments: [
            // Words, and the key types of SSH (`sk-ssh-ed25519@openssh.com`).
            "sk-learn", "sk_buff", "sk_receive_queue_length_limit", "sk-ssh-ed25519@openssh.com",
            "sk-ecdsa-sha2-nistp256@openssh.com",
            // A file name and a slug: digits among words, no long run of characters.
            "sk_20241201_screenshot.png", "sk-1234-5678-abcd-efgh",
            // The place where a key goes, with nothing in it.
            "sk-xxxxxxxxxxxxxxxxxxxxxxxx", "sk-proj-xxxxxxxxxxxxxxxxxxxx",
            // The end of a longer word.
            "task-1234567890abcdef", "desk_1234567890abcdef",
        ])
    func namesThatBeginLikeAKey(_ text: String) {
        #expect(found("see \(text) here").isEmpty)
    }

    @Test("A key that begins with sk- is found with what is around it in the line")
    func skInALine() {
        #expect(found("api_key = \"\(Fake.dashLive)\"") == [Fake.dashLive])
        #expect(found("OPENAI=\(Fake.dashShort), next") == [Fake.dashShort])
        #expect(found("(\(Fake.underscore))") == [Fake.underscore])
    }

    @Test("A token that is the end of a longer word is not one")
    func notInTheMiddleOfAWord() {
        #expect(found("x" + Fake.githubClassic).isEmpty)
        #expect(found("1" + Fake.awsKeyId).isEmpty)
        // An access key ID is exactly 20 characters long.
        #expect(found(Fake.awsKeyId + "X").isEmpty)
    }

    @Test("A token that the recognizer read with a space in it is one token")
    func strayBlank() {
        // The system's recognizer reads long runs of characters with a blank in them now and then.
        let read = "ghp_0123456789ABCDEFGHIJKLHNOPORS TUVWXYZ"
        #expect(found(read) == [read])
        #expect(found("token \(read)") == [read])
    }

    @Test("A blank is only taken into the token when what follows it ends the line")
    func blankInTheMiddleOfALine() {
        let text = "ghp_0123456789ABCDEFGHIJKLHNOPORS TUVWXYZ was revoked"
        #expect(found(text) == ["ghp_0123456789ABCDEFGHIJKLHNOPORS"])
        #expect(
            found("ghp_0123456789ABCDEFGHIJKLHNOPORS T") == ["ghp_0123456789ABCDEFGHIJKLHNOPORS"])
    }

    // MARK: Forms of their own

    @Test("A JSON Web Token is found whole")
    func jsonWebToken() {
        #expect(found("Authorization: Bearer \(Fake.jsonWebToken)") == [Fake.jsonWebToken])
        #expect(found("cookie=\(Fake.jsonWebToken); path=/") == [Fake.jsonWebToken])
    }

    @Test(
        "The first line of a private key is found",
        arguments: [
            "-----BEGIN RSA PRIVATE KEY-----", "-----BEGIN PRIVATE KEY-----",
            "-----BEGIN OPENSSH PRIVATE KEY-----", "-----BEGIN EC PRIVATE KEY-----",
            "-----BEGIN PGP PRIVATE KEY BLOCK-----",
        ])
    func privateKeyLine(_ line: String) {
        #expect(found(line) == [line])
    }

    @Test("The line of a public key or a certificate is not a secret")
    func publicKeyLine() {
        #expect(found("-----BEGIN CERTIFICATE-----").isEmpty)
        #expect(found("-----BEGIN PUBLIC KEY-----").isEmpty)
    }

    // MARK: What follows a word that says it is a secret

    @Test(
        "What follows a word for a secret is found, and the word is not",
        arguments: [
            ("Authorization: Bearer abcDEF1234567890xyzQ", "abcDEF1234567890xyzQ"),
            ("curl -H 'Authorization: Bearer abcDEF1234567890xyzQ'", "abcDEF1234567890xyzQ"),
            ("API_KEY=k3y-v4lue-0123", "k3y-v4lue-0123"),
            (#"const apiKey = "AbC123xyz""#, "AbC123xyz"),
            ("export OPENAI_API_KEY=\"abc-123-def\"", "abc-123-def"),
            ("password=hunter2!", "hunter2!"),
            ("Password: Tr0ub4dor&3", "Tr0ub4dor&3"),
            (#""password": "s3cr3t-pass","#, "s3cr3t-pass"),
            ("db_passwd: Tr0ub4dor", "Tr0ub4dor"),
            ("AWS_SECRET_ACCESS_KEY=abcdEFGH", "abcdEFGH"),
            ("client_secret = 'a1b2c3d4'", "a1b2c3d4"),
            (#""access_token": "abc.def-123""#, "abc.def-123"),
            ("密码：Abc12345", "Abc12345"),
            ("口令: x7Yz9", "x7Yz9"),
            ("登录密码 = pa55w0rd", "pa55w0rd"),
            ("postgres://admin:p4ssw0rd@db.example.com:5432/app", "p4ssw0rd"),
            ("https://user:hunter2@example.com/path", "hunter2"),
        ])
    func afterAWord(_ text: String, _ secret: String) {
        #expect(found(text) == [secret])
    }

    @Test(
        "A word for a secret that has a space in it, as the labels of a page do, is a word for it",
        arguments: [
            ("API Key: 7f3a9c1d2b8e4f60a1b2c3d4e5f60718", "7f3a9c1d2b8e4f60a1b2c3d4e5f60718"),
            ("Secret Key: abcd1234efgh", "abcd1234efgh"),
            ("AWS Secret Access Key = a1b2c3d4e5", "a1b2c3d4e5"),
            ("Private key: M1gHc2Q3", "M1gHc2Q3"),
            ("api key: 'k3y-v4lue'", "k3y-v4lue"),
        ])
    func withASpace(_ text: String, _ secret: String) {
        #expect(found(text) == [secret])
    }

    @Test(
        "Words for a secret with nothing secret after them are left alone",
        arguments: [
            "token_count=128", "max_tokens: 4096", "Tokens: 1,024", "password:", "password: ",
            "password: required", "password: ********", "secret: <your-secret>", "token: ${TOKEN}",
            "api_key=null", "密码：", "密码：******", "bearer of bad news", "Bearer abc",
            "Bearer internationalization", "https://example.com:8080/path",
            "ssh://git@example.com/repo", "tokenizer: fast", "secretary: Jane Doe",
            "token_url: https://example.com/oauth/token",
        ])
    func nothingAfterTheWord(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test(
        "A space in the word is no reason to take what follows for a secret",
        arguments: [
            "API key rotation: weekly", "API Key:", "Secret Key: ", "private key: <paste it here>",
            "Access key: required", "Secret Keys: 1024", "public key: abcd1234ef",
            "monkey: bananas",
        ])
    func nothingAfterTheWordWithASpace(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test("A password of digits is found by its word; a token of digits is a count")
    func digits() {
        #expect(found("password=123456") == ["123456"])
        #expect(found("密码：123456") == ["123456"])
        #expect(found("token=123456").isEmpty)
        #expect(found("secret: 2024").isEmpty)
    }

    // MARK: A long string that looks random

    @Test(
        "A long string of mixed characters that look drawn at random is found",
        arguments: [
            Fake.awsSecretKey, Fake.base64Line,
            "Zx9Qw3Er5Ty7Ui1Op2As4Df6Gh8Jk0Lm5Nb3Vc",
            "kJ8f2Lm9Qx3Zr7Tv1Bn5Cw0Dy4Hs6Ag2Pe8Uo1Wi3Xk",
        ])
    func randomLooking(_ token: String) {
        #expect(found("value \(token) end") == [token])
    }

    @Test("The padding of base 64 is part of the string, and the name before an equals sign is not")
    func padding() {
        #expect(found("data \(Fake.base64Line)==") == [Fake.base64Line + "=="])
        #expect(found("FOO=\(Fake.awsSecretKey)") == [Fake.awsSecretKey])
    }

    @Test(
        "What is long and made of letters and digits, but is not random, is left alone",
        arguments: [
            // The slug of an address, a path, a name in the camel case, the name of a constant.
            "com/hc/en-us/articles/206390367-No-Scrolling-Arrows-When-Doing-A-Long-Scrolling-Capture",
            "workflow-tools/experiments/2026-12-01-m62-plan/landing_f103",
            "docs/architecture/decisions/2026-11-24-adr-019-sdk-stamp-and-window-look",
            "/Users/someone/Project/app/Sources/App/Editor/EditorWindowController.swift",
            "applicationDidFinishLaunching2NotificationHandlerForTheWindow",
            "EditorWindowControllerForTheScrollViewAnd2Tests",
            "MAX_RETRY_COUNT_FOR_THE_NETWORK_REQUEST_2_SECONDS",
            "this-is-a-long-kebab-case-slug-for-a-blog-post-2026-12-01",
            // Hashes and numbers of things: letters from a to f and digits only.
            "da39a3ee5e6b4b0d3255bfef95601890afd80709",
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
            "123e4567-e89b-12d3-a456-426614174000",
            "5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed",  // an address with the capitals of a check
            "20261201143508123456789012345678901234567890",
            // Not drawn: the same few characters again and again, and the alphabet in blocks.
            "aB1aB1aB1aB1aB1aB1aB1aB1aB1aB1aB1aB1aB1aB1",
            "ABCDEFGHIJKLMNOPabcdefghijklmnop0123456789",
            // A name with many capitals but no digit, and a number with a few letters in it.
            "NSURLSessionTaskMetricsDomainResolutionProtocolHTTPS",
            "20261201143508a1B2c3D4e5F6g7H8i9J0k1L2m3N4",
        ])
    func notRandom(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test("A string shorter than 32 characters is not taken for a secret by how it looks")
    func tooShortToLookAt() {
        #expect(found("Zx9Qw3Er5Ty7Ui1Op2As4Df6Gh8Jk0").isEmpty)
    }

    // MARK: Together

    @Test("Every secret of a text is found, in the order they are in it")
    func severalSecrets() {
        let text = "id \(Fake.awsKeyId), token \(Fake.githubClassic), password=hunter2!"
        #expect(found(text) == [Fake.awsKeyId, Fake.githubClassic, "hunter2!"])
    }

    @Test("A secret that two ways find is one match")
    func oneSecretTwoWays() {
        #expect(found("GITHUB_TOKEN=\(Fake.githubClassic)") == [Fake.githubClassic])
        #expect(found("Authorization: Bearer \(Fake.jsonWebToken)") == [Fake.jsonWebToken])
    }

    @Test("The matches are of the category secret")
    func category() {
        #expect(SecretRule.matches(in: Fake.githubClassic).map(\.category) == [.secret])
    }

    @Test(
        "Ordinary text, numbers and addresses are not secrets",
        arguments: [
            "Total: 1,234.56 USD  Order #A12345  2024-01-31 18:30", "The quick brown fox",
            "https://api.example.com/v1", "ORD-20261201-00128", "CUS-20261201-082",
            "客户编号 CUS-20261201-082 创建于2026-11-18 标准套餐", "2026-12-0114:35:08", "",
            "Pacific Time (UTC-08:00)", "30 seconds • HTTP 200", "工单 #10482",
        ])
    func nothing(_ text: String) {
        #expect(found(text).isEmpty)
    }
}
