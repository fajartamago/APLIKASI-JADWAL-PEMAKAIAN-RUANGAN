import 'package:flutter/material.dart';
import '../../core/widgets/empty_state.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifikasi')),
      body: const EmptyState(
        icon: Icons.notifications_none_rounded,
        title: 'Belum ada notifikasi',
      ),
    );
  }
}
