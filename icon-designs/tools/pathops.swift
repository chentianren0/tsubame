// Path arithmetic for the icon artwork.
//
// Icon Composer wants outlined artwork: filled paths, no strokes, masks or
// clips. This tool turns a recipe of shapes and operations into such paths,
// using CoreGraphics. It reads a JSON recipe on standard input and writes a
// JSON object of SVG path strings on standard output.
//
// Paths go in and come out in SVG syntax, absolute M L Q C Z only.

import CoreGraphics
import Foundation

struct Op: Decodable {
    let name: String
    let op: String
    let d: String?
    let a: String?
    let b: String?
    let src: String?
    let width: Double?
    let cap: String?
    let join: String?
    let r: Double?
    let m: [Double]?
}

struct Recipe: Decodable {
    let ops: [Op]
    let out: [String]
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func parse(_ d: String) -> CGPath {
    let path = CGMutablePath()
    var tokens: [String] = []
    var current = ""
    func flush() {
        if !current.isEmpty { tokens.append(current); current = "" }
    }
    for ch in d {
        if ch.isLetter && ch != "e" {
            flush(); tokens.append(String(ch))
        } else if ch == "," || ch.isWhitespace {
            flush()
        } else if ch == "-" && !current.isEmpty && current.last != "e" {
            flush(); current.append(ch)
        } else {
            current.append(ch)
        }
    }
    flush()
    var i = 0
    func number() -> CGFloat {
        guard i < tokens.count, let v = Double(tokens[i]) else { fail("bad number in path: \(d.prefix(80))") }
        i += 1
        return CGFloat(v)
    }
    func point() -> CGPoint { let x = number(); let y = number(); return CGPoint(x: x, y: y) }
    var command = ""
    while i < tokens.count {
        if tokens[i].first!.isLetter { command = tokens[i]; i += 1 }
        switch command {
        case "M": path.move(to: point()); command = "L"
        case "L": path.addLine(to: point())
        case "Q": let c = point(); path.addQuadCurve(to: point(), control: c)
        case "C": let c1 = point(); let c2 = point(); path.addCurve(to: point(), control1: c1, control2: c2)
        case "Z", "z": path.closeSubpath()
        default: fail("unsupported path command \(command)")
        }
    }
    return path
}

func format(_ v: CGFloat) -> String {
    var s = String(format: "%.2f", Double(v))
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    if s == "-0" { s = "0" }
    return s
}

func serialize(_ path: CGPath) -> String {
    var parts: [String] = []
    func p(_ pt: CGPoint) -> String { "\(format(pt.x)) \(format(pt.y))" }
    path.applyWithBlock { e in
        let pts = e.pointee.points
        switch e.pointee.type {
        case .moveToPoint: parts.append("M\(p(pts[0]))")
        case .addLineToPoint: parts.append("L\(p(pts[0]))")
        case .addQuadCurveToPoint: parts.append("Q\(p(pts[0])) \(p(pts[1]))")
        case .addCurveToPoint: parts.append("C\(p(pts[0])) \(p(pts[1])) \(p(pts[2]))")
        case .closeSubpath: parts.append("Z")
        @unknown default: break
        }
    }
    return parts.joined()
}

func stroke(_ path: CGPath, width: Double, cap: String?, join: String?) -> CGPath {
    let lineCap: CGLineCap = cap == "butt" ? .butt : (cap == "square" ? .square : .round)
    let lineJoin: CGLineJoin = join == "miter" ? .miter : (join == "bevel" ? .bevel : .round)
    let outline = path.copy(strokingWithWidth: CGFloat(width), lineCap: lineCap, lineJoin: lineJoin, miterLimit: 10)
    return outline.normalized(using: .winding)
}

let input = FileHandle.standardInput.readDataToEndOfFile()
let recipe: Recipe
do { recipe = try JSONDecoder().decode(Recipe.self, from: input) } catch { fail("bad recipe: \(error)") }

var paths: [String: CGPath] = [:]
func get(_ name: String?) -> CGPath {
    guard let name, let p = paths[name] else { fail("unknown path \(name ?? "nil")") }
    return p
}

for op in recipe.ops {
    let result: CGPath
    switch op.op {
    case "path":
        result = parse(op.d ?? "").normalized(using: .winding)
    case "union":
        result = get(op.a).union(get(op.b), using: .winding)
    case "subtract":
        result = get(op.a).subtracting(get(op.b), using: .winding)
    case "intersect":
        result = get(op.a).intersection(get(op.b), using: .winding)
    case "stroke":
        // The outline of a stroke along an open or closed path.
        result = stroke(parse(op.d ?? ""), width: op.width ?? 1, cap: op.cap, join: op.join)
    case "expand":
        // Grow a shape by r on every side, with round corners.
        let s = get(op.src)
        result = s.union(stroke(s, width: 2 * (op.r ?? 0), cap: "round", join: "round"), using: .winding)
    case "shrink":
        // Take r off every side.
        let s = get(op.src)
        result = s.subtracting(stroke(s, width: 2 * (op.r ?? 0), cap: "round", join: "round"), using: .winding)
    case "transform":
        guard let m = op.m, m.count == 6 else { fail("transform needs six numbers") }
        var t = CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5])
        result = get(op.src).copy(using: &t) ?? get(op.src)
    default:
        fail("unknown operation \(op.op)")
    }
    paths[op.name] = result
}

var output: [String: String] = [:]
for name in recipe.out { output[name] = serialize(get(name)) }
let data = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
FileHandle.standardOutput.write(data)
