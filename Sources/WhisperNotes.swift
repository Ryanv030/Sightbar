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

// The design only knows the "whisper" and "copyNote" IDs. The shortcut
// name is fixed here and neither the model nor an import can override it.
@MainActor final class WhisperNotes:ObservableObject {
    nonisolated static let shortcut = "Sightbar Whisper Notes"
    nonisolated static let timeout = 30
    nonisolated static let limit = 2 * 1024 * 1024
    nonisolated static let setup = "Check that “Sightbar Whisper Notes” runs in Shortcuts and contains only Whisper Notes’ Get Last Transcription action."
    @Published private(set) var text:String?
    @Published private(set) var status = ""
    @Published private(set) var busy = false
    @Published private(set) var copied = false
    private var work:Task<Void,Never>?
    private let read:@Sendable () async throws -> String

    init(read:@escaping @Sendable () async throws -> String = { try await latest() }) {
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
        text = nil
        status = ""
        busy = false
        copied = false
    }

    func refresh() {
        guard enabled, !busy else { return }
        clear()
        busy = true
        status = "Getting last transcription…"
        work = Task { [weak self,read] in
            let result:Result<String,Error>
            do { result = .success(try await read()) }
            catch { result = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            work = nil
            busy = false
            switch result {
            case .success(let value):
                text = value
                status = ""
            case .failure(let error):
                status = (error as? StudioError)?.message ?? Self.setup
            }
        }
    }

    func copy(to pasteboard:NSPasteboard = .general) {
        guard enabled, let text else { return }
        pasteboard.clearContents()
        copied = pasteboard.setString(text,forType:.string)
        status = copied ? "" : "Copy failed. Try again."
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
