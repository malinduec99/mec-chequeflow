import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_config.dart';

class UpdateService {
  static const int currentVersionCode = 1;
  static const _channel = MethodChannel('com.mecglobal.chequeflow/updater');

  static String get _versionJsonUrl => AppConfig.edition.toLowerCase() == 'pro'
      ? 'https://mecpos.web.lk/chequeflow_pro_version.json'
      : 'https://mecpos.web.lk/chequeflow_free_version.json';

  static Future<void> checkForUpdate(BuildContext context) async {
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
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF111827),
            title: Text('Update Available (v$remoteVer)'),
            content: Text(notes),
            actions: [
              if (!force)
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Later'),
                ),
              ElevatedButton(
                onPressed: () async {
                  await _channel.invokeMethod('openUrl', {'url': downloadUrl});
                  if (ctx.mounted && !force) Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.black,
                ),
                child: const Text('Download Update'),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      // Silent fail when offline
    }
  }
}
