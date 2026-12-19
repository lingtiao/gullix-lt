/*
   Copyright (C) 2026  X140J

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU Affero General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU Affero General Public License for more details.

   You should have received a copy of the GNU Affero General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

package JettyNat

import (
	"encoding/json"
	"fmt"
	"log"
	"net"
	"strconv"
	"sync"

	"core/logger"
)

const (
	Response            = "Response"
	Ping                = "ping"
	MyName              = "myName"
	Master              = "Master"
	ConnectReady        = "ConnectReady"
	JettyConnectionsMsg = "JettyConnectionsMsg"
	GetMyForwardServers = "GetMyForwardServers"
	AuthChallenge       = "AuthChallenge"
	BatchForwardName    = "BatchForwardName"
	BatchForwardTYPE    = "BatchForwardTYPE"
)

func IsValidIPPort(addr string) bool {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		return false
	}

	// 检查IP
	if net.ParseIP(host) == nil {
		return false
	}

	// 检查端口
	p, err := strconv.Atoi(port)
	if err != nil || p < 1 || p > 65535 {
		return false
	}

	return true
}

func MsgHandler(info *Info, msg Msg) Msg {
	if isResponse(msg) {
		SendBack(msg.ChID, msg)
		return Msg{}
	}

	if NatInfoMgr.Config.Lighthouse.Serve || NatInfoMgr.Config.IsDiscoveryPeer(info.GetPubKey()) {
		switch msg.Type {
		case Ping, MyName, Master, ConnectReady, AuthChallenge:
		default:
			return Msg{ChID: msg.ChID, Type: Response, Success: false, Message: "灯塔仅提供身份认证与公钥发现"}
		}
	}
	switch msg.Type {
	case Ping:
		return Msg{ChID: msg.ChID, Type: Response, Success: true}
	case JettyConnectType:
		resp := JettyConnectHandler(msg, info)
		return resp
	case JettyConnectRequestType:
		resp := JettyConnectRequestHandler(info, msg)
		return resp
	case MyName:
		info.SetName(msg.Message)
		resp := Msg{
			ChID:    msg.ChID,
			Type:    Response,
			Success: true,
			Message: NatInfoMgr.Config.Common.Name,
			Data:    nil,
		}
		return resp
	case Master:
		var resp Msg
		if msg.Success {
			i, ok := NatInfoMgr.GetByName(msg.Message)
			if ok {
				info.SetMaster(i)
				resp = Msg{
					Type:    Response,
					Success: true,
					Message: "",
				}
			} else {
				resp = Msg{
					Type:    Response,
					Success: false,
					Message: "",
				}
			}
			return resp
		}
		if master := info.GetMaster(); master != nil {
			resp = Msg{
				Type:    Response,
				Success: false,
				Message: master.GetName(),
			}
			return resp
		}
		resp = Msg{
			Type:    Response,
			Success: true,
			Message: "",
		}
		return resp
	case ConnectReady:
		return Msg{Type: Response, Success: true}
	case ForwardTYPE:
		if err := JettyForwardHandler(info, msg); err != nil {
			return Msg{Type: Response, Success: false, Message: err.Error()}
		}
		return Msg{Type: Response, Success: true}
	case ForwardMsg:
		f, ok := info.GetForward(msg.Message)
		if !ok {
			return Msg{
				ChID:    msg.ChID,
				Type:    Response,
				Success: false,
			}
		}
		stream, err := info.GetDataStream(msg.StreamID)
		if err != nil {
			return Msg{
				ChID:    msg.ChID,
				Type:    Response,
				Success: false,
			}
		}
		go f.RunCustomer(stream)

		return Msg{
			ChID:    msg.ChID,
			Type:    Response,
			Success: true,
		}
	case "ForwardServerByLAddrProto":
		err := JettForwardByLAddrProtoHandler(info, msg)
		if err != nil {
			return Msg{Type: Response, Success: false, Message: err.Error()}
		}
		return Msg{Type: Response, Success: true}
	case BatchForwardName:
		err := JettBatchForwardByNameHandler(info, msg)
		if err != nil {
			return Msg{Type: Response, Success: false, Message: err.Error()}
		}
		// 返回成功，表示对端已经成功收到了这个大包，正在后台慢慢启动
		return Msg{Type: Response, Success: true}
	case BatchForwardTYPE:
		var forwards []*Forward
		err := json.Unmarshal(msg.Data, &forwards)
		if err != nil {
			return Msg{Type: Response, Success: false, Message: "解析失败"}
		}
		go func() {
			limitCh := make(chan struct{}, 100)
			var wg sync.WaitGroup
			for _, fw := range forwards {
				wg.Add(1)
				go func(f *Forward) {
					defer wg.Done()
					limitCh <- struct{}{}
					defer func() { <-limitCh }()
					if err := info.StartRemoteForward(f); err != nil {
						logger.Sugar.Warnf("拒绝对端批量转发请求: %v", err)
					}
				}(fw)
			}
			wg.Wait()
			logger.Sugar.Infof("接受端已成功就绪 %d 条底层网络隧道！", len(forwards))
		}()
		return Msg{Type: Response, Success: true}
	case ForwardName:
		err := JettForwardByNameHandler(info, msg)
		if err != nil {
			return Msg{Type: Response, Success: false, Message: err.Error()}
		}
		return Msg{Type: Response, Success: true}
	case RouteMsgAdvertise:
		manager := GetManager()
		if manager == nil || manager.routes == nil || !info.peerAuthorized() {
			return Msg{Type: Response, Success: false, Message: "身份认证尚未完成"}
		}
		if err := manager.routes.HandleAdvertisement(info, msg.Data); err != nil {
			return Msg{Type: Response, Success: false, Message: err.Error()}
		}
		return Msg{Type: Response, Success: true}
	case RouteMsgRequest:
		manager := GetManager()
		if manager == nil || manager.routes == nil || !info.peerAuthorized() {
			return Msg{Type: Response, Success: false, Message: "身份认证尚未完成"}
		}
		if err := manager.routes.HandleRouteRequest(info); err != nil {
			return Msg{Type: Response, Success: false, Message: err.Error()}
		}
		return Msg{Type: Response, Success: true}
	case ForwardStopMsg:
		f, ok := info.GetForward(msg.Message)
		if ok {
			f.Stop()
		}
		return Msg{Type: Response, Success: true}
	case "msg":
		fmt.Println("收到 msg：", msg.Message)
	case JettyConnectionsMsg:
		resp := jettyConnectionsMsg(msg)
		return resp
	case GetMyForwardServers:
		resp := forwardServersMsg(msg)
		return resp
	case AuthChallenge:
		replyMsg := HandleAuthChallenge(info, msg.Message)
		replyMsg.Type = Response
		return replyMsg
	default:
		log.Println("invalid type!" + msg.Type)
		return Msg{
			Type:    Response,
			Message: "invalid type:" + msg.Type,
			Success: false,
		}
	}
	return Msg{}
}

// IsResponse 判断是否为回复类容
func isResponse(msg Msg) bool {
	if msg.Type == Response {
		return true
	}
	return false
}
