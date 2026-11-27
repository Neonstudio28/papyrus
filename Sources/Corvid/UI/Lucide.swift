import SwiftUI

// MARK: - SVG path data

/// Minimal SVG path-data parser (M/L/H/V/C/S/Q/T/A/Z, absolute and relative).
/// Lucide ships 24×24 SVGs; `scripts/svg-to-swift.py` turns those files into the
/// path strings in `LucidePaths`, and this brings them back into a SwiftUI Path.
enum SVGPathParser {
    static func path(_ data: String) -> Path {
        var path = Path()
        var tokens = tokenize(data)
        var index = 0
        var current = CGPoint.zero
        var start = CGPoint.zero
        var lastControl: CGPoint?
        var command: Character = "M"

        func number() -> CGFloat {
            guard index < tokens.count, let value = parseNumber(tokens[index]) else { return 0 }
            index += 1
            return CGFloat(value)
        }

        /// Arc flags may arrive packed (`00`, `01`) because SVG allows them
        /// without separators. Read one flag and leave the rest of the token.
        func flag() -> Bool {
            guard index < tokens.count else { return false }
            let token = tokens[index]
            guard let first = token.first, first == "0" || first == "1" else { return false }
            let rest = String(token.dropFirst())
            if rest.isEmpty {
                index += 1
            } else {
                tokens[index] = rest
            }
            return first == "1"
        }

        func hasNumber() -> Bool {
            guard index < tokens.count else { return false }
            return parseNumber(tokens[index]) != nil
        }

        while index < tokens.count {
            if let first = tokens[index].first, first.isLetter, tokens[index].count == 1 {
                command = first
                index += 1
            } else if !hasNumber() {
                index += 1
                continue
            }

            let relative = command.isLowercase
            let origin = relative ? current : .zero

            switch Character(command.lowercased()) {
            case "m":
                let p = CGPoint(x: origin.x + number(), y: origin.y + number())
                path.move(to: p)
                current = p
                start = p
                command = relative ? "l" : "L"
            case "l":
                let p = CGPoint(x: origin.x + number(), y: origin.y + number())
                path.addLine(to: p)
                current = p
            case "h":
                let p = CGPoint(x: origin.x + number(), y: current.y)
                path.addLine(to: p)
                current = p
            case "v":
                let p = CGPoint(x: current.x, y: origin.y + number())
                path.addLine(to: p)
                current = p
            case "c":
                let c1 = CGPoint(x: origin.x + number(), y: origin.y + number())
                let c2 = CGPoint(x: origin.x + number(), y: origin.y + number())
                let end = CGPoint(x: origin.x + number(), y: origin.y + number())
                path.addCurve(to: end, control1: c1, control2: c2)
                lastControl = c2
                current = end
            case "s":
                let c2 = CGPoint(x: origin.x + number(), y: origin.y + number())
                let end = CGPoint(x: origin.x + number(), y: origin.y + number())
                let c1 = reflectedControl(last: lastControl, around: current)
                path.addCurve(to: end, control1: c1, control2: c2)
                lastControl = c2
                current = end
            case "q":
                let c = CGPoint(x: origin.x + number(), y: origin.y + number())
                let end = CGPoint(x: origin.x + number(), y: origin.y + number())
                path.addQuadCurve(to: end, control: c)
                lastControl = c
                current = end
            case "t":
                let end = CGPoint(x: origin.x + number(), y: origin.y + number())
                let c = reflectedControl(last: lastControl, around: current)
                path.addQuadCurve(to: end, control: c)
                lastControl = c
                current = end
            case "a":
                let rx = number()
                let ry = number()
                let rotation = number()
                let largeArc = flag()
                let sweep = flag()
                let end = CGPoint(x: origin.x + number(), y: origin.y + number())
                for segment in arcSegments(
                    from: current,
                    to: end,
                    rx: rx,
                    ry: ry,
                    rotationDegrees: rotation,
                    largeArc: largeArc,
                    sweep: sweep
                ) {
                    path.addCurve(to: segment.end, control1: segment.c1, control2: segment.c2)
                }
                lastControl = nil
                current = end
            case "z":
                path.closeSubpath()
                current = start
            default:
                index += 1
            }

            if Character(command.lowercased()) != "c",
               Character(command.lowercased()) != "s",
               Character(command.lowercased()) != "q",
               Character(command.lowercased()) != "t" {
                lastControl = nil
            }
        }
        return path
    }

    /// SVG path data runs numbers together, so a negative fraction can arrive as
    /// `-.9`, which `Double(_:)` refuses. Normalise it before parsing; anything
    /// else unreadable stays nil so the token loops can skip it.
    private static func parseNumber(_ token: String) -> Double? {
        if token.hasPrefix("-.") {
            return Double("-0" + token.dropFirst())
        }
        if token.hasPrefix("+.") {
            return Double("0" + token.dropFirst())
        }
        return Double(token)
    }

    private static func reflectedControl(last: CGPoint?, around point: CGPoint) -> CGPoint {
        guard let last else { return point }
        return CGPoint(x: 2 * point.x - last.x, y: 2 * point.y - last.y)
    }

    private struct ArcSegment {
        let c1: CGPoint
        let c2: CGPoint
        let end: CGPoint
    }

    /// Endpoint-parameterised arc converted into cubic Bézier segments.
    private static func arcSegments(
        from p0: CGPoint,
        to p1: CGPoint,
        rx rxIn: CGFloat,
        ry ryIn: CGFloat,
        rotationDegrees: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) -> [ArcSegment] {
        var rx = abs(rxIn)
        var ry = abs(ryIn)
        guard rx > 0, ry > 0, p0 != p1 else { return [] }

        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx2 = (p0.x - p1.x) / 2
        let dy2 = (p0.y - p1.y) / 2
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let scale = sqrt(lambda)
            rx *= scale
            ry *= scale
        }

        let sign: CGFloat = largeArc == sweep ? -1 : 1
        let numerator = max(0, rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p)
        let denominator = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        let coefficient = denominator == 0 ? 0 : sign * sqrt(numerator / denominator)
        let cxp = coefficient * (rx * y1p / ry)
        let cyp = coefficient * -(ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (p0.x + p1.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (p0.y + p1.y) / 2

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let len = sqrt(ux * ux + uy * uy) * sqrt(vx * vx + vy * vy)
            guard len > 0 else { return 0 }
            let value = max(-1, min(1, dot / len))
            let sign: CGFloat = (ux * vy - uy * vx) < 0 ? -1 : 1
            return sign * acos(value)
        }

        let startAngle = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var deltaAngle = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep && deltaAngle > 0 { deltaAngle -= 2 * .pi }
        if sweep && deltaAngle < 0 { deltaAngle += 2 * .pi }

        let segments = max(1, Int(ceil(abs(deltaAngle) / (.pi / 2))))
        let delta = deltaAngle / CGFloat(segments)
        var result: [ArcSegment] = []
        var theta = startAngle

        for _ in 0..<segments {
            let next = theta + delta
            let alpha = 4.0 / 3.0 * tan(delta / 4)

            func point(_ t: CGFloat) -> CGPoint {
                let x = rx * cos(t)
                let y = ry * sin(t)
                return CGPoint(x: cosPhi * x - sinPhi * y + cx, y: sinPhi * x + cosPhi * y + cy)
            }
            func derivative(_ t: CGFloat) -> CGPoint {
                let x = -rx * sin(t)
                let y = ry * cos(t)
                return CGPoint(x: cosPhi * x - sinPhi * y, y: sinPhi * x + cosPhi * y)
            }

            let start = point(theta)
            let end = point(next)
            let dStart = derivative(theta)
            let dEnd = derivative(next)
            result.append(
                ArcSegment(
                    c1: CGPoint(x: start.x + alpha * dStart.x, y: start.y + alpha * dStart.y),
                    c2: CGPoint(x: end.x - alpha * dEnd.x, y: end.y - alpha * dEnd.y),
                    end: end
                )
            )
            theta = next
        }
        return result
    }

    private static func tokenize(_ data: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        func flush() {
            if !current.isEmpty {
                tokens.append(current)
                current = ""
            }
        }
        for character in data {
            if character.isLetter {
                flush()
                tokens.append(String(character))
            } else if character == "," || character.isWhitespace {
                flush()
            } else if character == "-" || character == "+" {
                if current.hasSuffix("e") || current.hasSuffix("E") {
                    current.append(character)
                } else {
                    flush()
                    current = String(character)
                }
            } else if character == "." {
                // Path data may run numbers together ("1.1.9" is 1.1 and .9).
                if current.contains(".") {
                    flush()
                }
                current.append(character)
            } else {
                current.append(character)
            }
        }
        flush()
        return tokens
    }
}

// MARK: - Icons

/// A Lucide icon drawn as vector paths, scaled from the library's 24×24 grid.
struct LucideShape: Shape {
    let name: String

    func path(in rect: CGRect) -> Path {
        var result = Path()
        guard let commands = LucidePaths.byName[name] else { return result }
        let scale = min(rect.width, rect.height) / 24
        let offset = CGPoint(
            x: rect.midX - 12 * scale,
            y: rect.midY - 12 * scale
        )
        let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: offset.x, ty: offset.y)
        for command in commands {
            result.addPath(SVGPathParser.path(command), transform: transform)
        }
        return result
    }
}

struct LucideIcon: View {
    let name: String
    var size: CGFloat = 12
    /// Stroke width in the library's 24×24 unit space (Lucide's default is 2).
    var stroke: CGFloat = 2
    var color: Color = Theme.text
    var filled: Bool = false

    var body: some View {
        ZStack {
            if filled {
                LucideShape(name: name).fill(color)
            }
            LucideShape(name: name)
                .stroke(
                    color,
                    style: StrokeStyle(
                        lineWidth: stroke * (size / 24),
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension LucideIcon {
    static func mail(size: CGFloat = 12) -> LucideIcon { .init(name: "mail", size: size) }
}
