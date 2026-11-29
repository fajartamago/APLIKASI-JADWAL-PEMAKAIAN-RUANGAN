import 'package:flutter/material.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';

class MyBookingsPage extends StatelessWidget {
  const MyBookingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Permohonan Saya'),
        actions: const [NotificationBellButton()],
      ),
      body: const EmptyState(
        icon: Icons.event_note_outlined,
        title: 'Permohonan Saya',
      ),
    );
  }
}
