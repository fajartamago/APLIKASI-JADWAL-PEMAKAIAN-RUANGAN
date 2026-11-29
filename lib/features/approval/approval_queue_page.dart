import 'package:flutter/material.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';

class ApprovalQueuePage extends StatelessWidget {
  const ApprovalQueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Antrean Persetujuan'),
        actions: const [NotificationBellButton()],
      ),
      body: const EmptyState(
        icon: Icons.fact_check_outlined,
        title: 'Antrean Persetujuan',
      ),
    );
  }
}
