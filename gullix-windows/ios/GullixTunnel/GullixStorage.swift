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
    let legacy = ownApplicationSupportDataDirURL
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
          do {
            try fm.createDirectory(
              at: shared, withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            try fm.createDirectory(
              at: sharedConfig, withIntermediateDirectories: true,
              attributes: [.posixPermissions: 0o700])
            // The app may already have written a non-identity setting (for
            // example auto-connect-same-account) into the group container.
            // Merge the legacy identity/config without overwriting existing
            // group files; core.ini is copied last as the migration commit.
            try mergeMissingConfig(from: legacyConfig, to: sharedConfig, fm: fm)
            try? fm.setAttributes(
              [.posixPermissions: 0o700], ofItemAtPath: shared.path)
            try? fm.setAttributes(
              [.posixPermissions: 0o700], ofItemAtPath: sharedConfig.path)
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

  /// Copies entries missing from the shared config. Existing shared files win;
  /// core.ini is copied last so an interrupted merge never appears complete.
  private static func mergeMissingConfig(
    from source: URL,
    to destination: URL,
    fm: FileManager
  ) throws {
    let items = try fm.contentsOfDirectory(
      at: source, includingPropertiesForKeys: nil, options: [])
    for item in items where item.lastPathComponent != "core.ini" {
      try copyMissing(
        item, to: destination.appendingPathComponent(item.lastPathComponent), fm: fm)
    }
    let coreIni = source.appendingPathComponent("core.ini")
    if fm.fileExists(atPath: coreIni.path) {
      try copyMissing(
        coreIni, to: destination.appendingPathComponent("core.ini"), fm: fm)
    }
  }

  private static func copyMissing(
    _ source: URL,
    to destination: URL,
    fm: FileManager
  ) throws {
    var destinationIsDir: ObjCBool = false
    if fm.fileExists(atPath: destination.path, isDirectory: &destinationIsDir) {
      var sourceIsDir: ObjCBool = false
      if destinationIsDir.boolValue &&
          fm.fileExists(atPath: source.path, isDirectory: &sourceIsDir) &&
          sourceIsDir.boolValue {
        let items = try fm.contentsOfDirectory(
          at: source, includingPropertiesForKeys: nil, options: [])
        for item in items {
          try copyMissing(
            item, to: destination.appendingPathComponent(item.lastPathComponent),
            fm: fm)
        }
      }
      return
    }
    try fm.copyItem(at: source, to: destination)
  }
}
