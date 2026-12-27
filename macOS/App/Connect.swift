import CoreImage.CIFilterBuiltins
import SwiftUI

enum Clipboard {
    @MainActor static func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

enum QRCode {
    private static let context = CIContext(options: [.useSoftwareRenderer: true])
    private static let cache = NSCache<NSString, NSImage>()

    static func image(_ address: String) -> NSImage? {
        if let result = cache.object(forKey: address as NSString) { return result }
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(address.utf8)
        generator.correctionLevel = "M"
        guard let output = generator.outputImage else { return nil }
        let bounds = output.extent.insetBy(dx: -4, dy: -4)
        let white = CIImage(color: CIColor.white).cropped(to: bounds)
        let scaled = output.composited(over: white).transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        let result = NSImage(cgImage: cg, size: scaled.extent.size)
        cache.countLimit = 12
        cache.setObject(result, forKey: address as NSString)
        return result
    }
}

struct FolderPicker: View {
    @EnvironmentObject var model: ShareModel
    var body: some View {
        Picker(model.t[.folder], selection: $model.selectedID) {
            ForEach(model.enabledShares) { share in
                Text(verbatim: share.name).tag(share.id)
            }
        }.frame(maxWidth: .infinity)
    }
}

struct GuideView: View {
    @EnvironmentObject var model: ShareModel
    @State private var copied = false
    private var t: Language { model.t }

    private var instruction: Phrase {
        switch model.device {
        case .ios: return .iosGuide
        case .android: return .androidGuide
        case .windows: return .windowsGuide
        case .mac: return .macGuide
        case .linux: return .linuxGuide
        }
    }

    private func step(_ number: Int, _ phrase: Phrase) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)").font(.caption.weight(.bold)).foregroundStyle(.white)
                .frame(width: 19, height: 19).background(Color.ink, in: Circle())
            Text(t[phrase]).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func instructions(_ endpoint: Endpoint) -> some View {
        let value = endpoint.text(for: model.device)
        return Box {
            Picker(t[.connectHelp], selection: $model.device) {
                ForEach(Device.allCases) { device in
                    Text(verbatim: device.rawValue).tag(device)
                }
            }
            .labelsHidden().pickerStyle(.segmented).controlSize(.large)
            HStack(spacing: 12) {
                Text(verbatim: value)
                    .textSelection(.enabled).font(.system(size: 15, weight: .medium, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.layoutDirection, .leftToRight)
                Spacer(minLength: 0)
                Button {
                    Clipboard.copy(value)
                    copied = true
                } label: {
                    Label(t[copied ? .copied : .copy], systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .task(id: copied) {
                    guard copied else { return }
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    copied = false
                }
            }
            .padding(14).background(Color.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .onChange(of: value) { _ in copied = false }
            HStack(alignment: .center, spacing: 22) {
                if let qr = QRCode.image(endpoint.smb) {
                    VStack(spacing: 8) {
                        Image(nsImage: qr).interpolation(.none).resizable().frame(width: 170, height: 170)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.black.opacity(0.08)))
                            .accessibilityLabel(endpoint.smb)
                            .environment(\.layoutDirection, .leftToRight)
                        Text(t[.qrHelp]).font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }.frame(width: 182)
                }
                VStack(alignment: .leading, spacing: 15) {
                    Text(t[.connectHelp]).font(.system(size: 17, weight: .semibold))
                    step(1, instruction)
                    step(2, .signIn)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 8)
        }
    }

    var body: some View {
        if let share = model.selected {
            if model.server?.listening != true { ServicePanel() }
            if let host = model.currentHost {
                Box {
                    HStack(spacing: 20) {
                        FolderPicker()
                        Picker(t[.host], selection: $model.selectedHost) {
                            ForEach(model.addresses) { address in
                                let suffix = address.kind == .tunnel ? "VPN · \(address.adapter)" : address.adapter
                                Text(verbatim: "\(address.host) · \(suffix)").tag(address.host)
                            }
                        }.frame(maxWidth: .infinity)
                    }
                    if share.guest {
                        Label(t[.guest], systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                instructions(Endpoint(host: host, share: share.name))
            } else {
                Box { Label(t[.addressMissing], systemImage: "wifi.slash") }
            }
        } else {
            EmptyShares()
        }
    }
}

struct DrivesView: View {
    @EnvironmentObject var model: ShareModel
    @State private var input = ""
    private var t: Language { model.t }

    private func connect() {
        model.connect(input)
        input = ""
    }

    var body: some View {
        Box {
            Label(t[.newDrive], systemImage: "network").font(.headline)
            DetailText(t[.driveHelp])
            HStack(spacing: 12) {
                TextField("smb://server.local/Shared", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .environment(\.layoutDirection, .leftToRight)
                    .onSubmit(connect)
                Button(t[.connect], action: connect)
                    .buttonStyle(.borderedProminent).disabled(input.isEmpty)
            }.controlSize(.large)
        }
        Text(t[.mounted]).font(.title3.bold()).padding(.top, 6)
        if model.mounts.isEmpty {
            Box {
                VStack(spacing: 14) {
                    Symbol(name: Page.drives.icon, color: .sea, size: 58)
                    DetailText(t[.noDrives])
                }
                .padding(.vertical, 32).frame(maxWidth: .infinity)
            }
        } else {
            ForEach(model.mounts) { drive in
                Box {
                    HStack(spacing: 14) {
                        Symbol(name: "externaldrive.fill", color: .sea)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: drive.name).font(.headline).lineLimit(1)
                            FilePath(value: drive.server + " · " + drive.path)
                        }
                        Spacer()
                        Button(t[.openFinder]) {
                            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: drive.path)
                        }
                        Button { model.dialog = .eject(drive) } label: {
                            Image(systemName: "eject.fill")
                        }.accessibilityLabel(t[.eject]).help(t[.eject])
                    }
                }
            }
        }
    }
}
