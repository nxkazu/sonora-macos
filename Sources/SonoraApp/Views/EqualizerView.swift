import SwiftUI

struct EqualizerView: View {
    @ObservedObject var controller: AudioEngineController
    @State private var showingSaveSheet = false
    @State private var newProfileName = ""

    private var eqActive: Bool {
        controller.settings.masterEnabled && controller.settings.eqEnabled
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("10-полосный эквалайзер")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Text("Точная частотная коррекция от 31 Гц до 16 кГц в диапазоне −12 dB .. +12 dB")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SonoraTheme.textSecondary)
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        Button {
                            newProfileName = ""
                            showingSaveSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "plus.circle.fill")
                                Text("Сохранить профиль")
                            }
                        }
                        .buttonStyle(SonoraPillButtonStyle(isPrimary: true, accent: SonoraTheme.electricBlue))

                        Button("Сбросить EQ") {
                            controller.resetEQ()
                        }
                        .buttonStyle(SonoraPillButtonStyle())

                        AnimatedToggle(
                            isOn: Binding(
                                get: { controller.settings.eqEnabled },
                                set: { controller.settings.eqEnabled = $0; controller.settings.activeSoundModeID = nil }
                            ),
                            accent: SonoraTheme.electricBlue,
                            secondaryAccent: SonoraTheme.brightTurquoise
                        )
                    }
                }

                // Real-time Frequency Response Curve Graph + Faint Live FFT Overlay
                eqCurveCanvas

                // 10 Interactive Precision Vertical Faders
                HStack(spacing: 8) {
                    ForEach(0..<10, id: \.self) { index in
                        EQVerticalFader(
                            label: SonoraSettings.eqBandLabels[index],
                            value: controller.settings.eqBands.indices.contains(index) ? controller.settings.eqBands[index] : 0,
                            isDisabled: !eqActive
                        ) { newValue in
                            controller.setEQBand(index, gainDB: newValue)
                        }
                    }
                }
                .liquidGlassCard(cornerRadius: 20, isActive: eqActive, accent: SonoraTheme.electricBlue, padding: 18)

                // Built-in 11 Presets + User Custom EQ Profiles
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Пресеты эквалайзера")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(SonoraTheme.textPrimary)
                        Spacer()
                        Text("Двойной клик по ползунку сбрасывает полосу в 0 dB")
                            .font(.system(size: 11))
                            .foregroundStyle(SonoraTheme.textMuted)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                        ForEach(controller.allEQPresets) { preset in
                            let selected = controller.settings.selectedEQPresetID == preset.id
                            HStack(spacing: 6) {
                                Button {
                                    controller.applyEQPreset(preset)
                                } label: {
                                    HStack(spacing: 6) {
                                        if preset.isCustom {
                                            Image(systemName: "star.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(SonoraTheme.brightTurquoise)
                                        }
                                        Text(preset.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(selected ? .white : SonoraTheme.textPrimary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                if preset.isCustom {
                                    Button {
                                        controller.deleteCustomEQPreset(preset)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(SonoraTheme.textMuted)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Удалить профиль")
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(
                                        selected
                                        ? LinearGradient(colors: [SonoraTheme.violet.opacity(0.9), SonoraTheme.electricBlue.opacity(0.9)], startPoint: .leading, endPoint: .trailing)
                                        : LinearGradient(colors: [SonoraTheme.cardSurface.opacity(0.85), SonoraTheme.cardElevated.opacity(0.65)], startPoint: .leading, endPoint: .trailing)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(selected ? Color.white.opacity(0.32) : Color.white.opacity(0.09), lineWidth: 0.9)
                            )
                            .shadow(color: selected ? SonoraTheme.electricBlue.opacity(0.32) : .clear, radius: 10, x: 0, y: 3)
                        }
                    }
                }
            }
            .padding(24)
        }
        .sheet(isPresented: $showingSaveSheet) {
            saveEQProfileSheet
        }
    }

    private var eqCurveCanvas: some View {
        let curve = controller.eqCurvePoints
        let spec = controller.telemetry.spectrum

        return ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(hex: "#0A0C16"))

            Canvas { context, size in
                let padX: CGFloat = 18
                let padY: CGFloat = 18
                let w = size.width - padX * 2
                let h = size.height - padY * 2
                let midY = padY + h * 0.5

                // Horizontal dB grid (+12, +6, 0, -6, -12)
                for step in [-12.0, -6.0, 0.0, 6.0, 12.0] {
                    let y = midY - CGFloat(step / 14.0) * (h * 0.5)
                    var line = Path()
                    line.move(to: CGPoint(x: padX, y: y))
                    line.addLine(to: CGPoint(x: size.width - padX, y: y))
                    context.stroke(
                        line,
                        with: .color(step == 0 ? Color.white.opacity(0.18) : Color.white.opacity(0.05)),
                        style: StrokeStyle(lineWidth: step == 0 ? 1.0 : 0.7, dash: step == 0 ? [] : [4, 4])
                    )
                }

                // Live faint FFT spectrum behind EQ curve
                if !spec.isEmpty {
                    var specPath = Path()
                    specPath.move(to: CGPoint(x: padX, y: padY + h))
                    for i in 0..<spec.count {
                        let x = padX + (CGFloat(i) / CGFloat(max(1, spec.count - 1))) * w
                        let y = padY + h - CGFloat(spec[i]) * h * 0.85
                        specPath.addLine(to: CGPoint(x: x, y: y))
                    }
                    specPath.addLine(to: CGPoint(x: padX + w, y: padY + h))
                    specPath.closeSubpath()
                    context.fill(
                        specPath,
                        with: .linearGradient(
                            Gradient(colors: [SonoraTheme.electricBlue.opacity(0.14), Color.clear]),
                            startPoint: CGPoint(x: 0, y: padY),
                            endPoint: CGPoint(x: 0, y: padY + h)
                        )
                    )
                }

                // True mathematical combined biquad EQ response curve
                guard curve.count > 1 else { return }
                var linePath = Path()
                var fillPath = Path()
                fillPath.move(to: CGPoint(x: padX, y: midY))

                for i in 0..<curve.count {
                    let u = CGFloat(i) / CGFloat(curve.count - 1)
                    let x = padX + u * w
                    let db = max(-14.0, min(14.0, Double(curve[i])))
                    let y = midY - CGFloat(db / 14.0) * (h * 0.5)
                    let pt = CGPoint(x: x, y: y)
                    if i == 0 {
                        linePath.move(to: pt)
                    } else {
                        linePath.addLine(to: pt)
                    }
                    fillPath.addLine(to: pt)
                }
                fillPath.addLine(to: CGPoint(x: padX + w, y: midY))
                fillPath.closeSubpath()

                let activeGradient = Gradient(colors: eqActive
                    ? [SonoraTheme.violet, SonoraTheme.electricBlue, SonoraTheme.brightTurquoise]
                    : [SonoraTheme.textMuted.opacity(0.4), SonoraTheme.textMuted.opacity(0.4)])

                context.fill(
                    fillPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            (eqActive ? SonoraTheme.electricBlue : SonoraTheme.textMuted).opacity(0.24),
                            Color.clear
                        ]),
                        startPoint: CGPoint(x: 0, y: padY),
                        endPoint: CGPoint(x: 0, y: padY + h)
                    )
                )

                context.stroke(
                    linePath,
                    with: .linearGradient(activeGradient, startPoint: CGPoint(x: padX, y: midY), endPoint: CGPoint(x: padX + w, y: midY)),
                    style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
                )
            }

            // Left dB labels
            VStack {
                HStack {
                    Text("+12 dB")
                    Spacer()
                    Text("АЧХ В РЕАЛЬНОМ ВРЕМЕНИ")
                        .tracking(1.0)
                }
                Spacer()
                HStack {
                    Text("0 dB")
                    Spacer()
                }
                Spacer()
                HStack {
                    Text("−12 dB")
                    Spacer()
                    Text("20 Гц — 20 кГц")
                }
            }
            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
            .foregroundStyle(SonoraTheme.textMuted)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(height: 155)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(eqActive ? SonoraTheme.activeBorderGradient : SonoraTheme.glassBorderGradient, lineWidth: 1)
        )
    }

    private var saveEQProfileSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Сохранить профиль эквалайзера")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(SonoraTheme.textPrimary)

            Text("Текущая 10-полосная кривая будет сохранена и доступна для быстрого переключения.")
                .font(.system(size: 12.5))
                .foregroundStyle(SonoraTheme.textSecondary)

            TextField("Например: Мои наушники, Вечерний джаз...", text: $newProfileName)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("Отмена") {
                    showingSaveSheet = false
                }
                .buttonStyle(SonoraPillButtonStyle())

                Button("Сохранить") {
                    controller.saveCustomEQPreset(name: newProfileName)
                    showingSaveSheet = false
                }
                .buttonStyle(SonoraPillButtonStyle(isPrimary: true))
                .disabled(newProfileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(SonoraTheme.background)
    }
}
