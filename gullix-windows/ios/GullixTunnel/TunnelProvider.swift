import Foundation
import NetworkExtension
import Darwin
import CoreFoundation

/// Diagnostic-only reader for the extension's signed entitlements. See the
/// Runner AppDelegate for why SecTask is resolved dynamically instead of
/// importing a header that is not part of the public iOS SDK.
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

class PacketTunnelProvider: NEPacketTunnelProvider {
  private let pocRevision = "entitlements-fix-1"

  private var providerVersion: String {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "unknown"
  }

  private func entitlementValue(_ key: String) -> String {
    EntitlementReader.value(key)
  }

  override func startTunnel(options: [String : NSObject]?, completionHandler: @escaping (Error?) -> Void) {
    NSLog(
      "GULLIX_POC_TUNNEL_START options=%d mainThread=%d revision=%@ appId=%@ teamId=%@",
      Int32(options?.count ?? 0),
      Int32(Thread.isMainThread ? 1 : 0),
      pocRevision,
      entitlementValue("com.apple.application-identifier"),
      entitlementValue("com.apple.developer.team-identifier")
    )
    let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.240.0.1")
    let ipv4 = NEIPv4Settings(addresses: ["10.240.0.1"], subnetMasks: ["255.255.255.0"])
    ipv4.includedRoutes = [
      NEIPv4Route(destinationAddress: "10.240.0.0", subnetMask: "255.255.255.0")
    ]
    settings.ipv4Settings = ipv4
    setTunnelNetworkSettings(settings) { error in
      NSLog("GULLIX_POC_TUNNEL_START_RESULT error=%@", error?.localizedDescription ?? "none")
      completionHandler(error)
    }
  }

  override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
    NSLog("GULLIX_POC_TUNNEL_STOP reason=%d", Int32(reason.rawValue))
    completionHandler()
  }

  override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
    let hasCompletion = completionHandler != nil
    let echo = String(data: messageData, encoding: .utf8) ?? ""
    let pong = echo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ping"
    let appIdentifier = entitlementValue("com.apple.application-identifier")
    let teamIdentifier = entitlementValue("com.apple.developer.team-identifier")
    let payload: [String: Any] = [
      "pong": pong,
      "echo": echo,
      "provider": "GullixTunnelPoC",
      "version": providerVersion,
      "diagnostics": [
        "revision": pocRevision,
        "mainThread": Thread.isMainThread,
        "messageBytes": messageData.count,
        "appIdentifier": appIdentifier,
        "teamIdentifier": teamIdentifier,
        "networkExtension": entitlementValue("com.apple.developer.networking.networkextension"),
      ],
    ]
    let responseData: Data
    if let encoded = try? JSONSerialization.data(withJSONObject: payload, options: []) {
      responseData = encoded
    } else {
      responseData = Data("{\"pong\":false,\"provider\":\"GullixTunnelPoC\",\"error\":\"json-encode-failed\"}".utf8)
    }
    NSLog(
      "GULLIX_POC_TUNNEL_APP_MESSAGE bytes=%d hasCompletion=%d mainThread=%d pong=%d responseBytes=%d appId=%@ teamId=%@ revision=%@",
      Int32(messageData.count),
      Int32(hasCompletion ? 1 : 0),
      Int32(Thread.isMainThread ? 1 : 0),
      Int32(pong ? 1 : 0),
      Int32(responseData.count),
      appIdentifier,
      teamIdentifier,
      pocRevision
    )
    completionHandler?(responseData)
  }
}
