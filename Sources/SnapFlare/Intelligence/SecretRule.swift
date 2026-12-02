import Foundation

/// Secrets (F-103): the keys, tokens and passwords that let in whoever reads them. A line says it
/// in one of four ways, from the surest to the least sure:
///
/// 1. A token that begins the way the service that gives it says: `ghp_…`, `AKIA…`, `sk_live_…`.
/// 2. A token of a form of its own: a JSON Web Token, the first line of a private key.
/// 3. What follows a word that says it is one: `password=…`, `Bearer …`, `密码：…`, and the
///    password in the address `scheme://user:password@host`.
/// 4. A long string that looks drawn at random: capital and small letters mixed, digits among
///    them, many different characters, and not made of words.
///
/// The match is the secret and not the word before it. A secret that sits next to a label on a
/// page, with the label in a line of its own, is not found here: `LabeledValues` looks at labels.
///
/// The recognizer does not always read what is written: it sometimes puts a blank in a long run
/// of characters, and takes letters and digits for each other. Rules that want every character
/// right would miss such a token, so these go by how a token begins, and let the rest be as long
/// as it is.
enum SecretRule {
    static func matches(in text: String) -> [SensitiveMatch] {
        var found = knownBeginnings.flatMap { $0.ranges(in: text) }
            .map { withTheBlank($0, in: text) }
        found += jsonWebToken.ranges(in: text)
        found += privateKeyLine.ranges(in: text)
        found += bearer.ranges(in: text, group: 1)
        found += urlPassword.ranges(in: text, group: 1)
        for pattern in passwordWords {
            found += pattern.ranges(in: text, group: 1)
                .filter { isValue(text[$0], isPassword: true) }
        }
        for pattern in secretWords {
            found += pattern.ranges(in: text, group: 1)
                .filter { isValue(text[$0], isPassword: false) }
        }
        found += longToken.ranges(in: text).filter { looksDrawnAtRandom(text[$0]) }
        return found.united().map { SensitiveMatch(category: .secret, range: $0) }
    }

    // MARK: A beginning the service gives

    /// What the services say their tokens begin with, and the least a token that is not cut short
    /// is long. A token is not found in the middle of a longer word: no letter or digit comes
    /// before it. Nothing is asked of what comes after, a token with more characters than it
    /// should have is still one.
    private static let knownBeginnings: [Pattern] = [
        // GitHub: personal, OAuth, user, server and refresh tokens, and the fine-grained ones.
        #"gh[pousr]_[A-Za-z0-9]{20,}"#,
        #"github_pat_[A-Za-z0-9_]{20,}"#,
        // The key IDs of AWS: 4 letters that say what it is for and 16 more.
        #"(?:AKIA|ASIA|ABIA|ACCA|AGPA|AIDA|AIPA|ANPA|ANVA|AROA)[A-Z0-9]{16}(?![A-Za-z0-9])"#,
        // Google, Slack, Stripe.
        #"AIza[A-Za-z0-9_\-]{35}"#,
        #"xox[abeoprs]-[A-Za-z0-9\-]{10,}"#,
        #"xapp-[0-9]-[A-Za-z0-9\-]{10,}"#,
        #"[sr]k_(?:live|test)_[A-Za-z0-9]{16,}"#,
        // OpenAI and Anthropic.
        #"sk-(?:proj-|svcacct-|admin-|ant-[a-z0-9]+-)?[A-Za-z0-9_\-]{32,}"#,
        // Any other key that begins with `sk-` or `sk_`, which is how a secret key is named at
        // many services. Names of other things begin so too (`sk-learn`, `sk_buff`, the key type
        // `sk-ssh-ed25519`), and they are made of words. A key is not: it has a digit, and a run
        // of 12 letters and digits at least, which no word and no name made of words has.
        #"sk[-_](?=[A-Za-z0-9_\-]*[0-9])(?=[A-Za-z0-9_\-]*[A-Za-z0-9]{12})[A-Za-z0-9_\-]{16,}"#,
        // npm, PyPI, GitLab, Hugging Face, SendGrid.
        #"npm_[A-Za-z0-9]{36}"#,
        #"pypi-[A-Za-z0-9_\-]{50,}"#,
        #"glpat-[A-Za-z0-9_\-]{20,}"#,
        #"hf_[A-Za-z0-9]{30,}"#,
        #"SG\.[A-Za-z0-9_\-]{16,}\.[A-Za-z0-9_\-]{16,}"#,
    ].map { Pattern(#"(?<![A-Za-z0-9])"# + $0) }

    /// A blank and a short rest of a token, when that is all that is left of the line.
    private static let blankAndRest = Pattern(#" [A-Za-z0-9]{2,16}(?=[ \t]*$)"#)

    /// `range`, a token that begins as its service says, with what follows a blank in it: when
    /// the recognizer broke a token in two, the rest of it is the end of the line.
    private static func withTheBlank(
        _ range: Range<String.Index>, in text: String
    ) -> Range<String.Index> {
        guard let rest = blankAndRest.range(startingAt: range.upperBound, in: text) else {
            return range
        }
        return range.lowerBound..<rest.upperBound
    }

    // MARK: A form of its own

    /// Two parts that are JSON in base 64 (which is why both begin with `eyJ`), and the signature
    /// when there is one.
    private static let jsonWebToken = Pattern(
        #"(?<![A-Za-z0-9_\-])eyJ[A-Za-z0-9_\-]{8,}\.eyJ[A-Za-z0-9_\-]{8,}(?:\.[A-Za-z0-9_\-]{8,})?"#
    )

    /// The line before the base 64 of a private key. The lines of the key itself are one random
    /// looking string each, which `looksDrawnAtRandom` takes.
    private static let privateKeyLine = Pattern(
        #"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY(?: BLOCK)?-----"#)

    // MARK: After a word

    /// `Bearer` and a token with a digit in it (an ordinary word after "bearer" is not one).
    private static let bearer = Pattern(
        #"(?i)\bbearer[ \t]+((?=[A-Za-z0-9._~+/=\-]*[0-9])[A-Za-z0-9._~+/=\-]{16,})"#)

    /// The password of an address with a user in it: `scheme://user:password@host`.
    private static let urlPassword = Pattern(
        #"(?<![A-Za-z0-9+.\-])[A-Za-z][A-Za-z0-9+.\-]*://[^\s/:@]+:([^\s/@]+)@"#)

    /// A name with a word for a password in it, a colon or an equals sign, and the value up to
    /// the next blank, quote, comma or semicolon. A password of digits is a password.
    private static let passwordWords: [Pattern] = [
        assignment(words: "password|passwd|passphrase"),
        Pattern(#"(?:密码|口令)[ \t]*[:：=][ \t]*["“]?([^\s"”',;，；]{3,})"#),
    ]

    /// The same for the words for other secrets. A value that is a number is a count
    /// (`max_tokens: 4096`) and is not one. A key is written in code with no blank in it
    /// (`apiKey`, `API_KEY`, `api-key`) and on a page with one (`API Key`, `Secret Key`), and
    /// both are words for it.
    private static let secretWords: [Pattern] = [
        assignment(
            words: "secret|token|api[ _\\-]?key|access[ _\\-]?key|private[ _\\-]?key|secret key"),
        Pattern(#"(?:密钥|秘钥|私钥|令牌)[ \t]*[:：=][ \t]*["“]?([^\s"”',;，；]{3,})"#),
    ]

    /// The name may have more before the word (`db_password`) and, after a `_` or a `-`, more
    /// after it (`password_hash`); a word that goes on in letters is another word (`tokenizer`,
    /// `secretary`). The value is the group 1.
    private static func assignment(words: String) -> Pattern {
        Pattern(
            #"(?i)(?<![A-Za-z0-9])[A-Za-z0-9_\-]*(?:"# + words
                + #")s?(?:[_\-][A-Za-z0-9_\-]*)?["']?[ \t]*[:=：][ \t]*["']?([^\s"',;]{4,})"#)
    }

    /// What is written as the value of a word for a secret, and is not one: a word that stands
    /// for nothing, or for any value.
    private static let notValues: Set<String> = [
        "null", "nil", "none", "true", "false", "yes", "no", "on", "off", "undefined", "string",
        "required", "optional", "hidden", "masked", "redacted", "empty", "unset", "include",
        "omit", "bearer", "basic", "password", "secret", "token",
    ]

    private static func isValue(_ value: Substring, isPassword: Bool) -> Bool {
        guard value.contains(where: { $0.isLetter || $0.isNumber }) else { return false }
        // `<your-key>`, `${KEY}`, `{{ key }}`, `[REDACTED]`, `%s`: a place for a value.
        guard let first = value.first, !"<{[($%".contains(first) else { return false }
        guard !value.contains("://"), !notValues.contains(value.lowercased()) else { return false }
        return isPassword || value.contains(where: \.isLetter)
    }

    // MARK: A long string that looks random

    /// Letters, digits and `+/_-`, 32 or more, and the `=` that base 64 ends with. An `=` in the
    /// middle is not part of it: `cookie=eyJ…` is a name and its value.
    private static let longToken = Pattern(
        #"(?<![A-Za-z0-9+/_\-])[A-Za-z0-9+/_\-]{32,}={0,2}(?![A-Za-z0-9+/_\-=])"#)

    /// Whether `token` looks like a secret and not like what the names of things look like: git
    /// hashes, ids, paths, the slugs of addresses, names in the camel case. What those have in
    /// common, a drawn string has not:
    ///
    /// - It has a digit.
    /// - It has capital letters and small letters, 3 to 8 capitals in every 10 letters (a name of
    ///   a thing has 1 or 2: a few words that begin with one), and the letters change between
    ///   capital and small at least one time in five.
    /// - It has many different characters, evenly: 4.2 bits of entropy a character, where words
    ///   have about 3.5, and hex digits, which git hashes, UUIDs and checksums are made of, can
    ///   have 4 at the most.
    private static func looksDrawnAtRandom(_ token: Substring) -> Bool {
        let characters = Array(token)
        guard characters.contains(where: \.isNumber) else { return false }

        let letters = characters.filter(\.isLetter)
        guard letters.count >= 16 else { return false }
        let capitals = Double(letters.filter(\.isUppercase).count) / Double(letters.count)
        guard (0.3...0.8).contains(capitals) else { return false }
        let changes = zip(letters, letters.dropFirst())
            .filter { $0.isUppercase != $1.isUppercase }.count
        guard Double(changes) / Double(letters.count - 1) >= 0.2 else { return false }

        let counts = Dictionary(grouping: characters, by: { $0 }).mapValues(\.count)
        let total = Double(characters.count)
        let entropy = -counts.values.reduce(0.0) { sum, count in
            let share = Double(count) / total
            return sum + share * log2(share)
        }
        return entropy >= 4.2
    }
}
