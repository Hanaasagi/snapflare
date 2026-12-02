/// Phone numbers (F-103): mainland mobile numbers, landlines with their area code, and the
/// numbers of other countries, with the plus sign and the country code, or of North America
/// as it is written there.
///
/// The system's phone number detector is not used: it takes timestamps, serial numbers, QQ
/// numbers and dates for phone numbers. These patterns are strict about the number of digits,
/// and a number never starts or ends in the middle of a longer run of digits.
enum PhoneNumberRule {
    /// 11 digits, 1 and then 3 to 9: in one piece, or as 3-4-4 with a space or a hyphen between
    /// the parts; with or without +86 or 86 in front.
    private static let mobile = Pattern(
        #"(?<![0-9])(?:(?:\+|＋)?86[ -]?)?1[3-9][0-9][ -]?[0-9]{4}[ -]?[0-9]{4}(?![0-9])"#)

    /// A 3 or 4 digit area code that starts with 0, in parentheses or not, and then 7 or 8 digits,
    /// with a space or a hyphen between them or without. 400 and 800 numbers do not start with 0.
    /// Not in a longer token: the digits of a key or an id that has letters or an underscore
    /// next to them are not a number to call.
    private static let landline = Pattern(
        #"(?<![0-9A-Za-z_])(?:0[1-9][0-9]{1,2}|\(0[1-9][0-9]{1,2}\))[ -]?[0-9]{7,8}(?![0-9A-Za-z_])"#
    )

    /// A plus sign, the country code of 1 to 3 digits, and 2 to 5 groups of digits with a space,
    /// a hyphen or a dot between them, a group of them maybe in brackets. The brackets may be
    /// full-width: the system's recognizer reads them so. Whether there are 8 to 15 digits in all
    /// (the limit of the international form) is told afterwards.
    private static let international = Pattern(
        #"(?<![0-9A-Za-z])[+＋][ ]?[1-9][0-9]{0,2}(?:[ .\-－]?[(（]?[0-9]{1,5}[)）]?){2,5}(?![0-9])"#
    )

    /// The numbers of North America with no country code: 3 digits of area, 3 and 4, in groups
    /// with a space, a hyphen or a dot between them, the area maybe in brackets. Neither of the
    /// first two groups starts with 0 or 1, which dates, versions and addresses of networks
    /// mostly do. The areas that are service hotlines (`800` and the others of 8, and
    /// `400`, `500`, … as in China) are not personal numbers, as they are not for the mainland.
    ///
    /// A mark is needed after the area, as it is after the next 3, unless the area is in brackets:
    /// they stand for it, as in `(415)555-0138`. Without that, the 6 digits of a goods number
    /// such as `SKU-202612-1042` would be two groups.
    private static let northAmerican = Pattern(
        #"(?<![0-9A-Za-z+＋])(?:[(（](?![2-9]00|8)[2-9][0-9]{2}[)）][ .\-－]?|(?![2-9]00|8)[2-9][0-9]{2}[ .\-－])[2-9][0-9]{2}[ .\-－][0-9]{4}(?![0-9A-Za-z])"#
    )

    static func matches(in text: String) -> [SensitiveMatch] {
        let abroad = international.ranges(in: text).filter {
            (8...15).contains(text[$0].filter(\.isNumber).count)
        }
        let found =
            mobile.ranges(in: text) + landline.ranges(in: text) + abroad
            + northAmerican.ranges(in: text)
        return found.united().map { SensitiveMatch(category: .phoneNumber, range: $0) }
    }
}
