import SwiftUI

/// AI 找物助手：懒得动手找就问它。文字/语音提问，基于本地物品清单回答，
/// 位置大字 + 物品卡片点进详情；多轮追问保留本会话上下文。
/// 无 Key 时退回本地关键词匹配并提示填 Key。
struct AssistantView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var theme = ThemeSettings.shared
    @ObservedObject private var profile = ProfileSettings.shared
    /// 语音入口问句直达：打开就自动提问
    var initialQuestion: String = ""
    /// 悬浮球长按/摇一摇/唤醒词呼出：打开就开始听
    var autoVoice = false
    /// 助手 Tab 外部触发说话（深链/Siri），变化时开始听
    var voiceTrigger = 0
    @State private var sentInitial = false

    struct Message: Identifiable {
        let id = UUID()
        var isUser: Bool
        var text: String
        var itemIDs: [UUID] = []
    }

    @State private var messages: [Message] = []
    @State private var input = ""
    @State private var busy = false
    @State private var updatingItem: Item?
    @StateObject private var speech = SpeechRecognizer()
    @FocusState private var inputFocused: Bool

    private let quickPrompts = ["护照在哪", "借出去的东西有哪些", "快过期的东西",
                                "出国要带的东西都在哪", "最近记了什么"]

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if messages.isEmpty {
                            welcome
                        }
                        ForEach(messages) { message in
                            bubble(message)
                                .id(message.id)
                        }
                        if busy {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("正在帮你找…")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .glassCard(corner: 16)
                        }
                    }
                    .padding(16)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation(Design.fade) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            inputBar
        }
        .pageGlow()
        .sheet(item: $updatingItem) { item in
            UpdateLocationView(item: item)
        }
        .navigationTitle("助手")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: speech.transcript) { _, text in
            if speech.isRecording && !text.isEmpty { input = text }
        }
        .onAppear {
            guard !sentInitial else { return }
            sentInitial = true
            if !initialQuestion.isEmpty {
                input = initialQuestion
                Task { await send() }
            } else if autoVoice {
                Task { await toggleVoice() }
            }
        }
        .onDisappear {
            if speech.isRecording { speech.stop() }
        }
        .onChange(of: voiceTrigger) { _, _ in
            if !speech.isRecording { Task { await toggleVoice() } }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(11)
                    .background(.white.opacity(0.20),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(profile.hasProfile ? "\(profile.displayName)，懒得翻就问我" : "懒得翻就问我")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text("说一句，我直接告诉你在哪")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            Text(AIConfig.isConfigured
                 ? "问我东西在哪、借给谁了、哪类东西都在哪，我照着你的记录回答，位置直接给你，卡片点开看详情。"
                 : "还没填 AI Key，我先用本地关键词帮你找；去「我的」填了 Key，就能像聊天一样问我。")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.92))
            FlowChips(prompts: quickPrompts) { prompt in
                input = prompt
                Task { await send() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Design.heroGradient)
                Circle()
                    .fill(.white.opacity(0.16))
                    .frame(width: 170, height: 170)
                    .blur(radius: 36)
                    .offset(x: 120, y: -70)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .shadow(color: Design.brandDeep.opacity(0.35), radius: 16, y: 8)
        .softAppear()
    }

    @ViewBuilder
    private func bubble(_ message: Message) -> some View {
        if message.isUser {
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .foregroundStyle(.white)
                    .background(Design.heroGradient,
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: Design.brandDeep.opacity(0.28), radius: 8, y: 3)
            }
            .softAppear()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    IconTile(systemImage: "sparkles", size: 26, color: .purple)
                    Text("FindIt 助手")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(message.text)
                    .font(.body)
                    .textSelection(.enabled)
                ForEach(message.itemIDs, id: \.self) { id in
                    if let item = store.items.first(where: { $0.id == id }) {
                        itemCard(item)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .glassCard(corner: 18)
            .softAppear()
        }
    }

    /// 物品卡片：位置大字，点进详情
    private func itemCard(_ item: Item) -> some View {
        NavigationLink {
            ItemDetailView(itemID: item.id)
        } label: {
            HStack(spacing: 12) {
                if let cover = item.cover {
                    MediaThumb(ref: cover)
                        .frame(width: 52, height: 52)
                } else {
                    IconTile(systemImage: Categories.icon(for: item.category), size: 52,
                             color: Categories.color(for: item.category))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if item.status != .inPlace {
                        Text(item.status == .lentOut && !item.lentTo.isEmpty
                             ? "借给 \(item.lentTo) 了"
                             : item.status.rawValue)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.orange)
                            .lineLimit(2)
                    } else if !item.location.isEmpty {
                        Text(item.location)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Design.brand)
                            .lineLimit(2)
                    } else {
                        Text("还没记位置")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    Text("\(Categories.groupName(for: item.category)) · \(item.category)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .background(Categories.color(for: item.category).opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.pressable)
        .contextMenu {
            Button {
                updatingItem = item
            } label: {
                Label("更新位置", systemImage: "location.fill.viewfinder")
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            Button {
                Task { await toggleVoice() }
            } label: {
                Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(speech.isRecording
                                ? AnyShapeStyle(Color.red.gradient)
                                : AnyShapeStyle(Design.heroGradient),
                                in: Circle())
                    .shadow(color: Design.brandDeep.opacity(0.30), radius: 8, y: 3)
            }
            .buttonStyle(.plain)
            if speech.isRecording {
                Image(systemName: "waveform")
                    .foregroundStyle(.red)
                    .symbolEffect(.variableColor.iterative, isActive: true)
            }
            TextField(speech.isRecording ? "正在听…说完点停止" : "问我东西在哪，或打字兜底…",
                      text: $input, axis: .vertical)
                .lineLimit(1...3)
                .focused($inputFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassCapsule(interactive: false)
                .submitLabel(.send)
                .onSubmit { Task { await send() } }
            Button {
                Task { await send() }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(canSend ? Design.brand : Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.10), radius: 14, y: 4)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var canSend: Bool {
        !busy && !input.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func toggleVoice() async {
        if speech.isRecording {
            speech.stop()
            if !input.trimmingCharacters(in: .whitespaces).isEmpty {
                await send()
            }
        } else {
            await speech.start()
            if let message = speech.errorMessage {
                messages.append(Message(isUser: false, text: message))
            }
        }
    }

    private func send() async {
        let question = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy else { return }
        input = ""
        messages.append(Message(isUser: true, text: question))
        guard AIConfig.isConfigured else {
            messages.append(localFallback(question))
            return
        }
        busy = true
        defer { busy = false }
        // 多轮上下文：本会话最近几轮（不含刚发的这句，接口里单独拼）
        let history = messages.dropLast().suffix(6).map {
            (role: $0.isUser ? "user" : "assistant", text: $0.text)
        }
        do {
            let reply = try await AIService.assistantAnswer(
                question: question, history: history, items: store.items)
            messages.append(Message(isUser: false, text: reply.answer,
                                    itemIDs: reply.itemIDs))
        } catch {
            let fallback = localFallback(question)
            messages.append(Message(
                isUser: false,
                text: "AI 助手没连上（\((error as? LocalizedError)?.errorDescription ?? "网络问题")），先用本地记录帮你找：\n\(fallback.text)",
                itemIDs: fallback.itemIDs))
        }
    }

    /// 无 Key 本地兜底：关键词匹配 + 相近建议，找不到给最近更新的相关记录
    private func localFallback(_ question: String) -> Message {
        let tokens = question
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 }
        func score(_ item: Item) -> Int {
            var value = 0
            let fields = [item.name, item.category, Categories.groupName(for: item.category),
                          item.location, item.note] + item.keywords
            for token in tokens {
                if item.name.localizedCaseInsensitiveContains(token) { value += 3 }
                if fields.contains(where: { $0.localizedCaseInsensitiveContains(token) }) {
                    value += 1
                }
            }
            // 整句包含物品名权重最高（「护照在哪」这类问法）
            if question.contains(item.name) { value += 5 }
            return value
        }
        let ranked = store.items
            .map { (item: $0, score: score($0)) }
            .filter { $0.score > 0 }
            .sorted { $0.score > $1.score }
            .prefix(8)
        if let first = ranked.first {
            let item = first.item
            let whereText = item.status != .inPlace
                ? "\(item.status.rawValue)\(item.lentTo.isEmpty ? "" : "给 \(item.lentTo)")"
                : (item.location.isEmpty ? "还没记位置" : "在 \(item.location)")
            return Message(
                isUser: false,
                text: "「\(item.name)」\(whereText)。\(ranked.count > 1 ? "相关的还有下面这些，点卡片看详情。" : "")\n（填了 AI Key 后能像聊天一样追问。）",
                itemIDs: ranked.map { $0.item.id })
        }
        let recent = store.items.sorted { $0.updatedAt > $1.updatedAt }.prefix(5)
        return Message(
            isUser: false,
            text: recent.isEmpty
                ? "你还没记过东西，先记几件我才能帮你找。"
                : "记录里没找到这个，可能还没记过。下面是最近更新的几件，看看是不是你要找的；填了 AI Key 后我还能按意思帮你猜。",
            itemIDs: recent.map(\.id))
    }
}

/// 快捷提问 chips（自动换行）
private struct FlowChips: View {
    let prompts: [String]
    let action: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(stride(from: 0, to: prompts.count, by: 2)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(prompts[start..<min(start + 2, prompts.count)], id: \.self) { prompt in
                        Chip(title: prompt, selected: false) { action(prompt) }
                    }
                }
            }
        }
    }
}
