import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/auth_provider.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<NotificationModel> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      final list = await api.request('GET', '/notifications') as List<dynamic>;
      if (mounted) {
        setState(() {
          _items = list.map((e) => NotificationModel.fromJson(e as Map<String, dynamic>)).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(String id) async {
    final api = context.read<AuthProvider>().apiClient;
    await api.request('PATCH', '/notifications/$id/read');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Text('No notifications yet.'))
              : ListView.builder(
                  itemCount: _items.length,
                  itemBuilder: (_, idx) {
                    final n = _items[idx];
                    return ListTile(
                      leading: Icon(
                        n.status == 'read' ? Icons.mark_email_read : Icons.notifications_active,
                        color: n.status == 'failed' ? Colors.red : null,
                      ),
                      title: Text(n.title),
                      subtitle: Text('${n.body}\n[${n.channel} • ${n.status}]'),
                      isThreeLine: true,
                      onTap: () => _markRead(n.id),
                    );
                  },
                ),
    );
  }
}
