import Foundation
import Combine

@objc(DrawingWorker) private protocol DrawingWorker {
    @objc(frame:input:reply:) func frame(_ script:String,input:Data,reply:@escaping(Data?,String?)->Void)
}

struct ScriptEvent:Encodable,Equatable {
    var type:String
    var id:String?
    var value:Double?
    var x:Double?
    var y:Double?
    var passive:Bool { type == "hover" || type == "leave" || type == "draw" }
    var commits:Bool { type == "button" || type == "slider" || type == "up" }
}

struct ScriptInput:Encodable,Equatable {
    var data:[String:Double], labels:[String:String], height:Int, tint:String
    var preview:Bool, reduced:Bool, backdrop:Bool
    let networkHistory:[[Double?]]?
    var state = "{}", memory = "{}", canSave = false
    var time = 0.0, dt = 0.0
    var event = ScriptEvent(type:"draw")
    var pointer = ScriptEvent(type:"leave")

    init(_ program:WidgetCanvas,tint:Recipe.Tint,inputs:[String:CanvasAtom],preview:Bool,reduced:Bool,allowBackdrop:Bool = false,networkHistory:[[Double?]] = []) {
        data = inputs.compactMapValues(\.number)
        labels = inputs.mapValues(\.text)
        self.tint = tint.rawValue
        self.preview = preview
        self.networkHistory = program.networkHistory == true ? (preview ? [] : networkHistory) : nil
        self.reduced = reduced
        height = program.height
        backdrop = program.backdrop == true && (preview || allowBackdrop)
    }
}

// The CLI requests one still synchronously. The UI always submits on the
// background queue, with one outstanding frame per widget and no retries.
final class DrawingService:@unchecked Sendable {
    static let shared = DrawingService()
    private let queue = DispatchQueue(label:"Sightbar.drawing",qos:.userInitiated)
    private var connection:NSXPCConnection?
    private let offline = StudioError("Drawing service unavailable. Open the complete Sightbar app bundle.")

    deinit { connection?.invalidate() }

    private enum Reply {
        case output(Data)
        case rejected(StudioError)
        case interrupted
    }

    private final class Response:@unchecked Sendable {
        let finished = DispatchSemaphore(value:0)
        private let lock = NSLock()
        private var value:Reply?
        func finish(_ result:Reply) {
            lock.withLock {
                guard value == nil else { return }
                value = result
                finished.signal()
            }
        }
        func read() -> Reply? {
            guard finished.wait(timeout:.now()+2) == .success else { return nil }
            return lock.withLock { value }
        }
    }

    private func frame(source:String,input:ScriptInput) throws -> ScriptFrame {
        guard let id = Bundle.main.bundleIdentifier,
              FileManager.default.fileExists(atPath:Bundle.main.bundleURL.appendingPathComponent("Contents/XPCServices/Drawing.xpc").path)
        else { throw offline }
        if connection == nil {
            let service = NSXPCConnection(serviceName:id + ".Drawing")
            service.remoteObjectInterface = NSXPCInterface(with:DrawingWorker.self)
            service.resume()
            connection = service
        }
        let response = Response()
        guard let worker = connection?.remoteObjectProxyWithErrorHandler({ _ in
            response.finish(.interrupted)
        }) as? DrawingWorker else { throw offline }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let request = try encoder.encode(input)
        guard request.count <= 96 * 1024 else { throw StudioError("Reduce the amount of widget state.") }
        worker.frame(source,input:request) { result,message in
            if let result { response.finish(.output(result)) }
            else { response.finish(.rejected(StudioError(String((message ?? "Drawing stopped.").prefix(120))))) }
        }
        let bytes:Data
        let reply = response.read()
        switch reply {
        case .output(let data): bytes = data
        case .rejected(let error): throw error
        case .interrupted, nil:
            connection?.invalidate()
            connection = nil
            throw StudioError(reply == nil ? "Drawing service timed out." : "Drawing service interrupted. Restart drawing.")
        }
        do { return try ScriptFrame.read(bytes,height:input.height) }
        catch let error as StudioError { throw error }
        catch { throw StudioError("Invalid drawing command. Check the types and order of arguments.") }
    }

    func still(source:String,input:ScriptInput) throws -> ScriptFrame {
        try queue.sync { try frame(source:source,input:input) }
    }

    func submit(source:String,input:ScriptInput,completion:@escaping @MainActor (Result<ScriptFrame,Error>)->Void) {
        queue.async { [self] in
            let result = Result { try frame(source:source,input:input) }
            DispatchQueue.main.async { completion(result) }
        }
    }
}

// One clock and one state owner across the badge, open panel and backdrop.
// No worker is kept alive by an offscreen animation.
@MainActor final class ScriptPlayer:ObservableObject {
    @Published private(set) var frame:ScriptFrame?
    @Published private(set) var failure:String?
    // A slow request must not block the submission queue of another widget.
    private let service = DrawingService()
    private var mounts:Set<UUID> = []
    private var source = ""
    private var fps = 0
    private var latest:ScriptInput?
    private var pending:[ScriptEvent] = []
    private var pointer = ScriptEvent(type:"leave")
    private var state = "{}", memory = "{}", savedMemory = "{}"
    private var storage:(UserDefaults,String)?
    private var scheduled:Task<Void,Never>?
    private var sliderSave:Task<Void,Never>?
    private var pendingSave:String?
    private var running = false, dirty = false, retired = false
    private var elapsed = 0.0, last:TimeInterval?
    private var epoch = 0
    static func key(_ id:UUID) -> String { "script.memory." + id.uuidString }

    func connectStorage(_ defaults:UserDefaults,id:UUID) {
        let key = Self.key(id)
        storage = (defaults,key)
        if let saved = defaults.string(forKey:key),ScriptFrame.validObject(saved,limit:8192) {
            memory = saved
            savedMemory = saved
        } else { defaults.removeObject(forKey:key) }
    }
    private func flushSave() {
        sliderSave?.cancel()
        sliderSave = nil
        defer { pendingSave = nil }
        guard let value = pendingSave,value != savedMemory,let (defaults,key) = storage else { return }
        defaults.set(value,forKey:key)
        savedMemory = value
    }
    private func save(_ value:String,from event:ScriptEvent) {
        guard storage != nil,event.commits else { return }
        pendingSave = value
        guard event.type == "slider",!mounts.isEmpty else { flushSave(); return }
        // Sample continuous changes at most four times a second, including the final value.
        if sliderSave == nil {
            sliderSave = Task { [weak self] in
                try? await Task.sleep(for:.milliseconds(250))
                if !Task.isCancelled { self?.flushSave() }
            }
        }
    }
    func still(_ frame:ScriptFrame) { self.frame = frame }
    func attach(_ id:UUID,program:WidgetCanvas,input:ScriptInput) {
        guard !retired,let lines = program.script else { return }
        mounts.insert(id)
        source = lines.joined(separator:"\n")
        if fps != (program.fps ?? 0) {
            scheduled?.cancel()
            scheduled = nil
        }
        fps = program.fps ?? 0
        latest = input
        dirty = true
        schedule()
    }
    func detach(_ id:UUID,panel:Bool) {
        guard mounts.remove(id) != nil else { return }
        if panel {
            pending.removeAll { $0.passive }
            if !mounts.isEmpty { send(ScriptEvent(type:"leave")) }
        }
        guard mounts.isEmpty else { return }
        // Hiding the bar stops its clock. Finish accepted edits in order, even
        // if the final pointer-up is still queued behind an in-flight frame.
        scheduled?.cancel()
        scheduled = nil
        pending.removeAll { $0.passive }
        flushSave()
        last = nil
        schedule()
    }
    func reset(retire:Bool = false) {
        // Removing a widget or changing its program/access invalidates all work.
        sliderSave?.cancel()
        sliderSave = nil
        pendingSave = nil
        retired = retire
        mounts.removeAll()
        epoch += 1
        scheduled?.cancel()
        scheduled = nil
        latest = nil
        source = ""
        storage = nil
        state = "{}"
        memory = "{}"
        savedMemory = "{}"
        elapsed = 0
        last = nil
        running = false
        pending.removeAll()
        pointer = ScriptEvent(type:"leave")
        frame = nil
        failure = nil
    }
    func retry() {
        failure = nil
        state = "{}"
        elapsed = 0
        last = nil
        dirty = true
        schedule()
    }
    func send(_ event:ScriptEvent) {
        guard !mounts.isEmpty,failure == nil else { return }
        // Coalesce redundant samples, never replace a stroke boundary. Reserve
        // the last slot for pointer-up so even a saturated queue can commit.
        if let tail = pending.last {
            if (event.passive && tail.passive) ||
                (event.type == "slider" && tail.type == "slider" && event.id == tail.id) ||
                (event.type == "drag" && tail.type == "drag" && (event == tail || pending.count >= 5)) {
                pending.removeLast()
            }
        }
        if pending.count >= 31 {
            if let spare = pending.firstIndex(where:{ $0.passive || $0.type == "drag" }) {
                pending.remove(at:spare)
            } else if event.type != "up" || pending.count >= 32 { return }
        }
        pending.append(event)
        scheduled?.cancel()
        scheduled = nil
        schedule()
    }

    private func schedule() {
        guard !running,scheduled == nil,failure == nil,let latest else { return }
        let hidden = mounts.isEmpty
        if hidden && pending.isEmpty {
            pointer = ScriptEvent(type:"leave")
            last = nil
            return
        }
        guard dirty || !pending.isEmpty || (!latest.reduced && fps > 0) else { return }
        let hoverRate = latest.reduced ? 12 : max(12,fps)
        let rate = pending.first?.type == "hover" ? hoverRate : (!pending.isEmpty || dirty ? 30 : fps)
        let delay = hidden ? 0 : max(0,(last ?? 0) + 1/Double(rate) - ProcessInfo.processInfo.systemUptime)
        scheduled = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(for:.seconds(delay)) }
            guard !Task.isCancelled else { return }
            self?.scheduled = nil
            self?.draw()
        }
    }

    private func draw() {
        guard var input = latest,!mounts.isEmpty || !pending.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        input.dt = input.reduced || mounts.isEmpty ? 0 : min(1,max(0,now-(last ?? now)))
        elapsed += input.dt
        input.time = input.reduced ? 0 : elapsed
        last = mounts.isEmpty ? nil : now
        dirty = false
        input.state = state
        input.memory = memory
        input.canSave = storage != nil
        if !pending.isEmpty { input.event = pending.removeFirst() }
        let event = input.event
        if event.x != nil || event.type == "leave" { pointer = event }
        input.pointer = pointer
        running = true
        let stamp = epoch
        service.submit(source:source,input:input) { [weak self] result in
            guard let self,self.epoch == stamp else { return }
            self.running = false
            if self.mounts.isEmpty && event.passive {
                self.schedule()
                return
            }
            switch result {
            case .success(let output):
                self.state = output.state
                self.memory = output.memory
                self.save(output.memory,from:event)
                self.frame = output
                self.schedule()
            case .failure(let error):
                self.failure = error.localizedDescription
                self.frame = nil
                self.pending.removeAll()
            }
        }
    }
}
