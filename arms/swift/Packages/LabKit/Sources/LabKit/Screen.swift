/// The four screens of SH1, in sidebar order, and "Due".
public enum LabScreen: String, CaseIterable, Identifiable, Sendable {
    case photos, board, reader, theme, due

    /// The four screens of the fixed spec, which the campaign's runners and snapshots walk.
    public static let allCases: [LabScreen] = [.photos, .board, .reader, .theme]
    /// What the sidebar and the tab bar list.
    public static let sidebar = allCases + [.due]

    /// The sidebar's selection matches rows by this, so it is the screen itself.
    public var id: LabScreen { self }
    public var title: String { rawValue.capitalized }

    /// The SF Symbol of the sidebar or tab item.
    public var symbol: String {
        switch self {
        case .photos: "photo.on.rectangle"
        case .board: "rectangle.split.3x1"
        case .reader: "book"
        case .theme: "paintpalette"
        case .due: "calendar"
        }
    }
}
