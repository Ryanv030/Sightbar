import SwiftUI
import Carbon.HIToolbox

enum ShortcutAction:UInt32,CaseIterable {
    case bar = 2, backup = 1, focus = 4, bluetooth = 5, tower = 6, grok = 3

    var title:String {
        switch self {
        case .bar: return "Active widget bar"
        case .backup: return "Backup launcher"
        case .focus: return "Focus / Refocus"
        case .bluetooth: return "Bluetooth"
        case .tower: return "Agent Control Tower"
        case .grok: return "Grok Bot"
        }
    }
    var standard:HotChord {
        switch self {
        case .bar: return HotChord(kVK_Space,optionKey,"Space")
        case .backup: return HotChord(kVK_ANSI_B,"B")
        case .focus: return HotChord(kVK_ANSI_F,"F")
        case .bluetooth: return HotChord(kVK_ANSI_A,"A")
        case .tower: return HotChord(kVK_ANSI_T,"T")
        case .grok: return HotChord(kVK_ANSI_G,"G")
        }
    }
    var fallback:[HotChord] {
        switch self {
        case .bar: return [HotChord(kVK_Space,controlKey,"Space"),HotChord(kVK_ANSI_Grave,controlKey,"`")]
        case .focus,.bluetooth,.tower: return [HotChord(standard.code,standard.modifiers | shiftKey,standard.name)]
        default: return []
        }
    }
    var preference:String { "globalShortcut.\(rawValue)" }
}

struct HotChord:Codable,Equatable {
    let code:Int
    let modifiers:Int
    let name:String

    init(_ code:Int,_ modifiers:Int,_ name:String) {
        self.code = code
        self.modifiers = modifiers
        self.name = name
    }
    init(_ code:Int,_ name:String) { self.init(code,controlKey | optionKey,name) }

    static func == (a:Self,b:Self) -> Bool { a.code == b.code && a.modifiers == b.modifiers }
    var label:String {
        var value = ""
        for (flag,symbol) in [(controlKey,"⌃"),(optionKey,"⌥"),(shiftKey,"⇧"),(cmdKey,"⌘")] where modifiers & flag != 0 {
            value += symbol
        }
        return value + (name.count > 1 ? " " : "") + name
    }

    init?(_ event:NSEvent) {
        let flags = event.modifierFlags
        guard !flags.intersection([.control,.option,.command]).isEmpty else { return nil }
        var mods = 0
        if flags.contains(.control) { mods |= controlKey }
        if flags.contains(.option) { mods |= optionKey }
        if flags.contains(.shift) { mods |= shiftKey }
        if flags.contains(.command) { mods |= cmdKey }
        let code = Int(event.keyCode)
        let special = [kVK_Space:"Space",kVK_LeftArrow:"←",kVK_RightArrow:"→",kVK_UpArrow:"↑",kVK_DownArrow:"↓",
                       kVK_Return:"Return",kVK_Delete:"Delete"]
        let functionKeys = [kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,kVK_F10,kVK_F11,kVK_F12,
                            kVK_F13,kVK_F14,kVK_F15,kVK_F16,kVK_F17,kVK_F18,kVK_F19,kVK_F20]
        if mods == cmdKey && [kVK_ANSI_Q,kVK_ANSI_W,kVK_ANSI_A,kVK_ANSI_Z,kVK_ANSI_X,kVK_ANSI_C,kVK_ANSI_V,kVK_ANSI_S,kVK_ANSI_H,kVK_ANSI_M].contains(code) { return nil }
        if let name = special[code] { self.init(code,mods,name) }
        else if let i = functionKeys.firstIndex(of:code) { self.init(code,mods,"F\(i+1)") }
        else {
            guard let key = event.characters(byApplyingModifiers:[]),key.count == 1,
                  key.rangeOfCharacter(from:.alphanumerics.union(.punctuationCharacters).union(.symbols)) != nil else { return nil }
            self.init(code,mods,key.uppercased())
        }
    }
}

@MainActor final class GlobalShortcuts:ObservableObject {
    private let defaults:UserDefaults
    // The host registers the replacement before releasing the previous key.
    var bind:(ShortcutAction,HotChord?) -> Bool = { _,_ in false }
    var changed:() -> Void = {}
    @Published private(set) var active:[ShortcutAction:HotChord] = [:]
    @Published private(set) var unavailable:Set<ShortcutAction> = []
    @Published private(set) var recording:ShortcutAction?
    @Published private(set) var error:String?

    init(defaults:UserDefaults = .standard) { self.defaults = defaults }

    private func preferred(_ action:ShortcutAction) -> HotChord? {
        if defaults.object(forKey:action.preference) != nil {
            guard let data = defaults.data(forKey:action.preference),
                  let saved = try? JSONDecoder().decode(HotChord.self,from:data),
                  (0...127).contains(saved.code),saved.modifiers & (controlKey | optionKey | cmdKey) != 0,
                  saved.modifiers & ~(controlKey | optionKey | cmdKey | shiftKey) == 0 else { return nil }
            return saved
        }
        if action == .bar {
            switch defaults.string(forKey:"quickKey") {
            case "Off": return nil
            case "⌃ Space": return HotChord(kVK_Space,controlKey,"Space")
            case "⌃ `": return HotChord(kVK_ANSI_Grave,controlKey,"`")
            default: break
            }
        }
        return action.standard
    }

    func start() {
        // Reserve each preferred combination before trying any fallbacks.
        for action in ShortcutAction.allCases {
            guard let choice = preferred(action) else { continue }
            if install(choice,for:action) { continue }
            unavailable.insert(action)
        }
        for action in ShortcutAction.allCases where unavailable.contains(action) {
            guard defaults.object(forKey:action.preference) == nil else { continue }
            for chord in action.fallback {
                if install(chord,for:action) { break }
            }
        }
        changed()
    }

    func label(_ action:ShortcutAction) -> String {
        active[action]?.label ?? (unavailable.contains(action) ? "Unavailable" : "Off")
    }

    private func install(_ chord:HotChord?,for action:ShortcutAction) -> Bool {
        if let chord,active.contains(where:{ $0.key != action && $0.value == chord }) { return false }
        if active[action] != chord && !bind(action,chord) { return false }
        active[action] = chord
        unavailable.remove(action)
        return true
    }

    func begin(_ action:ShortcutAction?) {
        error = nil
        recording = action
    }

    func assign(_ chord:HotChord?,to action:ShortcutAction) {
        begin(nil)
        guard install(chord,for:action) else {
            if let chord,let other = active.first(where:{ $0.value == chord })?.key {
                error = "\(chord.label) is assigned to \(other.title). Choose another shortcut."
            } else {
                error = "macOS couldn’t register that shortcut. Your setting is unchanged."
            }
            return
        }
        if let chord {
            defaults.set(try? JSONEncoder().encode(chord),forKey:action.preference)
        } else {
            defaults.set(false,forKey:action.preference)
        }
        changed()
    }

    func reset(_ action:ShortcutAction) {
        assign(action.standard,to:action)
        guard error == nil else { return }
        defaults.removeObject(forKey:action.preference)
        if action == .bar { defaults.removeObject(forKey:"quickKey") }
    }

    func capture(_ event:NSEvent) -> Bool {
        guard let recording else { return false }
        if event.isARepeat { return true }
        if event.keyCode == kVK_Escape { begin(nil) }
        else if let chord = HotChord(event) { assign(chord,to:recording) }
        else { error = "Try another combination, like ⌃⌥K. Escape cancels." }
        return true
    }

    // Carbon delivers previously registered shortcuts instead of a local keyDown.
    func captureRegistered(_ action:ShortcutAction) -> Bool {
        guard let recording else { return false }
        if let chord = active[action] { assign(chord,to:recording) }
        return true
    }
}

struct ShortcutEditor:View {
    @ObservedObject var keys:GlobalShortcuts
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            VStack(alignment:.leading,spacing:5) {
                Text("Global shortcuts").fontWeight(.bold)
                Text(keys.error ?? (keys.recording == nil
                    ? "Select a shortcut to change it. Use × to turn it off or ↺ to reset."
                    : "Press Control, Option or Command with a key. Escape cancels."))
                    .foregroundStyle(keys.error != nil ? Color.orange : keys.recording == nil ? Color.dim : Color.lime)
                    .fixedSize(horizontal:false,vertical:true)
            }.frame(height:51,alignment:.leading)
            VStack(spacing:5) {
                ForEach(ShortcutAction.allCases,id:\.self) { action in
                    let selected = keys.recording == action
                    let label = selected ? "Press keys…" : keys.label(action)
                    HStack(spacing:9) {
                        Text(action.title)
                        Spacer()
                        Button { keys.begin(selected ? nil : action) } label: {
                            Text(label).fontWeight(.semibold).frame(width:114,height:28)
                                .foregroundStyle(selected ? Color.ink : keys.unavailable.contains(action) ? Color.orange : Color.lime)
                                .background(selected ? Color.lime : Color.white.opacity(0.07),in:RoundedRectangle(cornerRadius:7))
                                .contentShape(Rectangle())
                        }.accessibilityLabel("Change \(action.title) shortcut, \(label)")
                        Button { keys.assign(nil,to:action) } label: {
                            Image(systemName:"xmark").frame(width:22,height:28)
                        }.disabled(keys.active[action] == nil && !keys.unavailable.contains(action))
                            .accessibilityLabel("Disable \(action.title)").help("Turn off shortcut")
                        Button { keys.reset(action) } label: {
                            Image(systemName:"arrow.counterclockwise").frame(width:22,height:28)
                        }.accessibilityLabel("Reset \(action.title)").help("Restore \(action.standard.label)")
                    }.padding(.horizontal,12).frame(height:44)
                        .background(Color.white.opacity(0.045),in:RoundedRectangle(cornerRadius:10))
                }
            }.frame(height:296,alignment:.top)
        }
    }
}
