import 'package:flutter/material.dart';

import 'holidays_page.dart';
import 'master_data_page.dart';
import 'rooms_admin_page.dart';
import 'settings_page.dart';
import 'users_admin_page.dart';

/// Pusat Administrasi Superadmin: Ruangan, Pengguna, Fasilitas & Unit, Hari Libur, Pengaturan.
class AdminHubPage extends StatelessWidget {
  const AdminHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Administrasi'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                icon: Icon(Icons.meeting_room_outlined),
                text: 'Ruangan',
              ),
              Tab(
                icon: Icon(Icons.group_outlined),
                text: 'Pengguna',
              ),
              Tab(
                icon: Icon(Icons.category_outlined),
                text: 'Fasilitas & Unit',
              ),
              Tab(
                icon: Icon(Icons.event_busy_outlined),
                text: 'Hari Libur',
              ),
              Tab(
                icon: Icon(Icons.tune_rounded),
                text: 'Pengaturan',
              ),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            RoomsAdminPage(),
            UsersAdminPage(),
            MasterDataPage(),
            HolidaysPage(),
            SettingsPage(),
          ],
        ),
      ),
    );
  }
}
