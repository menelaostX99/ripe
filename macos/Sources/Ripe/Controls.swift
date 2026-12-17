import AppKit
import SwiftUI
import RipeCore

/// What the panel shows beside the timer, shared with the key handler.
@MainActor
final class PanelState: ObservableObject {
  @Published var showOptions = false
  /// Typing a name for the mix that is playing.
  @Published var namingMix = false
  /// Bumped by the E key: the minutes field takes the keyboard.
  @Published var editRequest = 0
  /// Where the controls that answer to the scroll wheel sit, in `panelSpace`.
  var regions: [String: CGRect] = [:]

  func editMinutes() { editRequest += 1 }

  func reset() {
    showOptions = false
    namingMix = false
  }

  func region(at point: CGPoint) -> String? {
    regions.first { $0.value.contains(point) }?.key
  }
}

/// Tells the panel where a control sits, so a scroll over it can reach it.
@MainActor
struct RegionReporter: View {
  let id: String
  let ui: PanelState

  var body: some View {
    GeometryReader { geometry in
      let frame = geometry.frame(in: .named(panelSpace))
      Color.clear
        .onAppear { ui.regions[id] = frame }
        .onChange(of: frame) { ui.regions[id] = $0 }
    }
  }
}

/// A button that gives a little under the pointer.
struct PressStyle: ButtonStyle {
  var scale: CGFloat = 0.97

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? scale : 1)
      .brightness(configuration.isPressed ? -0.05 : 0)
      .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
  }
}

/// A quiet square button that is only an icon.
@MainActor
struct IconButton: View {
  let symbol: String
  var help: String = ""
  var selected = false
  var size: CGFloat = 36
  let action: () -> Void

  // A plain State, not the @State macro: the macro's plugin comes only
  // with the full Xcode, and Ripe builds with the Command Line Tools.
  private let hoveringState = State(initialValue: false)
  private var hovering: Bool {
    get { hoveringState.wrappedValue }
    nonmutating set { hoveringState.wrappedValue = newValue }
  }

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(Theme.font(size > 30 ? 13 : 11, .semibold))
        .foregroundColor(selected ? Theme.accent : Theme.fg)
        .frame(width: size, height: size)
        .background(
          RoundedRectangle(cornerRadius: Theme.corner)
            .fill((selected ? Theme.accent : Theme.fg).opacity(hovering ? 0.14 : (selected ? 0.12 : 0.06)))
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(PressStyle())
    .help(help)
    .onHover { hovering = $0 }
  }
}

/// The clock's digits: as wide as each other, so the clock does not shuffle
/// sideways, and on macOS 14 a digit that changes rolls over.
@MainActor
struct ClockText: View {
  let text: String
  let size: CGFloat

  var body: some View {
    let label = Text(text)
      .font(.system(size: size, weight: .light).monospacedDigit())
      .foregroundColor(Theme.fg)
    if #available(macOS 14.0, *) {
      if Theme.reduceMotion {
        label
      } else {
        label
          .contentTransition(.numericText(countsDown: true))
          .animation(.easeOut(duration: 0.3), value: text)
      }
    } else {
      label
    }
  }
}

/// One sound in the mix. A click adds or removes it; dragging across the
/// tile (or scrolling over it) sets how loud it is, and the tile fills to
/// that level. While its sound plays, the fill slowly breathes.
@MainActor
struct SoundTile: View {
  let label: String
  let symbol: String
  let active: Bool
  /// Playing right now, as opposed to merely picked for the next session.
  let sounding: Bool
  let level: Double
  /// 0 to 1 and back while the sound plays: a sign of life, not a meter.
  let breath: Double
  let width: CGFloat
  let onToggle: () -> Void
  let onLevel: (Double) -> Void

  private let hoveringState = State(initialValue: false)
  private var hovering: Bool {
    get { hoveringState.wrappedValue }
    nonmutating set { hoveringState.wrappedValue = newValue }
  }
  private let pressedState = State(initialValue: false)
  private var pressed: Bool {
    get { pressedState.wrappedValue }
    nonmutating set { pressedState.wrappedValue = newValue }
  }
  private let draggingState = State(initialValue: false)
  private var dragging: Bool {
    get { draggingState.wrappedValue }
    nonmutating set { draggingState.wrappedValue = newValue }
  }

  var body: some View {
    let ink = active ? Theme.fg : Theme.dim
    let plate = (active ? Theme.accent : Theme.fg)
      .opacity(pressed ? 0.2 : hovering ? (active ? 0.16 : 0.1) : (active ? 0.1 : 0.05))
    ZStack(alignment: .leading) {
      RoundedRectangle(cornerRadius: Theme.corner).fill(plate)
      if active {
        RoundedRectangle(cornerRadius: max(0, Theme.corner - 1))
          .fill(Theme.accent.opacity(sounding ? 0.22 + 0.16 * breath : 0.14))
          .frame(width: max(0, (width - 2) * CGFloat(max(0, min(1, level)))))
          .padding(1)
      }
      VStack(spacing: 4) {
        Image(systemName: symbol)
          .font(Theme.font(15))
          .frame(height: 20)
        Text(label)
          .font(Theme.font(11))
          .lineLimit(1)
          .truncationMode(.tail)
      }
      .foregroundColor(ink)
      .padding(.horizontal, 4)
      .frame(width: width)
      // With animations turned off the tile cannot breathe, so a dot says
      // that this sound is actually coming out of the speakers.
      if sounding && Theme.reduceMotion {
        Circle()
          .fill(Theme.accent)
          .frame(width: 5, height: 5)
          .padding(6)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
      }
    }
    .frame(width: width, height: 56)
    .overlay(
      RoundedRectangle(cornerRadius: Theme.corner)
        .strokeBorder(Theme.accent.opacity(active ? 0.55 : 0), lineWidth: 1)
    )
    .contentShape(Rectangle())
    .onHover { hovering = $0 }
    .gesture(
      DragGesture(minimumDistance: 0)
        .onChanged { value in
          pressed = true
          if !dragging && abs(value.translation.width) > 5 { dragging = true }
          if dragging { onLevel(max(0.05, min(1, Double(value.location.x / width)))) }
        }
        .onEnded { _ in
          if !dragging { onToggle() }
          dragging = false
          pressed = false
        }
    )
    .help(label)
  }
}

/// A saved mix: click to load it. The name is the user's own text, so it is
/// only ever drawn as plain text.
@MainActor
struct MixChip: View {
  let name: String
  let current: Bool
  let action: () -> Void

  private let hoveringState = State(initialValue: false)
  private var hovering: Bool {
    get { hoveringState.wrappedValue }
    nonmutating set { hoveringState.wrappedValue = newValue }
  }

  var body: some View {
    Button(action: action) {
      Text(name)
        .font(Theme.font(12))
        .lineLimit(1)
        .truncationMode(.tail)
        .foregroundColor(current ? Theme.fg : Theme.dim)
        .frame(maxWidth: 140)
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(
          RoundedRectangle(cornerRadius: Theme.corner)
            .fill((current ? Theme.accent : Theme.fg).opacity(hovering ? 0.16 : (current ? 0.12 : 0.06)))
        )
        .overlay(
          RoundedRectangle(cornerRadius: Theme.corner)
            .strokeBorder(Theme.accent.opacity(current ? 0.55 : 0), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(PressStyle())
    .onHover { hovering = $0 }
  }
}

@MainActor
struct OptionRow: View {
  let title: String
  let isOn: Bool
  let set: (Bool) -> Void

  var body: some View {
    HStack {
      Text(title)
        .font(Theme.font(13))
        .foregroundColor(Theme.fg)
        .lineLimit(1)
        .truncationMode(.tail)
      Spacer(minLength: 12)
      Toggle("", isOn: Binding(get: { isOn }, set: { set($0) }))
        .toggleStyle(.switch)
        .labelsHidden()
        .controlSize(.small)
        .tint(Theme.accent)
    }
    .frame(height: 38)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Theme.fg.opacity(0.07)).frame(height: 1)
    }
  }
}

/// A key and what it does, drawn as a keycap beside a word.
@MainActor
struct KeyHint: View {
  let key: String
  let label: String

  var body: some View {
    HStack(spacing: 5) {
      Text(key)
        .font(Theme.font(10, .bold))
        .foregroundColor(Theme.fg.opacity(0.75))
        .padding(.horizontal, 5)
        .frame(minWidth: 18, minHeight: 18)
        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.fg.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.fg.opacity(0.16), lineWidth: 1))
      Text(label)
        .font(Theme.font(10))
        .foregroundColor(Theme.fg.opacity(0.45))
    }
  }
}

/// Lays its children out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
  var spacing: CGFloat = 6

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let limit = proposal.width ?? .infinity
    var x: CGFloat = 0
    var y: CGFloat = 0
    var row: CGFloat = 0
    var widest: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > limit {
        x = 0
        y += row + spacing
        row = 0
      }
      widest = max(widest, x + size.width)
      x += size.width + spacing
      row = max(row, size.height)
    }
    return CGSize(width: proposal.width ?? widest, height: y + row)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    var y = bounds.minY
    var row: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > bounds.minX && x + size.width > bounds.maxX {
        x = bounds.minX
        y += row + spacing
        row = 0
      }
      view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
      x += size.width + spacing
      row = max(row, size.height)
    }
  }
}

/// SF Symbols standing in for Blanket's icons, which are SVG.
let soundSymbols: [String: String] = [
  "rain": "cloud.rain",
  "storm": "cloud.bolt.rain",
  "wind": "wind",
  "waves": "water.waves",
  "stream": "drop",
  "birds": "bird",
  "summer-night": "moon.stars",
  "fireplace": "flame",
  "coffee-shop": "cup.and.saucer",
  "city": "building.2",
  "train": "tram",
  "boat": "sailboat",
  "white-noise": "waveform",
  "pink-noise": "waveform.path",
]

func soundSymbol(_ id: String) -> String {
  let name = soundSymbols[id] ?? "speaker.wave.2"
  return NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? "speaker.wave.2" : name
}
