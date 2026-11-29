import 'package:flutter/material.dart';
import '../../core/widgets/empty_state.dart';

class AdminHubPage extends StatelessWidget {
  const AdminHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Administrasi')),
      body: const EmptyState(
        icon: Icons.admin_panel_settings_outlined,
        title: 'Panel Administrasi',
      ),
    );
  }
}
