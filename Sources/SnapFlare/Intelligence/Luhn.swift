/// The check that the number of a bank card has to pass (ISO/IEC 7812): double every second digit
/// from the right, add the digits of what that gives, and the sum is a multiple of ten.
enum Luhn {
    /// Whether `digits`, which are all digits, pass the check. Nothing passes without digits.
    static func isValid(_ digits: [Int]) -> Bool {
        guard !digits.isEmpty else { return false }
        var sum = 0
        for (offset, digit) in digits.reversed().enumerated() {
            if offset % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }
}
