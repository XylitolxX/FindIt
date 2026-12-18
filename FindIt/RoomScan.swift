import SwiftUI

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
enum RoomLayoutStore {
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
    static var isSupported: Bool { false }
}

/// RoomPlan 扫描页（诊断桩）
struct RoomScanView: View {
    @Environment(\.dismiss) private var dismiss
    let room: String
    let onSaved: (RoomLayout) -> Void
    var body: some View {
        VStack(spacing: 16) {
            Text("扫描\(room)")
            Button("取消") { dismiss() }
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
