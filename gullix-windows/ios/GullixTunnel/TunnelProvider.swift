import Foundation
import Dispatch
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
  private let defaultDeviceName = "iPhone"
  private let coreQueue = DispatchQueue(label: "top.t2t.gullix.core", qos: .userInitiated)
  private let accountQueue = DispatchQueue(label: "top.t2t.gullix.account", qos: .utility)

  private static let baseRoute = "10.240.0.0/16"
  private static let defaultLocalIP = "10.255.255.254"

  private var packetBridge: GullixPacketBridge?
  private var coreDataDir: String?
  private var coreStartError: String?
  private var storageShared = false
  private var storageMigrated = false
  private var storageNote = ""
  private var routeTimer: DispatchSourceTimer?
  private var routePollingActive = false
  private var settingsInFlight = false
  private var settingsGeneration = 0
  private var lastAppliedRoutes: [String] = []
  private var lastSettingsError: String?

  private var providerVersion: String {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "unknown"
  }

  private var configuredDeviceName: String {
    let proto = protocolConfiguration as? NETunnelProviderProtocol
    let configured = (proto?.providerConfiguration?["deviceName"] as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return configured.isEmpty ? defaultDeviceName : configured
  }

  private func entitlementValue(_ key: String) -> String {
    EntitlementReader.value(key)
  }

  override func startTunnel(options: [String : NSObject]?, completionHandler: @escaping (Error?) -> Void) {
    coreQueue.async { [weak self] in
      guard let self = self else {
        completionHandler(NSError(
          domain: "GullixTunnel",
          code: 1,
          userInfo: [NSLocalizedDescriptionKey: "provider deallocated during start"]
        ))
        return
      }
      if self.routePollingActive || self.packetBridge != nil {
        self.stopLocked()
      }
      self.settingsGeneration += 1
      self.lastAppliedRoutes = []
      self.lastSettingsError = nil
      self.settingsInFlight = false
      self.coreStartError = nil

      let dataDir: String
      do {
        dataDir = try self.prepareDataDir()
      } catch {
        completionHandler(error)
        return
      }
      self.coreDataDir = dataDir

      let bridge = GullixPacketBridge()
      let goFd: Int32
      do {
        goFd = try bridge.start(packetFlow: self.packetFlow, magic: GullixCore.bridgeMagic())
      } catch {
        completionHandler(error)
        return
      }

      let attach = GullixCore.attachTun(fd: goFd)
      if (attach["ok"] as? Bool) != true {
        bridge.stop()
        let message = attach["error"] as? String ?? "failed to attach the packet bridge"
        completionHandler(NSError(
          domain: "GullixTunnel",
          code: 2,
          userInfo: [NSLocalizedDescriptionKey: message]
        ))
        return
      }
      self.packetBridge = bridge
      NSLog(
        "GULLIX_POC_STORAGE shared=%d migrated=%d dataDir=%@ note=%@",
        self.storageShared ? 1 : 0,
        self.storageMigrated ? 1 : 0,
        dataDir,
        self.storageNote
      )
      NSLog("GULLIX_POC_TUNNEL_START coreDataDir=%@", dataDir)

      let config = GullixCore.tunConfig()
      let localIP = config["localIP"] as? String ?? Self.defaultLocalIP
      let routes = self.sanitizedRoutes(config["includedRoutes"] as? [String])
      self.applyTunnelSettingsLocked(localIP: localIP, routes: routes) { [weak self] error in
        guard let self = self else {
          completionHandler(NSError(
            domain: "GullixTunnel",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "provider deallocated during settings apply"]
          ))
          return
        }
        if let error = error {
          self.cleanupAfterFailedStartLocked()
          completionHandler(error)
          return
        }
        let startResult = GullixCore.start(dataDir: dataDir, deviceName: self.configuredDeviceName)
        if (startResult["ok"] as? Bool) == true {
          self.coreStartError = nil
          NSLog("GULLIX_POC_CORE_START ok=1")
        } else {
          let message = startResult["error"] as? String ?? "core start failed"
          self.coreStartError = message
          NSLog("GULLIX_POC_CORE_START ok=0 error=%@", message)
        }
        self.startRoutePollingLocked()
        completionHandler(nil)
      }
    }
  }

  override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
    NSLog("GULLIX_POC_TUNNEL_STOP reason=%d", Int32(reason.rawValue))
    coreQueue.async { [weak self] in
      self?.stopLocked()
      completionHandler()
    }
  }

  private func prepareDataDir() throws -> String {
    let prepared = try GullixStorage.prepareExtensionDataDir()
    storageShared = prepared.shared
    storageMigrated = prepared.migrated
    storageNote = prepared.note
    return prepared.url.path
  }

  private func cleanupAfterFailedStartLocked() {
    routePollingActive = false
    routeTimer?.cancel()
    routeTimer = nil
    _ = GullixCore.stop()
    _ = GullixCore.detachTun()
    packetBridge?.stop()
    packetBridge = nil
    settingsInFlight = false
    lastAppliedRoutes = []
  }

  private func stopLocked() {
    routePollingActive = false
    routeTimer?.cancel()
    routeTimer = nil
    settingsGeneration += 1
    settingsInFlight = false
    _ = GullixCore.stop()
    _ = GullixCore.detachTun()
    packetBridge?.stop()
    packetBridge = nil
    lastAppliedRoutes = []
    lastSettingsError = nil
  }

  private func sanitizedRoutes(_ raw: [String]?) -> [String] {
    var result: [String] = []
    var seen = Set<String>()
    func add(_ cidr: String) {
      guard let parsed = Self.parseIPv4CIDR(cidr), parsed.prefixLength > 0 else { return }
      if seen.insert(cidr).inserted {
        result.append(cidr)
      }
    }
    add(Self.baseRoute)
    for cidr in raw ?? [] {
      add(cidr)
    }
    return result
  }

  private static func parseIPv4CIDR(_ cidr: String) -> (address: String, mask: String, prefixLength: Int)? {
    let parts = cidr.split(separator: "/", maxSplits: 1).map(String.init)
    guard parts.count == 2,
          let prefixLength = Int(parts[1]),
          prefixLength > 0,
          prefixLength <= 32 else {
      return nil
    }
    var address = in_addr()
    let valid = parts[0].withCString { pointer in
      inet_pton(AF_INET, pointer, &address) == 1
    }
    guard valid else { return nil }
    return (parts[0], ipv4Mask(prefixLength: prefixLength), prefixLength)
  }

  private static func ipv4Mask(prefixLength: Int) -> String {
    let mask: UInt32 = prefixLength == 0 ? 0 : (0xFFFF_FFFF << UInt32(32 - prefixLength))
    let octets: [UInt32] = [
      (mask >> 24) & 0xFF,
      (mask >> 16) & 0xFF,
      (mask >> 8) & 0xFF,
      mask & 0xFF,
    ]
    return octets.map { String($0) }.joined(separator: ".")
  }

  private func makeTunnelSettings(localIP: String, routes: [String]) -> NEPacketTunnelNetworkSettings {
    let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.240.0.1")
    let ipv4 = NEIPv4Settings(addresses: [localIP], subnetMasks: ["255.255.255.0"])
    ipv4.includedRoutes = routes.compactMap { route in
      guard let parsed = Self.parseIPv4CIDR(route) else { return nil }
      return NEIPv4Route(destinationAddress: parsed.address, subnetMask: parsed.mask)
    }
    settings.ipv4Settings = ipv4
    return settings
  }

  private func applyTunnelSettingsLocked(
    localIP: String,
    routes: [String],
    completion: ((Error?) -> Void)?
  ) {
    let settings = makeTunnelSettings(localIP: localIP, routes: routes)
    let generation = settingsGeneration
    settingsInFlight = true
    setTunnelNetworkSettings(settings) { [weak self] error in
      guard let self = self else {
        completion?(error)
        return
      }
      self.coreQueue.async {
        guard generation == self.settingsGeneration else {
          completion?(NSError(
            domain: "GullixTunnel",
            code: 4,
            userInfo: [NSLocalizedDescriptionKey: "tunnel settings superseded"]
          ))
          return
        }
        self.settingsInFlight = false
        self.lastSettingsError = error?.localizedDescription
        if error == nil {
          self.lastAppliedRoutes = routes
          NSLog("GULLIX_POC_ROUTE_SETTINGS routes=%@", routes.joined(separator: ","))
        }
        completion?(error)
      }
    }
  }

  private func startRoutePollingLocked() {
    routeTimer?.cancel()
    let timer = DispatchSource.makeTimerSource(queue: coreQueue)
    timer.schedule(deadline: .now() + .seconds(2), repeating: .seconds(2), leeway: .milliseconds(200))
    timer.setEventHandler { [weak self] in
      self?.refreshRoutesLocked()
    }
    timer.resume()
    routeTimer = timer
    routePollingActive = true
  }

  private func refreshRoutesLocked() {
    guard routePollingActive, !settingsInFlight else { return }
    let config = GullixCore.tunConfig()
    if let ok = config["ok"] as? Bool, ok == false {
      lastSettingsError = config["error"] as? String
      return
    }
    let localIP = config["localIP"] as? String ?? Self.defaultLocalIP
    let routes = sanitizedRoutes(config["includedRoutes"] as? [String])
    if routes == lastAppliedRoutes {
      return
    }
    applyTunnelSettingsLocked(localIP: localIP, routes: routes, completion: nil)
  }

  private func handleCoreCommandLocked(_ command: String) -> [String: Any] {
    switch command {
    case "coreStatus":
      var result = GullixCore.status()
      result["swiftBridge"] = packetBridge?.status() ?? [String: Any]()
      result["coreStartError"] = coreStartError ?? ""
      result["storageShared"] = storageShared
      result["storageNote"] = storageNote
      return result
    case "coreStart":
      let dataDir: String
      if let existing = coreDataDir {
        dataDir = existing
      } else {
        do {
          dataDir = try prepareDataDir()
          coreDataDir = dataDir
        } catch {
          return ["ok": false, "error": error.localizedDescription]
        }
      }
      let result = GullixCore.start(dataDir: dataDir, deviceName: configuredDeviceName)
      if (result["ok"] as? Bool) == true {
        coreStartError = nil
        refreshRoutesLocked()
      } else {
        coreStartError = result["error"] as? String ?? "core start failed"
      }
      var output = result
      output["swiftBridge"] = packetBridge?.status() ?? [String: Any]()
      output["coreStartError"] = coreStartError ?? ""
      return output
    case "coreStop":
      var result = GullixCore.stop()
      refreshRoutesLocked()
      result["swiftBridge"] = packetBridge?.status() ?? [String: Any]()
      result["coreStartError"] = coreStartError ?? ""
      return result
    case "routeTest":
      var config = GullixCore.tunConfig()
      if let ok = config["ok"] as? Bool, ok == false {
        return config
      }
      config["ok"] = true
      config["appliedRoutes"] = lastAppliedRoutes
      config["settingsError"] = lastSettingsError ?? ""
      config["settingsInFlight"] = settingsInFlight
      let included = config["includedRoutes"] as? [String] ?? []
      config["defaultRouteIncluded"] = included.contains { route in route.hasSuffix("/0") }
      config["swiftBridge"] = packetBridge?.status() ?? [String: Any]()
      return config
    case "bridgeTest":
      var result = GullixCore.bridgeProbe(timeoutMs: 2000)
      result["swiftBridge"] = packetBridge?.status() ?? [String: Any]()
      return result
    case "bridgeStatus":
      var result = GullixCore.bridgeStatus()
      result["swiftBridge"] = packetBridge?.status() ?? [String: Any]()
      return result
    case "storageInfo":
      let dataDir = coreDataDir ?? ""
      let info = dataDir.isEmpty
        ? [String: Any]()
        : GullixCore.controlInfo(dataDir: dataDir)
      var result: [String: Any] = [
        "ok": true,
        "dataDir": dataDir,
        "shared": storageShared,
        "migrated": storageMigrated,
        "storageNote": storageNote,
        "appGroupAvailable": GullixStorage.sharedDataDirURL != nil,
        "appGroupContainer": GullixStorage.appGroupContainerURL?.path ?? "",
        "legacyDataDir": GullixStorage.ownApplicationSupportDataDirURL?.path ?? "",
      ]
      for key in ["initialized", "publicKey", "deviceName", "accountName", "activated", "accountPresent"] {
        if let value = info[key] {
          result[key] = value
        }
      }
      if let error = info["error"] {
        result["storageError"] = error
      }
      return result
    case "controlInfo":
      let dataDir = coreDataDir ?? ""
      if dataDir.isEmpty {
        return ["ok": false, "error": "core data directory unavailable"]
      }
      var result = GullixCore.controlInfo(dataDir: dataDir)
      result["shared"] = storageShared
      result["storageNote"] = storageNote
      result["appGroupContainer"] = GullixStorage.appGroupContainerURL?.path ?? ""
      return result
    default:
      return ["ok": false, "error": "unknown core command"]
    }
  }

  private static func handleAccountRequest(
    dataDir: String,
    action: String,
    key: String,
    payload: [String: Any],
    portalURL: String
  ) -> [String: Any] {
    guard !action.isEmpty else {
      return ["ok": false, "error": "account action is empty"]
    }
    guard !dataDir.isEmpty else {
      return ["ok": false, "error": "core data directory unavailable"]
    }
    NSLog("GULLIX_POC_TUNNEL_ACCOUNT action=%@", action)
    let input: [String: Any] = [
      "portalUrl": portalURL,
      "key": key,
      "payload": payload,
    ]
    return GullixCore.accountAction(
      dataDir: dataDir,
      action: action,
      input: input
    )
  }

  override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
    if let json = try? JSONSerialization.jsonObject(with: messageData),
       let object = json as? [String: Any],
       (object["cmd"] as? String) == "account" {
      let action = object["action"] as? String ?? ""
      let portalURL = object["portalUrl"] as? String ?? ""
      let key = object["key"] as? String ?? ""
      let payload = object["payload"] as? [String: Any] ?? [:]
      let dataDir = coreDataDir ?? ""
      accountQueue.async {
        let result = Self.handleAccountRequest(
          dataDir: dataDir,
          action: action,
          key: key,
          payload: payload,
          portalURL: portalURL
        )
        completionHandler?(Self.jsonData(result))
      }
      return
    }
    let request = String(data: messageData, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let commands = [
      "coreStatus", "coreStart", "coreStop", "routeTest", "bridgeTest",
      "bridgeStatus", "storageInfo", "controlInfo",
    ]
    if commands.contains(request) {
      coreQueue.async { [weak self] in
        guard let self = self else {
          completionHandler?(Self.jsonData(["ok": false, "error": "provider deallocated"]))
          return
        }
        NSLog("GULLIX_POC_TUNNEL_COMMAND command=%@", request)
        completionHandler?(Self.jsonData(self.handleCoreCommandLocked(request)))
      }
      return
    }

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

  private static func jsonData(_ object: [String: Any]) -> Data? {
    guard JSONSerialization.isValidJSONObject(object) else { return nil }
    return try? JSONSerialization.data(withJSONObject: object, options: [])
  }
}
