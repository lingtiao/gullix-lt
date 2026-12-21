import Flutter
import UIKit
import NetworkExtension
import Darwin
import CoreFoundation

/// `SecTask` is present in the Security framework at runtime, but its header is
/// not part of the public iOS SDK. Resolve the two functions dynamically so
/// entitlement self-inspection stays diagnostic-only and never breaks the build
/// or the PoC if the symbols are unavailable.
private enum EntitlementReader {
  private typealias CreateTask = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
  private typealias CopyValue = @convention(c) (
    UnsafeMutableRawPointer, CFString, UnsafeMutablePointer<Unmanaged<CFError>?>?
  ) -> Unmanaged<CFTypeRef>?

  private static let functions: (create: CreateTask, copy: CopyValue)? = {
    guard let handle = dlopen(
      "/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY) else {
      return nil
    }
    guard let create = dlsym(handle, "SecTaskCreateFromSelf"),
          let copy = dlsym(handle, "SecTaskCopyValueForEntitlement") else {
      return nil
    }
    return (
      unsafeBitCast(create, to: CreateTask.self),
      unsafeBitCast(copy, to: CopyValue.self)
    )
  }()

  static func value(_ key: String) -> String {
    guard let functions = functions,
          let taskRef = functions.create(kCFAllocatorDefault) else {
      return ""
    }
    let task = taskRef.takeRetainedValue()
    let taskPointer = Unmanaged.passUnretained(task).toOpaque()
    guard let valueRef = functions.copy(taskPointer, key as CFString, nil) else {
      return ""
    }
    let value = valueRef.takeRetainedValue()
    if let string = value as? String {
      return string
    }
    if let array = value as? [String] {
      return array.joined(separator: ",")
    }
    return ""
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let methodChannelName = "gullix/ios_poc"
  private let pocRevision = "entitlements-fix-1"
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

  /// Reads this process's signed entitlements so a PoC result can prove whether
  /// the IPA installed on the device carries the provider-IPC entitlements.
  private func currentEntitlements() -> [String: String] {
    var values: [String: String] = [:]
    let appId = EntitlementReader.value("com.apple.application-identifier")
    if !appId.isEmpty {
      values["applicationIdentifier"] = appId
    }
    let teamId = EntitlementReader.value("com.apple.developer.team-identifier")
    if !teamId.isEmpty {
      values["teamIdentifier"] = teamId
    }
    let networkExtension = EntitlementReader.value(
      "com.apple.developer.networking.networkextension")
    if !networkExtension.isEmpty {
      values["networkExtension"] = networkExtension
    }
    return values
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
    case "coreStatus":
      handleProviderCommand("coreStatus", timeout: 10, result: result)
    case "coreStart":
      handleProviderCommand("coreStart", timeout: 20, result: result)
    case "coreStop":
      handleProviderCommand("coreStop", timeout: 20, result: result)
    case "routeTest":
      handleProviderCommand("routeTest", timeout: 10, result: result)
    case "bridgeTest":
      handleProviderCommand("bridgeTest", timeout: 10, result: result)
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
      "pocRevision": pocRevision,
      "entitlements": currentEntitlements(),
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

  private func handleProviderCommand(
    _ command: String,
    timeout: TimeInterval,
    result: @escaping FlutterResult
  ) {
    let message = Data(command.utf8)
    loadManager { [weak self] manager, error in
      DispatchQueue.main.async {
        guard let self = self else { return }
        if let error = error {
          result(FlutterError(
            code: "PROVIDER_LOAD_FAILED",
            message: error.localizedDescription,
            details: ["command": command]
          ))
          return
        }
        guard let manager = manager else {
          result(FlutterError(
            code: "PROVIDER_NO_VPN",
            message: "VPN 配置不存在，请先点击“启动 Tunnel”。",
            details: ["command": command]
          ))
          return
        }
        guard let session = manager.connection as? NETunnelProviderSession else {
          result(FlutterError(
            code: "PROVIDER_NO_SESSION",
            message: "当前 VPN 连接不是 Packet Tunnel 会话。",
            details: ["command": command]
          ))
          return
        }
        let status = self.statusString(manager.connection.status)
        let startedAt = Date()
        let appEntitlements = self.currentEntitlements()
        var finished = false
        func finish(_ payload: [String: Any]) {
          guard !finished else { return }
          finished = true
          result(payload)
        }
        NSLog(
          "GULLIX_POC_APP_COMMAND_ENTER command=%@ status=%@ mainThread=%d revision=%@",
          command,
          status,
          Int32(Thread.isMainThread ? 1 : 0),
          self.pocRevision
        )
        do {
          try session.sendProviderMessage(message) { response in
            DispatchQueue.main.async {
              let decoded = response.flatMap { String(data: $0, encoding: .utf8) }
              let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
              var payload: [String: Any] = [
                "command": command,
                "status": status,
                "response": decoded ?? "",
                "responseIsNil": response == nil,
                "responseBytes": response?.count ?? 0,
                "responseUTF8Valid": decoded != nil,
                "providerBundleIdentifier": self.providerBundleIdentifier,
                "pocRevision": self.pocRevision,
                "elapsedMs": elapsedMs,
                "appEntitlements": appEntitlements,
              ]
              if let response = response,
                 let object = try? JSONSerialization.jsonObject(with: response) {
                payload["responseJSON"] = object
              }
              NSLog(
                "GULLIX_POC_APP_COMMAND_RESPONSE command=%@ isNil=%d bytes=%d utf8=%d elapsedMs=%d",
                command,
                Int32(response == nil ? 1 : 0),
                Int32(response?.count ?? 0),
                Int32(decoded != nil ? 1 : 0),
                Int32(elapsedMs)
              )
              finish(payload)
            }
          }
        } catch {
          finished = true
          NSLog(
            "GULLIX_POC_APP_COMMAND_SEND_FAILED command=%@ error=%@",
            command,
            error.localizedDescription
          )
          result(FlutterError(
            code: "PROVIDER_SEND_FAILED",
            message: error.localizedDescription,
            details: ["command": command]
          ))
          return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
          guard !finished else { return }
          finished = true
          let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
          NSLog(
            "GULLIX_POC_APP_COMMAND_TIMEOUT command=%@ elapsedMs=%d",
            command,
            Int32(elapsedMs)
          )
          result([
            "command": command,
            "status": status,
            "response": "",
            "responseIsNil": true,
            "responseBytes": 0,
            "responseUTF8Valid": false,
            "responseTimedOut": true,
            "providerBundleIdentifier": self.providerBundleIdentifier,
            "pocRevision": self.pocRevision,
            "elapsedMs": elapsedMs,
            "appEntitlements": appEntitlements,
          ])
        }
      }
    }
  }

  private func handlePing(_ result: @escaping FlutterResult) {
    let message = Data("ping".utf8)
    loadManager { [weak self] manager, error in
      // The load completion is documented to run on the main thread, but keep
      // sendProviderMessage explicitly on the main queue so a future refactor
      // cannot move it off the main thread.
      DispatchQueue.main.async {
        guard let self = self else { return }
        if let error = error {
          result(FlutterError(code: "PING_LOAD_FAILED", message: error.localizedDescription, details: nil))
          return
        }
        guard let manager = manager else {
          result(FlutterError(code: "PING_NO_VPN", message: "VPN 配置不存在，请先点击“启动 Tunnel”。", details: nil))
          return
        }
        guard let session = manager.connection as? NETunnelProviderSession else {
          result(FlutterError(code: "PING_NO_SESSION", message: "当前 VPN 连接不是 Packet Tunnel 会话。", details: nil))
          return
        }
        let status = self.statusString(manager.connection.status)
        let startedAt = Date()
        let appEntitlements = self.currentEntitlements()
        var finished = false
        func finish(_ payload: [String: Any]) {
          guard !finished else { return }
          finished = true
          result(payload)
        }
        NSLog(
          "GULLIX_POC_APP_PING_ENTER provider=%@ status=%@ mainThread=%d revision=%@",
          self.providerBundleIdentifier,
          status,
          Int32(Thread.isMainThread ? 1 : 0),
          self.pocRevision
        )
        do {
          try session.sendProviderMessage(message) { response in
            DispatchQueue.main.async {
              let decoded = response.flatMap { String(data: $0, encoding: .utf8) }
              let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
              let payload: [String: Any] = [
                "status": status,
                "response": decoded ?? "",
                "responseIsNil": response == nil,
                "responseBytes": response?.count ?? 0,
                "responseUTF8Valid": decoded != nil,
                "providerBundleIdentifier": self.providerBundleIdentifier,
                "pocRevision": self.pocRevision,
                "elapsedMs": elapsedMs,
                "appEntitlements": appEntitlements,
              ]
              NSLog(
                "GULLIX_POC_APP_PING_RESPONSE isNil=%d bytes=%d utf8=%d elapsedMs=%d",
                Int32(response == nil ? 1 : 0),
                Int32(response?.count ?? 0),
                Int32(decoded != nil ? 1 : 0),
                Int32(elapsedMs)
              )
              finish(payload)
            }
          }
        } catch {
          finished = true
          NSLog("GULLIX_POC_APP_PING_SEND_FAILED error=%@", error.localizedDescription)
          result(FlutterError(
            code: "PING_SEND_FAILED",
            message: error.localizedDescription,
            details: [
              "providerBundleIdentifier": self.providerBundleIdentifier,
              "pocRevision": self.pocRevision,
              "appEntitlements": appEntitlements,
            ]
          ))
          return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
          guard !finished else { return }
          finished = true
          let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
          NSLog(
            "GULLIX_POC_APP_PING_TIMEOUT provider=%@ elapsedMs=%d",
            self.providerBundleIdentifier,
            Int32(elapsedMs)
          )
          result([
            "status": status,
            "response": "",
            "responseIsNil": true,
            "responseBytes": 0,
            "responseUTF8Valid": false,
            "responseTimedOut": true,
            "providerBundleIdentifier": self.providerBundleIdentifier,
            "pocRevision": self.pocRevision,
            "elapsedMs": elapsedMs,
            "appEntitlements": appEntitlements,
          ])
        }
      }
    }
  }
}
