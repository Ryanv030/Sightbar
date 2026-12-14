import Foundation

// Version 1 uses bounded expressions. Version 2 code is opaque to the host
// and can only run after approval in the separate drawing service.
struct WidgetCanvas:Codable,Equatable {
    typealias Layer = [String:WidgetExpression]
    let version:Int
    let height:Int
    let state:[String:Double]?
    let fields:[String:WidgetField]?
    private let badgeLayers:[Layer]?
    private let panelLayers:[Layer]?
    var badge:[Layer] { badgeLayers ?? [] }
    var panel:[Layer] { panelLayers ?? [] }
    var script:[String]?
    var fps:Int?
    let backdrop:Bool?
    let storage:Bool?
    let networkHistory:Bool?
    var scripted:Bool { version == 2 }

    // A change in playback speed doesn't alter code, inputs or capabilities.
    // Keep full Equatable comparisons for the editor and exported designs.
    var programIdentity:Self {
        var copy = self
        copy.fps = nil
        return copy
    }

    init(script:[String],height:Int) {
        version = 2
        self.height = height
        self.script = script
        fps = 0
        fields = nil
        badgeLayers = nil
        panelLayers = nil
        state = nil
        backdrop = nil
        storage = nil
        networkHistory = nil
    }
    enum CodingKeys:String,CodingKey,CaseIterable {
        case version,height,state,fields,badgeLayers = "badge",panelLayers = "panel",script,fps,backdrop,storage,networkHistory
    }
    static let maxBytes = 64 * 1024
    var byteLimit:Int { scripted ? Self.maxBytes : 32 * 1024 }
    static let keys = Set(CodingKeys.allCases.map(\.rawValue))

    // Check JSON depth before recursive decoding. Also used for imported designs
    // copied directly out of a chat in the Studio.
    static func checkEnvelope(_ object:Any) throws {
        guard let raw = object as? [String:Any], Set(raw.keys).isSubset(of:keys) else {
            throw StudioError("Unknown canvas key. Check the drawing format in Copy prompt.")
        }
        func visit(_ object:Any,depth:Int) throws {
            guard depth <= 18 else { throw StudioError("Canvas expressions are nested too deeply.") }
            if let values = object as? [Any] {
                for child in values { try visit(child,depth:depth+1) }
            } else if let fields = object as? [String:Any] {
                for child in fields.values { try visit(child,depth:depth+1) }
            } else if object is NSNull {
                throw StudioError("Omit unused canvas fields instead of using null.")
            }
        }
        try visit(raw,depth:0)
    }

    // The declaration is also a typed allowlist. Private producer fields
    // never become input variables unless the user approves the feed.
    func inputs(_ readings:[Recipe.Reading:ReadingValue],feed:WidgetFeed?,preview:Bool) -> [String:CanvasAtom] {
        var result = Dictionary(uniqueKeysWithValues:readings.map { ($0.key.rawValue,$0.value.atom) })
        guard readings[.feed] != nil,let fields else { return result }
        for (key,sample) in fields {
            guard let value = preview ? sample : feed?.fields[key],value.matches(sample) else { continue }
            result["feed." + key] = value.atom
        }
        return result
    }

    func validate(readings:[Recipe.Reading]) throws {
        guard version == 1 || scripted else { throw StudioError("Choose canvas version 1 or 2.") }
        guard !readings.contains(.whisper) else {
            throw StudioError("Use the standard Notes widget for transcripts. Canvas designs can’t read notes.")
        }
        let vars = state ?? [:]
        guard vars.count <= 16, vars.allSatisfy({ key,value in
            WidgetField.validName(key) &&
            value.isFinite && abs(value) <= 1e15
        }) else { throw StudioError("Use up to 16 short numeric state variables.") }
        var allowed = Set(readings.map(\.rawValue))
        if let fields {
            guard allowed.contains("feed"), (1...12).contains(fields.count),fields.keys.allSatisfy(WidgetField.validName) else {
                throw StudioError("Declare feed and use 1–12 short field names for sample data.")
            }
            allowed.formUnion(fields.keys.map { "feed." + $0 })
        }
        if scripted {
            if networkHistory == true && !readings.contains(.download) && !readings.contains(.upload) {
                throw StudioError("Network history needs a download or upload reading.")
            }
            guard badgeLayers == nil, panelLayers == nil, state == nil,
                  (40...300).contains(height), (0...30).contains(fps ?? 0),
                  let script,!script.isEmpty,script.count <= 2048,
                  script.joined(separator:"\n").utf8.count <= 49152,
                  script.contains(where:{ !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else {
                throw StudioError("Canvas 2 needs script lines up to 48 KiB, height 40–300 and optional fps 0–30. Omit badge, panel and state.")
            }
            return
        }
        guard script == nil, fps == nil, backdrop == nil, storage == nil, networkHistory == nil,
              (40...300).contains(height), !badge.isEmpty, !panel.isEmpty,
              badge.count <= 32, panel.count <= 80 else {
            throw StudioError("Canvas 1 needs 1–32 badge layers and 1–80 panel layers, height 40–300. Scripts require version 2.")
        }
        var budget = 4096
        for (surface,layers) in [("badge",badge),("panel",panel)] {
            var controls = 0, instances = 0
            for (index,layer) in layers.enumerated() {
                func problem(_ message:String) -> StudioError { StudioError("Canvas \(surface) layer \(index+1). " + message) }
                let common:Set<String> = ["type","x","y","show","color","opacity","repeat"]
                let box:Set<String> = ["width","height"]
                let required,options:Set<String>
                let type = layer["type"]?.literal
                switch type {
                case "rect": required = box; options = ["radius","gradient","stroke"]
                case "ellipse": required = box; options = ["gradient","stroke"]
                case "arc": required = ["radius","start","end"]; options = ["stroke"]
                case "path": required = ["points"]; options = ["stroke","gradient"]
                case "text": required = ["text"]; options = ["size","weight","width","align"]
                case "symbol": required = ["name"]; options = ["size"]
                case "chart": required = box.union(["source","min","max"]); options = ["stroke"]
                case "button": required = box.union(["text","set","value"]); options = ["size","background","radius"]
                case "info": required = ["source"]; options = []
                default: throw problem("Unknown type. Use rect, ellipse, arc, path, text, symbol, chart, button or info.")
                }
                let fields = Set(layer.keys)
                if let key = required.union(["x","y"]).subtracting(fields).sorted().first {
                    throw problem("Missing \(key).")
                }
                if let key = fields.subtracting(common.union(required).union(options)).sorted().first {
                    throw problem("Unsupported field \(key).")
                }
                let count = layer["repeat"] ?? .number(1)
                guard case .number(let n) = count, let copies = Int(exactly:n), (1...64).contains(copies) else {
                    throw problem("Use a fixed repeat count from 1 to 64.")
                }
                instances += copies
                guard instances <= 192 else { throw problem("Too many repeated layers.") }
                if type == "button" || type == "info" {
                    controls += 1
                    guard surface == "panel", copies == 1, controls <= 10 else {
                        throw problem("Use up to 10 individual controls in the panel only.")
                    }
                    // Keep hit targets inside the panel. The native app owns its
                    // title, system actions and access controls outside this area.
                    let w = layer["width"] ?? .number(24), h = layer["height"] ?? .number(24)
                    guard case .number(let x) = layer["x"], case .number(let y) = layer["y"],
                          case .number(let width) = w, case .number(let height) = h,
                          x >= 0, y >= 0, width >= 24, height >= 24, x+width <= 320, y+height <= Double(self.height) else {
                        throw problem("Controls need fixed positions, at least 24 × 24, inside the panel.")
                    }
                }
                if type == "button", vars[layer["set"]?.literal ?? ""] == nil { throw problem("Declare the button’s set variable in state.") }
                if type == "chart" || type == "info" {
                    guard let source = layer["source"]?.literal,allowed.contains(source) else { throw problem("Use a declared reading ID in source.") }
                    if type == "info", Recipe.Reading(rawValue:source)?.explanation(value:"") == nil {
                        throw problem("This reading doesn’t have built-in help.")
                    }
                }
                if type == "symbol" {
                    guard let name = layer["name"]?.literal, name.range(of:"^[a-zA-Z0-9.]{1,64}$",options:.regularExpression) != nil else {
                        throw problem("Use a literal SF Symbol name.")
                    }
                }
                if let align = layer["align"], !["left","center","right"].contains(align.literal ?? "") {
                    throw problem("Use left, center or right for text alignment.")
                }
                for (field,expr) in layer {
                    var items = [expr]
                    if field == "points" {
                        guard case .list(let points) = expr, (4...128).contains(points.count), points.count.isMultiple(of:2) else {
                            throw problem("Use a flat list of 2–64 x, y pairs for points.")
                        }
                        items = points
                    }
                    for item in items {
                        do {
                            let cost = try item.check(allowed:allowed,state:vars,depth:0)
                            budget -= cost * copies
                            guard budget >= 0 else { throw StudioError("Simplify the drawing or reduce repeat counts.") }
                        } catch { throw problem(error.localizedDescription) }
                    }
                }
            }
        }
    }
}

// Expressions use prefix arrays so the same JSON works in a chat or a file.
// No loops, recursion, external functions, or unbounded strings.
enum WidgetExpression:Codable,Equatable {
    case number(Double), string(String), list([WidgetExpression])

    init(from decoder:Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else { self = .list(try c.decode([WidgetExpression].self)) }
    }
    func encode(to encoder:Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .number(let n):try c.encode(n)
        case .string(let s):try c.encode(s)
        case .list(let items):try c.encode(items)
        }
    }
    var literal:String? { if case .string(let s) = self { return s }; return nil }
    var animated:Bool {
        switch self {
        case .string("$t"):return true
        case .list(let args):return args.contains(where:\.animated)
        default:return false
        }
    }
    func check(allowed:Set<String>,state:[String:Double],depth:Int) throws -> Int {
        guard depth <= 12 else { throw StudioError("Keep expressions within 12 levels.") }
        switch self {
        case .number(let n):
            guard n.isFinite,abs(n) <= 1e15 else { throw StudioError("Number outside canvas limits.") }
        case .string(let s):
            guard s.utf8.count <= 256,!s.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains) else {
                throw StudioError("Use short, single-line text.")
            }
            if s.hasPrefix("$"),s != "$t",s != "$i",!allowed.contains(String(s.dropFirst())) {
                throw StudioError("Declare \(s) in readings before using it.")
            }
            if s.hasPrefix("@"),state[String(s.dropFirst())] == nil { throw StudioError("Unknown state \(s).") }
        case .list(let parts):
            guard let op = parts.first?.literal else { throw StudioError("Start each expression with its operator.") }
            let arity:ClosedRange<Int>
            switch op {
            case "num","has","abs","round","sin","cos","floor","not": arity = 1...1
            case "+","-","*","/","%","min","max","<","<=",">",">=","==","and","or": arity = 2...2
            case "if","clamp": arity = 3...3
            case "cat": arity = 1...12
            default: throw StudioError("Unknown operator \(op).")
            }
            guard arity.contains(parts.count-1) else { throw StudioError("Check the number of arguments to \(op).") }
            var cost = 1
            for arg in parts.dropFirst() { cost += try arg.check(allowed:allowed,state:state,depth:depth+1) }
            return cost
        }
        return 1
    }
}

struct CanvasAtom:Equatable {
    let text:String
    let number:Double?
    static let missing = CanvasAtom(text:"—",number:nil)
    static func numeric(_ n:Double) -> Self {
        guard n.isFinite,abs(n) <= 1e15 else { return .missing }
        let text = Int(exactly:n).map(String.init) ?? String(format:"%.2f",n)
        return Self(text:text,number:n)
    }
}

struct CanvasFrame {
    let inputs:[String:CanvasAtom]
    let state:[String:Double]
    let time:Double
    var index = 0

    // Evaluate only the chosen branch. Missing measurements propagate through
    // arithmetic, so a disconnected link never becomes an excellent 0 dBm.
    func evaluate(_ expression:WidgetExpression) -> CanvasAtom {
        switch expression {
        case .number(let n):return .numeric(n)
        case .string("$t"):return .numeric(time)
        case .string("$i"):return .numeric(Double(index))
        case .string(let s):
            if s.hasPrefix("$") { return inputs[String(s.dropFirst())] ?? .missing }
            if s.hasPrefix("@") { return state[String(s.dropFirst())].map(CanvasAtom.numeric) ?? .missing }
            return CanvasAtom(text:s,number:nil)
        case .list(let parts):
            // Only validated programs reach a frame.
            guard let op = parts.first?.literal,parts.count >= 2 else { return .missing }
            if op == "cat" {
                let s = parts.dropFirst().map { evaluate($0).text }.joined()
                return CanvasAtom(text:String(s.prefix(160)),number:nil)
            }
            let a = evaluate(parts[1])
            if op == "has" { return .numeric(a.number == nil ? 0 : 1) }
            guard let x = a.number else { return .missing }
            switch op {
            case "if":return evaluate(parts[x != 0 ? 2 : 3])
            case "num":return .numeric(x)
            case "round":return .numeric(x.rounded())
            case "floor":return .numeric(floor(x))
            case "abs":return .numeric(abs(x))
            case "sin":return .numeric(sin(x))
            case "cos":return .numeric(cos(x))
            case "not":return .numeric(x == 0 ? 1 : 0)
            default:break
            }
            guard let y = evaluate(parts[2]).number else { return .missing }
            let result:Double
            switch op {
            case "+": result = x+y
            case "-": result = x-y
            case "*": result = x*y
            case "/": result = x/y
            case "%": result = x.truncatingRemainder(dividingBy:y)
            case "min": result = min(x,y)
            case "max": result = max(x,y)
            case "<": result = x < y ? 1 : 0
            case ">": result = x > y ? 1 : 0
            case "<=": result = x <= y ? 1 : 0
            case ">=": result = x >= y ? 1 : 0
            case "==": result = x == y ? 1 : 0
            case "and": result = x != 0 && y != 0 ? 1 : 0
            case "or": result = x != 0 || y != 0 ? 1 : 0
            case "clamp":
                guard let high = evaluate(parts[3]).number,high >= y else { return .missing }
                result = max(y,min(high,x))
            default:return .missing
            }
            return .numeric(result)
        }
    }
}
