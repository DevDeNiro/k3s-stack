package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestHandler(t *testing.T) {
	tests := map[string]struct {
		method, path string
		status       int
	}{
		"message":      {http.MethodGet, "/", http.StatusOK},
		"liveness":     {http.MethodGet, "/healthz", http.StatusOK},
		"readiness":    {http.MethodGet, "/readyz", http.StatusOK},
		"unknown path": {http.MethodGet, "/nope", http.StatusNotFound},
		"wrong method": {http.MethodPost, "/", http.StatusMethodNotAllowed},
	}
	for name, test := range tests {
		t.Run(name, func(t *testing.T) {
			response := httptest.NewRecorder()
			handler("bonjour", "test").ServeHTTP(response, httptest.NewRequest(test.method, test.path, nil))
			if response.Code != test.status {
				t.Errorf("status %d, want %d", response.Code, test.status)
			}
		})
	}
}

func TestMessage(t *testing.T) {
	response := httptest.NewRecorder()
	handler("bonjour", "test").ServeHTTP(response, httptest.NewRequest(http.MethodGet, "/", nil))
	var body map[string]string
	if err := json.NewDecoder(response.Body).Decode(&body); err != nil {
		t.Fatal(err)
	}
	if body["message"] != "bonjour" || body["environment"] != "test" {
		t.Errorf("unexpected body: %v", body)
	}
}
