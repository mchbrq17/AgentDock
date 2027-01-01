import AgentCore
import SwiftUI

private let accent = Color(red: 0.87, green: 0.49, blue: 0.36) // terracotta coral
private let blush = Color(red: 0.97, green: 0.78, blue: 0.71) // very light coral, for idle
private let cream = Color(red: 0.94, green: 0.92, blue: 0.86)

private func mono(_ size: CGFloat, _ weight: Font.Weight = .light) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
}

extension AgentState {
    var color: Color {
        switch self {
        case .waiting: return Color(red: 1.00, green: 0.72, blue: 0.35) // amber
        case .working: return Color(red: 0.60, green: 0.76, blue: 0.56) // sage
        case .idle: return blush.opacity(0.7)
        case .other: return Color(red: 0.72, green: 0.65, blue: 0.82)
        }
    }

    var isActive: Bool { self == .working || self == .waiting }
}

struct Widget: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Wordmark()
                Spacer()
                counter(.waiting)
                counter(.working)
                counter(.idle)
            }
            .padding(.bottom, 10)
            LinearGradient(colors: [accent.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)

            if let error = model.error {
                message(error, color: AgentState.waiting.color)
            } else if !model.loaded {
                message("scanning", color: accent)
            } else if model.agents.isEmpty {
                message("no agents", color: .secondary)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(model.showHidden ? model.agents : model.visible) { agent in
                            let isHidden = model.hidden.contains(agent.key)
                            Row(agent: agent, isHidden: isHidden,
                                toggleHidden: agent.state == .idle ? { model.hidden.formSymmetricDifference([agent.key]) } : nil)
                        }
                    }
                }
                if !model.hidden.isEmpty {
                    Button("\(model.hidden.count) hidden · \(model.showHidden ? "collapse" : "show")") { model.showHidden.toggle() }
                        .buttonStyle(.plain)
                        .font(mono(9))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
        .frame(minWidth: 250, maxWidth: .infinity, minHeight: 160, maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(colors: [Color(red: 0.13, green: 0.12, blue: 0.11), Color(red: 0.09, green: 0.085, blue: 0.08)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
    }

    private func counter(_ state: AgentState) -> some View {
        let count = model.visible.filter { $0.state == state }.count
        return HStack(spacing: 4) {
            Circle().fill(state.color).frame(width: 5, height: 5)
            Text("\(count)").font(mono(12)).foregroundStyle(count > 0 ? .primary : .tertiary)
        }
        .padding(.leading, 8)
        .help(state.label)
    }

    private func message(_ text: String, color: Color) -> some View {
        Text(text)
            .font(mono(11)).tracking(2)
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The name with the bubble's prompt, kept quiet.
private struct Wordmark: View {
    var body: some View {
        HStack(spacing: 5) {
            Text(">").foregroundStyle(accent)
            Text("agentdock").foregroundStyle(cream.opacity(0.85))
        }
        .font(mono(12, .medium))
    }
}

private struct Row: View {
    let agent: Agent
    let isHidden: Bool
    let toggleHidden: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        let active = agent.state.isActive
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Dot(color: agent.state.color, pulsing: active)
                    .id(agent.state.label) // restart the animation when the state changes
                VStack(alignment: .leading, spacing: 3) {
                    Text(agent.title)
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(active ? .primary : .secondary)
                        .lineLimit(1)
                    Text([active ? agent.state.label : nil, agent.waitingFor, agent.folder]
                        .compactMap { $0 }.joined(separator: " / "))
                        .font(mono(9))
                        .foregroundStyle(active ? AnyShapeStyle(agent.state.color) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if hovering, let toggleHidden {
                    Button(action: toggleHidden) {
                        Image(systemName: isHidden ? "arrow.uturn.backward" : "xmark").font(.system(size: 9)).frame(width: 24, height: 16).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(isHidden ? "Put back in the list" : "Hide from list (the session keeps running)")
                } else if let started = agent.started {
                    Text(age(started)).font(mono(10)).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 9)
            .opacity(isHidden ? 0.45 : 1)
            Color.white.opacity(0.18).frame(height: 0.5)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            let agent = agent
            Task.detached { openSession(agent) }
        }
        .background(Color.white.opacity(hovering ? 0.05 : 0))
        .help("\(agent.state.label) — click to open")
    }

    private func age(_ date: Date) -> String {
        let minutes = max(0, Int(-date.timeIntervalSinceNow / 60))
        if minutes < 60 { return "\(minutes)m" }
        if minutes < 1440 { return "\(minutes / 60)h" }
        return "\(minutes / 1440)d"
    }
}

private struct Dot: View {
    let color: Color
    let pulsing: Bool
    @State private var expanded = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .shadow(color: color, radius: pulsing ? 5 : 0)
            .background(
                Circle()
                    .stroke(color, lineWidth: 1.5)
                    .scaleEffect(expanded ? 2.4 : 1)
                    .opacity(pulsing && !expanded ? 0.8 : 0)
            )
            .frame(width: 16, height: 16)
            .onAppear {
                guard pulsing else { return }
                withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { expanded = true }
            }
    }
}

/// The small floating icon: a tiny terminal showing the most urgent state and its count.
struct Bubble: View {
    @ObservedObject var model: Model

    var body: some View {
        let waiting = model.agents.filter { $0.state == .waiting }.count
        let working = model.agents.filter { $0.state == .working }.count
        let state: AgentState = waiting > 0 ? .waiting : working > 0 ? .working : .idle
        let failed = model.error != nil

        TerminalIcon(
            color: failed ? AgentState.waiting.color : state.isActive ? state.color : blush,
            badge: failed ? "!" : state.isActive ? "\(waiting > 0 ? waiting : working)" : nil,
            spinning: !failed && state.isActive,
            hovering: model.bubbleHovered,
            nudging: failed || waiting > 0
        )
    }
}

struct TerminalIcon: View {
    let color: Color
    let badge: String?
    let spinning: Bool
    var hovering = false
    var nudging = false // amber alert: shake now and then to get noticed

    var body: some View {
        // Redraws fast only while moving or spinning; otherwise just often enough to blink.
        TimelineView(.periodic(from: .now, by: hovering || nudging ? 0.03 : spinning ? 0.05 : 0.6)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
            let angle = Angle.degrees(spinning ? time.truncatingRemainder(dividingBy: 2.4) * 150 : 45)
            let cursorOn = Int(time / 0.6) % 2 == 0
            // A 0.9s shake and pulse every 1.5s that dies down.
            let phase = time.truncatingRemainder(dividingBy: 1.5)
            let strength = nudging && !hovering && phase < 0.9 ? 1 - phase / 0.9 : 0
            let nudge = sin(phase * 30) * 11 * strength

            ZStack {
                shape.fill(LinearGradient(colors: [Color(red: 0.20, green: 0.18, blue: 0.16), Color(red: 0.09, green: 0.08, blue: 0.07)],
                                          startPoint: .top, endPoint: .bottom))
                shape.strokeBorder(
                    AngularGradient(colors: [color, color.opacity(0.1), cream, color.opacity(0.1), color],
                                    center: .center, angle: angle),
                    lineWidth: 1.8)
                HStack(spacing: 2) {
                    Text(">").font(.system(size: 17, weight: .bold, design: .monospaced)).foregroundStyle(color)
                    Rectangle().fill(cream).frame(width: 8, height: 2.5).offset(y: 6).opacity(cursorOn ? 1 : 0.1)
                }
                .shadow(color: color, radius: 3)
            }
            .frame(width: 40, height: 40)
            .shadow(color: color.opacity(nudging || spinning ? 0.8 : 0.35), radius: 5 + 7 * strength)
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.black)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(color, in: Capsule())
                        .offset(x: 5, y: -5)
                }
            }
            .scaleEffect(hovering ? 1.08 : 1 + 0.18 * strength)
            .rotationEffect(.degrees(hovering ? sin(time * 12) * 8 : 0))
            .offset(y: hovering ? sin(time * 8) * 2 : 0)
            .offset(x: nudge)
        }
        .frame(width: 88, height: 88) // leaves room for the nudge
        .environment(\.colorScheme, .dark)
    }
}
