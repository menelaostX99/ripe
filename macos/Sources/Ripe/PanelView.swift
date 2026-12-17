import AppKit
import SwiftUI
import RipeCore

/// The popover under the menu bar icon: the timer on the left, the
/// soundscape (or the options) on the right, and every key along the bottom.
@MainActor
struct PanelView: View {
  @ObservedObject var store: RipeStore
  @ObservedObject var ui: PanelState
  let shortcut: GlobalShortcut

  var body: some View {
    VStack(spacing: 16) {
      HStack(alignment: .top, spacing: 22) {
        TimerColumn(store: store, ui: ui)
          .frame(width: 250)
        Rectangle()
          .fill(Theme.fg.opacity(0.08))
          .frame(width: 1)
          .frame(maxHeight: .infinity)
        MixColumn(store: store, ui: ui, shortcut: shortcut)
          .frame(width: 352)
      }
      .fixedSize(horizontal: false, vertical: true)
      Rectangle()
        .fill(Theme.fg.opacity(0.08))
        .frame(height: 1)
      KeyHints()
    }
    .padding(20)
    .coordinateSpace(name: panelSpace)
  }
}

// ---------------------------------------------------------------- timer

@MainActor
struct TimerColumn: View {
  @ObservedObject var store: RipeStore
  @ObservedObject var ui: PanelState
  // A plain State, not the @State macro: the macro's plugin comes only
  // with the full Xcode, and Ripe builds with the Command Line Tools.
  private let ctaHoverState = State(initialValue: false)
  private var ctaHover: Bool {
    get { ctaHoverState.wrappedValue }
    nonmutating set { ctaHoverState.wrappedValue = newValue }
  }

  var body: some View {
    VStack(spacing: 16) {
      PhaseTabs(store: store)
      Dial(store: store)
      controls
      VStack(spacing: 8) {
        MinutesStepper(store: store, ui: ui)
        presets
      }
    }
  }

  private var ctaTitle: String {
    L.t(store.running ? "action.pause" : store.paused ? "action.resume" : "action.start")
  }

  private var controls: some View {
    HStack(spacing: 6) {
      // The one loud thing in the panel.
      Button {
        store.toggle()
      } label: {
        HStack(spacing: 9) {
          Image(systemName: store.running ? "pause.fill" : "play.fill")
            .font(Theme.font(12))
          Text(ctaTitle)
            .font(Theme.font(15, .bold))
        }
        .foregroundColor(Theme.onAccent)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(
          RoundedRectangle(cornerRadius: Theme.corner)
            .fill(Theme.accent)
            .brightness(ctaHover ? 0.06 : 0)
        )
        .contentShape(Rectangle())
      }
      .buttonStyle(PressStyle())
      .onHover { ctaHover = $0 }

      IconButton(symbol: "forward.end.fill", help: L.t("action.skip." + store.phase.rawValue)) {
        store.skip()
      }
      IconButton(symbol: "arrow.counterclockwise", help: L.t("action.reset")) {
        store.reset()
      }
      .opacity(store.idle ? 0.4 : 1)
    }
  }

  private var presets: some View {
    HStack(spacing: 2) {
      ForEach(Model.presets[store.phase] ?? [], id: \.self) { minutes in
        let selected = store.sessionMinutes == minutes
        Button {
          store.setLength(minutes)
        } label: {
          Text(L.number(minutes))
            .font(Theme.font(12, selected ? .semibold : .regular))
            .foregroundColor(selected ? Theme.fg : Theme.dim)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.fg.opacity(selected ? 0.12 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
      }
    }
  }
}

/// Focus or break: two halves with a thumb that slides between them.
@MainActor
struct PhaseTabs: View {
  @ObservedObject var store: RipeStore

  private let inset: CGFloat = 3
  private var half: CGFloat { (250 - inset * 2) / 2 }

  var body: some View {
    ZStack(alignment: .leading) {
      RoundedRectangle(cornerRadius: Theme.corner)
        .fill(Theme.fg.opacity(0.06))
      RoundedRectangle(cornerRadius: max(0, Theme.corner - inset))
        .fill(Theme.fg.opacity(0.14))
        .frame(width: half, height: 32 - inset * 2)
        .offset(x: inset + (store.phase == .rest ? half : 0))
        .animation(Theme.reduceMotion ? nil : .easeOut(duration: 0.18), value: store.phase)
      HStack(spacing: 0) {
        ForEach(Phase.allCases, id: \.self) { phase in
          let current = store.phase == phase
          Text(L.t("phase." + phase.rawValue))
            .font(Theme.font(13, current ? .bold : .regular))
            .foregroundColor(current ? Theme.fg : Theme.dim)
            .frame(width: half, height: 32 - inset * 2)
            .contentShape(Rectangle())
            .onTapGesture { store.selectPhase(phase) }
        }
      }
      .padding(.horizontal, inset)
    }
    .frame(height: 32)
  }
}

/// The dial: a ring that empties clockwise, a minute track inside it, and
/// the time in the middle. Clicking it starts or pauses.
@MainActor
struct Dial: View {
  @ObservedObject var store: RipeStore

  /// How long the wind-up at the start of a session takes.
  static let windLength = 0.8
  /// How long the ring of light at the end of a phase takes.
  static let rippleLength = 0.6

  private let size: CGFloat = 212

  /// The wind-up or the ripple is playing: frames at the display's own rate.
  private var animating: Bool {
    let now = Date()
    if let started = store.startedAt, now.timeIntervalSince(started) < Dial.windLength + 0.1 { return true }
    if let finished = store.finishedAt, now.timeIntervalSince(finished) < Dial.rippleLength + 0.1 { return true }
    return false
  }

  var body: some View {
    let animating = self.animating
    // A running clock moves slowly and needs few frames; the wind-up and
    // the ripple get every frame the display can show.
    let schedule: AnimationTimelineSchedule = .animation(
      minimumInterval: animating ? nil : 1.0 / 30.0,
      paused: !animating && !store.running)
    return Button {
      store.toggle()
    } label: {
      TimelineView(schedule) { context in
        face(at: context.date)
      }
      .frame(width: size, height: size)
      .contentShape(Circle())
    }
    .buttonStyle(PressStyle(scale: 0.98))
  }

  private func face(at date: Date) -> some View {
    let t = date.timeIntervalSince1970 * 1000
    let reduce = Theme.reduceMotion
    let remaining = 1 - store.progress(at: t)

    // Starting a session winds the dial up like a kitchen timer: the ring
    // and its minute marks sweep round to full, then the clock takes over.
    let sinceStart = store.startedAt.map { date.timeIntervalSince($0) } ?? -1
    let winding = !reduce && store.running && sinceStart >= 0 && sinceStart < Dial.windLength
    let wind = winding ? Ease.inOutCubic(sinceStart / Dial.windLength) : 1

    // A phase ran out with the panel open: one ring of light leaves the dial.
    let sinceEnd = store.finishedAt.map { date.timeIntervalSince($0) } ?? -1
    let rippling = !reduce && sinceEnd >= 0 && sinceEnd < Dial.rippleLength

    let drawing = DialDrawing(
      size: size,
      remaining: remaining,
      wind: wind,
      winding: winding,
      ripple: rippling ? Ease.outCubic(sinceEnd / Dial.rippleLength) : nil,
      idle: store.idle,
      running: store.running,
      paused: store.paused,
      color: store.phase == .focus ? Theme.accent : Theme.fg,
      fg: Theme.fg,
      accent: Theme.accent
    )
    return ZStack {
      Canvas { context, _ in drawing.draw(in: &context) }
      center(at: t)
    }
    .frame(width: size, height: size)
  }

  private func center(at t: Double) -> some View {
    let clock = Model.clock(store.remainingMs(at: t))
    let progress = store.progress(at: t)
    let color = store.phase == .focus ? Theme.accent : Theme.fg
    return VStack(spacing: 3) {
      // The tomato ripens with the session: it fills from the bottom and
      // its colour deepens from pale to full.
      TomatoView(level: store.idle ? 1 : progress,
                 color: store.idle ? Theme.dim : color.opacity(0.35 + 0.65 * progress))
        .frame(width: 22, height: 22)
        .opacity(store.paused ? 0.55 : 1)
      Color.clear.frame(height: 2)
      Text(stateLabel.uppercased())
        .font(Theme.font(11, .bold))
        .tracking(2)
        .foregroundColor(store.running ? color : Theme.dim)
      ClockText(text: clock, size: clock.count > 5 ? 32 : 42)
        .opacity(store.paused ? 0.55 : 1)
      Text(detailLabel)
        .font(Theme.font(12))
        .foregroundColor(Theme.dim)
    }
  }

  private var stateLabel: String {
    if store.paused { return L.t("state.paused") }
    if store.running { return L.t("state." + store.phase.rawValue) }
    return L.t("state.ready")
  }

  private var detailLabel: String {
    store.running
      ? L.t("ends", L.time(store.timer.endsAt))
      : L.t("length", L.number(store.sessionMinutes))
  }
}

/// Everything around the dial's clock, drawn in one pass on a canvas so a
/// frame costs little and every frame of the wind-up can be shown.
struct DialDrawing {
  let size: CGFloat
  let remaining: Double
  let wind: Double
  let winding: Bool
  /// How far the ring of light has spread, 0 to 1, or nil.
  let ripple: Double?
  let idle: Bool
  let running: Bool
  let paused: Bool
  let color: Color
  let fg: Color
  let accent: Color

  private let stroke: CGFloat = 5
  private var orbit: CGFloat { (size - stroke) / 2 - 4 }
  private var center: CGPoint { CGPoint(x: size / 2, y: size / 2) }

  /// A point on a circle round the centre, `angle` radians clockwise from
  /// the top.
  private func point(_ angle: Double, _ radius: CGFloat) -> CGPoint {
    CGPoint(x: center.x + radius * CGFloat(sin(angle)), y: center.y - radius * CGFloat(cos(angle)))
  }

  private func dot(_ at: CGPoint, _ diameter: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: at.x - diameter / 2, y: at.y - diameter / 2, width: diameter, height: diameter))
  }

  func draw(in context: inout GraphicsContext) {
    let shown = max(0, min(1, winding ? wind : remaining))
    let head = 2 * Double.pi * (1 - shown)

    if let ripple = ripple {
      let radius = (size - 8) / 2 * CGFloat(1 + 0.16 * ripple)
      context.stroke(dot(center, radius * 2), with: .color(accent.opacity(0.7 * (1 - ripple))), lineWidth: 2)
    }

    // Sixty minute marks: minutes still to run stay lit, spent ones go dark.
    for index in 0..<60 {
      let major = index % 5 == 0
      let at = Double(index) / 60
      let live = (idle || at >= 1 - remaining - 0.0001) && at >= 1 - wind - 0.0001
      let width: CGFloat = major ? 2 : 1
      let height: CGFloat = major ? 7 : 4
      let mark = Path(roundedRect: CGRect(x: -width / 2, y: -(size / 2 - 18), width: width, height: height),
                      cornerRadius: width / 2)
        .applying(CGAffineTransform(rotationAngle: CGFloat(at * 2 * Double.pi))
          .concatenating(CGAffineTransform(translationX: center.x, y: center.y)))
      context.fill(mark, with: .color(fg.opacity(live ? (major ? 0.5 : 0.26) : 0.08)))
    }

    // The track, and the ring from its head round to the top.
    context.stroke(dot(center, orbit * 2), with: .color(fg.opacity(0.09)), lineWidth: stroke)
    if shown > 0.001 {
      var arc = Path()
      let steps = max(2, Int(shown * 360))
      for step in 0...steps {
        let angle = head + (2 * Double.pi - head) * Double(step) / Double(steps)
        if step == 0 { arc.move(to: point(angle, orbit)) } else { arc.addLine(to: point(angle, orbit)) }
      }
      context.stroke(arc, with: .color(color.opacity(paused ? 0.5 : 1)),
                     style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round))
    }

    // A comet's tail behind the head: dots that shrink and fade along the
    // path it has just travelled, never back past the top.
    if running && !winding {
      for index in 0..<14 {
        let angle = head - Double(index + 1) * 0.034
        guard angle > 0 else { continue }
        let diameter = stroke * CGFloat(1 - Double(index) / 20)
        context.fill(dot(point(angle, orbit), diameter), with: .color(color.opacity(0.6 * (1 - Double(index) / 14))))
      }
    }

    // The head of the ring, with a soft halo.
    if !idle {
      context.fill(dot(point(head, orbit), 22), with: .color(color.opacity(0.22)))
      context.fill(dot(point(head, orbit), 11), with: .color(color))
    }
  }
}

/// The length of the session: minus and plus buttons around a number that
/// can be typed into or scrolled over. At rest it sets the saved length;
/// during a session it moves that session only.
@MainActor
struct MinutesStepper: View {
  @ObservedObject var store: RipeStore
  @ObservedObject var ui: PanelState
  private let textState = State(initialValue: "")
  private var text: String {
    get { textState.wrappedValue }
    nonmutating set { textState.wrappedValue = newValue }
  }
  @FocusState private var focused: Bool

  private var range: ClosedRange<Int> { Model.limits[store.phase] ?? 1...180 }
  private var value: Int { store.sessionMinutes }

  var body: some View {
    HStack(spacing: 6) {
      IconButton(symbol: "minus", size: 26) { bump(-1) }
        .opacity(value > range.lowerBound ? 1 : 0.4)
      field
      IconButton(symbol: "plus", size: 26) { bump(1) }
        .opacity(value < range.upperBound ? 1 : 0.4)
      Text(L.t("unit.min"))
        .font(Theme.font(12))
        .foregroundColor(Theme.dim)
        .padding(.leading, 4)
    }
  }

  private var field: some View {
    let box = TextField("", text: textState.projectedValue)
      .textFieldStyle(.plain)
      .font(Theme.font(13, .bold).monospacedDigit())
      .multilineTextAlignment(.center)
      .frame(width: 46, height: 26)
      .background(RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.fg.opacity(focused ? 0.1 : 0.06)))
      .overlay(
        RoundedRectangle(cornerRadius: Theme.corner)
          .strokeBorder(focused ? Theme.accent : Theme.fg.opacity(0.12), lineWidth: 1)
      )
      .focused($focused)
    let typed = box
      .onSubmit { submit() }
      .onExitCommand { cancel() }
      .onChange(of: text) { digitsOnly($0) }
      .onChange(of: focused) { focusChanged($0) }
    return typed
      .onChange(of: value) { valueChanged($0) }
      .onChange(of: ui.editRequest) { editRequested($0) }
      .onAppear { show() }
      .background(RegionReporter(id: "stepper", ui: ui))
  }

  private func submit() {
    commit()
    focused = false
  }

  private func cancel() {
    text = String(value)
    focused = false
  }

  private func digitsOnly(_ typed: String) {
    let digits = String(typed.filter(\.isNumber).prefix(3))
    if digits != typed { text = digits }
  }

  private func focusChanged(_ now: Bool) {
    if !now { commit() }
  }

  private func valueChanged(_ next: Int) {
    if !focused { text = String(next) }
  }

  private func editRequested(_ request: Int) {
    focused = true
  }

  private func show() {
    text = String(value)
  }

  private func bump(_ delta: Int) {
    let next = max(range.lowerBound, min(range.upperBound, value + delta))
    if next != value { store.setLength(next) }
  }

  private func commit() {
    if let typed = Int(text) {
      let next = max(range.lowerBound, min(range.upperBound, typed))
      if next != value { store.setLength(next) }
    }
    text = String(store.sessionMinutes)
  }
}

// ----------------------------------------------------------- soundscape

@MainActor
struct MixColumn: View {
  @ObservedObject var store: RipeStore
  @ObservedObject var ui: PanelState
  let shortcut: GlobalShortcut

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L.t(ui.showOptions ? "options.title" : "sounds.title"))
          .font(Theme.font(11, .bold))
          .tracking(2)
          .foregroundColor(Theme.dim)
        Spacer()
        IconButton(symbol: ui.showOptions ? "xmark" : "gearshape",
                   help: L.t(ui.showOptions ? "options.close" : "options.open"),
                   selected: ui.showOptions, size: 30) {
          ui.showOptions.toggle()
        }
      }
      .frame(height: 32)

      // The mix and the options trade places with a short slide and fade.
      ZStack(alignment: .topLeading) {
        MixView(store: store, ui: ui)
          .opacity(ui.showOptions ? 0 : 1)
          .offset(x: ui.showOptions ? -14 : 0)
          .allowsHitTesting(!ui.showOptions)
          .accessibilityHidden(ui.showOptions)
        OptionsView(store: store, shortcut: shortcut)
          .opacity(ui.showOptions ? 1 : 0)
          .offset(x: ui.showOptions ? 0 : 14)
          .allowsHitTesting(ui.showOptions)
          .accessibilityHidden(!ui.showOptions)
      }
      .animation(Theme.reduceMotion ? nil : .easeOut(duration: 0.18), value: ui.showOptions)
    }
  }
}

@MainActor
struct MixView: View {
  @ObservedObject var store: RipeStore
  @ObservedObject var ui: PanelState
  private let nameState = State(initialValue: "")
  private var name: String {
    get { nameState.wrappedValue }
    nonmutating set { nameState.wrappedValue = newValue }
  }
  @FocusState private var naming: Bool

  private let spacing: CGFloat = 6
  private var tileWidth: CGFloat { (352 - spacing * 3) / 4 }

  private var canSave: Bool {
    !store.settings.active.isEmpty && store.currentMix == nil && store.settings.mixes.count < Model.maxMixes
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if store.soundsAvailable {
        master
        tiles
        if !store.settings.mixes.isEmpty || canSave || ui.namingMix {
          mixes
        }
      }
      Text(hint)
        .font(Theme.font(11))
        .foregroundColor(Theme.faint)
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var hint: String {
    if !store.soundsAvailable { return L.t("sounds.missing") }
    if let failed = store.soundError { return L.t("sounds.error", L.t("sound." + failed)) }
    return L.t("sounds.hint")
  }

  private var master: some View {
    HStack(spacing: 10) {
      IconButton(symbol: store.audible ? "stop.fill" : "play.fill",
                 help: L.t(store.audible ? "sounds.stop" : "sounds.play"),
                 selected: store.audible) {
        store.toggleAmbient()
      }
      Slider(value: Binding(get: { store.settings.master }, set: { store.setMaster($0) }), in: 0...1)
        .controlSize(.small)
        .tint(Theme.accent)
        .background(RegionReporter(id: "master", ui: ui))
      Text(L.t("percent", L.number(Int((store.settings.master * 100).rounded()))))
        .font(Theme.font(12).monospacedDigit())
        .foregroundColor(Theme.dim)
        .frame(width: 38, alignment: .trailing)
    }
  }

  private var tiles: some View {
    let breathing = store.audible && !Theme.reduceMotion
    let rows = stride(from: 0, to: Model.sounds.count, by: 4).map { Array(Model.sounds[$0..<min($0 + 4, Model.sounds.count)]) }
    return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !breathing)) { context in
      VStack(alignment: .leading, spacing: spacing) {
        ForEach(0..<rows.count, id: \.self) { row in
          HStack(spacing: spacing) {
            ForEach(rows[row], id: \.self) { id in
              tile(id, date: context.date, breathing: breathing)
            }
          }
        }
      }
    }
  }

  private func tile(_ id: String, date: Date, breathing: Bool) -> some View {
    let index = Model.sounds.firstIndex(of: id) ?? 0
    // Each tile breathes at its own pace, so the mixer never pulses as a block.
    let tempo = Double(3200 + (index * 470) % 1900) / 1000
    let breath = breathing ? (1 - cos(2 * Double.pi * date.timeIntervalSinceReferenceDate / tempo)) / 2 : 0
    let active = store.soundActive(id)
    return SoundTile(
      label: L.t("sound." + id),
      symbol: soundSymbol(id),
      active: active,
      sounding: active && store.audible,
      level: store.settings.level(id),
      breath: breath,
      width: tileWidth,
      onToggle: { store.toggleSound(id) },
      onLevel: { store.setSoundLevel(id, $0) }
    )
    .background(RegionReporter(id: "tile:" + id, ui: ui))
  }

  /// Saved mixes, and a way to save the one that is picked now.
  private var mixes: some View {
    FlowLayout(spacing: 6) {
      ForEach(Array(store.settings.mixes.enumerated()), id: \.element.name) { index, mix in
        MixChip(name: mix.name, current: index == store.currentMix) {
          store.loadMix(mix.name)
        }
        .contextMenu {
          Button(L.t("mix.remove")) { store.deleteMix(mix.name) }
        }
      }
      if canSave && !ui.namingMix {
        MixChip(name: L.t("mix.save"), current: false) {
          name = ""
          ui.namingMix = true
        }
      }
      if ui.namingMix {
        TextField(L.t("mix.name"), text: nameState.projectedValue)
          .textFieldStyle(.plain)
          .font(Theme.font(12))
          .padding(.horizontal, 8)
          .frame(width: 170, height: 26)
          .background(RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.fg.opacity(0.08)))
          .overlay(RoundedRectangle(cornerRadius: Theme.corner).strokeBorder(Theme.accent, lineWidth: 1))
          .focused($naming)
          .onSubmit {
            store.saveMix(name)
            ui.namingMix = false
          }
          .onExitCommand { ui.namingMix = false }
          .onChange(of: naming) { now in
            if !now { ui.namingMix = false }
          }
          .onChange(of: name) { typed in
            if typed.count > Model.maxMixName { name = String(typed.prefix(Model.maxMixName)) }
          }
          .task {
            // Once the field is in the window, it takes the keyboard.
            await MainActor.run { naming = true }
          }
      }
    }
  }
}

@MainActor
struct OptionsView: View {
  @ObservedObject var store: RipeStore
  let shortcut: GlobalShortcut

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Flag.allCases, id: \.self) { flag in
        OptionRow(title: L.t("option." + flag.rawValue), isOn: store.settings[flag]) { on in
          store.setFlag(flag, on)
        }
        if flag == .focusDnd && store.settings.focusDnd && store.focusShortcuts == false {
          Text(L.t("dnd.setup"))
            .font(Theme.font(11))
            .foregroundColor(Theme.faint)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 6)
        }
      }
      ShortcutRow(shortcut: shortcut)
      OptionRow(title: L.t("option.launchAtLogin"), isOn: store.launchAtLogin) { on in
        store.setLaunchAtLogin(on)
      }
      HStack {
        Spacer()
        Button(L.t("action.quit")) { NSApp.terminate(nil) }
          .buttonStyle(.plain)
          .font(Theme.font(12))
          .foregroundColor(Theme.dim)
          .padding(.top, 10)
      }
    }
  }
}

/// The keys the panel answers to, as keycaps in one centred row.
@MainActor
struct KeyHints: View {
  private let keys: [(String, String)] = [
    ("Space", "toggle"), ("← →", "one"), ("↑ ↓", "five"), ("R", "reset"), ("E", "type"),
  ]

  var body: some View {
    HStack(spacing: 14) {
      ForEach(0..<keys.count, id: \.self) { index in
        KeyHint(key: keys[index].0, label: L.t("key." + keys[index].1))
      }
    }
    .frame(maxWidth: .infinity)
  }
}
