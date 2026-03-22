import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/branch_service.dart';

class BranchManagementScreen extends StatefulWidget {
  const BranchManagementScreen({super.key});

  @override
  State<BranchManagementScreen> createState() => _BranchManagementScreenState();
}

class _BranchManagementScreenState extends State<BranchManagementScreen> {
  static const List<int> _weekdayOrder = <int>[
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
    DateTime.saturday,
    DateTime.sunday,
  ];

  final TextEditingController _branchIdController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _latController = TextEditingController();
  final TextEditingController _lngController = TextEditingController();
  final TextEditingController _radiusController = TextEditingController();
  final TextEditingController _casualController = TextEditingController(
    text: '12',
  );
  final TextEditingController _sickController = TextEditingController(
    text: '8',
  );

  Set<int> _weeklyOffDays = <int>{DateTime.sunday};
  bool _savingBranch = false;
  bool _assigningBranch = false;
  String? _editingBranchId;
  String? _selectedUserId;
  String _selectedAssignBranchId = BranchService.defaultBranchId;

  @override
  void dispose() {
    _branchIdController.dispose();
    _nameController.dispose();
    _codeController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _radiusController.dispose();
    _casualController.dispose();
    _sickController.dispose();
    super.dispose();
  }

  String _weekdayLabel(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'Mon';
      case DateTime.tuesday:
        return 'Tue';
      case DateTime.wednesday:
        return 'Wed';
      case DateTime.thursday:
        return 'Thu';
      case DateTime.friday:
        return 'Fri';
      case DateTime.saturday:
        return 'Sat';
      case DateTime.sunday:
        return 'Sun';
      default:
        return weekday.toString();
    }
  }

  String _normalizeBranchId(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    if (clean.isEmpty) {
      return BranchService.defaultBranchId;
    }
    return clean;
  }

  double? _tryDouble(String raw) => double.tryParse(raw.trim());
  int? _tryInt(String raw) => int.tryParse(raw.trim());

  void _toggleWeeklyOff(int weekday, bool selected) {
    setState(() {
      if (selected) {
        _weeklyOffDays.add(weekday);
      } else {
        _weeklyOffDays.remove(weekday);
      }

      if (_weeklyOffDays.isEmpty) {
        _weeklyOffDays.add(DateTime.sunday);
      }
    });
  }

  void _populateForEdit(BranchProfile branch) {
    setState(() {
      _editingBranchId = branch.branchId;
      _branchIdController.text = branch.branchId;
      _nameController.text = branch.name;
      _codeController.text = branch.code;
      _latController.text = branch.latitude.toStringAsFixed(6);
      _lngController.text = branch.longitude.toStringAsFixed(6);
      _radiusController.text = branch.radiusInMeters.toStringAsFixed(0);
      _casualController.text = (branch.leaveQuota['CASUAL'] ?? 12).toString();
      _sickController.text = (branch.leaveQuota['SICK'] ?? 8).toString();
      _weeklyOffDays = Set<int>.from(branch.weeklyOffDays);
    });
  }

  void _resetForm() {
    setState(() {
      _editingBranchId = null;
      _branchIdController.clear();
      _nameController.clear();
      _codeController.clear();
      _latController.clear();
      _lngController.clear();
      _radiusController.clear();
      _casualController.text = '12';
      _sickController.text = '8';
      _weeklyOffDays = <int>{DateTime.sunday};
    });
  }

  Future<void> _saveBranch() async {
    final branchId = _normalizeBranchId(
      _branchIdController.text.trim().isNotEmpty
          ? _branchIdController.text
          : _editingBranchId,
    );
    final name = _nameController.text.trim();
    final code = _codeController.text.trim().toUpperCase();
    final lat = _tryDouble(_latController.text);
    final lng = _tryDouble(_lngController.text);
    final radius = _tryDouble(_radiusController.text);
    final casualQuota = _tryInt(_casualController.text);
    final sickQuota = _tryInt(_sickController.text);

    if (name.isEmpty ||
        code.isEmpty ||
        lat == null ||
        lng == null ||
        radius == null ||
        casualQuota == null ||
        sickQuota == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Form fields valid format me bharo.')),
      );
      return;
    }

    setState(() {
      _savingBranch = true;
    });

    try {
      await BranchService.upsertBranch(
        branchId: branchId,
        name: name,
        code: code,
        latitude: lat,
        longitude: lng,
        radiusInMeters: radius,
        weeklyOffDays: _weeklyOffDays,
        casualLeaveQuota: casualQuota,
        sickLeaveQuota: sickQuota,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _editingBranchId = branchId;
        _branchIdController.text = branchId;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Branch save ho gayi.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _savingBranch = false;
        });
      }
    }
  }

  Future<void> _deleteBranch(BranchProfile branch) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Branch'),
          content: Text(
            'Kya aap ${branch.name} (${branch.branchId}) delete karna chahte hain?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    try {
      await BranchService.deleteBranch(branch.branchId);
      if (!mounted) {
        return;
      }

      if (_editingBranchId == branch.branchId) {
        _resetForm();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Branch delete ho gayi.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  String _userLabel(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final name = (data['name'] as String?)?.trim();
    if (name != null && name.isNotEmpty) {
      return name;
    }

    final email = (data['email'] as String?)?.trim();
    if (email != null && email.isNotEmpty) {
      return email;
    }

    return doc.id;
  }

  Future<void> _assignUserBranch() async {
    final userId = _selectedUserId;
    if (userId == null || userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User select karo.')),
      );
      return;
    }

    setState(() {
      _assigningBranch = true;
    });

    try {
      await BranchService.assignUserBranch(
        userId: userId,
        branchId: _selectedAssignBranchId,
      );

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User branch assignment ho gaya.')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _assigningBranch = false;
        });
      }
    }
  }

  Widget _branchFormCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _editingBranchId == null ? 'Create Branch' : 'Edit Branch',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _branchIdController,
              decoration: const InputDecoration(
                labelText: 'Branch ID (e.g. delhi)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Branch Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _codeController,
              decoration: const InputDecoration(
                labelText: 'Branch Code (e.g. DEL)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _latController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Latitude',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _lngController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Longitude',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _radiusController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Geofence Radius (m)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _casualController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Casual Leave Quota',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _sickController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Sick Leave Quota',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Weekly Off Days',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _weekdayOrder.map((day) {
                final selected = _weeklyOffDays.contains(day);
                return FilterChip(
                  label: Text(_weekdayLabel(day)),
                  selected: selected,
                  onSelected: (value) => _toggleWeeklyOff(day, value),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _savingBranch ? null : _saveBranch,
                    icon: const Icon(Icons.save_outlined),
                    label: _savingBranch
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save Branch'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: _resetForm,
                  child: const Text('Clear'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _branchListCard() {
    return StreamBuilder<List<BranchProfile>>(
      stream: BranchService.branchesStream(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final branches = snapshot.data!;
        if (branches.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Branch list empty hai.'),
            ),
          );
        }

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Branches',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: branches.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final branch = branches[index];
                    final isDefault =
                        branch.branchId == BranchService.defaultBranchId;
                    final casual = branch.leaveQuota['CASUAL'] ?? 0;
                    final sick = branch.leaveQuota['SICK'] ?? 0;

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${branch.name} (${branch.code})'),
                      subtitle: Text(
                        'ID: ${branch.branchId} | Geofence: ${branch.radiusInMeters.toStringAsFixed(0)}m | Leave: C$casual / S$sick',
                      ),
                      trailing: Wrap(
                        spacing: 2,
                        children: [
                          IconButton(
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _populateForEdit(branch),
                          ),
                          IconButton(
                            tooltip: isDefault
                                ? 'Default branch delete nahi hota'
                                : 'Delete',
                            icon: Icon(
                              Icons.delete_outline,
                              color: isDefault ? Colors.grey : Colors.red,
                            ),
                            onPressed:
                                isDefault ? null : () => _deleteBranch(branch),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _userAssignmentCard() {
    return StreamBuilder<List<BranchProfile>>(
      stream: BranchService.branchesStream(),
      builder: (context, branchSnapshot) {
        if (!branchSnapshot.hasData) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final branches = branchSnapshot.data!;
        if (branches.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Branch list empty hai.'),
            ),
          );
        }

        final selectedBranch = branches.any(
          (b) => b.branchId == _selectedAssignBranchId,
        )
            ? _selectedAssignBranchId
            : branches.first.branchId;

        if (selectedBranch != _selectedAssignBranchId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            setState(() {
              _selectedAssignBranchId = selectedBranch;
            });
          });
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder: (context, userSnapshot) {
            if (!userSnapshot.hasData) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            }

            final users = userSnapshot.data!.docs.toList();
            users.sort((a, b) {
              return _userLabel(a)
                  .toLowerCase()
                  .compareTo(_userLabel(b).toLowerCase());
            });

            if (users.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Users list empty hai.'),
                ),
              );
            }

            final selectedUser = users.any((u) => u.id == _selectedUserId)
                ? _selectedUserId
                : users.first.id;

            if (selectedUser != _selectedUserId) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) {
                  return;
                }
                setState(() {
                  _selectedUserId = selectedUser;
                });
              });
            }

            final selectedUserIndex = users.indexWhere(
              (u) => u.id == selectedUser,
            );
            final userDoc =
                selectedUserIndex >= 0 ? users[selectedUserIndex] : users.first;
            final userData = userDoc.data();
            final currentBranchName =
                (userData['branchName'] as String?)?.trim().isNotEmpty == true
                    ? (userData['branchName'] as String).trim()
                    : _normalizeBranchId(userData['branchId'] as String?)
                        .toUpperCase();

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Assign User Branch',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text('Current Branch: $currentBranchName'),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedUser,
                      decoration: const InputDecoration(
                        labelText: 'User',
                        border: OutlineInputBorder(),
                      ),
                      items: users
                          .map(
                            (u) => DropdownMenuItem<String>(
                              value: u.id,
                              child: Text(_userLabel(u)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _selectedUserId = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedBranch,
                      decoration: const InputDecoration(
                        labelText: 'Target Branch',
                        border: OutlineInputBorder(),
                      ),
                      items: branches
                          .map(
                            (b) => DropdownMenuItem<String>(
                              value: b.branchId,
                              child: Text('${b.name} (${b.code})'),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _selectedAssignBranchId = value;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _assigningBranch ? null : _assignUserBranch,
                        icon: const Icon(Icons.hub_outlined),
                        label: _assigningBranch
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Assign Branch'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Branch Management'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _branchFormCard(),
          const SizedBox(height: 12),
          _branchListCard(),
          const SizedBox(height: 12),
          _userAssignmentCard(),
        ],
      ),
    );
  }
}
