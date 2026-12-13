import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

void main() {
  runApp(const MyCastApp());
}

class MyCastApp extends StatelessWidget {
  const MyCastApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyCast Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueAccent,
          brightness: Brightness.dark,
        ),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? _tvIp;
  int _tvPort = 8090;
  String _status = 'غير متصل بالتلفزيون';
  String? _selectedFileName;

  HttpServer? _localServer;
  File? _servedFile;
  final int _localPort = 8085;

  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _manualIpController = TextEditingController();

  @override
  void dispose() {
    _localServer?.close(force: true);
    _urlController.dispose();
    _manualIpController.dispose();
    super.dispose();
  }

  Future<String?> _getLocalPhoneIp() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback && addr.address.startsWith('192.168.')) {
          return addr.address;
        }
      }
    }
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
    return null;
  }

  String _guessMimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.mp4')) return 'video/mp4';
    if (lower.endsWith('.mkv')) return 'video/x-matroska';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    return 'application/octet-stream';
  }

  String _guessMediaType(String path) {
    final mime = _guessMimeType(path);
    if (mime.startsWith('image/')) return 'image';
    if (mime.startsWith('audio/')) return 'audio';
    return 'video';
  }

  Future<void> _ensureLocalServerStarted() async {
    if (_localServer != null) return;
    _localServer = await HttpServer.bind(InternetAddress.anyIPv4, _localPort);
    _localServer!.listen((HttpRequest req) async {
      try {
        final file = _servedFile;
        if (file == null || !await file.exists()) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }

        final fileLength = await file.length();
        final mime = _guessMimeType(file.path);
        req.response.headers.set('Access-Control-Allow-Origin', '*');
        req.response.headers.set('Accept-Ranges', 'bytes');
        req.response.headers.set('Content-Type', mime);

        final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
        int start = 0;
        int end = fileLength - 1;

        if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
          final parts = rangeHeader.substring(6).split('-');
          start = int.tryParse(parts[0]) ?? 0;
          if (parts.length > 1 && parts[1].isNotEmpty) {
            end = int.tryParse(parts[1]) ?? (fileLength - 1);
          }
          if (end >= fileLength) end = fileLength - 1;
          req.response.statusCode = HttpStatus.partialContent;
          req.response.headers.set(
            'Content-Range',
            'bytes $start-$end/$fileLength',
          );
        } else {
          req.response.statusCode = HttpStatus.ok;
        }

        req.response.headers.contentLength = end - start + 1;
        if (req.method == 'HEAD') {
          await req.response.close();
          return;
        }

        await req.response.addStream(file.openRead(start, end + 1));
        await req.response.close();
      } catch (_) {
        try {
          await req.response.close();
        } catch (_) {}
      }
    });
  }

  Future<void> _sendToTv(Map<String, dynamic> payload) async {
    if (_tvIp == null) {
      setState(() => _status = 'اعمل Scan لكود التلفزيون الأول!');
      return;
    }
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 5);
      final req = await client.post(_tvIp!, _tvPort, '/cast');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(payload));
      final res = await req.close();
      client.close();
      if (res.statusCode == 200) {
        setState(() => _status = 'تم الإرسال للشاشة بنجاح');
      } else {
        setState(() => _status = 'فشل الاتصال (${res.statusCode})');
      }
    } catch (e) {
      setState(() => _status = 'تعذر الوصول للشاشة: تأكد من الواي فاي');
    }
  }

  Future<void> _openQrScanner() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerPage()),
    );
    if (result == null) return;
    try {
      final data = jsonDecode(result) as Map<String, dynamic>;
      setState(() {
        _tvIp = data['ip'] as String?;
        _tvPort = (data['port'] as num?)?.toInt() ?? 8090;
        _manualIpController.text = _tvIp ?? '';
        _status = 'متصل بالشاشة: $_tvIp:$_tvPort';
      });
    } catch (_) {
      setState(() => _status = 'QR Code غير صالح');
    }
  }

  Future<void> _pickAndCastFile() async {
    if (_tvIp == null) {
      setState(() => _status = 'اعمل Scan لكود الشاشة الأول');
      return;
    }
    final picked = await FilePicker.pickFile();
    if (picked == null || picked.path == null) return;

    final file = File(picked.path!);
    await _ensureLocalServerStarted();
    final phoneIp = await _getLocalPhoneIp();
    if (phoneIp == null) {
      setState(() => _status = 'مش قادر أحدد IP الموبايل على الواي فاي');
      return;
    }

    setState(() {
      _servedFile = file;
      _selectedFileName = picked.name;
      _status = 'جاري البث: ${picked.name}';
    });

    final mediaType = _guessMediaType(file.path);
    final url =
        'http://$phoneIp:$_localPort/media?t=${DateTime.now().millisecondsSinceEpoch}';
    await _sendToTv({'type': mediaType, 'url': url});
  }

  Future<void> _castDirectUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    final type = _guessMediaType(url);
    await _sendToTv({'type': type, 'url': url});
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = _tvIp != null;
    return Scaffold(
      appBar: AppBar(title: const Text('MyCast - البث على LG')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Icon(
                      isConnected ? Icons.tv : Icons.qr_code_scanner,
                      size: 48,
                      color: isConnected ? Colors.greenAccent : Colors.blueAccent,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _status,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _openQrScanner,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Scan QR من شاشة التلفزيون'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _manualIpController,
                            decoration: const InputDecoration(
                              hintText: 'أو اكتب IP الشاشة يدوياً (192.168.1.X)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () {
                            final ip = _manualIpController.text.trim();
                            if (ip.isNotEmpty) {
                              setState(() {
                                _tvIp = ip;
                                _tvPort = 8090;
                                _status = 'متصل بالشاشة: $_tvIp:$_tvPort';
                              });
                            }
                          },
                          child: const Text('اتصال'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: _pickAndCastFile,
              icon: const Icon(Icons.perm_media),
              label: const Text(
                'اختيار فيديو / صورة / صوت من الموبايل وبثه',
                style: TextStyle(fontSize: 16),
              ),
            ),
            if (_selectedFileName != null) ...[
              const SizedBox(height: 8),
              Text(
                'الملف الحالي: $_selectedFileName',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    decoration: const InputDecoration(
                      labelText: 'أو الصق رابط فيديو/صورة مباشر (MP4 / URL)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _castDirectUrl,
                  icon: const Icon(Icons.cast),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'التحكم في العرض:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _sendToTv({'type': 'play'}),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('تشغيل'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _sendToTv({'type': 'pause'}),
                  icon: const Icon(Icons.pause),
                  label: const Text('إيقاف مؤقت'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _sendToTv({'type': 'stop'}),
                  icon: const Icon(Icons.stop),
                  label: const Text('إيقاف'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('وجّه الكاميرا نحو التلفزيون')),
      body: MobileScanner(
        controller: _controller,
        onDetect: (BarcodeCapture capture) {
          if (_handled) return;
          for (final barcode in capture.barcodes) {
            final value = barcode.rawValue;
            if (value != null && value.isNotEmpty) {
              _handled = true;
              Navigator.pop(context, value);
              break;
            }
          }
        },
      ),
    );
  }
}