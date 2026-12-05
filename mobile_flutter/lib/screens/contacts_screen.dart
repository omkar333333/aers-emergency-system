import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/auth_provider.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<EmergencyContactModel> _contacts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      final list = await api.request('GET', '/users/me/contacts') as List<dynamic>;
      if (mounted) {
        setState(() {
          _contacts = list.map((e) => EmergencyContactModel.fromJson(e as Map<String, dynamic>)).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addContactDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final relCtrl = TextEditingController(text: 'Family');
    String? dialogError;
    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Emergency Contact'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 8),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone (+91...)'),
              ),
              const SizedBox(height: 8),
              TextField(controller: relCtrl, decoration: const InputDecoration(labelText: 'Relationship')),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final api = context.read<AuthProvider>().apiClient;
                try {
                  await api.request('POST', '/users/me/contacts', body: {
                    'name': nameCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim(),
                    'relationship_label': relCtrl.text.trim(),
                    'priority': _contacts.length + 1,
                    'notify_on_sos': true,
                  });
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  _load();
                } catch (e) {
                  setDialogState(() => dialogError = e.toString());
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
    relCtrl.dispose();
  }

  Future<void> _delete(String id) async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      await api.request('DELETE', '/users/me/contacts/$id');
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency Contacts')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addContactDialog,
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _contacts.isEmpty
              ? const Center(child: Text('No emergency contacts added yet.'))
              : ListView.builder(
                  itemCount: _contacts.length,
                  itemBuilder: (_, idx) {
                    final c = _contacts[idx];
                    return ListTile(
                      leading: CircleAvatar(child: Text('${c.priority}')),
                      title: Text(c.name),
                      subtitle: Text('${c.phone} • ${c.relationshipLabel}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(c.id),
                      ),
                    );
                  },
                ),
    );
  }
}
