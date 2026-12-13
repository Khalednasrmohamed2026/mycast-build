var Service = require("webos-service");
var http = require("http");
var os = require("os");

var service = new Service("com.mycast.tvreceiver.service");
var server = null;
var activeMessage = null;
var PORT = 8090;

function getLocalIP() {
  var interfaces = os.networkInterfaces();
  for (var devName in interfaces) {
    var iface = interfaces[devName];
    for (var i = 0; i < iface.length; i++) {
      var alias = iface[i];
      if (alias.family === "IPv4" && !alias.internal && alias.address !== "127.0.0.1") {
        return alias.address;
      }
    }
  }
  return "0.0.0.0";
}

service.register("start", function (message) {
  activeMessage = message;

  if (!server) {
    server = http.createServer(function (req, res) {
      res.setHeader("Access-Control-Allow-Origin", "*");
      res.setHeader("Access-Control-Allow-Headers", "Content-Type");
      res.setHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");

      if (req.method === "OPTIONS") {
        res.writeHead(200);
        res.end();
        return;
      }

      if (req.method === "GET" && req.url === "/ping") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ ok: true, ip: getLocalIP(), port: PORT }));
        return;
      }

      if (req.method === "POST" && req.url === "/cast") {
        var body = "";
        req.on("data", function (chunk) {
          body += chunk;
        });
        req.on("end", function () {
          try {
            var payload = JSON.parse(body);
            if (activeMessage) {
              activeMessage.respond({
                subscribed: true,
                returnValue: true,
                event: "cast",
                payload: payload
              });
            }
            res.writeHead(200, { "Content-Type": "application/json" });
            res.end(JSON.stringify({ ok: true }));
          } catch (e) {
            res.writeHead(400, { "Content-Type": "application/json" });
            res.end(JSON.stringify({ ok: false, error: "Invalid JSON" }));
          }
        });
        return;
      }

      res.writeHead(404);
      res.end("Not Found");
    });

    server.listen(PORT, "0.0.0.0", function () {
      message.respond({
        subscribed: true,
        returnValue: true,
        event: "ready",
        ip: getLocalIP(),
        port: PORT
      });
    });
  } else {
    message.respond({
      subscribed: true,
      returnValue: true,
      event: "ready",
      ip: getLocalIP(),
      port: PORT
    });
  }
});