import Foundation
import NetworkExtension

class PacketTunnelProvider: NEPacketTunnelProvider {
  private var providerVersion: String {
    (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "unknown"
  }

  override func startTunnel(options: [String : NSObject]?, completionHandler: @escaping (Error?) -> Void) {
    let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.240.0.1")
    let ipv4 = NEIPv4Settings(addresses: ["10.240.0.1"], subnetMasks: ["255.255.255.0"])
    ipv4.includedRoutes = [
      NEIPv4Route(destinationAddress: "10.240.0.0", destinationSubnetMask: "255.255.255.0")
    ]
    settings.ipv4Settings = ipv4
    setTunnelNetworkSettings(settings) { error in
      completionHandler(error)
    }
  }

  override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
    completionHandler()
  }

  override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
    let echo = String(data: messageData, encoding: .utf8) ?? ""
    let pong = echo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ping"
    let payload: [String: Any] = [
      "pong": pong,
      "echo": echo,
      "provider": "GullixTunnelPoC",
      "version": providerVersion,
    ]
    let data = try? JSONSerialization.data(withJSONObject: payload, options: [])
    completionHandler?(data)
  }
}
