import json
from http.server import BaseHTTPRequestHandler, HTTPServer

ORDERS = [{"id": 1, "item": "Laptop", "status": "SHIPPED"},
          {"id": 2, "item": "Mouse", "status": "PENDING"}]

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        routes = {"/health": {"status": "ok"}, "/orders": ORDERS}
        body = routes.get(self.path, {"error": "not found"})
        self.send_response(200 if self.path in routes else 404)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())

HTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
