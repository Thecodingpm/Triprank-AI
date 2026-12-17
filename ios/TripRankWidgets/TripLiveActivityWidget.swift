import ActivityKit
import SwiftUI
import WidgetKit

@available(iOS 16.1, *)
struct TripLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TripActivityAttributes.self) { context in
      TripLockScreenView(
        state: context.state,
        startTimestamp: context.attributes.startTimestamp
      )
      .activityBackgroundTint(Color(red: 0.06, green: 0.07, blue: 0.09))
      .activitySystemActionForegroundColor(Color.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          VStack(alignment: .leading, spacing: 2) {
            Text("SPEED")
              .font(.system(size: 10, weight: .bold))
              .foregroundColor(.gray)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
              Text(context.state.formattedSpeedValue)
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
              Text(context.state.speedUnit)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.gray)
            }
          }
        }

        DynamicIslandExpandedRegion(.trailing) {
          VStack(alignment: .trailing, spacing: 2) {
            Text("DISTANCE")
              .font(.system(size: 10, weight: .bold))
              .foregroundColor(.gray)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
              Text(context.state.formattedDistanceValue)
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
              Text(context.state.distanceUnit)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.gray)
            }
          }
        }

        DynamicIslandExpandedRegion(.bottom) {
          HStack {
            HStack(spacing: 6) {
              Circle()
                .fill(context.state.isPaused ? Color.orange : Color.green)
                .frame(width: 8, height: 8)
              Text(context.state.isPaused ? "PAUSED" : "RECORDING TRIP")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(context.state.isPaused ? .orange : .green)
            }
            Spacer()
            Text(context.state.formattedElapsed)
              .font(.system(size: 14, weight: .bold, design: .monospaced))
              .foregroundColor(.white)
          }
          .padding(.top, 4)
        }
      } compactLeading: {
        HStack(spacing: 4) {
          Image(systemName: "car.fill")
            .foregroundColor(Color(red: 0.96, green: 0.73, blue: 0.21))
          Text(context.state.formattedSpeedValue)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundColor(.white)
        }
      } compactTrailing: {
        Text("\(context.state.formattedDistanceValue) \(context.state.distanceUnit)")
          .font(.system(size: 12, weight: .semibold, design: .rounded))
          .foregroundColor(.white.opacity(0.9))
      } minimal: {
        Image(systemName: "car.fill")
          .foregroundColor(Color(red: 0.96, green: 0.73, blue: 0.21))
      }
      .keylineTint(Color(red: 0.96, green: 0.73, blue: 0.21))
    }
  }
}

@available(iOS 16.1, *)
private struct TripLockScreenView: View {
  let state: TripActivityAttributes.ContentState
  let startTimestamp: Date

  private let amberAccent = Color(red: 0.96, green: 0.73, blue: 0.21)

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        HStack(spacing: 6) {
          Image(systemName: "car.fill")
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(amberAccent)
          Text("TRIPRANK")
            .font(.system(size: 11, weight: .heavy))
            .tracking(1.1)
            .foregroundColor(.white)
        }
        Spacer()
        HStack(spacing: 5) {
          Circle()
            .fill(state.isPaused ? Color.orange : Color.green)
            .frame(width: 7, height: 7)
          Text(state.isPaused ? "PAUSED" : "LIVE DRIVE")
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.white.opacity(0.75))
        }
      }

      HStack(spacing: 12) {
        statColumn(
          label: "SPEED",
          value: state.formattedSpeedValue,
          unit: state.speedUnit
        )
        Divider().background(Color.white.opacity(0.14))
        statColumn(
          label: "DISTANCE",
          value: state.formattedDistanceValue,
          unit: state.distanceUnit
        )
        Divider().background(Color.white.opacity(0.14))
        VStack(spacing: 3) {
          Text("ELAPSED")
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.gray)
          if state.isPaused {
            Text(state.formattedElapsed)
              .font(.system(size: 20, weight: .heavy, design: .monospaced))
              .foregroundColor(.white)
          } else {
            Text(
              timerInterval: startTimestamp...Date.distantFuture,
              countsDown: false
            )
            .font(.system(size: 20, weight: .heavy, design: .monospaced))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
          }
        }
        .frame(maxWidth: .infinity)
      }
    }
    .padding(16)
  }

  private func statColumn(label: String, value: String, unit: String) -> some View {
    VStack(spacing: 3) {
      Text(label)
        .font(.system(size: 10, weight: .bold))
        .foregroundColor(.gray)
      HStack(alignment: .firstTextBaseline, spacing: 2) {
        Text(value)
          .font(.system(size: 20, weight: .heavy, design: .rounded))
          .foregroundColor(.white)
        Text(unit)
          .font(.system(size: 10, weight: .semibold))
          .foregroundColor(.gray)
      }
    }
    .frame(maxWidth: .infinity)
  }
}
