import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_config.dart';

class UpdateService {
  static const int currentVersionCode = 4;
  static const _channel = MethodChannel('com.mecglobal.chequeflow/updater');
  static bool _checkedThisLaunch = false;

  static String get _versionJsonUrl => AppConfig.edition.toLowerCase() == 'pro'
      ? 'https://mecpos.web.lk/chequeflow_pro_version.json'
      : 'https://mecpos.web.lk/chequeflow_free_version.json';

  static Future<void> checkForUpdate(BuildContext context, {bool forceCheck = false}) async {
    if (_checkedThisLaunch && !forceCheck) return;
    _checkedThisLaunch = true;

    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(Uri.parse(_versionJsonUrl));
      final res = await req.close();
      if (res.statusCode != 200) return;

      final body = await res.transform(utf8.decoder).join();
      final data = jsonDecode(body) as Map<String, dynamic>;
      final remoteCode = (data['versionCode'] ?? data['version_code'] ?? 1) as int;
      final remoteVer = (data['version'] ?? '1.0.0').toString();
      final downloadUrl = (data['apkUrl'] ?? data['downloadUrl'] ?? '').toString();
      final notes = (data['releaseNotes'] ?? 'New improvements and bug fixes.').toString();
      final force = data['forceUpdate'] == true;

      if (remoteCode > currentVersionCode && downloadUrl.isNotEmpty && context.mounted) {
        await showDialog(
          context: context,
          barrierDismissible: !force,
          builder: (ctx) => _UpdateDialog(
            version: remoteVer,
            notes: notes,
            downloadUrl: downloadUrl,
            force: force,
          ),
        );
      }
    } catch (_) {
      // Silent fail when offline
    }
  }
}

class _UpdateDialog extends StatefulWidget {
  final String version;
  final String notes;
  final String downloadUrl;
  final bool force;

  const _UpdateDialog({
    required this.version,
    required this.notes,
    required this.downloadUrl,
    required this.force,
  });

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  int _progress = 0;
  double _downloadedMb = 0;
  double _totalMb = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    UpdateService._channel.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'onProgress') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final dl = ((args['downloaded'] ?? 0) as num).toDouble() / (1024 * 1024);
        final tot = ((args['total'] ?? 0) as num).toDouble() / (1024 * 1024);
        setState(() {
          _progress = (args['progress'] ?? 0) as int;
          _downloadedMb = dl;
          _totalMb = tot > 0 ? tot : 0;
        });
      } else if (call.method == 'onError') {
        setState(() {
          _downloading = false;
          _error = call.arguments?.toString() ?? 'Download failed';
        });
      }
    });
  }

  Future<void> _startInAppDownload() async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });
    await UpdateService._channel.invokeMethod('downloadAndInstallApk', {
      'url': widget.downloadUrl,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF111827),
      title: Text('Update Available (v${widget.version})'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.notes, style: const TextStyle(fontSize: 13, color: Colors.white70)),
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _progress > 0 ? _progress / 100.0 : null,
              backgroundColor: Colors.white12,
              color: const Color(0xFF10B981),
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 8),
            Text(
              _totalMb > 0
                  ? 'Downloading... $_progress% (${_downloadedMb.toStringAsFixed(1)} / ${_totalMb.toStringAsFixed(1)} MB)'
                  : 'Downloading... ${_downloadedMb.toStringAsFixed(1)} MB',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF6EE7B7)),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: Color(0xFFFDA4AF), fontSize: 12)),
          ],
        ],
      ),
      actions: [
        if (!widget.force && !_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
        if (!_downloading)
          ElevatedButton.icon(
            onPressed: _startInAppDownload,
            icon: const Icon(Icons.bolt, size: 18),
            label: const Text('Fast Update Now'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.black,
            ),
          ),
      ],
    );
  }
}
