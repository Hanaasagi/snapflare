/// The language the user asks the interface to speak (F-009, ADR-057).
///
/// What is stored is a stable identifier, never a translated name. A language is offered under its
/// own name ("English", "简体中文"), so it stays recognizable whatever the interface speaks; only
/// "follow the system" is a caption of the interface and goes through the String Catalog.
enum LanguagePreference: String, CaseIterable, Identifiable, Sendable {
    /// Whatever language macOS has in effect for this app, including a per-app choice made in
    /// System Settings. The default.
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    var id: String { rawValue }

    /// The name of a language in its own language; nil for "follow the system", whose name is a
    /// caption of the interface (`settings.general.language.system`).
    var endonym: String? {
        switch self {
        case .system: nil
        case .english: "English"
        case .simplifiedChinese: "简体中文"
        }
    }
}
