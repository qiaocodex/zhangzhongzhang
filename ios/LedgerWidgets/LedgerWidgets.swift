import SwiftUI
import WidgetKit

private struct WidgetLine: Decodable {
  let label: String
  let value: String
}

private struct WidgetContent: Decodable {
  let title: String
  let value: String
  let caption: String
  let lines: [WidgetLine]
  let progress: Double?
  let progressText: String
  let quickAdd: Bool

  init(
    title: String,
    value: String = "",
    caption: String = "",
    lines: [WidgetLine] = [],
    progress: Double? = nil,
    progressText: String = "",
    quickAdd: Bool = false
  ) {
    self.title = title
    self.value = value
    self.caption = caption
    self.lines = lines
    self.progress = progress
    self.progressText = progressText
    self.quickAdd = quickAdd
  }

  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
    value = try values.decodeIfPresent(String.self, forKey: .value) ?? ""
    caption = try values.decodeIfPresent(String.self, forKey: .caption) ?? ""
    lines = try values.decodeIfPresent([WidgetLine].self, forKey: .lines) ?? []
    progress = try values.decodeIfPresent(Double.self, forKey: .progress)
    progressText = try values.decodeIfPresent(String.self, forKey: .progressText) ?? ""
    quickAdd = try values.decodeIfPresent(Bool.self, forKey: .quickAdd) ?? false
  }

  private enum CodingKeys: String, CodingKey {
    case title, value, caption, lines, progress, progressText, quickAdd
  }
}

private struct WidgetSnapshot: Decodable {
  let locale: String?
  let themeMode: String?
  let themeColor: UInt32?
  let widgets: [String: WidgetContent]
}

private enum WidgetSnapshotStore {
  static let appGroupIdentifier = "group.com.ledgerinhand.ledgerInHand"
  private static let snapshotKey = "widget_snapshot_v1"

  static func load() -> WidgetSnapshot? {
    guard let raw = UserDefaults(suiteName: appGroupIdentifier)?.string(forKey: snapshotKey),
      let data = raw.data(using: .utf8)
    else {
      return nil
    }
    return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
  }

  static func content(kind: String, snapshot: WidgetSnapshot?) -> WidgetContent {
    snapshot?.widgets[kind] ?? WidgetContent(
      title: WidgetCopy.title(kind: kind, locale: snapshot?.locale),
      value: kind == "quickAdd" ? "＋" : "—",
      caption: kind == "quickAdd"
        ? WidgetCopy.quickAddHint(locale: snapshot?.locale)
        : WidgetCopy.openHint(locale: snapshot?.locale),
      quickAdd: kind == "quickAdd"
    )
  }
}

/// 小组件内容直接读取 App 快照；首次安装尚无快照时使用系统语言。
private enum WidgetCopy {
  private static let titles: [String: [String: String]] = [
    "zh": [
      "cashflow": "收支速览", "netWorth": "净资产", "quickAdd": "快速记账",
      "budget": "预算", "recent": "最近交易", "dashboard": "仪表盘",
      "pace": "消费节奏", "streak": "记账连续",
    ],
    "zhHant": [
      "cashflow": "收支速覽", "netWorth": "淨資產", "quickAdd": "快速記帳",
      "budget": "預算", "recent": "最近交易", "dashboard": "儀表板",
      "pace": "消費節奏", "streak": "記帳連續",
    ],
    "en": [
      "cashflow": "Cash flow", "netWorth": "Net worth", "quickAdd": "Quick add",
      "budget": "Budget", "recent": "Recent activity", "dashboard": "Dashboard",
      "pace": "Spending pace", "streak": "Streak",
    ],
  ]

  private static func language(_ locale: String?) -> String {
    let identifier = (locale ?? Locale.preferredLanguages.first ?? "en")
      .replacingOccurrences(of: "_", with: "-")
      .lowercased()
    if identifier.hasPrefix("zh-hant") || identifier.contains("-tw") ||
      identifier.contains("-hk") || identifier.contains("-mo")
    {
      return "zhHant"
    }
    return identifier.hasPrefix("zh") ? "zh" : "en"
  }

  static func title(kind: String, locale: String?) -> String {
    let language = language(locale)
    return titles[language]?[kind] ?? titles["en"]?[kind] ?? "LedgerInHand"
  }

  static func openHint(locale: String?) -> String {
    switch language(locale) {
    case "zh": return "打开掌中账查看详情"
    case "zhHant": return "打開掌中賬查看詳情"
    default: return "Open LedgerInHand for details"
    }
  }

  static func quickAddHint(locale: String?) -> String {
    switch language(locale) {
    case "zh": return "点一下，立即记一笔"
    case "zhHant": return "點一下，立即記一筆"
    default: return "One tap to add a transaction"
    }
  }

  static func quickAction(locale: String?) -> String {
    switch language(locale) {
    case "zh": return "记一笔"
    case "zhHant": return "記一筆"
    default: return "Add transaction"
    }
  }

  static func description(kind: String, locale: String?) -> String {
    let title = title(kind: kind, locale: locale)
    switch language(locale) {
    case "zh": return "在主屏幕查看\(title)，数据来自掌中账。"
    case "zhHant": return "在主畫面查看\(title)，資料來自掌中賬。"
    default: return "View \(title) from LedgerInHand on your home screen."
    }
  }
}

private struct LedgerWidgetEntry: TimelineEntry {
  let date: Date
  let content: WidgetContent
  let themeColor: UInt32
  let themeMode: String
  let locale: String

  var accent: Color {
    Color(
      .sRGB,
      red: Double((themeColor >> 16) & 0xff) / 255,
      green: Double((themeColor >> 8) & 0xff) / 255,
      blue: Double(themeColor & 0xff) / 255,
      opacity: 1
    )
  }
}

private struct LedgerWidgetProvider: TimelineProvider {
  let kind: String

  func placeholder(in context: Context) -> LedgerWidgetEntry {
    makeEntry()
  }

  func getSnapshot(in context: Context, completion: @escaping (LedgerWidgetEntry) -> Void) {
    completion(makeEntry())
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<LedgerWidgetEntry>) -> Void
  ) {
    let now = Date()
    let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ??
      now.addingTimeInterval(1800)
    completion(Timeline(entries: [makeEntry(now: now)], policy: .after(next)))
  }

  private func makeEntry(now: Date = Date()) -> LedgerWidgetEntry {
    let snapshot = WidgetSnapshotStore.load()
    return LedgerWidgetEntry(
      date: now,
      content: WidgetSnapshotStore.content(kind: kind, snapshot: snapshot),
      themeColor: snapshot?.themeColor ?? 0x0E9F87,
      themeMode: snapshot?.themeMode ?? "system",
      locale: snapshot?.locale ?? Locale.preferredLanguages.first ?? "en"
    )
  }
}

private struct LedgerWidgetEntryView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.colorScheme) private var systemColorScheme
  let entry: LedgerWidgetEntry

  private var dark: Bool {
    switch entry.themeMode {
    case "dark": return true
    case "light": return false
    default: return systemColorScheme == .dark
    }
  }

  private var background: Color { dark ? .black : Color(white: 0.98) }
  private var primaryText: Color { dark ? .white : Color(white: 0.08) }
  private var secondaryText: Color { dark ? Color(white: 0.68) : Color(white: 0.42) }

  private var rowLimit: Int {
    switch family {
    case .systemSmall: return entry.content.value.isEmpty ? 2 : 0
    case .systemMedium: return 2
    default: return 4
    }
  }

  private var valueFont: Font {
    let size: CGFloat
    switch family {
    case .systemSmall: size = entry.content.quickAdd ? 42 : 25
    case .systemMedium: size = entry.content.quickAdd ? 46 : 29
    default: size = entry.content.quickAdd ? 54 : 35
    }
    return .system(size: size, weight: .bold, design: .rounded)
  }

  private var launchURL: URL {
    URL(string: entry.content.quickAdd
      ? "ledgerinhand://widget/quick-add"
      : "ledgerinhand://widget/open")!
  }

  var body: some View {
    ZStack(alignment: .topLeading) {
      RoundedRectangle(cornerRadius: 20, style: .continuous)
        .fill(background)
      VStack(alignment: .leading, spacing: family == .systemLarge ? 9 : 6) {
        RoundedRectangle(cornerRadius: 2)
          .fill(entry.accent)
          .frame(width: 34, height: 3)

        Text(entry.content.title)
          .font(.system(size: 12, weight: .semibold))
          .foregroundColor(secondaryText)
          .lineLimit(1)

        if !entry.content.value.isEmpty {
          Text(entry.content.value)
            .font(valueFont)
            .foregroundColor(entry.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }

        if !entry.content.caption.isEmpty {
          Text(entry.content.caption)
            .font(.system(size: family == .systemLarge ? 13 : 11))
            .foregroundColor(secondaryText)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
        }

        if let progress = entry.content.progress, family != .systemSmall {
          ProgressView(value: min(max(progress, 0), 1))
            .progressViewStyle(.linear)
            .accentColor(entry.accent)
          if !entry.content.progressText.isEmpty {
            Text(entry.content.progressText)
              .font(.system(size: 10))
              .foregroundColor(secondaryText)
              .lineLimit(1)
          }
        }

        if !entry.content.quickAdd {
          ForEach(Array(entry.content.lines.prefix(rowLimit).enumerated()), id: \.offset) { item in
            HStack(spacing: 8) {
              Text(item.element.label)
                .font(.system(size: family == .systemLarge ? 13 : 11))
                .foregroundColor(secondaryText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
              Text(item.element.value)
                .font(.system(size: family == .systemLarge ? 13 : 11, weight: .medium))
                .foregroundColor(primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
          }
        }

        Spacer(minLength: 0)

        if entry.content.quickAdd {
          HStack(spacing: 6) {
            Image(systemName: "plus.circle.fill")
              .foregroundColor(entry.accent)
            Text(WidgetCopy.quickAction(locale: entry.locale))
              .font(.system(size: 13, weight: .semibold))
              .foregroundColor(primaryText)
              .lineLimit(1)
              .minimumScaleFactor(0.75)
          }
          .frame(maxWidth: .infinity, alignment: .center)
        }
      }
      .padding(family == .systemLarge ? 18 : 14)
    }
    .overlay(
      RoundedRectangle(cornerRadius: 20, style: .continuous)
        .stroke(entry.accent.opacity(dark ? 0.85 : 0.25), lineWidth: dark ? 1.2 : 1)
    )
    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    .widgetURL(launchURL)
    .modifier(WidgetBackgroundModifier(color: background))
  }
}

private struct WidgetBackgroundModifier: ViewModifier {
  let color: Color

  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      content.containerBackground(color, for: .widget)
    } else {
      content.background(color)
    }
  }
}

private enum LedgerWidgetDefinition {
  static func make(kind: String) -> some WidgetConfiguration {
    let snapshot = WidgetSnapshotStore.load()
    return StaticConfiguration(kind: kind, provider: LedgerWidgetProvider(kind: kind)) { entry in
      LedgerWidgetEntryView(entry: entry)
    }
    .configurationDisplayName(
      Text(verbatim: WidgetCopy.title(kind: kind, locale: snapshot?.locale))
    )
    .description(
      Text(verbatim: WidgetCopy.description(kind: kind, locale: snapshot?.locale))
    )
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

private struct CashflowWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "cashflow") }
}

private struct NetWorthWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "netWorth") }
}

private struct QuickAddWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "quickAdd") }
}

private struct BudgetWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "budget") }
}

private struct RecentWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "recent") }
}

private struct DashboardWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "dashboard") }
}

private struct PaceWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "pace") }
}

private struct StreakWidget: Widget {
  var body: some WidgetConfiguration { LedgerWidgetDefinition.make(kind: "streak") }
}

@main
struct LedgerWidgetsBundle: WidgetBundle {
  @WidgetBundleBuilder
  var body: some Widget {
    CashflowWidget()
    NetWorthWidget()
    QuickAddWidget()
    BudgetWidget()
    RecentWidget()
    DashboardWidget()
    PaceWidget()
    StreakWidget()
  }
}
