import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LiveAdminDashboard extends StatelessWidget {
  const LiveAdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Live Admin Dashboard")),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('attendance')
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          int totalEmployees = docs.length;
          int presentToday = 0;
          int totalMinutes = 0;

          final today = DateTime.now();
          final todayKey =
              "${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}";

          for (var doc in docs) {
            final data = doc.data() as Map<String, dynamic>;

            if (data['date'] == todayKey) {
              presentToday++;
              totalMinutes += (data['workingMinutes'] ?? 0) as int;
            }
          }

          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _card("Total Records", totalEmployees.toString()),
                _card("Present Today", presentToday.toString()),
                _card("Total Working Minutes", totalMinutes.toString()),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _card(String title, String value) {
    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      child: ListTile(
        title: Text(title),
        trailing: Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
