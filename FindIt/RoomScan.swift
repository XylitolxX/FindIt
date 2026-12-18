import SwiftUI
import RoomPlan
import simd

/// 雷达扫描出的真实布局元素（墙/门/窗/家具），俯视平面坐标（米）
struct LayoutElement: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: String        // wall / door / window / opening / object
    var name: String        // 柜子 / 桌子 / 床 …
    var x: Float
    var z: Float
    var width: Float
    var depth: Float
    var angle: Float        // 绕 Y 轴弧度
}

struct RoomLayout: Codable, Equatable {
    var room: String
    var scannedAt: Date
    var elements: [LayoutElement]
    var furniture: [LayoutElement] { elements.filter { $0.kind == "object" } }
}

/// 扫描布局存当前用户目录，按房间名一文件
@MainActor enum RoomLayoutStore {
    private static func fileURL(room: String) -> URL {
        let safe = room.replacingOccurrences(of: "/", with: "_")
        return UserManager.shared.currentDirectory
            .appendingPathComponent("layout-\(safe).json")
    }
    static func load(room: String) -> RoomLayout? {
        guard let data = try? Data(contentsOf: fileURL(room: room)) else { return nil }
        return try? JSONDecoder().decode(RoomLayout.self, from: data)
    }
    static func save(_ layout: RoomLayout) {
        guard let data = try? JSONEncoder().encode(layout) else { return }
        try? data.write(to: fileURL(room: layout.room), options: .atomic)
    }
    static func delete(room: String) {
        try? FileManager.default.removeItem(at: fileURL(room: room))
    }
}

enum RoomScanSupport {
    static var isSupported: Bool { RoomCaptureSession.isSupported }
}

/// RoomPlan 扫描页：举着手机绕房间走一圈，AI 生成墙/门窗/家具真实布局
struct RoomScanView: View {
    @Environment(\.dismiss) private var dismiss
    let room: String
    let onSaved: (RoomLayout) -> Void
    @State private var scanning = false
    @State private var finished = false
    @State private var errorMessage: String?
    @State private var captureView = RoomCaptureView(frame: .zero)

    var body: some View {
        ZStack(alignment: .bottom) {
            RoomCaptureRepresentable(captureView: captureView, room: room) { layout in
                RoomLayoutStore.save(layout)
                finished = true
                onSaved(layout)
                dismiss()
            } onError: { message in
                errorMessage = message
            }
            .ignoresSafeArea()
            VStack(spacing: 12) {
                Text(scanning
                     ? "慢慢绕房间走一圈，对准墙、门窗和柜子桌子"
                     : "用雷达扫描「\(room)」，生成真实布局和陈列")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 2)
                HStack(spacing: 12) {
                    Button("取消") {
                        captureView.captureSession.stop()
                        dismiss()
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 13)
                    .background(.ultraThinMaterial, in: Capsule())
                    Button {
                        if scanning {
                            captureView.captureSession.stop()
                        } else {
                            scanning = true
                            captureView.captureSession.run(
                                configuration: RoomCaptureSession.Configuration())
                        }
                    } label: {
                        Label(scanning ? "完成扫描" : "开始扫描",
                              systemImage: scanning ? "checkmark.circle.fill" : "lidar.viewfinder")
                            .font(.headline)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 13)
                    }
                    .buttonStyle(.brandPrimary)
                }
            }
            .padding(20)
            .padding(.bottom, 12)
        }
        .alert("扫描没成功", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onDisappear {
            if !finished { captureView.captureSession.stop() }
        }
    }
}

private struct RoomCaptureRepresentable: UIViewRepresentable {
    let captureView: RoomCaptureView
    let room: String
    let onSaved: (RoomLayout) -> Void
    let onError: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(onSaved: onSaved, onError: onError)
    }

    func makeUIView(context: Context) -> RoomCaptureView {
        captureView.delegate = context.coordinator
        context.coordinator.roomName = room
        return captureView
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}

    @objc(FindItRoomCaptureCoordinator) final class Coordinator: NSObject, RoomCaptureViewDelegate {
        let onSaved: (RoomLayout) -> Void
        let onError: (String) -> Void
        var roomName = ""
        init(onSaved: @escaping (RoomLayout) -> Void,
             onError: @escaping (String) -> Void) {
            self.onSaved = onSaved
            self.onError = onError
            super.init()
        }
        required init?(coder: NSCoder) {
            self.onSaved = { _ in }
            self.onError = { _ in }
            super.init()
        }
        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            true
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            if let error {
                onError("处理扫描结果失败：\(error.localizedDescription)")
                return
            }
            onSaved(RoomLayout(room: roomName, scannedAt: Date(),
                               elements: Self.elements(from: processedResult)))
        }

        private static func elements(from room: CapturedRoom) -> [LayoutElement] {
            var result: [LayoutElement] = []
            func add(kind: String, name: String,
                     dimensions: SIMD3<Float>, transform: simd_float4x4) {
                let angle = atan2(transform.columns.0.z, transform.columns.0.x)
                result.append(LayoutElement(
                    kind: kind, name: name,
                    x: transform.columns.3.x, z: transform.columns.3.z,
                    width: dimensions.x, depth: max(dimensions.z, 0.08),
                    angle: angle))
            }
            for wall in room.walls {
                add(kind: "wall", name: "墙", dimensions: wall.dimensions,
                    transform: wall.transform)
            }
            for door in room.doors {
                add(kind: "door", name: "门", dimensions: door.dimensions,
                    transform: door.transform)
            }
            for window in room.windows {
                add(kind: "window", name: "窗", dimensions: window.dimensions,
                    transform: window.transform)
            }
            for opening in room.openings {
                add(kind: "opening", name: "开口", dimensions: opening.dimensions,
                    transform: opening.transform)
            }
            for object in room.objects {
                add(kind: "object", name: name(for: object.category),
                    dimensions: object.dimensions, transform: object.transform)
            }
            return result
        }

        private static func name(for category: CapturedRoom.Object.Category) -> String {
            switch category {
            case .storage: return "柜子"
            case .refrigerator: return "冰箱"
            case .stove: return "灶台"
            case .bed: return "床"
            case .sink: return "水槽"
            case .washerDryer: return "洗衣机"
            case .toilet: return "马桶"
            case .bathtub: return "浴缸"
            case .oven: return "烤箱"
            case .dishwasher: return "洗碗机"
            case .table: return "桌子"
            case .sofa: return "沙发"
            case .chair: return "椅子"
            case .fireplace: return "壁炉"
            case .television: return "电视"
            case .stairs: return "楼梯"
            @unknown default: return "家具"
            }
        }
    }
}

/// 真实布局电影级渲染：深色木地板、暖光氛围、家具拟物块带投影，
/// 墙体厚重、门扇开启弧、窗光洒入。不是线框平面图。家具可点。
struct RoomLayoutPlanView: View {
    let layout: RoomLayout
    let onTapFurniture: (LayoutElement) -> Void

    var body: some View {
        GeometryReader { geo in
            let bounds = self.bounds
            let scale = min(geo.size.width / CGFloat(max(bounds.width, 0.1)),
                            geo.size.height / CGFloat(max(bounds.height, 0.1))) * 0.9
            ZStack {
                // 电影级地面：深色木地板 + 暖光晕 + 暗角
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(red: 0.23, green: 0.17, blue: 0.12),
                                 Color(red: 0.13, green: 0.09, blue: 0.06)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                Canvas { context, size in
                    // 地板木纹横线
                    var y: CGFloat = 18
                    while y < size.height {
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(path, with: .color(.white.opacity(0.05)),
                                       lineWidth: 1)
                        y += 26
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                RadialGradient(colors: [Color.orange.opacity(0.28), .clear],
                               center: .init(x: 0.5, y: 0.38),
                               startRadius: 30, endRadius: 340)
                    .blendMode(.screen)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .allowsHitTesting(false)
                ForEach(layout.elements.filter { $0.kind != "object" }) { element in
                    structureView(element, bounds: bounds, scale: scale, size: geo.size)
                }
                ForEach(layout.furniture) { element in
                    furnitureView(element, bounds: bounds, scale: scale, size: geo.size)
                }
                // 暗角收边
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.black.opacity(0.45), lineWidth: 18)
                    .blur(radius: 14)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
        }
        .frame(height: 340)
    }

    private var bounds: (minX: Float, minZ: Float, width: Float, height: Float) {
        guard !layout.elements.isEmpty else { return (0, 0, 4, 4) }
        let xs = layout.elements.map { $0.x }
        let zs = layout.elements.map { $0.z }
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
        let minZ = zs.min() ?? 0, maxZ = zs.max() ?? 0
        return (minX, minZ, max(maxX - minX, 1), max(maxZ - minZ, 1))
    }

    private func center(_ element: LayoutElement,
                        bounds: (minX: Float, minZ: Float, width: Float, height: Float),
                        scale: CGFloat, size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width / 2 + CGFloat(element.x - bounds.minX - bounds.width / 2) * scale,
            y: size.height / 2 + CGFloat(element.z - bounds.minZ - bounds.height / 2) * scale)
    }

    /// 墙/门/窗：厚重材质 + 光影
    private func structureView(_ element: LayoutElement,
                               bounds: (minX: Float, minZ: Float, width: Float, height: Float),
                               scale: CGFloat, size: CGSize) -> some View {
        let w = max(CGFloat(element.width) * scale, 8)
        let isWindow = element.kind == "window"
        let isDoor = element.kind == "door"
        return ZStack {
            if isWindow {
                // 窗光洒入地面的光斑
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(LinearGradient(colors: [Color.cyan.opacity(0.5),
                                                  Color.cyan.opacity(0.05)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: w, height: 64)
                    .offset(y: 34)
                    .blur(radius: 6)
            }
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(
                    colors: isWindow
                        ? [Color(red: 0.65, green: 0.85, blue: 0.95), .cyan]
                        : isDoor
                            ? [Color(red: 0.72, green: 0.5, blue: 0.3),
                               Color(red: 0.5, green: 0.34, blue: 0.2)]
                            : [Color(red: 0.92, green: 0.88, blue: 0.82),
                               Color(red: 0.7, green: 0.65, blue: 0.58)],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: w, height: element.kind == "wall" ? 11 : 8)
                .shadow(color: .black.opacity(0.45), radius: 5, y: 3)
        }
        .rotationEffect(.radians(Double(-element.angle)))
        .position(center(element, bounds: bounds, scale: scale, size: size))
    }

    /// 家具：拟物图块 + 立体投影 + 标签，整块可点
    private func furnitureView(_ element: LayoutElement,
                               bounds: (minX: Float, minZ: Float, width: Float, height: Float),
                               scale: CGFloat, size: CGSize) -> some View {
        let w = min(max(CGFloat(element.width) * scale, 54), 150)
        let d = min(max(CGFloat(element.depth) * scale, 44), 120)
        return Button {
            onTapFurniture(element)
        } label: {
            ZStack(alignment: .bottom) {
                RoomArtImage(name: FurnitureArt.name(for: element.name))
                    .frame(width: w, height: d)
                    .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.6)],
                               startPoint: .center, endPoint: .bottom)
                    .frame(width: w, height: d)
                Text(element.name)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.bottom, 4)
            }
            .frame(width: w, height: d)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.55), radius: 12, y: 7)
        }
        .buttonStyle(.pressable)
        .rotationEffect(.radians(Double(-element.angle)))
        .position(center(element, bounds: bounds, scale: scale, size: size))
    }
}

/// 把已有物品挂到扫描出的家具上：位置自动变成「房间 › 家具」
struct AssignItemView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    let room: String
    let furniture: String

    var body: some View {
        NavigationStack {
            List {
                if store.items.isEmpty {
                    Text("还没记物品，先拍一件再挂到\(furniture)上。")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.items) { item in
                    Button {
                        var updated = item
                        updated.location = "\(room) › \(furniture)"
                        store.update(updated)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(item.location.isEmpty ? "还没记位置" : item.location)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "pin.fill")
                                .foregroundStyle(Design.buttonColor)
                        }
                    }
                }
            }
            .navigationTitle("挂到\(furniture)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
