import 'package:flutter/material.dart';

import '../../services/employee_profile_service.dart';

class EmployeeProfileScreen extends StatefulWidget {
  const EmployeeProfileScreen({super.key});

  @override
  State<EmployeeProfileScreen> createState() => _EmployeeProfileScreenState();
}

class _EmployeeProfileScreenState extends State<EmployeeProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _employeeCodeController = TextEditingController();
  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _designationController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  final TextEditingController _emergencyNameController =
      TextEditingController();
  final TextEditingController _emergencyPhoneController =
      TextEditingController();
  final TextEditingController _emergencyRelationController =
      TextEditingController();

  final TextEditingController _bankHolderController = TextEditingController();
  final TextEditingController _bankAccountController = TextEditingController();
  final TextEditingController _bankIfscController = TextEditingController();
  final TextEditingController _upiController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String _email = '-';
  String _role = 'employee';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _employeeCodeController.dispose();
    _departmentController.dispose();
    _designationController.dispose();
    _addressController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    _emergencyRelationController.dispose();
    _bankHolderController.dispose();
    _bankAccountController.dispose();
    _bankIfscController.dispose();
    _upiController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loading = true;
    });

    try {
      final profile = await EmployeeProfileService.fetchMyProfile();

      _nameController.text = profile.name;
      _phoneController.text = profile.phone;
      _employeeCodeController.text = profile.employeeCode;
      _departmentController.text = profile.department;
      _designationController.text = profile.designation;
      _addressController.text = profile.address;
      _emergencyNameController.text = profile.emergencyContactName;
      _emergencyPhoneController.text = profile.emergencyContactPhone;
      _emergencyRelationController.text = profile.emergencyContactRelation;
      _bankHolderController.text = profile.bankAccountHolder;
      _bankAccountController.text = profile.bankAccountNumber;
      _bankIfscController.text = profile.bankIfsc;
      _upiController.text = profile.upiId;

      _email = profile.email.isEmpty ? '-' : profile.email;
      _role = profile.role;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _saveProfile() async {
    setState(() {
      _saving = true;
    });

    try {
      await EmployeeProfileService.upsertMyProfile(
        name: _nameController.text,
        phone: _phoneController.text,
        employeeCode: _employeeCodeController.text,
        department: _departmentController.text,
        designation: _designationController.text,
        address: _addressController.text,
        emergencyContactName: _emergencyNameController.text,
        emergencyContactPhone: _emergencyPhoneController.text,
        emergencyContactRelation: _emergencyRelationController.text,
        bankAccountHolder: _bankHolderController.text,
        bankAccountNumber: _bankAccountController.text,
        bankIfsc: _bankIfscController.text,
        upiId: _upiController.text,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile successfully update ho gaya.')),
      );
      await _loadProfile();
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
          _saving = false;
        });
      }
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Employee Self-Service Profile'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _loadProfile,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Account Info',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text('Email: $_email'),
                          Text('Role: ${_role.toUpperCase()}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Personal Details',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          _field('Full Name *', _nameController),
                          const SizedBox(height: 10),
                          _field(
                            'Phone Number',
                            _phoneController,
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 10),
                          _field('Employee Code', _employeeCodeController),
                          const SizedBox(height: 10),
                          _field('Department', _departmentController),
                          const SizedBox(height: 10),
                          _field('Designation', _designationController),
                          const SizedBox(height: 10),
                          _field('Address', _addressController, maxLines: 2),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Emergency Contact',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          _field('Contact Name', _emergencyNameController),
                          const SizedBox(height: 10),
                          _field(
                            'Contact Phone',
                            _emergencyPhoneController,
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 10),
                          _field('Relation', _emergencyRelationController),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Bank / Payment Details',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          _field('Account Holder Name', _bankHolderController),
                          const SizedBox(height: 10),
                          _field(
                            'Account Number',
                            _bankAccountController,
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 10),
                          _field('IFSC Code', _bankIfscController),
                          const SizedBox(height: 10),
                          _field('UPI ID', _upiController),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _saveProfile,
                      icon: const Icon(Icons.save_outlined),
                      label: _saving
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save Profile'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
