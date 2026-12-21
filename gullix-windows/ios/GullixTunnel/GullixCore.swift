import Foundation

/// Thin Swift wrapper over the Go c-archive exported by ioslib.
/// Every function returns the native JSON envelope as a Swift dictionary.
enum GullixCore {
  private static func consume(_ pointer: UnsafeMutablePointer<CChar>?) -> [String: Any] {
    guard let pointer = pointer else {
      return ["ok": false, "error": "native core returned a null result"]
    }
    let text = String(cString: pointer)
    gullix_core_free(pointer)
    guard let data = text.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: data),
          let object = json as? [String: Any] else {
      return ["ok": false, "error": "native core returned invalid JSON", "raw": text]
    }
    return object
  }

  static func start(dataDir: String, deviceName: String) -> [String: Any] {
    return dataDir.withCString { dirPointer in
      deviceName.withCString { namePointer in
        consume(gullix_core_start(
          UnsafeMutablePointer(mutating: dirPointer),
          UnsafeMutablePointer(mutating: namePointer)
        ))
      }
    }
  }

  static func stop() -> [String: Any] {
    return consume(gullix_core_stop())
  }

  static func status() -> [String: Any] {
    return consume(gullix_core_status_json())
  }

  static func tunConfig() -> [String: Any] {
    return consume(gullix_core_tun_config_json())
  }

  static func attachTun(fd: Int32) -> [String: Any] {
    return consume(gullix_core_attach_tun(fd))
  }

  static func detachTun() -> [String: Any] {
    return consume(gullix_core_detach_tun())
  }

  static func bridgeMagic() -> String {
    guard let pointer = gullix_core_bridge_magic() else {
      return "GULLIX_BRIDGE_PROBE_V1:"
    }
    let text = String(cString: pointer)
    gullix_core_free(pointer)
    return text
  }

  static func bridgeStatus() -> [String: Any] {
    return consume(gullix_core_bridge_status_json())
  }

  static func bridgeProbe(timeoutMs: Int32) -> [String: Any] {
    return consume(gullix_core_bridge_probe(timeoutMs))
  }

  /// Reads identity/control metadata from the runtime data directory. The
  /// returned envelope includes the local control passkey and certificate and
  /// must only be sent to the containing app over provider IPC.
  static func controlInfo(dataDir: String) -> [String: Any] {
    return dataDir.withCString { dirPointer in
      consume(gullix_control_info_json(
        UnsafeMutablePointer(mutating: dirPointer)
      ))
    }
  }

  static func accountAction(
    dataDir: String,
    action: String,
    input: [String: Any]
  ) -> [String: Any] {
    guard let encoded = try? JSONSerialization.data(withJSONObject: input),
          let json = String(data: encoded, encoding: .utf8) else {
      return ["ok": false, "error": "account request could not be encoded"]
    }
    return dataDir.withCString { dirPointer in
      action.withCString { actionPointer in
        json.withCString { inputPointer in
          consume(gullix_account_action_json(
            UnsafeMutablePointer(mutating: dirPointer),
            UnsafeMutablePointer(mutating: actionPointer),
            UnsafeMutablePointer(mutating: inputPointer)
          ))
        }
      }
    }
  }
}
