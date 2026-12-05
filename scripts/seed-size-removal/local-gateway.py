#!/usr/bin/env python3
"""Local-only proxy matching Supabase URL routing for real browser validation."""
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
import urllib.request,urllib.error
class Proxy(BaseHTTPRequestHandler):
 def log_message(self,*args):pass
 def do_OPTIONS(self):
  self.send_response(204);self.cors();self.end_headers()
 def cors(self):
  self.send_header('Access-Control-Allow-Origin','*')
  self.send_header('Access-Control-Allow-Headers','authorization,apikey,content-type,x-client-info,x-supabase-api-version,prefer,range,accept-profile,content-profile')
  self.send_header('Access-Control-Allow-Methods','GET,POST,PATCH,DELETE,OPTIONS')
  self.send_header('Access-Control-Expose-Headers','content-range,location,preference-applied')
 def proxy(self):
  if self.path.startswith('/auth/v1/'):
   target='http://127.0.0.1:55434'+self.path[len('/auth/v1'):]
  elif self.path.startswith('/rest/v1/'):
   target='http://127.0.0.1:55433'+self.path[len('/rest/v1'):]
  else:self.send_error(404);return
  headers={k:v for k,v in self.headers.items() if k.lower() not in ['host','content-length','connection','accept-encoding']}
  n=int(self.headers.get('Content-Length','0'))
  req=urllib.request.Request(target,data=self.rfile.read(n) if n else None,headers=headers,method=self.command)
  try:r=urllib.request.urlopen(req,timeout=30)
  except urllib.error.HTTPError as e:r=e
  data=r.read();self.send_response(r.status)
  for k,v in r.headers.items():
   if k.lower() not in ['connection','transfer-encoding','content-length','access-control-allow-origin']:self.send_header(k,v)
  self.cors();self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
 do_GET=do_POST=do_PATCH=do_DELETE=proxy
ThreadingHTTPServer(('127.0.0.1',55435),Proxy).serve_forever()
