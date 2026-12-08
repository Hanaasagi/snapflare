import Foundation

/// Whether the characters of a text are those of a credential, whatever the words around it say
/// (F-103, ADR-029): "Xk9#mP2$vL8@qR4z", "ghp_16C7e42F292c6912E7710c838347Ae178B4a".
///
/// A credential made by a program is long, is made of the characters of a keyboard, has no blank
/// and mixes kinds of characters. That is all there is to see of it, and a good deal of what a
/// page shows looks the same: the id of a request, the number of an order, the name of a file or
/// of a site, a time zone, the name of a model. The text alone does not tell them from a
/// credential, so the kinds of text that are well known are left out here, and what is left is
/// what nothing else explains. A secret that a person made is shorter, and no shape tells it
/// from the many short names a page has, but for one: the password that a policy asks for. The
/// value of a label that says it is a secret (`SensitiveLabels`) is covered whatever it looks
/// like, and does not depend on this.
enum CredentialShape {
    /// The fewest and the most characters of a credential.
    private static let lengths = 12...128

    /// What a program makes is about this long or longer, and a text of this length with three
    /// kinds of characters (or two, with digits) is a credential. Below it the names that look
    /// like one are many ("status=200", "MacBookPro18,3"), and only what a policy of passwords
    /// asks for is a credential: a capital, a small letter, a digit and one of `signsOfAPolicy`.
    private static let longEnoughForThreeKinds = 16

    /// The signs that a policy of passwords lists, and that a person who must use a sign picks.
    private static let signsOfAPolicy = Set("!@#$%^&*")

    /// A text with one of these is code or data ("rgba(255,255,255,0.5)", "[1,2,3]", "a;b"), not a
    /// secret: no generator of passwords or of tokens puts a bracket, a comma or a semicolon in.
    private static let marksOfStructure = Set("()[]{}<>,;")

    /// A day, which a text may go on after (a time). Or a version, an amount of money (the
    /// recognizer drops the blank of "NT$ 1,288"), or an address of mail (a password may have an
    /// at sign in it, but not one that is followed by a domain).
    private static let notCredentials: [Pattern] = [
        Pattern(#"^(?:\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{4})"#),
        Pattern(#"^v?\d+(?:\.\d+){1,3}(?:[-+][A-Za-z0-9.]+)?$"#),
        Pattern(#"^[A-Za-z]{0,3}[$€£¥￥]?\d[\d.,]*[€£¥￥]?$"#),
        Pattern(#"^[^@\s]+@[^@\s]+\.[^@\s]+$"#),
    ]

    /// The identifiers that look like a credential and are well known not to be one:
    ///
    /// - hex digits in groups with hyphens between them: the id of a request (UUID), of a trace;
    /// - five groups of about 8, 4, 4, 4 and 12 characters, which is a UUID that the recognizer
    ///   misread in a place or two ("e" for "€", "1" for "l");
    /// - hex digits and colons, which is the address of a network card or of the internet;
    /// - capitals and digits in groups with hyphens between them, which is the number of an order
    ///   or of a part ("SKU-202612-1042", "TRC-9F3A-72B1-0C44").
    private static let identifiers: [Pattern] = [
        Pattern(#"^[0-9A-Fa-f]+(?:-[0-9A-Fa-f]+)+$"#),
        Pattern(#"^[^-\s]{6,9}(?:-[^-\s]{3,5}){3}-[^-\s]{9,13}$"#),
        Pattern(#"^[0-9A-Fa-f]*(?::[0-9A-Fa-f]*){2,}$"#),
        Pattern(#"^[A-Z]{2,6}(?:-[A-Z0-9]{2,})+$"#),
    ]

    /// What a person or a program called a thing, in words and digits, which a page shows in
    /// every place that has a name or a value to show:
    ///
    /// - names joined by dots that end in an extension or in a domain ("Annual_Report_2026.pdf",
    ///   "api.eu-west-2.example.com"), a site and what follows it, a path;
    /// - a time zone and a kind of content ("America/New_York", "application/json;charset=utf-8");
    /// - names of at most 12 characters joined by hyphens, underscores, dots or slashes, which are
    ///   a branch, a model, a suite of ciphers ("feature/login-v2", "TLS_AES_256_GCM_SHA384"): a
    ///   credential has a run of random characters between its joints that is longer than that
    ///   ("sk-live-4eC39HqLyjWDarjtT1zdp7dc");
    /// - words and then a number ("NSLocalizedDescription2");
    /// - a tag or a handle ("#DesignTeam2026", "@zhangsan2024").
    private static let names: [Pattern] = [
        Pattern(#"^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*\.[A-Za-z][A-Za-z0-9]{0,7}$"#),
        Pattern(#"^[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+[/?#]"#),
        Pattern(#"^[~.]{0,2}/[A-Za-z0-9_./-]+$"#),
        Pattern(#"^[A-Z][a-z]+(?:/[A-Z][A-Za-z_+-]+){1,2}$"#),
        Pattern(#"^[a-z]+/[a-z0-9.+-]+(?:;.*)?$"#),
        Pattern(#"^[A-Za-z0-9]{1,12}(?:[-_./][A-Za-z0-9]{1,12})+$"#),
        Pattern(#"^[A-Za-z][A-Za-z_-]*[0-9]{1,4}$"#),
        Pattern(#"^[@#][A-Za-z0-9_.-]+$"#),
    ]

    /// A key and its value that the recognizer read as one word because there is no blank after
    /// the colon or the equals sign ("Commit:a3f9c2e4b1d8", "order=6620901891554782",
    /// "Content-Type:application/json"), or the scheme of an address ("mailto:").
    private static let aKeyAndItsValue = Pattern(
        #"^(?:[A-Za-z][A-Za-z0-9_.-]{0,31}:|[A-Za-z_][A-Za-z0-9_.-]{0,31}=[^=])"#)

    static func looksLikeCredential(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The characters of a keyboard: the other scripts are words, and what is a number to
        // Unicode is not a digit of a credential ("三", "十" in a sentence).
        guard lengths.contains(value.count), value.allSatisfy(\.isASCII),
            !value.contains(where: \.isWhitespace), value.contains(where: \.isLetter),
            !value.contains(where: { marksOfStructure.contains($0) })
        else { return false }
        if aKeyAndItsValue.isMatch(value) { return false }
        if notCredentials.contains(where: { $0.isMatch(value) }) { return false }
        if identifiers.contains(where: { $0.isMatch(value) }) { return false }
        if names.contains(where: { $0.isMatch(value) }) { return false }
        let lower = value.contains(where: \.isLowercase)
        let upper = value.contains(where: \.isUppercase)
        let digit = value.contains(where: \.isNumber)
        let mark = value.contains { !$0.isLetter && !$0.isNumber }
        if value.count < longEnoughForThreeKinds {
            return lower && upper && digit && value.contains { signsOfAPolicy.contains($0) }
        }
        let kinds = [lower, upper, digit, mark].filter { $0 }.count
        return kinds >= 3 || (kinds >= 2 && digit)
    }
}
