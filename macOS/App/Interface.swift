import SwiftUI

extension Color {
    static let sea = Color(red: 0.02, green: 0.50, blue: 0.56)
    static let ink = Color(red: 0.10, green: 0.38, blue: 0.82)
    static let pane = Color(nsColor: .windowBackgroundColor)
}

struct Box<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(scheme == .dark ? Color.white.opacity(0.055) : .white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.08)))
    }
}

struct Symbol: View {
    let name: String
    var color: Color = .blue
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.11), in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

struct ServiceDot: View {
    @EnvironmentObject private var model: ShareModel
    var body: some View {
        let listening = model.server?.listening
        let color: Color = listening == nil ? .secondary : (listening == true ? .green : .orange)
        Circle().fill(color).frame(width: 8, height: 8)
            .overlay(Circle().stroke(color.opacity(0.17), lineWidth: 4))
            .accessibilityHidden(true)
    }
}

struct FilePath: View {
    let value: String
    var body: some View {
        Text(verbatim: value)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
            .help(value)
    }
}

struct DetailText: View {
    let value: String
    init(_ value: String) { self.value = value }
    var body: some View {
        Text(verbatim: value)
            .font(.callout)
            .lineSpacing(3)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Sidebar: View {
    @EnvironmentObject private var model: ShareModel
    @Environment(\.colorScheme) var scheme
    private var t: Language { model.t }

    private func section(_ title: Phrase) -> some View {
        Text(t[title]).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 12).padding(.bottom, 4)
    }

    private func item(_ page: Page) -> some View {
        let selected = model.page == page
        return Button {
            model.page = page
        } label: {
            HStack(spacing: 10) {
                Image(systemName: page.icon)
                    .frame(width: 20)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(selected ? .white : (scheme == .dark ? Color.cyan : Color.ink))
                Text(t[page.title]).font(.body.weight(selected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? .white : Color.primary)
            .padding(.horizontal, 11)
            .frame(minHeight: 36)
            .contentShape(Rectangle())
            .background(selected ? Color.ink : .clear, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 44, height: 44)
                Text("PeykShare").font(.system(size: 19, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 5).padding(.bottom, 28)
            section(.thisMac)
            item(.folders)
            item(.guide)
            item(.activity)
            section(.network).padding(.top, 22)
            item(.drives)
            Spacer()
            item(.settings)
            Divider().padding(.vertical, 9)
            HStack(spacing: 9) {
                ServiceDot()
                Text(t[model.status]).font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 12)
            if let address = model.addresses.first {
                Text(verbatim: address.host)
                    .lineLimit(1).truncationMode(.middle)
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.top, 2).help(address.host)
            }
        }
        .padding(.horizontal, 12).padding(.top, 42).padding(.bottom, 23)
        .frame(width: 215)
        .background(scheme == .dark ? Color.black.opacity(0.14) : Color.ink.opacity(0.042))
    }
}

struct RootView: View {
    @EnvironmentObject var model: ShareModel
    private var t: Language { model.t }

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text(t[model.page.title]).font(.system(size: 25, weight: .bold))
                    Spacer()
                    if model.page != .settings {
                        Button { model.refresh() } label: {
                            Image(systemName: "arrow.clockwise").frame(width: 22, height: 22)
                        }
                        .keyboardShortcut("r")
                        .buttonStyle(.borderless)
                        .help(t[.refresh])
                        .accessibilityLabel(t[.refresh])
                    }
                    if model.page == .folders && !model.shares.isEmpty {
                        Button(action: model.chooseFolder) {
                            Label(t[.newShare], systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .keyboardShortcut("n")
                        .disabled(model.failed)
                    }
                }
                .frame(minHeight: 38)
                .padding(.horizontal, 28).padding(.top, 32).padding(.bottom, 18)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if model.failed && [.folders, .activity, .guide].contains(model.page) {
                            Box {
                                Label(t[.readFailure], systemImage: "exclamationmark.triangle")
                                Button(t[.sharingSettings], action: model.showSharingSettings)
                            }
                        }
                        switch model.page {
                        case .folders: FoldersView()
                        case .guide: GuideView()
                        case .activity: ActivityView()
                        case .drives: DrivesView()
                        case .settings: SettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 28).padding(.bottom, 24)
                }
                .id(model.page)
            }
        }
        .frame(minWidth: 860, idealWidth: 962, minHeight: 590, idealHeight: 680)
        .background(Color.pane.ignoresSafeArea())
        .disabled(model.busy)
        .overlay {
            if model.busy {
                ZStack {
                    Color.black.opacity(0.1).ignoresSafeArea()
                    ProgressView(t[.approved]).padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .sheet(item: $model.dialog) { dialog in
            Group {
                switch dialog {
                case .new(let folder): ReviewSheet(folder: folder)
                case .edit(let share): ReviewSheet(share: share)
                case .remove(let share):
                    ConfirmSheet(title: .stop, message: .stopNote, name: share.name, path: share.path) {
                        model.apply(.remove(share))
                    }
                case .eject(let drive):
                    ConfirmSheet(title: .eject, message: .ejectNote, name: drive.name, path: drive.path) {
                        model.disconnect(drive)
                    }
                }
            }
            .environmentObject(model)
            .environment(\.layoutDirection, t.rtl ? .rightToLeft : .leftToRight)
        }
        .alert(t[.error], isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button(t[.ok]) { model.errorMessage = nil }
        } message: { Text(verbatim: model.errorMessage ?? "") }
        .environment(\.layoutDirection, t.rtl ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: t.rawValue))
        .preferredColorScheme(model.theme.scheme)
        .tint(.ink)
    }
}
