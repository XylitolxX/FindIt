import SwiftUI
import AVFoundation
import UIKit

/// 收纳盒二维码标签：生成、保存到相册、分享打印
struct QRLabelView: View {
    let location: String
    @State private var saved = false
    @State private var sharing = false

    var body: some View {
        VStack(spacing: 18) {
            if let label = QRCode.labelImage(location: location) {
                Image(uiImage: label)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Design.corner, style: .continuous))
                    .shadow(radius: 8)
                    .padding(.horizontal, 32)
            }
            Text("把这张标签保存或打印出来，贴在「\(location)」的盒子/抽屉上，之后扫码就能看里面记了什么。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            HStack(spacing: 12) {
                Button {
                    if let label = QRCode.labelImage(location: location) {
                        UIImageWriteToSavedPhotosAlbum(label, nil, nil, nil)
                        saved = true
                    }
                } label: {
                    Label(saved ? "已保存" : "保存到相册", systemImage: "square.and.arrow.down")
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                }
                .buttonStyle(.brandPrimary)
                Button {
                    sharing = true
                } label: {
                    Label("分享/打印", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageGlow()
        .navigationTitle("二维码标签")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $sharing) {
            if let label = QRCode.labelImage(location: location) {
                ShareSheet(items: [label])
            }
        }
        .softAppear()
    }
}

/// 扫码看盒子：相机扫二维码，解析位置后列出该位置物品
struct QRScannerView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var scannedLocation: String?
    @State private var cameraDenied = false

    var body: some View {
        NavigationStack {
            Group {
                if let location = scannedLocation {
                    boxContent(location)
                } else if cameraDenied {
                    ContentUnavailableView(
                        "相机没开权限",
                        systemImage: "camera.fill",
                        description: Text("到「设置 → FindIt → 相机」打开权限，才能扫二维码标签。"))
                } else {
                    ZStack {
                        QRScannerRepresentable { payload in
                            if let location = AppRouter.parseBoxPayload(payload) {
                                scannedLocation = location
                            }
                        } onDenied: {
                            cameraDenied = true
                        }
                        .ignoresSafeArea()
                        VStack {
                            Spacer()
                            Text("对准收纳盒上的FindIt 二维码")
                                .font(.headline)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(.bottom, 36)
                        }
                    }
                }
            }
            .navigationTitle(scannedLocation ?? "扫码看盒子")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                if scannedLocation != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("再扫一个") { scannedLocation = nil }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func boxContent(_ location: String) -> some View {
        let found = store.items(atLocation: location)
        if found.isEmpty {
            ContentUnavailableView(
                "「\(location)」还没记东西",
                systemImage: "shippingbox",
                description: Text("这个位置/盒子里还没有记录，记一件时把位置填成「\(location)」就会出现在这里。"))
        } else {
            List(found) { item in
                NavigationLink {
                    ItemDetailView(itemID: item.id)
                } label: {
                    ItemRow(item: item)
                }
            }
            .listStyle(.insetGrouped)
        }
    }
}

/// 某个位置/盒子的物品列表（深链进入）
struct BoxItemsView: View {
    @EnvironmentObject var store: Store
    let location: String

    var body: some View {
        let found = store.items(atLocation: location)
        Group {
            if found.isEmpty {
                ContentUnavailableView("「\(location)」还没记东西", systemImage: "shippingbox")
            } else {
                List(found) { item in
                    NavigationLink {
                        ItemDetailView(itemID: item.id)
                    } label: {
                        ItemRow(item: item)
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(location)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    QRLabelView(location: location)
                } label: {
                    Image(systemName: "qrcode")
                }
            }
        }
    }
}

struct QRScannerRepresentable: UIViewControllerRepresentable {
    var onScan: (String) -> Void
    var onDenied: () -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onScan = onScan
        vc.onDenied = onDenied
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {}
}

final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onScan: ((String) -> Void)?
    var onDenied: (() -> Void)?
    private var session: AVCaptureSession?
    private var didScan = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setup()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.setup() } else { self?.onDenied?() }
                }
            }
        default:
            onDenied?()
        }
    }

    private func setup() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            onDenied?()
            return
        }
        let session = AVCaptureSession()
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        self.session = session
        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        view.layer.sublayers?.first?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        session?.stopRunning()
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !didScan,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let payload = object.stringValue else { return }
        didScan = true
        session?.stopRunning()
        onScan?(payload)
    }
}
