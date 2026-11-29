import 'package:flutter/material.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/empty_state.dart';

class CatalogPage extends StatelessWidget {
  const CatalogPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Katalog Ruangan'),
        actions: const [NotificationBellButton()],
      ),
      body: const EmptyState(
        icon: Icons.meeting_room_outlined,
        title: 'Katalog Ruangan',
        subtitle: 'Memuat daftar ruangan Kantor Regional II BKN Surabaya...',
      ),
    );
  }
}
