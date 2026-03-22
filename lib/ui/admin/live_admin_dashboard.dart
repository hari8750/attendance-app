import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LiveAdminDashboard extends StatelessWidget {
  const LiveAdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final today =
        DateTime.now().toIso8601String().substring(0, 10);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Live Admin Dashboard"),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('attendance')
            .where('date', isEqualTo: today)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(
                child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;

          if (docs.isEmpty) {
            return const Center(
                child: Text("No Attendance Today"));
          }

          int activeCount = docs
              .where((doc) =>
                  doc['punchOut'] == null)
              .length;

          return Column(
            children: [
              const SizedBox(height: 20),

              Text(
                "Active Employees: $activeCount",
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),

              const Divider(),

              Expanded(
                child: ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data =
                        docs[index].data()
                            as Map<String, dynamic>;

                    final isActive =
                        data['punchOut'] == null;

                    return ListTile(
                      leading: Icon(
                        isActive
                            ? Icons.circle
                            : Icons.check_circle,
                        color: isActive
                            ? Colors.green
                            : Colors.grey,
                      ),
                      title:
                          Text(data['uid'] ?? 'Unknown'),
                      subtitle:
                          Text(data['date'] ?? ''),
                      trailing: Text(
                        isActive
                            ? "Working"
                            : "Completed",
                        style: TextStyle(
                          color: isActive
                              ? Colors.green
                              : Colors.grey,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

