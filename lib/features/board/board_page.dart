import 'package:flutter/material.dart';

class BoardPage extends StatelessWidget {
  const BoardPage({super.key, this.temaParam, this.modeParam});

  final String? temaParam;
  final String? modeParam;

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('Layar TV Jadwal Ruangan')),
    );
  }
}
