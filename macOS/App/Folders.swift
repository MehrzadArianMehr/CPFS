import SwiftUI

struct ServicePanel: View {
    @EnvironmentObject var model: ShareModel
    var body: some View {
        let on = model.server?.listening == true
        HStack(spacing: 14) {
            Symbol(name: on ? "network" : "wifi.exclamationmark", color: on ? .sea : .orange, size: 46)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.t[model.status]).font(.headline)
                DetailText(model.t[on ? .serviceReady : .serviceExplain])
            }
            Spacer(minLength: 0)
            Button(model.t[.sharingSettings], action: model.showSharingSettings)
        }
        .padding(17)
        .background((on ? Color.sea : .orange).opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct EmptyShares: View {
    @EnvironmentObject var model: ShareModel
    var body: some View {
        if !model.loaded {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
        } else if !model.failed {
            Box {
                VStack(spacing: 14) {
                    Symbol(name: "folder.badge.plus", color: .ink, size: 66)
                    Text(model.t[.noShares]).font(.title2.bold())
                    DetailText(model.t[.howToStart]).multilineTextAlignment(.center).frame(maxWidth: 335)
                    Button(model.t[.choose], action: model.chooseFolder)
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .keyboardShortcut("n")
                        .padding(.top, 4)
                }
                .padding(.vertical, 54).frame(maxWidth: .infinity)
            }
        }
    }
}

struct FoldersView: View {
    @EnvironmentObject var model: ShareModel
    private var t: Language { model.t }

    private func shareRow(_ share: Share) -> some View {
        Box {
            HStack(spacing: 12) {
                Symbol(name: share.managed ? "folder.fill" : "folder", color: share.managed ? .blue : .secondary, size: 43)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: share.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        .truncationMode(.middle).textSelection(.enabled)
                    FilePath(value: share.path)
                }
                Spacer(minLength: 4)
                if share.enabled {
                    Button(t[.connect]) { model.guide(for: share) }.controlSize(.large)
                }
                Menu {
                    Button(t[.openFinder]) {
                        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: share.path)
                    }
                    if let host = model.currentHost, share.enabled {
                        Button(t[.copyURL]) { Clipboard.copy(Endpoint(host: host, share: share.name).smb) }
                    }
                    Divider()
                    if share.managed {
                        if share.enabled {
                            Button(t[.edit]) { model.dialog = .edit(share) }
                        }
                        Button(t[.stop] + "…", role: .destructive) { model.dialog = .remove(share) }
                    } else {
                        Button(t[.sharingSettings], action: model.showSharingSettings)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 17)).frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(t[.more]).help(t[.more])
            }
            Divider()
            if share.enabled {
                HStack(spacing: 16) {
                    Label(t[share.access.readOnly ? .readOnly : .writable], systemImage: share.access.readOnly ? "eye" : "pencil")
                    Label(t[share.access.encrypted ? .encrypted : .optional], systemImage: share.access.encrypted ? "lock.fill" : "lock.open")
                    Label(t[share.guest ? .guest : .noGuest], systemImage: share.guest ? "exclamationmark.triangle.fill" : "person.crop.circle.badge.checkmark")
                        .foregroundStyle(share.guest ? Color.orange : .secondary)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Label(t[.disabled], systemImage: "pause.circle").foregroundStyle(.secondary)
            }
            if !share.managed { Text(t[.systemShare]).font(.caption).foregroundStyle(.secondary) }
        }
    }

    var body: some View {
        ServicePanel()
        if model.shares.isEmpty {
            EmptyShares()
        } else {
            ForEach(model.shares) { share in shareRow(share) }
        }
    }
}

struct ReviewSheet: View {
    @EnvironmentObject var model: ShareModel
    private var t: Language { model.t }
    let folder: LocalFolder?
    let existing: Share?
    @State private var name: String
    @State private var access: Access
    @State private var recordID = Share.newID()

    init(folder: LocalFolder) {
        self.folder = folder
        existing = nil
        _name = State(initialValue: ShareChange.suggestName(URL(fileURLWithPath: folder.path)))
        _access = State(initialValue: Access())
    }

    init(share: Share) {
        folder = nil
        existing = share
        _name = State(initialValue: share.name)
        _access = State(initialValue: share.access)
    }

    private var change: ShareChange {
        if let existing { return .update(existing, access) }
        return .create(folder: folder!, name: name, access: access, id: recordID)
    }

    private var validation: String? {
        if model.failed { return t[.readFailure] }
        do {
            try change.check(against: model.shares)
            return nil
        } catch let problem as ShareProblem { return t.message(problem) }
        catch { return error.localizedDescription }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Symbol(name: "folder.badge.gearshape", color: .ink, size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t[existing == nil ? .newShare : .review]).font(.title2.bold())
                    FilePath(value: change.target.path)
                }
            }
            Box {
                HStack(spacing: 16) {
                    Text(t[.shareName]).fontWeight(.medium)
                    Spacer()
                    if existing != nil {
                        Text(verbatim: name).font(.body.monospaced()).lineLimit(1)
                    } else {
                        TextField("Shared", text: $name)
                            .multilineTextAlignment(.leading).textFieldStyle(.roundedBorder)
                            .environment(\.layoutDirection, .leftToRight)
                            .frame(width: 240)
                    }
                }
                Divider()
                Toggle(t[.readOnly], isOn: $access.readOnly)
                Toggle(t[.encrypt], isOn: $access.encrypted)
                Label(t[.noGuest], systemImage: "person.crop.circle.badge.checkmark").foregroundStyle(.secondary)
            }
            .toggleStyle(.switch)
            DetailText(t[.permissionNote])
            if let validation {
                Label(validation, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else if !access.readOnly || !access.encrypted {
                DetailText(t[.riskNote])
            }
            HStack {
                Button(t[.sharingSettings], action: model.showSharingSettings).buttonStyle(.link)
                Spacer()
                Button(t[.cancel]) { model.dialog = nil }.keyboardShortcut(.cancelAction)
                Button(t[existing == nil ? .apply : .save]) { model.apply(change) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(validation != nil || (existing?.access == access && existing?.guest == false))
            }
        }
        .padding(26).frame(width: 530)
    }
}

struct ConfirmSheet: View {
    @EnvironmentObject var model: ShareModel
    let title: Phrase
    let message: Phrase
    let name: String
    let path: String
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.t[title]).font(.title2.bold())
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: name).font(.headline)
                FilePath(value: path)
            }
            DetailText(model.t[message])
            HStack {
                Spacer()
                Button(model.t[.cancel]) { model.dialog = nil }.keyboardShortcut(.cancelAction)
                Button(model.t[title], role: .destructive, action: confirm).buttonStyle(.borderedProminent).tint(.red)
            }
        }.padding(26).frame(width: 440)
    }
}
