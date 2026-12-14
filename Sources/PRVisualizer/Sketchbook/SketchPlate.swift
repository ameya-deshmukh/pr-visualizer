import PRCore
import SwiftUI

struct SketchInk: Equatable {
    let accent: Color
    let wash: Color
    let marker: Color

    static let paper = Color(red: 1, green: 0.996, blue: 0.98)
    static let pencil = Color(red: 0.13, green: 0.21, blue: 0.28)
    static let start = Self(accent: Color(red: 0.20, green: 0.33, blue: 0.59),
                            wash: Color(red: 0.82, green: 0.88, blue: 1),
                            marker: Color(red: 0.86, green: 0.91, blue: 1))
    static let before = Self(accent: Color(red: 0.63, green: 0.26, blue: 0.12),
                             wash: Color(red: 1, green: 0.86, blue: 0.74),
                             marker: Color(red: 1, green: 0.86, blue: 0.61))
    static let after = Self(accent: Color(red: 0.03, green: 0.42, blue: 0.33),
                            wash: Color(red: 0.74, green: 0.92, blue: 0.84),
                            marker: Color(red: 0.67, green: 0.94, blue: 0.81))
}

/// All geometry is local. Model text goes only to a fitted, plain text label.
struct SketchPlate: View, Equatable {
    let scene: Sketchbook.Scene
    let ink: SketchInk

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 160, size.height / 110)
            context.translateBy(x: (size.width - 160 * scale) / 2, y: (size.height - 110 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            Pen(context: context, ink: ink).illustrate(scene)
        }
        .accessibilityHidden(true)
    }
}

/// Draw on a 160 × 110 plate with slightly curved edges and loose pen strokes.
private struct Pen {
    let context: GraphicsContext
    let ink: SketchInk
    let paper = SketchInk.paper
    let pencil = SketchInk.pencil
    let shade = Color(red: 0.90, green: 0.92, blue: 0.94)
    let rule = Color(red: 0.56, green: 0.63, blue: 0.70)

    func draw(_ path: Path, _ fill: Color? = nil, stroke: Color = SketchInk.pencil, width: CGFloat = 2.3) {
        if let fill { context.fill(path, with: .color(fill)) }
        if width > 0 {
            context.stroke(path, with: .color(stroke),
                           style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
    }

    func pen(_ commands: StaticString, _ fill: Color? = nil, stroke: Color = SketchInk.pencil, width: CGFloat = 2.3) {
        guard let path = Path(commands.description) else { return assertionFailure("Invalid drawing") }
        draw(path, fill, stroke: stroke, width: width)
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color, border: CGFloat = 0) {
        draw(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), color, width: border)
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Color, width: CGFloat = 2.1) {
        let r = min(5, h / 3)
        var path = Path()
        path.move(to: CGPoint(x: x + r, y: y))
        func curve(_ cx: CGFloat, _ cy: CGFloat, _ ex: CGFloat, _ ey: CGFloat) {
            path.addQuadCurve(to: CGPoint(x: x + ex, y: y + ey), control: CGPoint(x: x + cx, y: y + cy))
        }
        curve(w/2, -1.8, w-r, 0)
        curve(w, 0, w, r)
        curve(w+1, h/2, w, h-r)
        curve(w, h, w-r, h)
        curve(w/2, h+1.8, r, h)
        curve(0, h, 0, h-r)
        curve(-1, h/2, 0, r)
        curve(0, 0, r, 0)
        draw(path, fill, width: width)
    }

    func label(_ text: String, at x: CGFloat, _ y: CGFloat, width: CGFloat = 86, size: CGFloat = 21) {
        let word = context.resolve(Text(verbatim: text).font(.custom("Figtree-Bold", size: size))
            .foregroundStyle(ink.accent))
        let measure = word.measure(in: CGSize(width: 4096, height: 60))
        let scale = min(1, width / max(1, measure.width))
        var layer = context
        layer.translateBy(x: x, y: y)
        layer.scaleBy(x: scale, y: scale)
        layer.draw(word, at: .zero)
    }

    func browser() {
        box(23, 19, 116, 72, shade)
        box(19, 15, 116, 72, paper)
        pen("20 32 m 75 30 134 32 q", width: 1.7)
        for x in [29, 37, 45] { dot(CGFloat(x), 24, 2, x == 29 ? ink.accent : rule) }
    }

    func document() {
        pen("45 13 m 69 11 98 13 q 116 31 l 117 60 114 96 q 76 98 43 95 q 41 62 45 13 q h", paper)
        pen("98 13 m 98 31 l 115 31 l", shade, width: 1.8)
        pen("55 28 m 82 27 l", width: 3)
        pen("55 39 m 78 38 102 39 q 55 49 m 88 50 l", stroke: rule, width: 3)
    }

    func illustrate(_ scene: Sketchbook.Scene) {
        let value = scene.label, wash = ink.wash, accent = ink.accent
        switch scene.drawing {
        case .window, .tabs, .menu, .terminal:
            if scene.drawing == .tabs { box(34, 8, 110, 65, wash) }
            browser()
            switch scene.drawing {
            case .menu:
                box(25, 50, 101, 22, wash, width: 0)
                pen("32 41 m 65 40 l 32 79 m 78 79 l", stroke: rule, width: 3)
                label(value, at: 75, 61, size: 17)
            case .terminal:
                pen("29 45 m 38 52 l 29 60 l 43 60 m 51 60 l", stroke: accent, width: 3)
                label(value, at: 89, 52, width: 66, size: 18)
                pen("30 74 m 62 73 l 71 73 m 98 73 l", stroke: rule, width: 3)
            default:
                box(28, 41, 98, 36, wash, width: 0)
                label(value, at: 77, 59)
            }
        case .keys:
            box(25, 28, 109, 57, shade)
            box(25, 21, 109, 55, wash)
            box(33, 27, 93, 40, paper, width: 1.4)
            label(value, at: 79, 47, size: 25)
            pen("55 94 m 78 92 105 93 q", stroke: rule)
        case .document, .stack:
            if scene.drawing == .stack {
                pen("24 26 m 89 13 l 107 89 l 40 101 l h", shade)
                pen("66 10 m 138 23 l 122 100 l 52 87 l h", wash)
            }
            document()
            box(49, 59, 60, 26, wash, width: 0)
            label(value, at: 79, 72, width: 55)
        case .folder:
            pen("23 89 m 20 22 l 59 21 l 70 32 l 131 31 l 128 88 l h", shade)
            pen("44 55 m 47 12 l 117 18 l 114 55 l h", paper)
            pen("57 24 m 87 26 l 57 34 m 103 37 l", stroke: rule)
            pen("19 45 m 78 43 140 45 q 129 93 l 31 94 l h", wash)
            label(value, at: 79, 69)
        case .database:
            pen("32 25 m 32 83 l 35 105 126 101 128 83 c 128 25 l h", paper)
            pen("32 43 m 34 65 124 64 128 43 c 128 72 l 124 92 34 92 32 72 c h", wash)
            draw(Path(ellipseIn: CGRect(x: 32, y: 11, width: 96, height: 27)), shade)
            label(value, at: 80, 70, width: 76, size: 17)
        case .broadcast:
            for flip in [false, true] {
                var layer = context
                if flip { layer.translateBy(x: 160, y: 0); layer.scaleBy(x: -1, y: 1) }
                Pen(context: layer, ink: ink).pen("54 25 m 35 42 54 59 q 43 14 m 12 42 43 70 q",
                                                 stroke: accent, width: 3.5)
            }
            dot(80, 42, 15, wash, border: 2.4)
            dot(80, 42, 6, accent)
            label(value, at: 80, 87)
        case .merge, .split:
            let merging = scene.drawing == .merge
            pen(merging ? "32 24 m 92 24 71 46 126 46 c 32 68 m 91 68 73 46 112 46 c" :
                    "32 46 m 87 46 75 24 126 24 c 33 46 m 90 46 76 68 125 68 c", stroke: accent, width: 4)
            for y: CGFloat in [24, 68] { dot(merging ? 32 : 126, y, 11, paper, border: 2.3) }
            dot(merging ? 126 : 32, 46, 13, wash, border: 2.3)
            label(value, at: 80, 91, size: 18)
        case .filter:
            pen("25 30 m 79 29 135 30 q 92 66 l 91 99 l 69 92 l 68 66 l h", paper)
            pen("34 38 m 125 38 l 93 60 l 65 60 l h", wash, width: 0)
            for x in [47, 68, 88, 109] { dot(CGFloat(x), 17, 5, x == 88 ? shade : wash, border: 1.8) }
            label(value, at: 80, 48, width: 60, size: 16)
        case .search:
            box(14, 31, 124, 46, paper)
            pen("116 59 m 146 86 l 137 95 l 109 65 l h", shade)
            dot(106, 46, 26, wash, border: 2.3)
            pen("94 41 m 117 40 l 94 51 m 108 51 l", stroke: accent, width: 3)
            label(value, at: 48, 54, width: 54)
        case .clock:
            dot(79, 52, 42, wash, border: 2.3)
            dot(79, 52, 35, paper, border: 1.6)
            pen("78 25 m 79 52 l 99 44 l", stroke: accent, width: 3.8)
            dot(79, 52, 4, pencil)
            box(40, 72, 78, 26, wash)
            label(value, at: 79, 85, width: 69, size: 17)
        case .lock:
            pen("49 51 m 42 -4 116 -4 110 50 c", width: 11)
            pen("49 51 m 42 -4 116 -4 110 50 c", stroke: shade, width: 6)
            box(34, 42, 91, 52, wash)
            label(value, at: 79, 67, width: 78)
        case .checklist:
            box(34, 15, 90, 82, paper)
            box(54, 9, 51, 15, wash)
            pen("45 39 m 50 44 l 59 32 l 45 56 m 50 61 l 59 49 l", stroke: accent, width: 3)
            pen("68 39 m 108 38 l 67 56 m 97 57 l", stroke: rule, width: 3)
            label(value, at: 79, 79, width: 73, size: 18)
        case .receipt:
            pen("39 10 m 121 11 l 120 99 l 107 91 l 94 99 l 80 91 l 66 99 l 54 91 l 39 99 l h", paper)
            pen("52 24 m 79 23 l 52 35 m 106 35 l 52 46 m 94 47 l", stroke: rule, width: 3)
            pen("46 56 m 113 55 l", width: 1.5)
            label(value, at: 80, 73, width: 69)
        case .queue:
            for y: CGFloat in [15, 43, 71] { box(26, y, 106, 21, y == 43 ? wash : paper) }
            pen("38 25 m 89 25 l 38 81 m 106 80 l", stroke: rule, width: 3)
            label(value, at: 79, 53, size: 17)
        case .cloud:
            pen("38 83 m 8 84 4 44 37 42 c 32 15 66 8 81 26 c 103 2 133 20 124 43 c 154 45 153 81 125 83 c h", wash)
            label(value, at: 80, 55, width: 91)
        }
        badge(scene.mark)
    }

    func badge(_ mark: Sketchbook.Scene.Mark) {
        guard mark != .none else { return }
        dot(133, 82, 17, ink.wash, border: 2.1)
        switch mark {
        case .check: pen("123 82 m 130 89 l 143 74 l", stroke: ink.accent, width: 3.8)
        case .cross: pen("126 75 m 140 89 l 126 89 m 140 75 l", stroke: ink.accent, width: 3.8)
        case .question, .alert: label(mark == .question ? "?" : "!", at: 133, 82, size: 24)
        case .none: break
        }
    }
}
