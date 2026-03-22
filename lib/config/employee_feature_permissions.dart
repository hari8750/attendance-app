class EmployeeFeatureOption {
  final String key;
  final String label;

  const EmployeeFeatureOption({
    required this.key,
    required this.label,
  });
}

class EmployeeFeaturePermissions {
  static const String callingCrm = 'calling_crm';
  static const String aiCallingAgent = 'ai_calling_agent';
  static const String crmCrossEmployeeWork = 'crm_cross_employee_work';
  static const String shiftStatus = 'shift_status';
  static const String correction = 'correction';
  static const String applyLeave = 'apply_leave';
  static const String timesheet = 'timesheet';
  static const String expenses = 'expenses';
  static const String profile = 'profile';
  static const String salaryAdvance = 'salary_advance';
  static const String payslipPdfs = 'payslip_pdfs';
  static const String approvalQueue = 'approval_queue';
  static const String utilization = 'utilization';

  static const List<EmployeeFeatureOption> options = <EmployeeFeatureOption>[
    EmployeeFeatureOption(key: callingCrm, label: 'Calling CRM'),
    EmployeeFeatureOption(
      key: aiCallingAgent,
      label: 'AI Calling Agent',
    ),
    EmployeeFeatureOption(
      key: crmCrossEmployeeWork,
      label: 'CRM Cross Employee Work',
    ),
    EmployeeFeatureOption(key: shiftStatus, label: 'Shift Status'),
    EmployeeFeatureOption(key: correction, label: 'Correction'),
    EmployeeFeatureOption(key: applyLeave, label: 'Apply Leave'),
    EmployeeFeatureOption(key: timesheet, label: 'Timesheet'),
    EmployeeFeatureOption(key: expenses, label: 'Expenses'),
    EmployeeFeatureOption(key: profile, label: 'Profile'),
    EmployeeFeatureOption(key: salaryAdvance, label: 'Salary Advance'),
    EmployeeFeatureOption(key: payslipPdfs, label: 'Payslip PDFs'),
    EmployeeFeatureOption(key: approvalQueue, label: 'Approval Queue'),
    EmployeeFeatureOption(key: utilization, label: 'Utilization'),
  ];

  static Map<String, bool> defaults() {
    final defaults = <String, bool>{
      for (final option in options) option.key: true,
    };
    defaults[crmCrossEmployeeWork] = false;
    return defaults;
  }

  static Map<String, bool> mergeWithDefaults(dynamic raw) {
    final merged = defaults();
    if (raw is! Map) {
      return merged;
    }

    raw.forEach((dynamic key, dynamic value) {
      if (key is! String) {
        return;
      }
      if (value is bool) {
        merged[key] = value;
      }
    });
    return merged;
  }
}
