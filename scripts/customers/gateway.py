#!/usr/bin/env python3
"""Local Supabase-shaped URL routing. Destinations are fixed synthetic services."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import urllib.request, urllib.error

class Proxy(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass  # Never log authorization headers or login payloads.

    def cors(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Headers', 'authorization,apikey,content-type,x-client-info,x-supabase-api-version,prefer,range,accept-profile,content-profile')
        self.send_header('Access-Control-Allow-Methods', 'GET,POST,PATCH,DELETE,OPTIONS')
        self.send_header('Access-Control-Expose-Headers', 'content-range,location,preference-applied')

    def do_OPTIONS(self):
        self.send_response(204)
        self.cors()
        self.end_headers()

    def proxy(self):
        if self.path.startswith('/auth/v1/'):
            target = 'http://127.0.0.1:55534' + self.path[len('/auth/v1'):]
        elif self.path.startswith('/rest/v1/'):
            target = 'http://127.0.0.1:55533' + self.path[len('/rest/v1'):]
        else:
            self.send_error(404)
            return
        headers = {key: value for key, value in self.headers.items() if key.lower() not in ['host', 'content-length', 'connection', 'accept-encoding']}
        length = int(self.headers.get('Content-Length', '0'))
        request = urllib.request.Request(target, data=self.rfile.read(length) if length else None, headers=headers, method=self.command)
        try:
            response = urllib.request.urlopen(request, timeout=30)
        except urllib.error.HTTPError as error:
            response = error
        data = response.read()
        self.send_response(response.status)
        for key, value in response.headers.items():
            if key.lower() not in ['connection', 'transfer-encoding', 'content-length', 'access-control-allow-origin']:
                self.send_header(key, value)
        self.cors()
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PATCH = do_DELETE = proxy

ThreadingHTTPServer(('127.0.0.1', 55535), Proxy).serve_forever()
