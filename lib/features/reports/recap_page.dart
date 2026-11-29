import 'package:flutter/material.dart';
import '../../core/widgets/empty_state.dart';

class RecapPage extends StatelessWidget {
  const RecapPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rekap Pemakaian')),
      body: const EmptyState(
        icon: Icons.assessment_outlined,
        title: 'Rekap Pemakaian',
      ),
    );
  }
}
