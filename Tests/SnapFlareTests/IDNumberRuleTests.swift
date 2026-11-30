import Foundation
import Testing

@testable import SnapFlare

struct IDNumberRuleTests {
    /// Numbers made up for these tests. The check character of each was worked out by hand from the
    /// weights of GB 11643, not by the code that is tested.
    private static let valid = [
        "110105199003070017",
        "310104200002291236",  // 29 February of a leap year
        "440306198511302143",
        "510107197504150881",
        "11010519900307005X",  // a check character that is a letter
        "11010519000101001X",  // the first day that is accepted
    ]

    private var now: Date { day(2026, 11, 30) }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func found(_ text: String, now: Date? = nil) -> [String] {
        IDNumberRule.matches(in: text, now: now ?? self.now).texts(in: text)
    }

    @Test("An ID number is found, and only the number", arguments: valid)
    func validNumbers(_ number: String) {
        #expect(found("身份证号：\(number)（有效期长期）") == [number])
    }

    @Test("A check character written in lower case counts")
    func lowerCaseCheckCharacter() {
        #expect(found("11010519900307005x") == ["11010519900307005x"])
    }

    @Test("Several numbers in a text are all found")
    func severalNumbers() {
        #expect(
            found("甲 110105199003070017 乙 440306198511302143")
                == ["110105199003070017", "440306198511302143"])
    }

    @Test(
        "A wrong check character or a changed digit is not an ID number",
        arguments: [
            "110105199003070018",  // the check character is 7
            "110105199003080017",  // the day is changed, the rest is not
            "210105199003070017",  // the region is changed
        ])
    func failsTheCheck(_ number: String) {
        #expect(found(number).isEmpty)
    }

    @Test(
        "A birth date that is not a day of the calendar is not an ID number, whatever the check",
        arguments: [
            "11010519900230001X",  // 30 February
            "110105199004310019",  // 31 April
            "110105190002290017",  // 29 February 1900: not a leap year
            "110105200102290010",  // 29 February 2001: not a leap year
        ])
    func notADay(_ number: String) {
        #expect(found(number).isEmpty)
    }

    @Test("Nobody is born after today")
    func notAfterToday() {
        #expect(found("110105202611290018") == ["110105202611290018"])
        #expect(found("110105202612010014").isEmpty)
        #expect(found("110105204912310018").isEmpty)
        #expect(found("110105204912310018", now: day(2050, 1, 1)) == ["110105204912310018"])
    }

    @Test("The day it is is a day someone can be born")
    func today() {
        #expect(found("110105202611290018", now: day(2026, 11, 29)) == ["110105202611290018"])
    }

    @Test(
        "A number in the middle of longer digits, or a shorter one, is left alone",
        arguments: [
            "9110105199003070017",  // a digit in front
            "1101051990030700171",  // a digit after
            "11010519900307001",  // 17 digits
            "010105199003070013",  // no region code starts with 0
            "110105189912310015",  // born before 1900
            "110105 19900307 0017",  // written in parts
            "110105-19900307-0017",
            "110105900307001",  // the 15 digits of before 1999
        ])
    func notTheShape(_ text: String) {
        #expect(found(text).isEmpty)
    }

    @Test("isValid refuses what is not 18 characters")
    func isValidChecksLength() {
        #expect(IDNumberRule.isValid("110105199003070017", now: now))
        #expect(!IDNumberRule.isValid("11010519900307001", now: now))
        #expect(!IDNumberRule.isValid("", now: now))
    }
}
