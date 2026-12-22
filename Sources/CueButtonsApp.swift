import AppKit
import CoreText
import SwiftUI

@main
struct CueButtonsApp: App {
    @AppStorage("appearance") private var appearance = Appearance.system

    init() {
        if let fontURL = Bundle.main.url(forResource: "PublicSans", withExtension: "ttf", subdirectory: "Fonts") {
            CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
        }
    }

    var body: some Scene {
        Window("PIXERA Cue Buttons", id: "main") {
            CueWindow(appearance: $appearance)
                .frame(minWidth: 390, minHeight: 540)
                .preferredColorScheme(appearance.scheme)
        }
        .defaultSize(width: 760, height: 680)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Lizenzen von Drittanbietern") {
                    if let url = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "txt") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }
}

private enum Appearance: String, CaseIterable, Identifiable {
    case system = "Auto"
    case light = "Hell"
    case dark = "Dunkel"

    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private enum CueColorFilter: Hashable {
    case all
    case green
    case exact(RGB)

    func includes(_ color: RGB) -> Bool {
        switch self {
        case .all: true
        case .green: color.isGreen
        case .exact(let selected): color == selected
        }
    }
}

private struct CueWindow: View {
    @Environment(\.colorScheme) private var scheme
    @Binding var appearance: Appearance

    @AppStorage("pixeraHost") private var host = ""
    @AppStorage("scanPort") private var scanPort = "1400"
    @AppStorage("scanProtocol") private var scanProtocol = PixeraProtocol.tcp
    @AppStorage("companionPort") private var companionPort = ""
    @AppStorage("connectionLabel") private var connectionLabel = "PIXERA"
    @AppStorage("pageName") private var pageName = "PIXERA Cues"
    @AppStorage("grid") private var grid = ButtonGrid.streamDeck

    @State private var showSettings = false
    @State private var scan: CueScan?
    @State private var scannedEndpoint: PixeraEndpoint?
    @State private var timelineID: Int64?
    @State private var colorFilter = CueColorFilter.all
    @State private var isScanning = false
    @State private var isExporting = false
    @State private var errorMessage: String?
    @State private var exportedFolder: URL?
    @State private var exportedPages = 0

    private var accent: Color {
        scheme == .dark ? Color(red: 0.73, green: 0.78, blue: 0.85) : Color(red: 0.114, green: 0.196, blue: 0.310)
    }

    private var selection: [Cue] {
        scan?.cues.filter {
            (timelineID == nil || timelineID == $0.timelineID) && colorFilter.includes($0.color)
        } ?? []
    }

    private var palette: [RGB] {
        Set(scan?.cues.map(\.color) ?? []).sorted { $0.encoded < $1.encoded }
    }

    private var endpoint: PixeraEndpoint? {
        try? PixeraEndpoint(host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                            port: scanPort, wireProtocol: scanProtocol)
    }

    private var needsScan: Bool { scannedEndpoint == nil || endpoint != scannedEndpoint }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    connection
                    cues
                }
                .padding(22)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(accent)
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 24) {
                title
                Spacer(minLength: 12)
                appearancePicker
            }
            VStack(alignment: .leading, spacing: 10) {
                title
                appearancePicker
            }
        }
    }

    private var title: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("PIXERA Cue Buttons").font(.custom("Public Sans", size: 22, relativeTo: .title2).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Timeline-Cues für Bitfocus Companion").font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var appearancePicker: some View {
        Picker("Darstellung", selection: $appearance) {
            ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: 160)
        .accessibilityLabel("Darstellung")
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PIXERA-Verbindung").font(.headline).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                TextField("PIXERA-IP", text: $host, prompt: Text("192.168.1.50"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .accessibilityLabel("PIXERA-IP")
                    .onSubmit { if !isScanning && !isExporting { startScan() } }
                Button(action: startScan) { Label("Cues scannen", systemImage: "arrow.clockwise") }
                    .buttonStyle(needsScan ? CueButtonStyle.prominent : CueButtonStyle.secondary)
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(isScanning || isExporting)
            }
            .controlSize(.large)

            DisclosureGroup("Verbindung und Export einstellen", isExpanded: $showSettings) {
                VStack(alignment: .leading, spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { protocolPicker; scanPortField; companionPortField }
                        VStack(alignment: .leading, spacing: 8) { protocolPicker; scanPortField; companionPortField }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { connectionField; pageNameField }
                        VStack(alignment: .leading, spacing: 8) { connectionField; pageNameField }
                    }
                    Text("Das PIXERA-Modul in Companion benötigt einen JSON/TCP-Eingang.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            }
            .font(.subheadline)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Color(nsColor: .systemRed))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .onChange(of: host) { errorMessage = nil }
        .onChange(of: scanPort) { errorMessage = nil }
        .onChange(of: scanProtocol) { errorMessage = nil }
    }

    private var protocolPicker: some View {
        Picker("Protokoll", selection: $scanProtocol) {
            ForEach(PixeraProtocol.allCases) { Text($0.rawValue).tag($0) }
        }
    }

    private var scanPortField: some View {
        TextField("Scan-Port", text: $scanPort)
            .textFieldStyle(.roundedBorder)
            .frame(minWidth: 115, idealWidth: 135)
    }

    private var companionPortField: some View {
        TextField("Companion-Port", text: $companionPort, prompt: Text("Automatisch"))
            .textFieldStyle(.roundedBorder)
            .frame(minWidth: 142, idealWidth: 165)
    }

    private var connectionField: some View {
        TextField("Companion-Verbindung", text: $connectionLabel)
            .textFieldStyle(.roundedBorder)
    }

    private var pageNameField: some View {
        TextField("Seitenname", text: $pageName)
            .textFieldStyle(.roundedBorder)
    }

    private var cues: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Cue-Vorschau").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if let scan {
                    Text("\(selection.count) von \(scan.cues.count)")
                        .monospacedDigit()
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if isScanning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Timelines, Cues und Farben werden gelesen …").foregroundStyle(.secondary)
                }
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            } else if let scan {
                filters(scan)
                cueList
            } else {
                Text("Gib die IP-Adresse deines PIXERA-Servers ein und starte den Scan.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(24)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func filters(_ scan: CueScan) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { timelinePicker(scan); colorPicker; gridPicker }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) { timelinePicker(scan); colorPicker }
                gridPicker
            }
        }
        .controlSize(.large)
    }

    private func timelinePicker(_ scan: CueScan) -> some View {
        Picker("Timeline", selection: $timelineID) {
            Text("Alle Timelines").tag(nil as Int64?)
            ForEach(scan.timelines) { timeline in
                Text(timeline.name).tag(Optional(timeline.id))
            }
        }
        .labelsHidden()
        .accessibilityLabel("Timeline")
    }

    private var colorPicker: some View {
        Picker("Cue-Farbe", selection: $colorFilter) {
            Text("Alle Farben").tag(CueColorFilter.all)
            Text("Grüntöne").tag(CueColorFilter.green)
            if !palette.isEmpty { Divider() }
            ForEach(palette, id: \.self) { color in
                Text(color.hex).tag(CueColorFilter.exact(color))
            }
        }
        .labelsHidden()
        .accessibilityLabel("Cue-Farbe")
    }

    private var gridPicker: some View {
        Picker("Raster", selection: $grid) {
            ForEach(ButtonGrid.allCases) { Text($0.rawValue).tag($0) }
        }
    }

    private var cueList: some View {
        Group {
            if selection.isEmpty {
                Text("Keine Cues für diese Auswahl.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(24)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(selection) { cue in
                        HStack(spacing: 11) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(red: Double(cue.color.red) / 255,
                                            green: Double(cue.color.green) / 255,
                                            blue: Double(cue.color.blue) / 255))
                                .strokeBorder(.primary.opacity(0.15), lineWidth: 1)
                                .frame(width: 16, height: 16)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(cue.label).lineLimit(1)
                                Text(cue.timeline).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Text(cue.color.hex)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .accessibilityElement(children: .combine)
                        Divider()
                    }
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { exportStatus; Spacer(minLength: 4); exportButton }
            VStack(alignment: .leading, spacing: 10) {
                exportStatus
                HStack { Spacer(); exportButton }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(.regularMaterial)
    }

    private var exportStatus: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let folder = exportedFolder {
                Label("\(exportedPages) \(exportedPages == 1 ? "Seite erstellt" : "Seiten erstellt")",
                      systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium))
                Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .buttonStyle(.link)
            } else if scan != nil {
                let count = grid.pageCount(for: selection.count)
                Text(needsScan ? "Verbindung geändert. Scanne erneut." : "\(count) Companion-\(count == 1 ? "Seite" : "Seiten")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text("Import in Companion 5.1")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var exportButton: some View {
        Button(action: startExport) {
            Label(isExporting ? "Export läuft …" : "Buttons exportieren", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(needsScan ? CueButtonStyle.secondary : CueButtonStyle.prominent)
        .controlSize(.large)
        .keyboardShortcut("e", modifiers: .command)
        .disabled(isScanning || isExporting || selection.isEmpty || needsScan)
    }

    private func startScan() {
        errorMessage = nil
        exportedFolder = nil
        do {
            let endpoint = try PixeraEndpoint(host: host.trimmingCharacters(in: .whitespacesAndNewlines),
                                              port: scanPort, wireProtocol: scanProtocol)
            let sameEndpoint = endpoint == scannedEndpoint
            isScanning = true
            Task {
                defer { isScanning = false }
                do {
                    let result = try await Task.detached(priority: .userInitiated) { try PixeraClient.scan(endpoint) }.value
                    scan = result
                    scannedEndpoint = endpoint
                    if !sameEndpoint || !result.timelines.contains(where: { $0.id == timelineID }) { timelineID = nil }
                    if case .exact(let color) = colorFilter, !palette.contains(color) { colorFilter = .all }
                } catch {
                    scan = nil
                    scannedEndpoint = nil
                    errorMessage = error.localizedDescription
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startExport() {
        guard let scannedEndpoint, !needsScan, !selection.isEmpty else { return }
        errorMessage = nil
        let effectivePort = companionPort.isEmpty
            ? (scannedEndpoint.wireProtocol == .tcp ? scannedEndpoint.port : 1400)
            : UInt16(companionPort)
        guard let effectivePort, effectivePort > 0 else {
            errorMessage = "Der Companion-Port muss zwischen 1 und 65535 liegen."
            showSettings = true
            return
        }
        let label = connectionLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = pageName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, !name.isEmpty else {
            errorMessage = "Gib einen Verbindungsnamen und einen Seitennamen ein."
            showSettings = true
            return
        }
        let panel = NSOpenPanel()
        panel.prompt = "Hier exportieren"
        panel.message = "Die App legt einen neuen Ordner mit den Companion-Seiten an."
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        let cues = selection
        let settings = ExportSettings(host: scannedEndpoint.host, port: effectivePort, connectionLabel: label,
                                      pageName: name, grid: grid)
        isExporting = true
        Task {
            defer { isExporting = false }
            guard await panel.begin() == .OK, let parent = panel.url else { return }
            do {
                let folder = try await Task.detached(priority: .userInitiated) {
                    try CompanionExport.write(cues: cues, settings: settings, inside: parent)
                }.value
                exportedPages = settings.grid.pageCount(for: cues.count)
                exportedFolder = folder
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct CueButtonStyle: ButtonStyle {
    static let prominent = CueButtonStyle(isProminent: true)
    static let secondary = CueButtonStyle(isProminent: false)
    let isProminent: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let navy = Color(red: 0.114, green: 0.196, blue: 0.310)
        let lightBlue = Color(red: 0.73, green: 0.78, blue: 0.85)
        let background = isProminent ? (scheme == .dark ? lightBlue : navy) : Color.primary.opacity(0.08)
        return configuration.label
            .font(.callout.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .foregroundStyle(isProminent ? (scheme == .dark ? navy : .white) : .primary)
            .background(background, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.primary.opacity(isProminent ? 0 : 0.1))
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
    }
}
