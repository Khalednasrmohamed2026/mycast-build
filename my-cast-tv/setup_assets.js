var fs = require("fs");
var path = require("path");
var zlib = require("zlib");
var https = require("https");

function crc32(buf) {
  var c = 0xffffffff;
  for (var i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (var k = 0; k < 8; k++) c = (c >>> 1) ^ (c & 1 ? 0xedb88320 : 0);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  var len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  var t = Buffer.from(type, "ascii");
  var crcBuf = Buffer.concat([t, data]);
  var crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(crcBuf), 0);
  return Buffer.concat([len, t, data, crc]);
}

function createSolidPng(width, height, r, g, b, outPath) {
  var sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  var ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 2; // RGB

  var rowSize = 1 + width * 3;
  var raw = Buffer.alloc(rowSize * height);
  for (var y = 0; y < height; y++) {
    var rowStart = y * rowSize;
    raw[rowStart] = 0;
    for (var x = 0; x < width; x++) {
      var px = rowStart + 1 + x * 3;
      raw[px] = r;
      raw[px + 1] = g;
      raw[px + 2] = b;
    }
  }

  var idat = zlib.deflateSync(raw);
  var png = Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", idat),
    pngChunk("IEND", Buffer.alloc(0))
  ]);
  fs.writeFileSync(outPath, png);
}

fs.mkdirSync(path.join(__dirname, "app"), { recursive: true });
createSolidPng(80, 80, 22, 119, 255, path.join(__dirname, "app/icon.png"));
createSolidPng(130, 130, 22, 119, 255, path.join(__dirname, "app/largeIcon.png"));
console.log("Icons created successfully.");

var qrUrl = "https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js";
var qrDest = path.join(__dirname, "app/qrcode.min.js");
function fail(msg) {
  console.error("ERROR: " + msg);
  try { fs.unlinkSync(qrDest); } catch (e) {}
  process.exit(1);
}

function download(url, redirectsLeft) {
  https.get(url, function (res) {
    if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location && redirectsLeft > 0) {
      res.resume();
      return download(new URL(res.headers.location, url).toString(), redirectsLeft - 1);
    }
    if (res.statusCode !== 200) {
      res.resume();
      return fail("qrcode.min.js download returned HTTP " + res.statusCode);
    }
    var chunks = [];
    res.on("data", function (c) { chunks.push(c); });
    res.on("end", function () {
      var body = Buffer.concat(chunks);
      // Sanity checks: a real qrcode.min.js is several KB and defines QRCode.
      if (body.length < 2000 || body.toString("utf8").indexOf("QRCode") === -1) {
        return fail("downloaded qrcode.min.js looks invalid (" + body.length + " bytes)");
      }
      fs.writeFileSync(qrDest, body);
      console.log("qrcode.min.js downloaded (" + body.length + " bytes).");
    });
  }).on("error", function (err) {
    fail("could not download qrcode.min.js: " + err.message);
  });
}

download(qrUrl, 5);