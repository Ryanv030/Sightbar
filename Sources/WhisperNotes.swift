import SwiftUI

// On macOS the Shortcuts menu-bar helper can take focus, then return
// it to the app that was active before Sightbar. The Shortcuts editor
// itself is a normal app switch and must still dismiss the panel.
enum NoteHandoff {
    case wait, restore, dismiss

    static func isHelper(_ bundle:String?) -> Bool {
        bundle?.lowercased() == "com.apple.workflowkit.shortcutsviewservice"
    }

    static func decide(frontPID:pid_t?,bundle:String?,previous:pid_t?,busy:Bool) -> Self {
        guard let frontPID, !isHelper(bundle) else { return .wait }
        guard frontPID == previous || frontPID == getpid() else { return .dismiss }
        return busy ? .wait : .restore
    }
}

struct WhisperEntry:Sendable,Identifiable {
    let id = UUID()
    let date:Date?
    let text:String

    static func recent(_ data:Data) throws -> [Self] {
        struct Message:Decodable {
            let createdAt:Double?
            let isDeleted:Bool?
            let text:String?
        }
        let rows = try JSONDecoder().decode([Message].self,from:data)
        return Array(rows.compactMap { row -> Self? in
            guard row.isDeleted != true, let time = row.createdAt, let text = row.text,
                  !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return nil }
            return Self(date:Date(timeIntervalSince1970:time),text:text)
        }.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }.prefix(5))
    }

    static func load(folder:String) async throws -> [Self] {
        let url = URL(fileURLWithPath:folder).appendingPathComponent("messages.json")
        return try await Task.detached(priority:.userInitiated) {
            let handle = try FileHandle(forReadingFrom:url)
            defer { try? handle.close() }
            let limit = 64 * 1024 * 1024
            guard let data = try handle.read(upToCount:limit+1), data.count <= limit else {
                throw StudioError("Cannot load Whisper Notes history.")
            }
            return try recent(data)
        }.value
    }
}

// The design only knows the "whisper" and "copyNote" IDs. The shortcut
// name is fixed here and neither the model nor an import can override it.
@MainActor final class WhisperNotes:ObservableObject {
    nonisolated static let shortcut = "Sightbar Whisper Notes"
    nonisolated static let timeout = 30
    nonisolated static let limit = 2 * 1024 * 1024
    nonisolated static let setup = "Check that “Sightbar Whisper Notes” runs in Shortcuts and contains only Whisper Notes’ Get Last Transcription action."
    @Published private(set) var entries:[WhisperEntry] = []
    var text:String? { entries.first?.text }
    private let defaults:UserDefaults
    private var folder:String? { defaults.string(forKey:"whisperLibraryFolder") }
    @Published private(set) var status = ""
    @Published private(set) var busy = false
    private var work:Task<Void,Never>?
    private let read:@Sendable () async throws -> String

    init(defaults:UserDefaults = .standard,read:@escaping @Sendable () async throws -> String = { try await latest() }) {
        self.defaults = defaults
        self.read = read
    }

    @Published private(set) var enabled = false
    func setAccess(_ allowed:Bool) {
        enabled = allowed
        if !allowed { clear() }
    }

    func clear() {
        guard work != nil || text != nil || !status.isEmpty else { return }
        work?.cancel()
        work = nil
        entries = []
        status = ""
        busy = false
    }

    func chooseFolder() {
        let dialog = NSOpenPanel()
        dialog.canChooseDirectories = true
        dialog.canChooseFiles = false
        dialog.message = "Select the Whisper Notes storage folder containing messages.json."
        if let folder { dialog.directoryURL = URL(fileURLWithPath:folder) }
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        guard FileManager.default.fileExists(atPath:url.appendingPathComponent("messages.json").path) else {
            status = "No messages.json in that folder."
            return
        }
        defaults.set(url.path,forKey:"whisperLibraryFolder")
        refresh(recent:true)
    }

    func refresh(recent:Bool = false,completion:(() -> Void)? = nil) {
        guard enabled, !busy else { return }
        clear()
        busy = true
        status = recent ? "Getting recent notes…" : "Getting last transcription…"
        let path = recent ? folder : nil
        work = Task { [weak self,read] in
            let result:Result<[WhisperEntry],Error>
            do {
                if let path, let entries = try? await WhisperEntry.load(folder:path) {
                    guard !entries.isEmpty else { throw StudioError("No transcriptions yet.") }
                    result = .success(entries)
                } else {
                    try Task.checkCancellation()
                    result = .success([WhisperEntry(date:nil,text:try await read())])
                }
            } catch { result = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            work = nil
            busy = false
            switch result {
            case .success(let values):
                entries = values
                status = ""
            case .failure(let error):
                status = (error as? StudioError)?.message ?? Self.setup
            }
            completion?()
        }
    }

    func copy(_ id:UUID? = nil,to pasteboard:NSPasteboard = .general,onSuccess:() -> Void) {
        guard enabled, let text = entries.first(where:{ id == nil || $0.id == id })?.text else { return }
        guard text.utf8.count <= Self.limit else {
            status = "Note too long. Open Whisper Notes to copy it."
            return
        }
        pasteboard.clearContents()
        guard pasteboard.setString(text,forType:.string) else {
            status = "Copy failed. Try again."
            return
        }
        onSuccess()
    }

    var excerpt:String {
        if !status.isEmpty { return status }
        guard let text else { return "" }
        return String(text.prefix(800))
    }

    nonisolated static func decode(_ data:Data) throws -> String {
        guard data.count <= limit else { throw StudioError("Note too long. Open Whisper Notes to copy it.") }
        guard let text = String(data:data,encoding:.utf8),
              !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            throw StudioError("No text returned. Finish a transcription in Whisper Notes and refresh.")
        }
        return text
    }

    // Read the command's plain text output through a pipe, never a temp file
    // or the clipboard. Do not surface shortcut diagnostics containing data.
    nonisolated private static func latest() async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/shortcuts")
        // Get Last Transcription already returns text. Asking Shortcuts to
        // convert it to public.utf8-plain-text can exit 0 with empty stdout.
        process.arguments = ["run",shortcut]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        let stop:@Sendable () -> Void = { if process.isRunning { process.terminate() } }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try process.run()
            let deadline = DispatchWorkItem(block:stop)
            DispatchQueue.global().asyncAfter(deadline:.now() + .seconds(timeout),execute:deadline)
            defer {
                deadline.cancel()
                stop()
                try? pipe.fileHandleForReading.close()
            }
            try Task.checkCancellation()
            var data = Data()
            while data.count <= limit, let bytes = try pipe.fileHandleForReading.read(upToCount:65536), !bytes.isEmpty {
                data.append(bytes)
                try Task.checkCancellation()
            }
            if data.count > limit { throw StudioError("Note too long. Open Whisper Notes to copy it.") }
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw StudioError(setup) }
            return try decode(data)
        } onCancel: { stop() }
    }
}

struct WhisperPreview:View {
    @ObservedObject var notes:WhisperNotes
    let lines:Int
    let tint:Color
    let preview:Bool
    private var enabled:Bool { notes.enabled }
    let settings:() -> Void

    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack {
                Label(preview ? "Sample note" : "Latest transcription",systemImage:"waveform")
                    .font(.system(size:11,weight:.semibold)).foregroundStyle(tint)
                Spacer()
                if !preview {
                    if enabled {
                        if !notes.status.isEmpty && !notes.busy {
                            Button("Shortcuts") { WidgetLink.open("com.apple.shortcuts") { _ in } }
                                .foregroundStyle(tint)
                        }
                        Button { notes.refresh() } label: {
                            Image(systemName:"arrow.clockwise").frame(width:22,height:20)
                        }.disabled(notes.busy).accessibilityLabel("Refresh note").help("Refresh note")
                    } else {
                        Button("Enable…",action:settings).foregroundStyle(tint)
                    }
                }
            }
            Text(verbatim:preview ? "Send the design review notes before Friday’s meeting." :
                 !enabled ? "Enable Whisper Notes in Integrations to see your latest transcript." :
                 notes.excerpt)
                .lineLimit(lines,reservesSpace:true).font(.system(size:12))
                .foregroundStyle(preview || notes.text != nil ? Color.cream : Color.dim)
                .frame(maxWidth:.infinity,alignment:.leading)
        }.padding(10).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:10))
    }
}

struct RecentNotes:View {
    @ObservedObject var notes:WhisperNotes
    let tint:Color
    let close:() -> Void
    let chooseFolder:() -> Void
    @State private var hovered:UUID?

    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text("Recent notes").fontWeight(.bold)
                Spacer()
                if !notes.status.isEmpty && !notes.entries.isEmpty {
                    Text(notes.status).foregroundStyle(Color.orange).lineLimit(1).help(notes.status)
                } else {
                    Text("Select to copy").foregroundStyle(Color.dim)
                }
            }
            VStack(spacing:5) {
                ForEach(notes.entries) { entry in
                    Button { notes.copy(entry.id,onSuccess:close) } label: {
                        HStack(spacing:10) {
                            VStack(alignment:.leading,spacing:3) {
                                Text(entry.date?.formatted(date:.abbreviated,time:.shortened) ?? "Latest · Shortcut")
                                    .font(.system(size:10,weight:.semibold)).foregroundStyle(tint)
                                Text(verbatim:String(entry.text.prefix(400)))
                                    .lineLimit(2,reservesSpace:true).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength:0)
                            Image(systemName:"doc.on.doc").foregroundStyle(tint)
                        }
                        .padding(.horizontal,10).frame(height:60)
                        .background(.white.opacity(hovered == entry.id ? 0.11 : 0.05),in:RoundedRectangle(cornerRadius:9))
                        .contentShape(Rectangle())
                    }.onHover { over in hovered = over ? entry.id : nil }
                }
                if notes.entries.first?.date == nil {
                    Text(notes.status.isEmpty ? "Choose your Whisper Notes folder to see up to five notes." : notes.status)
                        .foregroundStyle(Color.dim).frame(maxWidth:.infinity,alignment:.leading)
                }
            }.frame(height:320,alignment:.top)
            HStack {
                Button(action:chooseFolder) { Label("Choose folder…",systemImage:"folder") }
                Spacer()
                Button { notes.refresh(recent:true) } label: { Label("Refresh",systemImage:"arrow.clockwise") }
            }.foregroundStyle(tint).disabled(notes.busy)
        }
    }
}
