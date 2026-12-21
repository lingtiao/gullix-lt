import Foundation

/// Shared storage resolution for the Gullix app and its Packet Tunnel
/// extension. The container is only used when the signed entitlements make it
/// available; otherwise the extension keeps using its Phase 1 private
/// Application Support directory and the app reaches it over provider IPC.
enum GullixStorage {
  static let appGroupIdentifier = "group.top.t2t.gullix.gullixDesktop"
  static let dataDirectoryName = "Gullix"

  static var appGroupContainerURL: URL? {
    FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroupIdentifier)
  }

  static var sharedDataDirURL: URL? {
    guard let container = appGroupContainerURL else { return nil }
    return container
      .appendingPathComponent("Library", isDirectory: true)
      .appendingPathComponent("Application Support", isDirectory: true)
      .appendingPathComponent(dataDirectoryName, isDirectory: true)
  }

  static var ownApplicationSupportDataDirURL: URL? {
    guard let base = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask).first else {
      return nil
    }
    return base.appendingPathComponent(dataDirectoryName, isDirectory: true)
  }

  struct Prepared {
    let url: URL
    let shared: Bool
    let migrated: Bool
    let note: String
  }

  /// Chooses the extension data directory. When a new App Group container is
  /// available but empty, an existing identity in the extension's private
  /// container is copied into it first so upgrades never lose an identity.
  static func prepareExtensionDataDir() throws -> Prepared {
    let fm = FileManager.default
    let legacy = ownApplicationSupportDataDirURL()
    if let shared = sharedDataDirURL {
      var migrated = false
      var note = ""
      let sharedConfig = shared.appendingPathComponent("config", isDirectory: true)
      let sharedIni = sharedConfig.appendingPathComponent("core.ini")
      if let legacy = legacy {
        let legacyConfig = legacy.appendingPathComponent("config", isDirectory: true)
        let legacyIni = legacyConfig.appendingPathComponent("core.ini")
        if !fm.fileExists(atPath: sharedIni.path) &&
            fm.fileExists(atPath: legacyIni.path) {
          if fm.fileExists(atPath: sharedConfig.path) {
            // A shared config directory without an identity may contain
            // unrelated files. Never merge over it; preserve the old identity
            // and let the app discover the extension's real location via IPC.
            note = "shared config exists without core.ini; using legacy data directory"
            try fm.createDirectory(
              at: legacy, withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            try fm.createDirectory(
              at: legacy.appendingPathComponent("logs", isDirectory: true),
              withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            return Prepared(
              url: legacy, shared: false, migrated: false, note: note)
          }
          do {
            try fm.createDirectory(
              at: shared, withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            try fm.copyItem(at: legacyConfig, to: sharedConfig)
            migrated = true
          } catch {
            note = "legacy identity migration failed: \(error.localizedDescription)"
            NSLog(
              "GULLIX_POC_STORAGE_MIGRATION_FAILED error=%@",
              error.localizedDescription)
            try? fm.createDirectory(
              at: legacy, withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            try? fm.createDirectory(
              at: legacy.appendingPathComponent("logs", isDirectory: true),
              withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            return Prepared(
              url: legacy, shared: false, migrated: false, note: note)
          }
        }
      }
      do {
        try fm.createDirectory(
          at: shared, withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700])
        try fm.createDirectory(
          at: shared.appendingPathComponent("logs", isDirectory: true),
          withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700])
        return Prepared(
          url: shared, shared: true, migrated: migrated, note: note)
      } catch {
        note = "shared data directory unavailable: \(error.localizedDescription)"
        NSLog(
          "GULLIX_POC_STORAGE_SHARED_UNAVAILABLE error=%@",
          error.localizedDescription)
        if let legacy = legacy {
          try fm.createDirectory(
            at: legacy, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
          try fm.createDirectory(
            at: legacy.appendingPathComponent("logs", isDirectory: true),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
          return Prepared(
            url: legacy, shared: false, migrated: false, note: note)
        }
        throw error
      }
    }
    guard let legacy = legacy else {
      throw NSError(
        domain: "GullixStorage",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Application Support directory is unavailable"])
    }
    let note = appGroupContainerURL == nil
      ? "app group container unavailable"
      : "shared data directory unavailable"
    try fm.createDirectory(
      at: legacy, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try fm.createDirectory(
      at: legacy.appendingPathComponent("logs", isDirectory: true),
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    return Prepared(url: legacy, shared: false, migrated: false, note: note)
  }
}
