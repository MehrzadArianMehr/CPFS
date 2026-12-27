import SwiftUI

struct ActivityView: View {
    @EnvironmentObject var model: ShareModel
    private var t: Language { model.t }

    private func rate(_ number: Double?) -> String {
        guard let number, number.isFinite, number >= 0 else { return "—" }
        let bytes = Int64(min(number, Double(Int64.max / 2)))
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .binary) + "/s"
    }

    private func eventLabel(_ kind: FolderEvent.Kind) -> (Phrase, String, Color) {
        switch kind {
        case .added: return (.added, "plus.circle.fill", .green)
        case .changed: return (.changed, "pencil.circle.fill", .blue)
        case .renamed: return (.renamed, "arrow.right.circle.fill", .purple)
        case .removed: return (.removed, "minus.circle.fill", .orange)
        case .missed: return (.missed, "exclamationmark.triangle.fill", .orange)
        }
    }

    private func row(_ event: FolderEvent) -> some View {
        let (phrase, icon, color) = eventLabel(event.kind)
        return HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(color)
            Text(t[phrase]).font(.callout.weight(.medium))
            FilePath(value: event.path)
            Spacer()
            Text(event.time, style: .time).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.padding(.vertical, 4)
    }

    private var peerBox: some View {
        Box {
            HStack {
                Text(t[.peers]).font(.title3.bold())
                Spacer()
                ServiceDot()
                Text(t[model.status]).font(.callout).foregroundStyle(.secondary)
            }
            if model.server != nil {
                if model.peers.isEmpty {
                    HStack(spacing: 12) {
                        Symbol(name: "desktopcomputer", color: .secondary, size: 36)
                        Text(t[.noPeers]).foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(model.peers) { peer in
                        HStack(spacing: 12) {
                            Symbol(name: "desktopcomputer", color: .sea, size: 34)
                            Text(verbatim: peer.address).font(.body.monospaced()).textSelection(.enabled)
                            Spacer(minLength: 4)
                            Label(rate(peer.receivedPerSecond), systemImage: "arrow.down.circle")
                                .help(t[.incoming]).accessibilityLabel(t[.incoming] + " " + rate(peer.receivedPerSecond))
                            Label(rate(peer.sentPerSecond), systemImage: "arrow.up.circle")
                                .help(t[.outgoing]).accessibilityLabel(t[.outgoing] + " " + rate(peer.sentPerSecond))
                        }.monospacedDigit()
                    }
                }
            }
            DetailText(t[.peerNote])
        }
    }

    var body: some View {
        peerBox
        if model.selected != nil {
            Box {
                HStack {
                    Text(t[.recent]).font(.title3.bold())
                    Spacer()
                    Toggle(t[.watch], isOn: Binding(get: { model.history != nil }, set: model.watch))
                        .toggleStyle(.switch).fixedSize()
                }
                FolderPicker()
                DetailText(t[.watchNote])
                if let history = model.history {
                    Divider()
                    if history.rows.isEmpty {
                        Label(t[.waiting], systemImage: "clock")
                            .foregroundStyle(.secondary).padding(.vertical, 12)
                    } else {
                        HStack {
                            FilePath(value: history.root)
                            Spacer()
                            Button(t[.clear]) { model.history = ActivityHistory(root: history.root) }
                        }
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(history.rows) { event in row(event) }
                        }
                    }
                }
            }
        } else {
            EmptyShares()
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: ShareModel
    private var t: Language { model.t }

    var body: some View {
        Box {
            HStack {
                Label(t[.language], systemImage: "globe").fontWeight(.medium)
                Spacer()
                Picker(t[.language], selection: $model.language) {
                    ForEach(Language.allCases) { language in
                        Text(language.name).tag(language)
                    }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 235)
            }
            Divider()
            HStack {
                Label(t[.theme], systemImage: "circle.lefthalf.filled").fontWeight(.medium)
                Spacer()
                Picker(t[.theme], selection: $model.theme) {
                    ForEach(Theme.allCases, id: \.self) { theme in
                        Text(t[theme.label]).tag(theme)
                    }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 235)
            }
            Divider()
            Toggle(isOn: $model.showsMenu) { Label(t[.menu], systemImage: "menubar.rectangle").fontWeight(.medium) }
                .toggleStyle(.switch)
        }
        Text(t[.about]).font(.title3.bold()).padding(.top, 6)
        Box {
            HStack(spacing: 16) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: "PeykShare \(model.version) · \(Platform.architecture)").font(.headline)
                    DetailText(t[.aboutNote])
                }
            }
            Divider()
            HStack(spacing: 18) {
                Link(t[.source], destination: URL(string: "https://github.com/MehrzadArianMehr/CPFS/tree/macos/macOS")!)
                if let license = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
                    Button(t[.license]) { NSWorkspace.shared.open(license) }.buttonStyle(.link)
                }
                Spacer()
                Button(t[.sharingSettings], action: model.showSharingSettings)
            }
        }
    }
}
