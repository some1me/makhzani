import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/database_backup.dart';
import '../providers/app_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  String _label(AppProvider app, String ar, String en) =>
      app.locale.languageCode == 'ar' ? ar : en;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(app.text('settings'))),
      body: ListView(
        children: [
          ListTile(
            title: Text(app.text('language')),
            trailing: DropdownButton<String>(
              value: app.locale.languageCode,
              items: [
                DropdownMenuItem(value: 'ar', child: Text(app.text('arabic'))),
                DropdownMenuItem(value: 'en', child: Text(app.text('english'))),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) app.setLanguage(value);
                    },
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(_label(app, 'تصدير نسخة احتياطية', 'Export database backup')),
            subtitle: Text(_label(
              app,
              'إنشاء ملف SQLite ومشاركته لحفظه خارج الجهاز',
              'Create and share a SQLite copy for safekeeping',
            )),
            enabled: !_busy,
            onTap: _exportBackup,
          ),
          ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title: Text(_label(app, 'فحص سلامة قاعدة البيانات', 'Check database integrity')),
            enabled: !_busy,
            onTap: _checkIntegrity,
          ),
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_label(
              app,
              'البيانات محفوظة محلياً باستخدام SQLite. احفظ النسخ الاحتياطية في مكان آمن. الاستعادة من نسخة احتياطية غير متاحة حالياً؛ لا تحذف بيانات التطبيق قبل التأكد من نسختك الاحتياطية.',
              'Data is stored locally in SQLite. Keep exported backups in a safe location. Restore from backup is not available yet; do not delete app data before verifying your backup.',
            )),
          ),
        ],
      ),
    );
  }

  Future<void> _exportBackup() async {
    final app = context.read<AppProvider>();
    setState(() => _busy = true);
    File? file;
    try {
      file = await app.database.createBackupCopy();
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        text: _label(app, 'نسخة احتياطية من قاعدة بيانات مخزني', 'Makhzani database backup'),
      ));
      if (mounted) {
        _message(_label(app, 'تم إنشاء ملف النسخة الاحتياطية', 'Backup file created'));
      }
    } catch (error) {
      if (mounted) _message('${app.text('error')}: $error');
    } finally {
      if (file != null) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          // Temporary-file cleanup is best-effort; the shared copy remains valid.
        }
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkIntegrity() async {
    final app = context.read<AppProvider>();
    setState(() => _busy = true);
    try {
      final results = await app.database.checkIntegrity();
      final healthy = results.length == 1 && results.first.toLowerCase() == 'ok';
      if (mounted) {
        _message(healthy
            ? _label(app, 'قاعدة البيانات سليمة', 'Database integrity check passed')
            : '${_label(app, 'نتيجة الفحص', 'Integrity check')}: ${results.join(', ')}');
      }
    } catch (error) {
      if (mounted) _message('${app.text('error')}: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}
