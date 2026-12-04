import SwiftUI

struct SpectrumVisualizerView: View {
    @ObservedObject var controller: AudioEngineController
    var height: CGFloat = 290

    var body: some View {
        let tel = controller.telemetry
        let bassIntensity = controller.settings.combinedBassIntensity
        let masterOn = controller.settings.masterEnabled

        ZStack {
            // Deep acoustic obsidian chamber backdrop
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#0D0F1B"), Color(hex: "#080910")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // Reactive GPU-accelerated Canvas
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawBackdropAurora(context: &context, size: size, time: t, tel: tel, bassBoost: bassIntensity, active: masterOn)

                    switch controller.visualizerStyle {
                    case .harmonicSpectrum:
                        drawHarmonicSpectrum(context: &context, size: size, time: t, tel: tel, bassBoost: bassIntensity, active: masterOn)
                    case .liquidWave:
                        drawLiquidWaves(context: &context, size: size, time: t, tel: tel, bassBoost: bassIntensity, active: masterOn)
                    case .orbitalPulse:
                        drawOrbitalPulse(context: &context, size: size, time: t, tel: tel, bassBoost: bassIntensity, active: masterOn)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            // Top HUD bar inside visualizer
            VStack {
                HStack(alignment: .center) {
                    // Frequency band live energy badges
                    HStack(spacing: 12) {
                        bandMetric(label: "НИЗКИЕ", value: Double(tel.lowEnergy), color: SonoraTheme.violet)
                        bandMetric(label: "СРЕДНИЕ", value: Double(tel.midEnergy), color: SonoraTheme.electricBlue)
                        bandMetric(label: "ВЫСОКИЕ", value: Double(tel.highEnergy), color: SonoraTheme.brightTurquoise)
                    }

                    Spacer()

                    // Interactive visualizer style switcher
                    HStack(spacing: 3) {
                        ForEach(VisualizerStyle.allCases) { style in
                            let selected = controller.visualizerStyle == style
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    controller.visualizerStyle = style
                                }
                            } label: {
                                Text(style.title)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(selected ? .white : SonoraTheme.textSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        Capsule()
                                            .fill(selected ? SonoraTheme.electricBlue.opacity(0.36) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(Color.black.opacity(0.42)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)

                Spacer()

                // Bottom frequency axis & Bass intensity indicator
                HStack(alignment: .bottom) {
                    if controller.visualizerStyle == .harmonicSpectrum {
                        HStack(spacing: 0) {
                            ForEach(["31 Гц", "125 Гц", "500 Гц", "2 кГц", "8 кГц", "16 кГц"], id: \.self) { hz in
                                Text(hz)
                                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(SonoraTheme.textMuted.opacity(0.85))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .frame(maxWidth: 460)
                    } else {
                        Text(controller.engineStatus.label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(SonoraTheme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    // Reactive Bass Intensity Pill
                    HStack(spacing: 6) {
                        Circle()
                            .fill(SonoraTheme.violet)
                            .frame(width: 6, height: 6)
                            .shadow(color: SonoraTheme.violet, radius: CGFloat(4 + tel.bassPulse * 8))
                        Text("ЭНЕРГИЯ БАСА")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(SonoraTheme.textSecondary)
                        Text("\(Int(min(100, (Double(tel.bassPulse) * 0.72 + bassIntensity * 0.28) * 100)))%")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(SonoraTheme.textPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.46)))
                    .overlay(Capsule().strokeBorder(SonoraTheme.violet.opacity(0.32 + Double(tel.bassPulse) * 0.4), lineWidth: 0.85))
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
        }
        .frame(height: height)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: masterOn
                        ? [
                            SonoraTheme.violet.opacity(0.42 + Double(tel.bassPulse) * 0.40),
                            SonoraTheme.electricBlue.opacity(0.35 + Double(tel.midEnergy) * 0.30),
                            SonoraTheme.brightTurquoise.opacity(0.35 + Double(tel.highEnergy) * 0.30)
                        ]
                        : [Color.white.opacity(0.14), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
        )
        .shadow(color: Color.black.opacity(0.55), radius: 26, x: 0, y: 14)
        .shadow(color: masterOn ? SonoraTheme.violet.opacity(0.14 + Double(tel.bassPulse) * 0.22) : .clear, radius: 28, x: 0, y: 6)
    }

    private func bandMetric(label: String, value: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .tracking(0.9)
                    .foregroundStyle(SonoraTheme.textMuted)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 44, height: 3.5)
                    Capsule()
                        .fill(color)
                        .frame(width: max(3, CGFloat(min(1.0, value)) * 44), height: 3.5)
                        .shadow(color: color.opacity(0.6), radius: 4)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.35)))
    }

    // MARK: - Canvas Drawing Routines

    private func drawBackdropAurora(
        context: inout GraphicsContext,
        size: CGSize,
        time: Double,
        tel: TelemetrySnapshot,
        bassBoost: Double,
        active: Bool
    ) {
        let bassAmp = active ? (Double(tel.bassPulse) * (1.0 + bassBoost * 0.7)) : 0.05
        let midAmp = active ? Double(tel.midEnergy) : 0.04
        let hiAmp = active ? Double(tel.highEnergy) : 0.04

        // Sub-bass violet core aura (left-center)
        let bassCenter = CGPoint(
            x: size.width * (0.28 + 0.05 * sin(time * 0.55)),
            y: size.height * (0.58 + 0.04 * cos(time * 0.42))
        )
        let bassRadius = max(size.width, size.height) * (0.34 + bassAmp * 0.24)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [
                    SonoraTheme.violet.opacity(active ? (0.20 + min(0.35, bassAmp * 0.35)) : 0.06),
                    Color.clear
                ]),
                center: bassCenter,
                startRadius: 8,
                endRadius: bassRadius
            )
        )

        // Electric blue mid aura (center)
        let midCenter = CGPoint(
            x: size.width * (0.52 + 0.06 * cos(time * 0.38)),
            y: size.height * (0.48 + 0.05 * sin(time * 0.62))
        )
        let midRadius = max(size.width, size.height) * (0.32 + midAmp * 0.20)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [
                    SonoraTheme.electricBlue.opacity(active ? (0.14 + min(0.28, midAmp * 0.28)) : 0.05),
                    Color.clear
                ]),
                center: midCenter,
                startRadius: 6,
                endRadius: midRadius
            )
        )

        // Turquoise high-frequency shimmer (right)
        let hiCenter = CGPoint(
            x: size.width * (0.76 + 0.05 * sin(time * 0.48 + 1.4)),
            y: size.height * (0.44 + 0.05 * cos(time * 0.52))
        )
        let hiRadius = max(size.width, size.height) * (0.28 + hiAmp * 0.20)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(colors: [
                    SonoraTheme.brightTurquoise.opacity(active ? (0.12 + min(0.25, hiAmp * 0.24)) : 0.04),
                    Color.clear
                ]),
                center: hiCenter,
                startRadius: 6,
                endRadius: hiRadius
            )
        )

        // Subtle horizontal acoustic grid lines
        for row in 1...3 {
            let y = size.height * CGFloat(row) / 4.0
            var line = Path()
            line.move(to: CGPoint(x: 16, y: y))
            line.addLine(to: CGPoint(x: size.width - 16, y: y))
            context.stroke(line, with: .color(Color.white.opacity(0.035)), lineWidth: 0.7)
        }
    }

    private func drawHarmonicSpectrum(
        context: inout GraphicsContext,
        size: CGSize,
        time: Double,
        tel: TelemetrySnapshot,
        bassBoost: Double,
        active: Bool
    ) {
        let count = tel.spectrum.count
        guard count > 0 else { return }

        let insetX: CGFloat = 22
        let usableW = size.width - insetX * 2
        let baselineY = size.height * 0.76
        let maxBarH = size.height * 0.56
        let stepX = usableW / CGFloat(count)
        let barW = max(3.0, stepX * 0.58)

        let hasSignal = (tel.outputRmsL + tel.outputRmsR) > 0.0005

        // Build smooth harmonic crest path
        var crestPoints: [CGPoint] = []
        crestPoints.reserveCapacity(count)

        for i in 0..<count {
            let frac = Double(i) / Double(max(1, count - 1))
            let rawVal = Double(tel.spectrum[i])
            let bell = sin(frac * .pi)
            let idleWave = (0.09 + 0.14 * bell * (0.55 + 0.45 * sin(time * 1.8 + frac * 6.5)) + 0.05 * cos(time * 1.1 - frac * 4.0))
            let lowWeight = frac < 0.28 ? (1.0 + bassBoost * 0.35) : 1.0
            let amp = active
                ? (hasSignal ? min(1.0, rawVal * lowWeight) : idleWave)
                : idleWave * 0.38

            let barH = max(4.0, CGFloat(amp) * maxBarH)
            let x = insetX + CGFloat(i) * stepX + (stepX - barW) * 0.5
            let topY = baselineY - barH

            crestPoints.append(CGPoint(x: x + barW * 0.5, y: topY))

            let barColor = spectrumColor(at: frac, active: active)
            let barRect = CGRect(x: x, y: topY, width: barW, height: barH)
            let barPath = Path(roundedRect: barRect, cornerRadius: barW * 0.5)

            context.fill(
                barPath,
                with: .linearGradient(
                    Gradient(colors: [barColor.opacity(0.95), barColor.opacity(0.28)]),
                    startPoint: CGPoint(x: x, y: topY),
                    endPoint: CGPoint(x: x, y: baselineY)
                )
            )

            // Mirrored soft reflection below horizon
            let reflH = barH * 0.26
            let reflRect = CGRect(x: x, y: baselineY + 3, width: barW, height: reflH)
            context.fill(
                Path(roundedRect: reflRect, cornerRadius: barW * 0.5),
                with: .linearGradient(
                    Gradient(colors: [barColor.opacity(0.26), Color.clear]),
                    startPoint: CGPoint(x: x, y: baselineY + 3),
                    endPoint: CGPoint(x: x, y: baselineY + 3 + reflH)
                )
            )
        }

        // Smooth luminous Bezier envelope flowing across spectrum crests
        if crestPoints.count > 2 {
            var smoothPath = Path()
            smoothPath.move(to: crestPoints[0])
            for i in 1..<crestPoints.count {
                let prev = crestPoints[i - 1]
                let curr = crestPoints[i]
                let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
                smoothPath.addQuadCurve(to: mid, control: prev)
            }
            if let last = crestPoints.last {
                smoothPath.addLine(to: last)
            }

            context.stroke(
                smoothPath,
                with: .linearGradient(
                    Gradient(colors: [SonoraTheme.violet, SonoraTheme.electricBlue, SonoraTheme.brightTurquoise]),
                    startPoint: CGPoint(x: insetX, y: 0),
                    endPoint: CGPoint(x: size.width - insetX, y: 0)
                ),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
            )
        }

        // Horizon glow line
        var horizon = Path()
        horizon.move(to: CGPoint(x: insetX, y: baselineY + 1))
        horizon.addLine(to: CGPoint(x: size.width - insetX, y: baselineY + 1))
        context.stroke(
            horizon,
            with: .linearGradient(
                Gradient(colors: [Color.clear, SonoraTheme.violet.opacity(0.55), SonoraTheme.electricBlue.opacity(0.65), SonoraTheme.brightTurquoise.opacity(0.55), Color.clear]),
                startPoint: CGPoint(x: insetX, y: baselineY),
                endPoint: CGPoint(x: size.width - insetX, y: baselineY)
            ),
            lineWidth: 1.0
        )
    }

    private func drawLiquidWaves(
        context: inout GraphicsContext,
        size: CGSize,
        time: Double,
        tel: TelemetrySnapshot,
        bassBoost: Double,
        active: Bool
    ) {
        let midY = size.height * 0.54
        let hasSignal = (tel.outputRmsL + tel.outputRmsR) > 0.0005

        let layers: [(color: Color, energy: Double, freq: Double, speed: Double, phase: Double, ampScale: CGFloat)] = [
            (SonoraTheme.violet, active ? (hasSignal ? Double(tel.lowEnergy) * (1.1 + bassBoost * 0.65) : 0.16) : 0.07, 2.3, 2.2, 0.0, size.height * 0.30),
            (SonoraTheme.electricBlue, active ? (hasSignal ? Double(tel.midEnergy) : 0.14) : 0.06, 3.8, -1.8, 1.4, size.height * 0.25),
            (SonoraTheme.brightTurquoise, active ? (hasSignal ? Double(tel.highEnergy) : 0.12) : 0.05, 5.6, 2.9, 2.7, size.height * 0.20)
        ]

        let samples = 96
        for (idx, layer) in layers.enumerated() {
            var linePath = Path()
            var fillPath = Path()

            for i in 0...samples {
                let t = Double(i) / Double(samples)
                let x = CGFloat(t) * size.width
                let env = sin(t * .pi)
                let specIdx = min(tel.spectrum.count - 1, Int(t * Double(tel.spectrum.count - 1)))
                let specBoost = hasSignal ? Double(tel.spectrum[specIdx]) * 0.45 : 0.0
                let bassSample = (idx == 0 && hasSignal) ? Double(tel.bassWave[min(tel.bassWave.count - 1, Int(t * Double(tel.bassWave.count - 1)))]) * 0.48 : 0.0

                let wave = sin(t * .pi * 2.0 * layer.freq + time * layer.speed + layer.phase)
                         * (0.45 + 0.55 * cos(t * .pi * 3.0 - time * 1.1))
                let yOffset = CGFloat((wave * (layer.energy + specBoost) + bassSample) * env) * layer.ampScale
                let pt = CGPoint(x: x, y: midY + yOffset)

                if i == 0 {
                    linePath.move(to: pt)
                    fillPath.move(to: CGPoint(x: 0, y: size.height))
                    fillPath.addLine(to: pt)
                } else {
                    linePath.addLine(to: pt)
                    fillPath.addLine(to: pt)
                }
            }
            fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
            fillPath.closeSubpath()

            context.fill(
                fillPath,
                with: .linearGradient(
                    Gradient(colors: [layer.color.opacity(0.24), Color.clear]),
                    startPoint: CGPoint(x: 0, y: midY - layer.ampScale * 0.6),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(
                linePath,
                with: .color(layer.color.opacity(0.90)),
                style: StrokeStyle(lineWidth: idx == 0 ? 2.8 : 2.0, lineCap: .round, lineJoin: .round)
            )
        }
    }

    private func drawOrbitalPulse(
        context: inout GraphicsContext,
        size: CGSize,
        time: Double,
        tel: TelemetrySnapshot,
        bassBoost: Double,
        active: Bool
    ) {
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.52)
        let hasSignal = (tel.outputRmsL + tel.outputRmsR) > 0.0005
        let bass = active ? (hasSignal ? Double(tel.bassPulse) * (1.0 + bassBoost * 0.55) : 0.12 + 0.06 * sin(time * 2.0)) : 0.05
        let baseRadius = min(size.width, size.height) * (0.21 + CGFloat(bass) * 0.055)

        // Expanding sub-bass shockwave rings
        for ring in 1...3 {
            let expand = CGFloat(ring) * 14.0 + CGFloat(bass) * 26.0 * CGFloat(ring) * 0.45
            let r = baseRadius + expand
            let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            context.stroke(
                Path(ellipseIn: rect),
                with: .color(SonoraTheme.violet.opacity(max(0.04, 0.28 - Double(ring) * 0.07 + bass * 0.14))),
                lineWidth: 1.2
            )
        }

        // Radial 64-ray spectrum around the obsidian core
        let count = tel.spectrum.count
        for i in 0..<count {
            let frac = Double(i) / Double(count)
            let angle = frac * .pi * 2.0 - .pi * 0.5 + time * 0.18
            let val = active
                ? (hasSignal ? Double(tel.spectrum[i]) : 0.10 + 0.06 * sin(time * 2.2 + frac * 12.0))
                : 0.05
            let rayLen = CGFloat(val) * min(size.width, size.height) * 0.24 + 6.0

            let p0 = CGPoint(x: center.x + cos(angle) * (baseRadius + 4), y: center.y + sin(angle) * (baseRadius + 4))
            let p1 = CGPoint(x: center.x + cos(angle) * (baseRadius + 4 + rayLen), y: center.y + sin(angle) * (baseRadius + 4 + rayLen))
            var ray = Path()
            ray.move(to: p0)
            ray.addLine(to: p1)
            context.stroke(
                ray,
                with: .color(spectrumColor(at: frac, active: active).opacity(0.9)),
                style: StrokeStyle(lineWidth: 2.6, lineCap: .round)
            )
        }

        // Inner obsidian core with luminous rim
        let coreRect = CGRect(x: center.x - baseRadius, y: center.y - baseRadius, width: baseRadius * 2, height: baseRadius * 2)
        context.fill(
            Path(ellipseIn: coreRect),
            with: .radialGradient(
                Gradient(colors: [SonoraTheme.violet.opacity(0.32 + bass * 0.3), Color(hex: "#0A0C15")]),
                center: center,
                startRadius: 2,
                endRadius: baseRadius
            )
        )
        context.stroke(
            Path(ellipseIn: coreRect),
            with: .linearGradient(
                Gradient(colors: [SonoraTheme.violet, SonoraTheme.electricBlue, SonoraTheme.brightTurquoise]),
                startPoint: CGPoint(x: coreRect.minX, y: coreRect.minY),
                endPoint: CGPoint(x: coreRect.maxX, y: coreRect.maxY)
            ),
            lineWidth: 2.0
        )
    }

    private func spectrumColor(at frac: Double, active: Bool) -> Color {
        guard active else { return SonoraTheme.textMuted.opacity(0.45) }
        if frac < 0.35 {
            return SonoraTheme.violet
        } else if frac < 0.70 {
            return SonoraTheme.electricBlue
        } else {
            return SonoraTheme.brightTurquoise
        }
    }
}
