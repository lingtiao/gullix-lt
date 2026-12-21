package engine

import (
	"encoding/json"
	"fmt"
	"net/http"
	"sync"

	JettyNat "core/jetty_nat"
	"core/logger"
)

// Event 是推送给外部的标准事件结构体
type Event struct {
	Type string `json:"type"`
	Data any    `json:"data"`
}

var (
	subscribers   = make(map[chan Event]bool)
	subscribersMu sync.RWMutex
)

func Publish(eventType string, data any) {
	e := Event{Type: eventType, Data: data}

	subscribersMu.RLock()
	defer subscribersMu.RUnlock()

	if eventType != "CurrentSpeed" {
		logger.Sugar.Infoln("Publish:", eventType, "data:", data)
	}

	for clientCh := range subscribers {
		select {
		case clientCh <- e:
		default:
		}
	}
}

// EventStreamHandler 处理外部系统的订阅请求 (SSE)
func EventStreamHandler(w http.ResponseWriter, r *http.Request) {
	// 1. 设置 SSE 必备的 HTTP 响应头
	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")
	w.Header().Set("Access-Control-Allow-Origin", "*")

	if !checkAuth(r) {
		logger.Sugar.Warnf("非法 API 调用尝试，IP: %s", r.RemoteAddr)
		w.WriteHeader(http.StatusUnauthorized)
		w.Write([]byte(`{"success":false,"message":"身份验证失败：无效的通信密钥"}`))
		return
	}

	if CoreManager == nil {
		w.WriteHeader(http.StatusBadRequest)
		w.Write([]byte(`{"success":false,"message":"核心状态不可用"}`))
		return
	}

	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "Streaming unsupported", http.StatusInternalServerError)
		return
	}

	clientCh := make(chan Event, 100)

	subscribersMu.Lock()
	subscribers[clientCh] = true
	subscribersMu.Unlock()

	defer func() {
		subscribersMu.Lock()
		delete(subscribers, clientCh)
		subscribersMu.Unlock()
		close(clientCh)
	}()

	for {
		select {
		case e := <-clientCh:
			payload, _ := json.Marshal(e)
			fmt.Fprintf(w, "data: %s\n\n", payload)

			flusher.Flush()

		case <-r.Context().Done():
			return
		}
	}
}

func mountPublish(stop <-chan struct{}) {
	NewConnectCh := JettyNat.NewConnectCh.Subscribe()
	NewDisConnectCh := JettyNat.NewDisconnectCh.Subscribe()
	NewForwardCh := JettyNat.NewForwardCh.Subscribe()
	NewDisForwardCh := JettyNat.NewDisForwardCh.Subscribe()
	NewSpeedCh := JettyNat.CurrentSpeedCh.Subscribe()
	NewCoreMsgCh := JettyNat.NewCoreMsgCh.Subscribe()
	defer func() {
		JettyNat.NewConnectCh.Unsubscribe(NewConnectCh)
		JettyNat.NewDisconnectCh.Unsubscribe(NewDisConnectCh)
		JettyNat.NewForwardCh.Unsubscribe(NewForwardCh)
		JettyNat.NewDisForwardCh.Unsubscribe(NewDisForwardCh)
		JettyNat.CurrentSpeedCh.Unsubscribe(NewSpeedCh)
		JettyNat.NewCoreMsgCh.Unsubscribe(NewCoreMsgCh)
	}()

	for {
		select {
		case <-stop:
			return
		case Msg := <-NewCoreMsgCh:
			Publish("CoreMsg", map[string]any{
				"msg": Msg,
			})
		case info := <-NewConnectCh:
			Publish("Connect", map[string]any{
				"name": info.Name,
			})
		case name := <-NewDisConnectCh:
			Publish("DisConnect", map[string]any{
				"name": name,
			})
		case name := <-NewForwardCh:
			Publish("ForwardStart", map[string]any{
				"name": name,
			})
		case name := <-NewDisForwardCh:
			Publish("ForwardStop", map[string]any{
				"name": name,
			})
		case speed := <-NewSpeedCh:
			Publish("CurrentSpeed", map[string]any{
				"up":   speed.CurrentTxSpeed,
				"down": speed.CurrentRxSpeed,
			})
		}
	}
}
