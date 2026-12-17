import SwiftUI
import WidgetKit

struct TripStreakSnapshot {
  static let appGroupId = "group.com.trippulse.tripPulseAi"

  let streakDays: Int
  let totalTrips: Int
  let overallScore: Double
  let lastTripDistance: Double
  let distanceUnit: String
  let lastTripScore: Double
  let lastTripAddress: String

  static let placeholder = TripStreakSnapshot(
    streakDays: 3,
    totalTrips: 12,
    overallScore: 91,
    lastTripDistance: 14.8,
    distanceUnit: "km",
    lastTripScore: 94,
    lastTripAddress: "Morning Commute"
  )

  static func loadFromSharedDefaults() -> TripStreakSnapshot {
    guard let defaults = UserDefaults(suiteName: appGroupId) else {
      return TripStreakSnapshot(
        streakDays: 0,
        totalTrips: 0,
        overallScore: 0,
        lastTripDistance: 0,
        distanceUnit: "km",
        lastTripScore: 0,
        lastTripAddress: "No recent trip"
      )
    }
    return TripStreakSnapshot(
      streakDays: defaults.integer(forKey: "widget_streak_days"),
      totalTrips: defaults.integer(forKey: "widget_total_trips"),
      overallScore: defaults.double(forKey: "widget_overall_score"),
      lastTripDistance: defaults.double(forKey: "widget_last_trip_distance"),
      distanceUnit: defaults.string(forKey: "widget_distance_unit") ?? "km",
      lastTripScore: defaults.double(forKey: "widget_last_trip_score"),
      lastTripAddress: defaults.string(forKey: "widget_last_trip_address") ?? "No recent trip"
    )
  }
}

struct TripStreakTimelineEntry: TimelineEntry {
  let date: Date
  let snapshot: TripStreakSnapshot
}

struct TripStreakTimelineProvider: TimelineProvider {
  func placeholder(in context: Context) -> TripStreakTimelineEntry {
    TripStreakTimelineEntry(date: Date(), snapshot: .placeholder)
  }

  func getSnapshot(
    in context: Context,
    completion: @escaping (TripStreakTimelineEntry) -> Void
  ) {
    let snapshot = context.isPreview
      ? TripStreakSnapshot.placeholder
      : TripStreakSnapshot.loadFromSharedDefaults()
    completion(TripStreakTimelineEntry(date: Date(), snapshot: snapshot))
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<TripStreakTimelineEntry>) -> Void
  ) {
    let now = Date()
    let snapshot = TripStreakSnapshot.loadFromSharedDefaults()
    let entry = TripStreakTimelineEntry(date: now, snapshot: snapshot)
    let nextRefresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
    completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
  }
}

struct TripStreakHomeWidget: Widget {
  let kind = "TripStreakHomeWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: TripStreakTimelineProvider()) { entry in
      TripStreakWidgetEntryView(entry: entry)
    }
    .configurationDisplayName("Driving Streak & Stats")
    .description("Track your daily driving streak, driver score, and latest trip.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

private struct TripStreakWidgetEntryView: View {
  @Environment(\.widgetFamily) private var family
  let entry: TripStreakTimelineEntry

  private let cardBg = Color(red: 0.05, green: 0.06, blue: 0.08)
  private let amber = Color(red: 0.96, green: 0.73, blue: 0.21)

  var body: some View {
    Group {
      switch family {
      case .systemMedium:
        mediumView
      default:
        smallView
      }
    }
    .widgetBackgroundCompat(cardBg)
  }

  private var smallView: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Image(systemName: "flame.fill")
          .font(.system(size: 18, weight: .bold))
          .foregroundColor(entry.snapshot.streakDays > 0 ? amber : .gray)
        Spacer()
        Text("SCORE \(Int(entry.snapshot.overallScore.rounded()))")
          .font(.system(size: 10, weight: .bold))
          .foregroundColor(.white.opacity(0.65))
      }

      Spacer()

      VStack(alignment: .leading, spacing: 2) {
        Text("\(entry.snapshot.streakDays)")
          .font(.system(size: 36, weight: .heavy, design: .rounded))
          .foregroundColor(.white)
        Text(entry.snapshot.streakDays == 1 ? "day streak" : "day streak")
          .font(.system(size: 12, weight: .semibold))
          .foregroundColor(.white.opacity(0.65))
      }

      Text("\(entry.snapshot.totalTrips) trips")
        .font(.system(size: 11, weight: .semibold))
        .foregroundColor(amber)
    }
    .padding(14)
  }

  private var mediumView: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 5) {
          Image(systemName: "flame.fill")
            .foregroundColor(entry.snapshot.streakDays > 0 ? amber : .gray)
          Text("STREAK")
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.white.opacity(0.65))
        }
        Spacer()
        Text("\(entry.snapshot.streakDays)")
          .font(.system(size: 38, weight: .heavy, design: .rounded))
          .foregroundColor(.white)
        Text("days in a row")
          .font(.system(size: 12, weight: .medium))
          .foregroundColor(.white.opacity(0.65))
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      Divider().background(Color.white.opacity(0.14))

      VStack(alignment: .leading, spacing: 6) {
        Text("LATEST DRIVE")
          .font(.system(size: 10, weight: .bold))
          .foregroundColor(.white.opacity(0.65))
        Text(
          String(
            format: "%.1f %@",
            entry.snapshot.lastTripDistance,
            entry.snapshot.distanceUnit
          )
        )
        .font(.system(size: 22, weight: .heavy, design: .rounded))
        .foregroundColor(.white)
        Text(entry.snapshot.lastTripAddress)
          .font(.system(size: 11, weight: .medium))
          .foregroundColor(.white.opacity(0.75))
          .lineLimit(1)
        Spacer()
        HStack(spacing: 10) {
          Text("Score \(Int(entry.snapshot.overallScore.rounded()))")
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(amber)
          Text("\(entry.snapshot.totalTrips) total")
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.white.opacity(0.6))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(14)
  }
}

private extension View {
  @ViewBuilder
  func widgetBackgroundCompat(_ color: Color) -> some View {
    if #available(iOS 17.0, *) {
      containerBackground(for: .widget) {
        color
      }
    } else {
      background(color)
    }
  }
}
