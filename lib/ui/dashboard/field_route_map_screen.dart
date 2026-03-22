import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config/office_location.dart';
import '../../services/attendance_service.dart';

class FieldRouteMapScreen extends StatelessWidget {
  final String? attendanceDocId;
  final String title;

  const FieldRouteMapScreen({
    super.key,
    this.attendanceDocId,
    this.title = 'Field Route Proof Map',
  });

  Stream<DocumentSnapshot<Map<String, dynamic>>> _sourceStream() {
    if (attendanceDocId == null || attendanceDocId!.trim().isEmpty) {
      return AttendanceService.todayStream();
    }

    return FirebaseFirestore.instance
        .collection('attendance')
        .doc(attendanceDocId!.trim())
        .snapshots();
  }

  double _toDouble(dynamic value) {
    if (value is num) {
      return value.toDouble();
    }
    return 0;
  }

  List<LatLng> _points(dynamic raw) {
    if (raw is! List) {
      return <LatLng>[];
    }

    final points = <LatLng>[];
    for (final item in raw) {
      if (item is! Map) {
        continue;
      }

      final lat = _toDouble(item['lat']);
      final lng = _toDouble(item['lng']);
      if (lat == 0 && lng == 0) {
        continue;
      }

      points.add(LatLng(lat, lng));
    }
    return points;
  }

  String _dateTime(dynamic value) {
    if (value is! Timestamp) {
      return '-';
    }
    final d = value.toDate();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final h = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$y-$m-$day $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _sourceStream(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!.data();
          if (data == null) {
            return const Center(child: Text('Route data nahi mila.'));
          }

          final points = _points(data['routePoints']);
          final workMode =
              AttendanceService.normalizeWorkMode(data['workMode'] as String?);
          final routeDistance =
              AttendanceService.routeDistanceMeters(data).toStringAsFixed(1);
          final checkpoints = AttendanceService.routeCheckpointCount(data);

          final officeRaw = data['officeLocation'];
          final officeLat = officeRaw is Map
              ? _toDouble(officeRaw['lat'])
              : OfficeLocation.latitude;
          final officeLng = officeRaw is Map
              ? _toDouble(officeRaw['lng'])
              : OfficeLocation.longitude;
          final branchName = (data['branchName'] as String?)?.trim() ?? '';

          final office = LatLng(
            officeLat == 0 ? OfficeLocation.latitude : officeLat,
            officeLng == 0 ? OfficeLocation.longitude : officeLng,
          );
          final center = points.isNotEmpty ? points.last : office;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Employee: ${data['uid'] ?? '-'}'),
                        Text('Date: ${data['date'] ?? '-'}'),
                        if (branchName.isNotEmpty) Text('Branch: $branchName'),
                        Text('Work Mode: $workMode'),
                        Text('Checkpoints: $checkpoints'),
                        Text('Route Distance: $routeDistance m'),
                        Text('Punch In: ${_dateTime(data['punchIn'])}'),
                        Text('Punch Out: ${_dateTime(data['punchOut'])}'),
                        if (workMode != 'FIELD')
                          const Text(
                            'Note: Yeh attendance FIELD mode me nahi hai.',
                            style: TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 13.5,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.attendance_app',
                        ),
                        if (points.length > 1)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: points,
                                color: Colors.blue,
                                strokeWidth: 4,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              width: 38,
                              height: 38,
                              point: office,
                              child: const Icon(
                                Icons.business,
                                color: Colors.red,
                                size: 30,
                              ),
                            ),
                            if (points.isNotEmpty)
                              Marker(
                                width: 38,
                                height: 38,
                                point: points.first,
                                child: const Icon(
                                  Icons.play_circle_fill,
                                  color: Colors.green,
                                  size: 30,
                                ),
                              ),
                            if (points.length > 1)
                              Marker(
                                width: 38,
                                height: 38,
                                point: points.last,
                                child: const Icon(
                                  Icons.flag_circle,
                                  color: Colors.blue,
                                  size: 30,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
