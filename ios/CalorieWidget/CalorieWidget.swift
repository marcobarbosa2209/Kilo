import CoreText
import SwiftUI
import UIKit
import WidgetKit

/// Reads the App Group snapshot written by `CalorieWidgetSnapshot`.
/// The day boundary matches `DayBoundaryCalc`: subtract the offset, then
/// take the local calendar day. When that day id no longer matches, the
/// widget shows a placeholder instead of yesterday's intake.
private enum CalorieWidgetKeys {
    /// Per flavour, from the `ONT_APP_GROUP_ID` build setting via Info.plist,
    /// so a develop install never reads or clears the App Store build's data.
    static let appGroupId =
        Bundle.main.object(forInfoDictionaryKey: "ONTAppGroupId") as? String
        ?? "group.app.kilo.gym"
    /// The figures and the labels that describe them, as one JSON string
    /// (`CalorieWidgetSnapshot.encode`). One value is one write, so a
    /// reading is either the old snapshot or the new one, never a mix.
    static let snapshot = "ont_calorie_snapshot"
    /// The labels that depend only on the language, as one JSON string
    /// (`CalorieWidgetLabels.encodeLanguage`). A wipe keeps them.
    static let labels = "ont_calorie_labels"

    static func decode<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard
            let json = UserDefaults(suiteName: appGroupId)?.string(forKey: key),
            let data = json.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

private struct StoredLanguageLabels: Decodable {
    var title: String?
    var unit: String?
    var openApp: String?
    var description: String?
}

private struct StoredFigureLabels: Decodable {
    var goal: String?
    var accessibility: String?
}

private struct StoredMacro: Decodable {
    var g: Int
    var goalG: Int
}

private struct StoredMacros: Decodable {
    var carbs: StoredMacro
    var protein: StoredMacro
    var fat: StoredMacro
}

private struct StoredSnapshot: Decodable {
    var hasData: Bool
    var day: String
    var offsetMinutes: Int
    var consumed: Int
    var goal: Int
    var labels: StoredFigureLabels?
    var macros: StoredMacros?
    var next: String?
}

/// Copy the app writes in its own language (`CalorieWidgetLabels` in Dart),
/// so translations come through the ARB/Weblate pipeline. The English
/// fallbacks only cover the time before the app's first write.
private struct CalorieLabels {
    var title: String
    var unit: String
    var goal: String
    var accessibility: String
    var openApp: String
    var description: String

    /// The goal and VoiceOver lines come from `reading`, which decoded
    /// them from the same stored value as its figures.
    static func load(for reading: CalorieReading? = nil) -> CalorieLabels {
        let language = CalorieWidgetKeys.decode(
            StoredLanguageLabels.self,
            forKey: CalorieWidgetKeys.labels
        )
        func stored(_ value: String?, or fallback: String) -> String {
            guard let value = value, !value.isEmpty else { return fallback }
            return value
        }
        let consumed = reading?.consumed ?? 0
        let goal = reading?.goal ?? 0
        return CalorieLabels(
            title: stored(language?.title, or: "Calories"),
            unit: stored(language?.unit, or: "kcal"),
            goal: stored(reading?.goalLabel, or: "of \(goal)"),
            accessibility: stored(
                reading?.accessibilityLabel,
                or: "\(consumed) of \(goal) kilocalories"
            ),
            openApp: stored(language?.openApp, or: "Open the app"),
            description: stored(
                language?.description,
                or: "Today's calories eaten and your goal."
            )
        )
    }
}

private struct CalorieReading {
    var hasData: Bool
    var dayId: String
    var offsetMinutes: Int
    var consumed: Int
    var goal: Int
    var goalLabel: String? = nil
    var accessibilityLabel: String? = nil
    var macros: StoredMacros? = nil
    var next: String? = nil

    /// One read and one decode, so the day, the figures and their labels
    /// all come from the same write.
    static func load() -> CalorieReading {
        guard let stored = CalorieWidgetKeys.decode(
            StoredSnapshot.self,
            forKey: CalorieWidgetKeys.snapshot
        ) else {
            return CalorieReading(hasData: false, dayId: "", offsetMinutes: 0, consumed: 0, goal: 0)
        }
        return CalorieReading(
            hasData: stored.hasData,
            dayId: stored.day,
            offsetMinutes: stored.offsetMinutes,
            consumed: stored.consumed,
            goal: stored.goal,
            goalLabel: stored.labels?.goal,
            accessibilityLabel: stored.labels?.accessibility,
            macros: stored.macros,
            next: stored.next
        )
    }

    func isCurrent(at moment: Date) -> Bool {
        guard hasData, goal > 0, !dayId.isEmpty else { return false }
        return dayId == Self.dayId(for: moment, offsetMinutes: offsetMinutes)
    }

    func nextBoundary(after moment: Date) -> Date {
        let offset = Self.sanitisedOffset(offsetMinutes)
        let start = Self.logicalDayStart(for: moment, offsetMinutes: offset)
        let nextDay = Self.calendar.date(byAdding: .day, value: 1, to: start) ?? moment
        return nextDay.addingTimeInterval(TimeInterval(offset * 60))
    }

    /// Dart's `DateTime` is always Gregorian, so the day id has to be too.
    /// `Calendar.current` follows the device setting (Buddhist, Hebrew,
    /// Islamic, ...) and would format a different year and day.
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar
    }

    private static func sanitisedOffset(_ minutes: Int) -> Int {
        if minutes < 0 || minutes >= 24 * 60 { return 0 }
        return minutes
    }

    private static func logicalDayStart(for moment: Date, offsetMinutes: Int) -> Date {
        let offset = sanitisedOffset(offsetMinutes)
        let shifted = moment.addingTimeInterval(TimeInterval(-offset * 60))
        return calendar.startOfDay(for: shifted)
    }

    private static func dayId(for moment: Date, offsetMinutes: Int) -> String {
        let start = logicalDayStart(for: moment, offsetMinutes: offsetMinutes)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: start)
    }
}

private struct CalorieEntry: TimelineEntry {
    var date: Date
    var reading: CalorieReading
    var labels: CalorieLabels
    var showsNumbers: Bool
}

private struct CalorieProvider: TimelineProvider {
    func placeholder(in context: Context) -> CalorieEntry {
        CalorieEntry(
            date: Date(),
            reading: CalorieReading(hasData: false, dayId: "", offsetMinutes: 0, consumed: 0, goal: 0),
            labels: CalorieLabels.load(),
            showsNumbers: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (CalorieEntry) -> Void) {
        let reading = CalorieReading.load()
        let now = Date()
        completion(
            CalorieEntry(
                date: now,
                reading: reading,
                labels: CalorieLabels.load(for: reading),
                showsNumbers: reading.isCurrent(at: now)
            )
        )
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CalorieEntry>) -> Void) {
        let reading = CalorieReading.load()
        let labels = CalorieLabels.load(for: reading)
        let now = Date()
        let boundary = reading.nextBoundary(after: now)
        let current = CalorieEntry(
            date: now,
            reading: reading,
            labels: labels,
            showsNumbers: reading.isCurrent(at: now)
        )
        let expired = CalorieEntry(
            date: boundary,
            reading: reading,
            labels: labels,
            showsNumbers: false
        )
        completion(Timeline(entries: [current, expired], policy: .after(boundary)))
    }
}

/// Kilo design tokens (design/tokens.json), light and dark.
private enum K {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let bgRaised = dyn(0xFFFFFF, 0x1A1E26)
    static let ink = dyn(0x0B0D11, 0xF5F6F8)
    static let ink2 = dyn(0x565E6D, 0x9BA3B1)
    static let accent = dyn(0x2449DE, 0x6380F6)
    static let over = dyn(0xC4321C, 0xFF8068)
    static let track = dyn(0xECEEF2, 0x262B35)
    static let carbs = dyn(0x6380F6, 0xDDE5FF)
    static let protein = dyn(0x2449DE, 0x94ABFF)
    static let fat = dyn(0x11205F, 0x4368F0)
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// Archivo (text) and Archivo Narrow (numbers), read from the app's own
/// Flutter assets so the extension does not ship a second copy.
private enum KFont {
    private static let registered: Bool = {
        let appex = Bundle.main.bundleURL
        let app = appex.deletingLastPathComponent().deletingLastPathComponent()
        let dir = app.appendingPathComponent("Frameworks/App.framework/flutter_assets/assets/fonts/kilo")
        for name in ["Archivo-Variable.ttf", "ArchivoNarrow-Variable.ttf"] {
            CTFontManagerRegisterFontsForURL(dir.appendingPathComponent(name) as CFURL, .process, nil)
        }
        return true
    }()

    private static func make(_ family: String, _ size: CGFloat, _ weight: CGFloat) -> Font {
        _ = registered
        let wght = 0x7767_6874 // 'wght'
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: family,
            kCTFontVariationAttribute as UIFontDescriptor.AttributeName: [wght: weight],
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        if font.familyName != family {
            let fallback = Font.system(size: size, weight: weight >= 600 ? .bold : .regular)
            if #available(iOSApplicationExtension 16.0, *), family.contains("Narrow") {
                return fallback.width(.condensed)
            }
            return fallback
        }
        return Font(font)
    }

    static func num(_ size: CGFloat, bold: Bool = true) -> Font {
        make("Archivo Narrow", size, bold ? 700 : 500).monospacedDigit()
    }

    static func text(_ size: CGFloat) -> Font { make("Archivo", size, 400) }
}

private let grouping: NumberFormatter = {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    return f
}()

private func int(_ v: Int) -> String { grouping.string(from: NSNumber(value: v)) ?? "\(v)" }

private struct Ring: View {
    var fraction: Double
    var color: Color
    var width: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(K.track, lineWidth: width)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(width / 2)
    }
}

private struct CalorieWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: CalorieEntry

    private var r: CalorieReading { entry.reading }
    private var left: Int { r.goal - r.consumed }

    var body: some View {
        Group {
            if !entry.showsNumbers {
                placeholder
            } else if family == .systemMedium {
                medium
            } else {
                small
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackground()
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(left < 0 ? "Calories over" : "Calories left")
                .font(KFont.text(14))
                .foregroundStyle(K.ink2)
            Text(int(abs(left)))
                .font(KFont.num(52))
                .foregroundStyle(left < 0 ? K.over : K.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                Text("\(int(r.consumed)) of \(int(r.goal))")
                    .font(KFont.num(14, bold: false))
                    .foregroundStyle(K.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Ring(
                    fraction: Double(r.consumed) / Double(max(r.goal, 1)),
                    color: left < 0 ? K.over : K.accent,
                    width: 7
                )
                .frame(width: 54, height: 54)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(a11y))
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                hero
                Spacer(minLength: 0)
                if let next = r.next {
                    Text(next)
                        .font(KFont.text(14))
                        .foregroundStyle(K.ink2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let m = r.macros {
                VStack(alignment: .leading, spacing: 6) {
                    macro("Carbs", m.carbs, K.carbs)
                    macro("Protein", m.protein, K.protein)
                    macro("Fat", m.fat, K.fat)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(a11y))
    }

    private func macro(_ name: String, _ v: StoredMacro, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Ring(fraction: Double(v.g) / Double(max(v.goalG, 1)), color: color, width: 5)
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(KFont.text(13)).foregroundStyle(K.ink2)
                Text("\(int(v.g)) / \(int(v.goalG)) g")
                    .font(KFont.num(15))
                    .foregroundStyle(K.ink)
            }
        }
    }

    private var a11y: String {
        var s = left < 0
            ? "\(int(-left)) calories over. \(int(r.consumed)) of \(int(r.goal)) eaten."
            : "\(int(left)) calories left. \(int(r.consumed)) of \(int(r.goal)) eaten."
        if family == .systemMedium, let m = r.macros {
            s += " Carbs \(m.carbs.g) of \(m.carbs.goalG) grams. Protein \(m.protein.g) of \(m.protein.goalG) grams. Fat \(m.fat.g) of \(m.fat.goalG) grams."
            if let next = r.next { s += " \(next)." }
        }
        return s
    }

    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Calories left")
                .font(KFont.text(13))
                .foregroundStyle(K.ink2)
            Spacer(minLength: 0)
            Text("Open Kilo to see today")
                .font(KFont.text(13))
                .foregroundStyle(K.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    @ViewBuilder
    func widgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            padding(2).containerBackground(K.bgRaised, for: .widget)
        } else {
            padding(16).background(K.bgRaised)
        }
    }
}

struct CalorieProgressWidget: Widget {
    let kind = "CalorieProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CalorieProvider()) { entry in
            CalorieWidgetView(entry: entry)
        }
        .configurationDisplayName("Kilo")
        .description("Calories left today, your macros and the next workout.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct CalorieWidgetBundle: WidgetBundle {
    var body: some Widget {
        CalorieProgressWidget()
    }
}
