import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_tokens.dart';
import '../models/models.dart';
import '../state/auth_provider.dart';
import '../state/sos_provider.dart';
import '../widgets/design_components.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<IncidentModel> _incidents = [];
  bool _loading = true;
  String _search = '';
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthProvider>().apiClient;
    try {
      final list = await api.request('GET', '/incidents') as List<dynamic>;
      if (mounted) {
        setState(() {
          _incidents = list.map((e) => IncidentModel.fromJson(e as Map<String, dynamic>)).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'resolved':
        return AppTokens.success;
      case 'cancelled':
      case 'no_responder':
        return AppTokens.textSecondary;
      default:
        return AppTokens.emergency;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _incidents.where((inc) {
      final matchesSearch = _search.isEmpty ||
          inc.title.toLowerCase().contains(_search.toLowerCase()) ||
          inc.category.toLowerCase().contains(_search.toLowerCase());
      final matchesStatus = _statusFilter == 'all' || inc.status == _statusFilter;
      return matchesSearch && matchesStatus;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Incident History'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTokens.s16, AppTokens.s8, AppTokens.s16, AppTokens.s8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search by category or description...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppTokens.s16, vertical: 4),
            child: Row(
              children: ['all', 'reported', 'dispatching', 'assigned', 'resolved', 'no_responder'].map((s) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 11)),
                    selected: _statusFilter == s,
                    onSelected: (_) => setState(() => _statusFilter = s),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(child: Text('No matching incidents found.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppTokens.s16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppTokens.s12),
                        itemBuilder: (_, idx) {
                          final inc = filtered[idx];
                          return AppCard(
                            onTap: () {
                              context.read<SosProvider>().setActiveIncident(inc);
                              context.push('/tracking');
                            },
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(inc.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${inc.category.toUpperCase()} • ${DateFormat('dd MMM, HH:mm').format(inc.createdAt.toLocal())}',
                                        style: const TextStyle(fontSize: 12, color: AppTokens.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusPill(label: inc.status, color: _statusColor(inc.status)),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
