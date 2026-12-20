import Flutter
import UIKit
import NetworkExtension

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let methodChannelName = "gullix/ios_poc"
  private var pocChannel: FlutterMethodChannel?
  private var vpnManager: NETunnelProviderManager?

  private var providerBundleIdentifier: String {
    let base = Bundle.main.bundleIdentifier ?? "top.t2t.gullix.gullixDesktop"
    return base + ".tunnel"
  }

  private var appVersion: String {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "unknown"
  }

  private var appBuild: String {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "unknown"
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GullixIosPoc") else {
      NSLog("Gullix iOS PoC: could not obtain plugin registrar")
      return
    }
    let channel = FlutterMethodChannel(name: methodChannelName, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    pocChannel = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      handleStatus(result)
    case "start":
      handleStart(result)
    case "stop":
      handleStop(result)
    case "ping":
      handlePing(result)
    case "version":
      handleVersion(result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func statusString(_ status: NEVPNStatus) -> String {
    switch status {
    case .invalid: return "invalid"
    case .disconnected: return "disconnected"
    case .connecting: return "connecting"
    case .connected: return "connected"
    case .reasserting: return "reasserting"
    case .disconnecting: return "disconnecting"
    @unknown default: return "unknown"
    }
  }

  private func loadManager(completion: @escaping (NETunnelProviderManager?, Error?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
      if let error = error {
        completion(nil, error)
        return
      }
      guard let self = self else {
        completion(nil, nil)
        return
      }
      let target = managers?.first { manager in
        guard let proto = manager.protocolConfiguration as? NETunnelProviderProtocol else { return false }
        return proto.providerBundleIdentifier == self.providerBundleIdentifier
      }
      completion(target, nil)
    }
  }

  private func handleStatus(_ result: @escaping FlutterResult) {
    loadManager { [weak self] manager, error in
      DispatchQueue.main.async {
        if let error = error {
          result(FlutterError(code: "STATUS_FAILED", message: error.localizedDescription, details: nil))
          return
        }
        let status = manager?.connection.status ?? .invalid
        result([
          "status": self?.statusString(status) ?? "invalid",
          "enabled": manager?.isEnabled ?? false,
          "hasManager": manager != nil,
          "providerBundleIdentifier": self?.providerBundleIdentifier ?? "",
          "appVersion": self?.appVersion ?? "unknown",
        ])
      }
    }
  }

  private func handleVersion(_ result: @escaping FlutterResult) {
    result([
      "appVersion": appVersion,
      "appBuild": appBuild,
      "providerBundleIdentifier": providerBundleIdentifier,
      "methodChannel": methodChannelName,
    ])
  }

  private func handleStart(_ result: @escaping FlutterResult) {
    loadManager { [weak self] manager, error in
      guard let self = self else { return }
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(code: "START_LOAD_FAILED", message: error.localizedDescription, details: nil))
        }
        return
      }
      let target = manager ?? NETunnelProviderManager()
      let proto = NETunnelProviderProtocol()
      proto.providerBundleIdentifier = self.providerBundleIdentifier
      proto.serverAddress = "Gullix iOS PoC"
      target.protocolConfiguration = proto
      target.localizedDescription = "Gullix iOS PoC"
      target.isEnabled = true
      self.vpnManager = target
      target.saveToPreferences { error in
        if let error = error {
          DispatchQueue.main.async {
            result(FlutterError(code: "START_SAVE_FAILED", message: error.localizedDescription, details: nil))
          }
          return
        }
        target.loadFromPreferences { error in
          if let error = error {
            DispatchQueue.main.async {
              result(FlutterError(code: "START_RELOAD_FAILED", message: error.localizedDescription, details: nil))
            }
            return
          }
          DispatchQueue.main.async {
            do {
              try target.connection.startVPNTunnel()
              self.vpnManager = target
              result([
                "status": self.statusString(target.connection.status),
                "started": true,
                "hasManager": true,
                "providerBundleIdentifier": self.providerBundleIdentifier,
              ])
            } catch {
              result(FlutterError(code: "START_FAILED", message: error.localizedDescription, details: nil))
            }
          }
        }
      }
    }
  }

  private func handleStop(_ result: @escaping FlutterResult) {
    loadManager { [weak self] manager, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(code: "STOP_LOAD_FAILED", message: error.localizedDescription, details: nil))
        }
        return
      }
      guard let manager = manager else {
        DispatchQueue.main.async {
          result(["status": "invalid", "hasManager": false])
        }
        return
      }
      manager.connection.stopVPNTunnel()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        result([
          "status": self?.statusString(manager.connection.status) ?? "invalid",
          "hasManager": true,
        ])
      }
    }
  }

  private func handlePing(_ result: @escaping FlutterResult) {
    loadManager { [weak self] manager, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(code: "PING_LOAD_FAILED", message: error.localizedDescription, details: nil))
        }
        return
      }
      guard let manager = manager else {
        DispatchQueue.main.async {
          result(FlutterError(code: "PING_NO_VPN", message: "VPN 配置不存在，请先点击“启动 Tunnel”。", details: nil))
        }
        return
      }
      guard let session = manager.connection as? NETunnelProviderSession else {
        DispatchQueue.main.async {
          result(FlutterError(code: "PING_NO_SESSION", message: "当前 VPN 连接不是 Packet Tunnel 会话。", details: nil))
        }
        return
      }
      do {
        try session.sendProviderMessage(Data("ping".utf8)) { response, error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "PING_FAILED", message: error.localizedDescription, details: nil))
              return
            }
            let text = response.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            result([
              "status": self?.statusString(manager.connection.status) ?? "invalid",
              "response": text,
            ])
          }
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "PING_SEND_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
