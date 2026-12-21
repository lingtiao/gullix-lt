package engine

import "testing"

func TestCloseHandlerIsUsedInsteadOfProcessExit(t *testing.T) {
	SetCloseHandler(nil)
	t.Cleanup(func() { SetCloseHandler(nil) })

	called := make(chan struct{})
	SetCloseHandler(func() { close(called) })
	if !runCloseHandler() {
		t.Fatal("expected an installed close handler")
	}
	select {
	case <-called:
	default:
		t.Fatal("close handler was not invoked")
	}

	SetCloseHandler(nil)
	if runCloseHandler() {
		t.Fatal("nil close handler must report no handler")
	}
}
