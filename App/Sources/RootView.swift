import SwiftUI
import NetworkExtension

// MARK: - 状态模型

final class YushangStatusModel: ObservableObject {

    @Published var vpnStatus: NEVPNStatus = .disconnected
    @Published var tunnelConnected = false
    @Published var capturing = false
    @Published var pipActive = false
    @Published var pipFallback = false
    @Published var floatData = FloatData()
    @Published var lastErrorText: String?

    private var yushangObservers: [NSObjectProtocol] = []

    init() {
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main) { [weak self] _ in
                self?.vpnStatus = NEVPNManager.shared().connection.status
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangTunnelChanged, object: nil, queue: .main) { [weak self] _ in
                self?.tunnelConnected = TunnelBridge.shared.tunnelConnected
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangCaptureChanged, object: nil, queue: .main) { [weak self] _ in
                self?.capturing = TunnelBridge.shared.capturing
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangPipChanged, object: nil, queue: .main) { [weak self] _ in
                self?.pipActive = FloatPiPController.shared.isActive
                self?.pipFallback = FloatPiPController.shared.fallbackActive
            })
        yushangObservers.append(NotificationCenter.default.addObserver(
            forName: .yushangFloatUpdate, object: nil, queue: .main) { [weak self] _ in
                self?.floatData = FloatPiPController.shared.currentData
            })
    }

    var vpnStatusText: String {
        switch vpnStatus {
        case .connected: return "已连接"
        case .connecting: return "连接中"
        case .disconnecting: return "断开中"
        case .reasserting: return "重新协商"
        default: return "未启用"
        }
    }

    var vpnConnected: Bool { vpnStatus == .connected }
}

// MARK: - 主界面

struct RootView: View {

    @StateObject private var status = YushangStatusModel()
    @State private var yushangShowConsole = false
    @State private var yushangBusy = false

    // 深蓝紫玻璃风
    private let yushangBgTop = Color(red: 0.05, green: 0.06, blue: 0.13)       // #0d0f22
    private let yushangBgBottom = Color(red: 0.09, green: 0.07, blue: 0.19)
    private let yushangText = Color(red: 0.9, green: 0.93, blue: 1.0)          // #e7ecff
    private let yushangAccent = Color(red: 0.45, green: 0.5, blue: 1.0)
    private let yushangAccent2 = Color(red: 0.6, green: 0.4, blue: 0.95)

    var body: some View {
        ZStack {
            LinearGradient(colors: [yushangBgTop, yushangBgBottom],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Text("小野")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                yushangStatusCard()
                yushangActions()
                Spacer()
            }
            // PiP 不可用时的 App 内悬浮面板
            if status.pipFallback && status.pipActive {
                VStack {
                    Spacer()
                    FloatCanvas(data: status.floatData)
                        .frame(width: 300, height: 169)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.5), radius: 12)
                        .padding(.bottom, 24)
                }
            }
        }
        .onAppear {
            TunnelBridge.shared.start()
            NotifyCenter.shared.requestAuthorization()
            status.vpnStatus = NEVPNManager.shared().connection.status
        }
        .fullScreenCover(isPresented: $yushangShowConsole) {
            YushangConsoleView()
        }
    }

    // MARK: 状态卡

    @ViewBuilder
    private func yushangStatusCard() -> some View {
        VStack(spacing: 10) {
            yushangStatusRow(title: "VPN 状态",
                             value: status.vpnStatusText,
                             ok: status.vpnConnected)
            yushangStatusRow(title: "隧道连接",
                             value: status.tunnelConnected ? "已连接" : "未连接",
                             ok: status.tunnelConnected)
            yushangStatusRow(title: "抓包中",
                             value: status.capturing ? "进行中" : "停止",
                             ok: status.capturing)
            yushangStatusRow(title: "PiP 开",
                             value: status.pipActive ? "开启" : "关闭",
                             ok: status.pipActive)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        )
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func yushangStatusRow(title: String, value: String, ok: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(yushangText.opacity(0.75))
            Spacer()
            Circle()
                .fill(ok ? Color.green : Color.white.opacity(0.3))
                .frame(width: 8, height: 8)
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(ok ? yushangText : yushangText.opacity(0.55))
        }
    }

    // MARK: 操作区

    @ViewBuilder
    private func yushangActions() -> some View {
        VStack(spacing: 10) {
            Button {
                yushangEnableVPN()
            } label: {
                HStack {
                    if yushangBusy {
                        ProgressView().tint(.white)
                    }
                    Text(status.vpnConnected ? "VPN 已启用" : "启用 VPN")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(LinearGradient(colors: [yushangAccent, yushangAccent2],
                                             startPoint: .leading, endPoint: .trailing))
                )
            }
            .disabled(yushangBusy)
            .opacity(status.vpnConnected ? 0.75 : 1)

            Button {
                yushangShowConsole = true
            } label: {
                Text("打开控制台")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(0.08))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    )
            }

            Button {
                FloatPiPController.shared.toggle()
            } label: {
                Text(status.pipActive ? "关悬浮窗" : "开悬浮窗")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(yushangText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.white.opacity(0.08))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    )
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: VPN 启用

    private func yushangEnableVPN() {
        yushangBusy = true
        let manager = NEVPNManager.shared()
        manager.loadFromPreferences { error in
            DispatchQueue.main.async {
                if let error {
                    status.lastErrorText = error.localizedDescription
                    yushangBusy = false
                    return
                }
                let proto = NETunnelProviderProtocol()
                proto.providerBundleIdentifier = "com.yushang.xiaoye.tunnel"
                proto.serverAddress = "小野隧道"
                proto.providerConfiguration = ["port": 8195]
                manager.protocolConfiguration = proto
                manager.isEnabled = true

                manager.saveToPreferences { saveError in
                    DispatchQueue.main.async {
                        if let saveError {
                            status.lastErrorText = saveError.localizedDescription
                            yushangBusy = false
                            return
                        }
                        manager.loadFromPreferences { reloadError in
                            DispatchQueue.main.async {
                                if let reloadError {
                                    status.lastErrorText = reloadError.localizedDescription
                                } else {
                                    // startVPNTunnel 会抛（配置无效/未授权），这里吞掉并记状态
                                    do { try manager.connection.startVPNTunnel() }
                                    catch { status.lastErrorText = error.localizedDescription }
                                }
                                yushangBusy = false
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 控制台全屏页

struct YushangConsoleView: View {
    @Environment(\.dismiss) private var yushangDismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            YushangWebViewContainer()
                .ignoresSafeArea()
            Button {
                yushangDismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(.white.opacity(0.7))
                    .shadow(radius: 4)
            }
            .padding(.trailing, 16)
            .padding(.top, 12)
        }
        .onAppear {
            WebShell.shared.loadHome()
        }
    }
}
