import Foundation
import Dispatch
import NetworkExtension
import Darwin

/// Bridges NEPacketTunnelProvider.packetFlow to the Go core over an AF_UNIX
/// SOCK_DGRAM socketpair. All socket state is confined to `queue`; status
/// snapshots synchronize onto it.
final class GullixPacketBridge {
  private let queue = DispatchQueue(label: "top.t2t.gullix.packetbridge", qos: .userInitiated)

  private var running = false
  private var swiftFd: Int32 = -1
  private var packetFlow: NEPacketTunnelFlow?
  private var magic = Data()
  private var readSource: DispatchSourceRead?
  private var cancelSemaphore: DispatchSemaphore?
  private var readBuffer = [UInt8](repeating: 0, count: 65536)

  private var packetsFromPacketFlow = 0
  private var datagramsToGo = 0
  private var datagramsFromGo = 0
  private var packetsToPacketFlow = 0
  private var probeEchoes = 0
  private var dropped = 0
  private var lastError: String?

  private static func configureSocket(_ fd: Int32) {
    var one: Int32 = 1
    var valueLength = socklen_t(MemoryLayout<Int32>.size)
    _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, valueLength)
    var bufferSize: Int32 = 1 << 20
    valueLength = socklen_t(MemoryLayout<Int32>.size)
    _ = setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &bufferSize, valueLength)
    _ = setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &bufferSize, valueLength)
  }

  /// Creates the socketpair and starts the Swift-side reader. The returned fd
  /// is the Go end and ownership is transferred to the caller; on attach
  /// failure the caller must close it (the Go C API also closes on failure).
  func start(packetFlow: NEPacketTunnelFlow, magic: String) throws -> Int32 {
    var alreadyRunning = false
    queue.sync {
      alreadyRunning = running
    }
    if alreadyRunning {
      throw NSError(
        domain: "GullixPacketBridge",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "packet bridge is already running"]
      )
    }

    var fds: [Int32] = [0, 0]
    let result = socketpair(AF_UNIX, SOCK_DGRAM, 0, &fds)
    guard result == 0 else {
      let code = errno
      throw NSError(
        domain: NSPOSIXErrorDomain,
        code: Int(code),
        userInfo: [NSLocalizedDescriptionKey: "socketpair failed: \(String(cString: strerror(code)))"]
      )
    }
    Self.configureSocket(fds[0])
    Self.configureSocket(fds[1])

    let swiftFdValue = fds[0]
    let cancelSemaphore = DispatchSemaphore(value: 0)
    let source = DispatchSource.makeReadSource(fileDescriptor: swiftFdValue, queue: queue)
    queue.sync {
      running = true
      swiftFd = swiftFdValue
      self.packetFlow = packetFlow
      self.magic = Data(magic.utf8)
      readSource = source
      self.cancelSemaphore = cancelSemaphore
      packetsFromPacketFlow = 0
      datagramsToGo = 0
      datagramsFromGo = 0
      packetsToPacketFlow = 0
      probeEchoes = 0
      dropped = 0
      lastError = nil

      source.setEventHandler { [weak self] in
        self?.handleSocketReadable()
      }
      source.setCancelHandler {
        Darwin.close(swiftFdValue)
        cancelSemaphore.signal()
      }
      source.resume()
      armPacketFlowReadLocked()
    }
    NSLog("GULLIX_POC_PACKET_BRIDGE_START goFd=%d", fds[1])
    return fds[1]
  }

  func stop() {
    let semaphore: DispatchSemaphore? = queue.sync {
      guard running else { return nil }
      running = false
      readSource?.cancel()
      let semaphore = cancelSemaphore
      swiftFd = -1
      packetFlow = nil
      magic = Data()
      return semaphore
    }
    if let semaphore = semaphore {
      _ = semaphore.wait(timeout: .now() + 1)
    }
    queue.sync {
      readSource = nil
      cancelSemaphore = nil
    }
  }

  func status() -> [String: Any] {
    return queue.sync { () -> [String: Any] in
      return [
        "running": running,
        "swiftSocketOpen": swiftFd >= 0,
        "packetsFromPacketFlow": packetsFromPacketFlow,
        "datagramsToGo": datagramsToGo,
        "datagramsFromGo": datagramsFromGo,
        "packetsToPacketFlow": packetsToPacketFlow,
        "probeEchoes": probeEchoes,
        "dropped": dropped,
        "lastError": lastError ?? "",
      ]
    }
  }

  private func armPacketFlowReadLocked() {
    guard running, let packetFlow = packetFlow else { return }
    packetFlow.readPackets { [weak self] packets, _ in
      guard let self = self else { return }
      self.queue.async {
        guard self.running else { return }
        self.handlePacketsFromOSLocked(packets)
        self.armPacketFlowReadLocked()
      }
    }
  }

  private func handlePacketsFromOSLocked(_ packets: [Data]) {
    guard running, swiftFd >= 0 else { return }
    let descriptor = swiftFd
    for data in packets {
      guard !data.isEmpty else {
        dropped += 1
        continue
      }
      packetsFromPacketFlow += 1
      let sent = data.withUnsafeBytes { buffer in
        send(descriptor, buffer.baseAddress, buffer.count, Int32(MSG_DONTWAIT))
      }
      if sent == data.count {
        datagramsToGo += 1
      } else {
        dropped += 1
        lastError = "socketpair send failed: \(String(cString: strerror(errno)))"
      }
    }
  }

  private func handleSocketReadable() {
    guard running, swiftFd >= 0 else { return }
    let descriptor = swiftFd
    let count = readBuffer.withUnsafeMutableBytes { buffer in
      recv(descriptor, buffer.baseAddress, buffer.count, Int32(MSG_DONTWAIT))
    }
    if count <= 0 {
      if count < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR {
        lastError = "socketpair recv failed: \(String(cString: strerror(errno)))"
      }
      return
    }
    let data = Data(readBuffer[0..<count])
    if !magic.isEmpty && data.count >= magic.count && data.prefix(magic.count).elementsEqual(magic) {
      probeEchoes += 1
      let sent = data.withUnsafeBytes { buffer in
        send(swiftFd, buffer.baseAddress, buffer.count, Int32(MSG_DONTWAIT))
      }
      if sent != data.count {
        dropped += 1
        lastError = "probe echo send failed: \(String(cString: strerror(errno)))"
      }
      return
    }
    datagramsFromGo += 1
    guard let first = data.first else {
      dropped += 1
      return
    }
    let protocolNumber: Int32
    switch first >> 4 {
    case 4:
      protocolNumber = AF_INET
    case 6:
      protocolNumber = AF_INET6
    default:
      dropped += 1
      return
    }
    guard let packetFlow = packetFlow else {
      dropped += 1
      return
    }
    packetsToPacketFlow += 1
    packetFlow.writePackets([data], withProtocols: [NSNumber(value: protocolNumber)])
  }
}
