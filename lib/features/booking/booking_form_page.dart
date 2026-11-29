import 'package:flutter/material.dart';

class BookingFormPage extends StatelessWidget {
  const BookingFormPage({
    super.key,
    required this.roomId,
    this.initialStart,
    this.initialEnd,
    this.resubmitBookingId,
  });

  final String roomId;
  final DateTime? initialStart;
  final DateTime? initialEnd;
  final String? resubmitBookingId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajukan Peminjaman')),
      body: Center(child: Text('Form peminjaman ruangan $roomId')),
    );
  }
}
