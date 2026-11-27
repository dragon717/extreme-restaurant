package main

import (
	"bytes"
	"compress/gzip"
	"io"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
)

func TestGameTransfer(t *testing.T) {
	site := t.TempDir()
	payload := bytes.Repeat([]byte("canyon "), 400)
	if err := os.WriteFile(filepath.Join(site, "index.pck"), payload, 0600); err != nil {
		t.Fatal(err)
	}
	host := serveGame(site, "test")
	response := func(method, accept, span, since string) *httptest.ResponseRecorder {
		request := httptest.NewRequest(method, "/index.pck", nil)
		request.Header.Set("Accept-Encoding", accept)
		if span != "" {
			request.Header.Set("Range", span)
		}
		if since != "" {
			request.Header.Set("If-Modified-Since", since)
		}
		w := httptest.NewRecorder()
		host.ServeHTTP(w, request)
		return w
	}
	encoded := response("GET", "br, gzip", "", "")
	if encoded.Code != 200 || encoded.Header().Get("Vary") != "Accept-Encoding" || encoded.Header().Get("Content-Encoding") != "gzip" || encoded.Header().Get("Content-Length") != "" {
		t.Fatal(encoded.Result().Header)
	}
	reader, err := gzip.NewReader(encoded.Body)
	if err != nil {
		t.Fatal(err)
	}
	raw, err := io.ReadAll(reader)
	reader.Close()
	if err != nil || !bytes.Equal(raw, payload) {
		t.Fatal("invalid compressed payload", err)
	}
	identity := response("GET", "*;q=1, gzip;q=0", "", "")
	if !bytes.Equal(identity.Body.Bytes(), payload) || identity.Header().Get("Content-Encoding") != "" {
		t.Fatal("identity negotiation")
	}
	partial := response("GET", "gzip", "bytes=2-5", "")
	if partial.Code != 206 || !bytes.Equal(partial.Body.Bytes(), payload[2:6]) || partial.Header().Get("Content-Encoding") != "" {
		t.Fatal("range response")
	}
	cached := response("GET", "gzip", "", encoded.Header().Get("Last-Modified"))
	if cached.Code != 304 || cached.Body.Len() != 0 || response("HEAD", "gzip", "", "").Body.Len() != 0 {
		t.Fatal("conditional or HEAD response")
	}
}
