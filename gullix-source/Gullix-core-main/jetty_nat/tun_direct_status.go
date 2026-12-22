package JettyNat

import "sort"

// TunPeerStatus is a snapshot of one active TUN peer for direct-access diagnostics.
type TunPeerStatus struct {
	PublicKey string
	PeerName  string
	Interface string
	LocalIP   string
	RemoteIP  string
	CIDR      string
	Active    bool
}

// TunPeers returns snapshots of every currently active TUN peer, sorted by
// PeerName then PublicKey. It is safe to call on a nil manager.
func (m *NatInfoManager) TunPeers() []TunPeerStatus {
	if m == nil {
		return nil
	}
	connections := m.GetAllConnections()
	peers := make([]TunPeerStatus, 0, len(connections))
	for _, info := range connections {
		if info == nil {
			continue
		}
		snap := info.tunSnapshot()
		if !snap.Active {
			continue
		}
		publicKey := info.GetPubKey()
		name := info.GetName()
		if name == "" {
			name = shortPeerKey(publicKey)
		}
		peers = append(peers, TunPeerStatus{
			PublicKey: publicKey,
			PeerName:  name,
			Interface: snap.Interface,
			LocalIP:   snap.LocalIP,
			RemoteIP:  snap.RemoteIP,
			CIDR:      snap.CIDR,
			Active:    true,
		})
	}
	sort.SliceStable(peers, func(i, j int) bool {
		if peers[i].PeerName != peers[j].PeerName {
			return peers[i].PeerName < peers[j].PeerName
		}
		return peers[i].PublicKey < peers[j].PublicKey
	})
	return peers
}
