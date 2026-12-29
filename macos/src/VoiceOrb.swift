import AppKit
import QuartzCore

final class VoiceOrb: NSView {
    enum Phase { case idle, listening, thinking, speaking }
    var phase: Phase = .idle {
        didSet {
            if phase == oldValue { return }
            if phase != .speaking { envelope = [] }
            level = 0
            updateClock()
            needsDisplay = true
        }
    }
    var inputLevel: (() -> CGFloat)?
    private var level: CGFloat = 0
    private var envelope: [CGFloat] = []
    private var began = CACurrentMediaTime()
    private var clock: CADisplayLink?
    private var lastTick = CACurrentMediaTime()

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateClock()
    }

    private func updateClock() {
        clock?.invalidate()
        clock = nil
        guard window != nil, phase != .idle else { return }
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        lastTick = CACurrentMediaTime()
        link.add(to: .main, forMode: .common)
        clock = link
    }

    @objc private func frame(_ link: CADisplayLink) {
        advance()
    }
    private var time: CGFloat = 0

    func playback(_ levels: [CGFloat]) {
        phase = .speaking
        envelope = levels
        began = CACurrentMediaTime()
        advance()
    }

    private func advance() {
        let target: CGFloat
        switch phase {
        case .listening: target = inputLevel?() ?? 0
        case .speaking:
            let index = Int((CACurrentMediaTime() - began) * 16)
            target = envelope.indices.contains(index) ? envelope[index] : 0
        default: target = 0
        }
        let now = CACurrentMediaTime()
        let dt = min(0.1, max(0, now - lastTick))
        lastTick = now
        level += (target - level) * (1 - exp(-15 * dt))
        time += dt * (phase == .thinking ? 0.6 : (0.84 + level * 2.16))
        needsDisplay = true
    }

    private func color(_ hex: Int, alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette: (Int, Int, Int, Int)
        switch phase {
        case .idle: palette = (0xD5F6F1, 0x7FC8CF, 0x487993, 0xAEBCF1)
        case .listening: palette = (0xD3FFF2, 0x46C8B3, 0x167F87, 0x7FDEE6)
        case .thinking: palette = (0xF5E9FF, 0xB4A7DA, 0x776DA0, 0xD7C8F6)
        case .speaking: palette = (0xFFF0E8, 0xDBA2CE, 0x8462AE, 0xF8B5AA)
        }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius: CGFloat = 53 + level * 8
        func circle(_ radius: CGFloat) -> NSRect {
            NSRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2)
        }
        for number in 0..<3 {
            let r = radius + CGFloat(3-number) * (8 + level * 3)
            color(palette.1, alpha: 0.045 + CGFloat(number) * 0.012).setFill()
            NSBezierPath(ovalIn: circle(r)).fill()
        }
        let orb = NSBezierPath(ovalIn: circle(radius))
        NSGraphicsContext.saveGraphicsState()
        orb.addClip()
        NSGradient(colors: [color(palette.0), color(palette.1), color(palette.2)])?
            .draw(in: orb, relativeCenterPosition: NSPoint(x: -0.46, y: 0.6))
        for band in 0..<22 {
            let fraction = CGFloat(band) / 21
            let line = NSBezierPath()
            for step in 0...36 {
                let x = -1 + CGFloat(step) / 18
                let t = fraction * 2.4 + time
                let curve = sin(x * (phase == .speaking ? 3.8 : 2.8) + t) * (0.20 + level * 0.23)
                let y = -0.40 + fraction * 0.69 + x * 0.14 + curve + cos(x * 3.9 - t) * 0.12
                let pt = CGPoint(x: center.x+x*radius, y: center.y+y*radius)
                if step == 0 { line.move(to: pt) } else { line.line(to: pt) }
            }
            line.lineWidth = 0.7 + 1.4 * sin(fraction * .pi)
            color(band < 12 ? palette.3 : 0xFFFFFF, alpha: 0.35 + 0.26 * fraction).setStroke()
            line.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        color(0xFFFFFF, alpha: 0.5).setStroke()
        orb.lineWidth = 1
        orb.stroke()
    }
}
