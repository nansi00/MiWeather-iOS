import SwiftUI

/// 仿小米天气全屏动态背景：昼夜分时段色温渐变 + Canvas 实时雨/雪/云/星空/雷电微光动效
struct WeatherBackgroundView: View {
    let condition: WeatherConditionInfo
    let isNight: Bool
    var dayPhase: DayPhase = .day

    var body: some View {
        ZStack {
            LinearGradient(
                colors: condition.backgroundColors(isNight: isNight, phase: dayPhase),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.7), value: condition.code)
            .animation(.easeInOut(duration: 0.7), value: isNight)
            .animation(.easeInOut(duration: 0.7), value: dayPhase)

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    drawAtmosphere(context: &context, size: size, time: t)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private func drawAtmosphere(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        switch condition.animation {
        case .clearDay, .clearNight:
            if isNight {
                drawStars(context: &context, size: size, time: time)
            } else {
                drawSunGlow(context: &context, size: size, time: time)
            }
        case .cloudy, .overcast:
            drawClouds(context: &context, size: size, time: time, dense: condition.animation == .overcast)
        case .rainLight:
            drawClouds(context: &context, size: size, time: time, dense: true)
            drawRain(context: &context, size: size, time: time, count: 55, speed: 460)
        case .rainHeavy:
            drawClouds(context: &context, size: size, time: time, dense: true)
            drawRain(context: &context, size: size, time: time, count: 95, speed: 680)
        case .thunder:
            drawClouds(context: &context, size: size, time: time, dense: true)
            drawRain(context: &context, size: size, time: time, count: 95, speed: 700)
            drawLightning(context: &context, size: size, time: time)
        case .snow:
            drawSnow(context: &context, size: size, time: time, count: 65)
        case .fogHaze:
            drawFogBands(context: &context, size: size, time: time)
        }
    }

    private func drawSunGlow(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let pulse = 1.0 + 0.05 * sin(time * 0.8)
        let center = CGPoint(x: size.width * 0.82, y: size.height * 0.14)
        let radius = size.width * 0.48 * pulse
        let gradient = Gradient(colors: [
            Color.yellow.opacity(0.32),
            Color.white.opacity(0.14),
            Color.clear
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(gradient, center: center, startRadius: 10, endRadius: radius)
        )
    }

    private func drawStars(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for i in 0..<42 {
            let seed = Double(i * 97 + 13)
            let x = (sin(seed * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1.0)
            let y = (sin(seed * 78.233) * 43758.5453).truncatingRemainder(dividingBy: 1.0)
            let px = abs(x) * size.width
            let py = abs(y) * size.height * 0.55
            let twinkle = 0.25 + 0.65 * (0.5 + 0.5 * sin(time * (1.2 + Double(i % 5) * 0.4) + seed))
            let r = 1.0 + Double(i % 3) * 0.6
            let rect = CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(twinkle)))
        }
    }

    private func drawClouds(context: inout GraphicsContext, size: CGSize, time: TimeInterval, dense: Bool) {
        let count = dense ? 6 : 4
        let baseOpacity = dense ? 0.14 : 0.11
        for i in 0..<count {
            let speed = 8.0 + Double(i) * 2.5
            let w = size.width * (0.65 + Double(i % 3) * 0.18)
            let h = w * 0.42
            let span = size.width + w
            let rawX = (time * speed + Double(i) * 190.0).truncatingRemainder(dividingBy: span)
            let x = rawX - w
            let y = size.height * (0.04 + Double(i) * 0.08)
            let rect = CGRect(x: x, y: y, width: w, height: h)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(baseOpacity)))
        }
    }

    private func drawRain(context: inout GraphicsContext, size: CGSize, time: TimeInterval, count: Int, speed: Double) {
        for i in 0..<count {
            let seed = Double(i)
            let xFrac = abs((sin(seed * 45.164) * 10000.0).truncatingRemainder(dividingBy: 1.0))
            let yOffset = abs((cos(seed * 91.732) * 10000.0).truncatingRemainder(dividingBy: 1.0))
            let dropSpeed = speed * (0.75 + Double(i % 4) * 0.12)
            let totalH = size.height + 60
            let y = (time * dropSpeed + yOffset * totalH).truncatingRemainder(dividingBy: totalH) - 30
            let x = xFrac * size.width
            let len = 14.0 + Double(i % 4) * 4.0

            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x - 3.5, y: y + len))
            context.stroke(path, with: .color(.white.opacity(0.32)), lineWidth: 1.2)
        }
    }

    private func drawSnow(context: inout GraphicsContext, size: CGSize, time: TimeInterval, count: Int) {
        for i in 0..<count {
            let seed = Double(i + 1)
            let xFrac = abs((sin(seed * 31.7) * 10000.0).truncatingRemainder(dividingBy: 1.0))
            let yOffset = abs((cos(seed * 67.3) * 10000.0).truncatingRemainder(dividingBy: 1.0))
            let fallSpeed = 38.0 + Double(i % 5) * 11.0
            let totalH = size.height + 20
            let y = (time * fallSpeed + yOffset * totalH).truncatingRemainder(dividingBy: totalH) - 10
            let sway = sin(time * 1.4 + seed) * 16.0
            let x = xFrac * size.width + sway
            let r = 1.6 + Double(i % 4) * 0.8
            context.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(.white.opacity(0.65))
            )
        }
    }

    private func drawFogBands(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for i in 0..<4 {
            let drift = sin(time * 0.25 + Double(i)) * 30.0
            let y = size.height * (0.12 + Double(i) * 0.16)
            let rect = CGRect(x: -60 + drift, y: y, width: size.width + 120, height: 110)
            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.09)))
        }
    }

    private func drawLightning(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        // 每 6.5 秒产生一次短暂柔和的云层雷电微光
        let cycle = time.truncatingRemainder(dividingBy: 6.5)
        let flashOpacity: Double
        if cycle > 5.8 && cycle < 5.92 {
            flashOpacity = 0.22
        } else if cycle > 6.02 && cycle < 6.18 {
            flashOpacity = 0.14
        } else {
            return
        }
        let center = CGPoint(x: size.width * 0.45, y: size.height * 0.16)
        let radius = size.width * 0.75
        let grad = Gradient(colors: [Color.white.opacity(flashOpacity), Color.cyan.opacity(flashOpacity * 0.4), Color.clear])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(grad, center: center, startRadius: 10, endRadius: radius)
        )
    }
}

/// 统一的小米风格磨砂半透明卡片容器
struct GlassCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.7)
                    )
            )
    }
}
