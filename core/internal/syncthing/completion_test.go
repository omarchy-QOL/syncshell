package syncthing

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestFolderCompletionUsesExactPair(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet || r.URL.Path != "/rest/db/completion" ||
			r.URL.Query().Get("folder") != "folder &+?" || r.URL.Query().Get("device") != "REMOTE" ||
			r.Header.Get("X-API-Key") != testAPIKey {
			t.Error("completion query did not preserve the authenticated folder-device pair")
		}
		writeJSON(w, `{"remoteState":"notSharing","completion":0}`)
	}))
	defer server.Close()
	result, err := testClient(t, server.URL, "", false).FolderCompletion(context.Background(), "folder &+?", "REMOTE")
	if err != nil || result.RemoteState != "notSharing" {
		t.Fatalf("completion = %#v, %v", result, err)
	}
}

// A completion query on a large folder answers after many seconds. It must
// not fall under the header timeout that bounds every other request.
func TestFolderCompletionWaitsPastTheHeaderTimeout(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(150 * time.Millisecond)
		writeJSON(w, `{"remoteState":"valid","state":"idle"}`)
	}))
	defer server.Close()
	client := testClient(t, server.URL, "", false)
	client.http.Transport.(*http.Transport).ResponseHeaderTimeout = 30 * time.Millisecond
	if _, err := client.FolderStatus(context.Background(), "folder"); err == nil {
		t.Fatal("the test server is not slower than the header timeout")
	}
	result, err := client.FolderCompletion(context.Background(), "folder", "REMOTE")
	if err != nil || result.RemoteState != "valid" {
		t.Fatalf("slow completion = %#v, %v", result, err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Millisecond)
	defer cancel()
	if _, err := client.FolderCompletion(ctx, "folder", "REMOTE"); err == nil {
		t.Fatal("the caller's deadline did not bound the lookup")
	}
}
