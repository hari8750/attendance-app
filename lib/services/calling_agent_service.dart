class CallingAgentBrief {
  final String script;
  final List<String> checklist;
  final List<String> objectionResponses;
  final List<String> dynamicQuickNotes;

  const CallingAgentBrief({
    required this.script,
    this.checklist = const <String>[],
    this.objectionResponses = const <String>[],
    this.dynamicQuickNotes = const <String>[],
  });
}

class CallingAgentService {
  static const List<String> _defaultChecklist = <String>[
    'Lead name aur number verify karein',
    'Need + blocker 1 line me capture karein',
    'Outcome + next follow-up time save karke close karein',
  ];

  static String _safeUpper(String value, {String fallback = ''}) {
    final clean = value.trim().toUpperCase();
    return clean.isEmpty ? fallback : clean;
  }

  static String _safeObType(String value) {
    final normalized = _safeUpper(value, fallback: 'ALL')
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    if (normalized == 'PRE_OB' ||
        normalized == 'POST_OB' ||
        normalized == 'FOD_TRACKER') {
      return normalized;
    }
    return 'ALL';
  }

  static String _safeStatus(String value) {
    final normalized = _safeUpper(value, fallback: 'NEW')
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    if (normalized == 'INPROGRESS') {
      return 'IN_PROGRESS';
    }
    if (normalized == 'NOANSWER') {
      return 'NO_ANSWER';
    }
    if (normalized == 'FOLLOWUP') {
      return 'FOLLOW_UP';
    }
    if (normalized == 'NOTINTERESTED') {
      return 'NOT_INTERESTED';
    }
    return normalized;
  }

  static String _safePriority(String value) {
    final normalized = _safeUpper(value, fallback: 'MEDIUM');
    if (normalized == 'HIGH' || normalized == 'LOW' || normalized == 'MEDIUM') {
      return normalized;
    }
    return 'MEDIUM';
  }

  static String _safeFirstName(String value) {
    final clean = value.trim();
    if (clean.isEmpty) {
      return 'sir/maam';
    }
    final parts = clean.split(RegExp(r'\s+'));
    return parts.first;
  }

  static String _openingForStatus(String status) {
    switch (status) {
      case 'CALLBACK':
        return 'Aapne callback request ki thi, usi ke follow-up me call kar raha/rahi hoon.';
      case 'FOLLOW_UP':
        return 'Pichli baat ke follow-up me call kar raha/rahi hoon.';
      case 'NO_ANSWER':
        return 'Pichle attempts me connect nahi ho paye the, isliye quick re-connect kar rahe hain.';
      case 'IN_PROGRESS':
      case 'CONNECTED':
        return 'Pichli conversation continue karte hain aur pending point close karte hain.';
      default:
        return 'Aapki enquiry receive hui thi, uske next steps discuss karte hain.';
    }
  }

  static String _goalForObType(String obType) {
    switch (obType) {
      case 'PRE_OB':
        return 'Goal: onboarding ke pending prerequisites clear karke joining slot lock karna.';
      case 'POST_OB':
        return 'Goal: activation ke baad order-start blocker identify karke resolve plan lock karna.';
      case 'FOD_TRACKER':
        return 'Goal: pending orders aur performance gap ke liye actionable recovery plan final karna.';
      default:
        return 'Goal: customer requirement confirm karke clear next action finalize karna.';
    }
  }

  static List<String> _questionsForObType(String obType) {
    switch (obType) {
      case 'PRE_OB':
        return const <String>[
          'Document/KYC side me koi blocker hai?',
          'Preferred city/store ya shift kya rahegi?',
          'Joining ke liye exact date-time kya lock karein?',
        ];
      case 'POST_OB':
        return const <String>[
          'ID active hone ke baad first order start me kya blocker aa raha hai?',
          'App/login/payment/training me se issue kis step par hai?',
          'Aaj order start karne ke liye kaunsi support chahiye?',
        ];
      case 'FOD_TRACKER':
        return const <String>[
          'Pending orders ka primary reason kya hai?',
          'Aaj ka realistic order target kitna rahega?',
          'Store/support escalation me kis help ki zarurat hai?',
        ];
      default:
        return const <String>[
          'Current requirement ya blocker kya hai?',
          'Aapko kis timeline me next step chahiye?',
          'Aaj call ke baad kaun sa action lock karein?',
        ];
    }
  }

  static List<String> _objectionResponsesForObType(String obType) {
    final shared = <String>[
      'Busy ho to 30-second summary dekar callback slot lock kar lete hain.',
      'Not interested se pehle ek final point verify kar leta/leti hoon, phir close kar denge.',
      'Agar profile already joined hai to main status update karke follow-up stop kar deta/deti hoon.',
    ];
    if (obType == 'POST_OB') {
      shared[2] =
          'Agar ID active hai par order start pending hai to blocker capture karke same-day support route karte hain.';
    } else if (obType == 'FOD_TRACKER') {
      shared[2] =
          'Agar orders pending hain to micro-target aur next check-in slot abhi freeze kar dete hain.';
    }
    return shared;
  }

  static List<String> quickNotesForOutcome({
    required String outcome,
    required String obType,
  }) {
    final safeOutcome = _safeStatus(outcome);
    final safeObType = _safeObType(obType);
    if (safeOutcome == 'NO_ANSWER') {
      return const <String>[
        'No answer - ringing only',
        'No answer - switched off',
        'Retry window requested on chat',
      ];
    }
    if (safeOutcome == 'CALLBACK') {
      return const <String>[
        'Callback requested - time confirmed',
        'Callback requested - slot pending',
        'Customer asked for WhatsApp reminder',
      ];
    }
    if (safeOutcome == 'INTERESTED') {
      if (safeObType == 'POST_OB') {
        return const <String>[
          'Interested - order start today',
          'Interested - support needed for first order',
          'Interested - training refresher requested',
        ];
      }
      return const <String>[
        'Interested - wants immediate next step',
        'Interested - documents under process',
        'Interested - follow-up at fixed slot',
      ];
    }
    if (safeOutcome == 'NOT_INTERESTED') {
      return const <String>[
        'Not interested - compensation concern',
        'Not interested - location/shift mismatch',
        'Not interested - joined elsewhere',
      ];
    }
    if (safeOutcome == 'FOLLOW_UP') {
      return const <String>[
        'Follow-up required - pending verification',
        'Follow-up required - shared checklist',
        'Follow-up required - awaiting customer confirmation',
      ];
    }
    return const <String>[
      'Connected - requirement understood',
      'Connected - blocker captured',
      'Connected - next action aligned',
    ];
  }

  static String buildRemarkDraft({
    required String customerName,
    required String outcome,
    required String status,
    required String priority,
    required String obType,
    required String lifecycleStatus,
  }) {
    final safeName = customerName.trim().isEmpty ? 'Customer' : customerName;
    final safeOutcome = _safeStatus(outcome);
    final safeStatus = _safeStatus(status);
    final safePriority = _safePriority(priority);
    final safeObType = _safeObType(obType);
    final lifecycle = lifecycleStatus.trim();

    final header =
        '[$safeOutcome] $safeName | Stage: $safeObType | Priority: $safePriority | Prev: $safeStatus';
    final lifecycleLine = lifecycle.isEmpty ? '' : 'Lifecycle: $lifecycle | ';

    switch (safeOutcome) {
      case 'NO_ANSWER':
        return '$header\n${lifecycleLine}Observation: no response.\nNext retry slot: ____';
      case 'CALLBACK':
        return '$header\n${lifecycleLine}Customer requested callback.\nConfirmed callback time: ____';
      case 'FOLLOW_UP':
        return '$header\n${lifecycleLine}Follow-up required.\nPending point: ____ | Follow-up at: ____';
      case 'INTERESTED':
        return '$header\n${lifecycleLine}Customer interested.\nAction locked: ____ | ETA: ____';
      case 'NOT_INTERESTED':
        return '$header\n${lifecycleLine}Customer not interested.\nReason: ____ | Closure needed: Yes/No';
      default:
        return '$header\n${lifecycleLine}Need captured: ____\nBlocker: ____ | Next action: ____';
    }
  }

  static CallingAgentBrief buildBrief({
    required String greeting,
    required String customerName,
    required String callerName,
    required String modeLabel,
    required String status,
    required String priority,
    required String obType,
    required String lifecycleStatus,
    required String lastOutcome,
  }) {
    final safeStatus = _safeStatus(status);
    final safePriority = _safePriority(priority);
    final safeObType = _safeObType(obType);
    final safeLastOutcome = _safeStatus(lastOutcome);
    final safeName = _safeFirstName(customerName);
    final safeCaller = callerName.trim().isEmpty ? 'Agent' : callerName.trim();
    final lifecycle = lifecycleStatus.trim();
    final priorityLine = safePriority == 'HIGH'
        ? 'Priority note: is lead ko HIGH priority mark kiya gaya hai, clear next step lock karna zaruri hai.'
        : safePriority == 'LOW'
            ? 'Priority note: low urgency hai, lekin action owner aur date clear rakhein.'
            : 'Priority note: medium urgency, next action aur timeline confirm karein.';
    final lifecycleLine =
        lifecycle.isEmpty ? '' : 'Lifecycle context: $lifecycle';

    final lines = <String>[
      '$greeting $safeName ji.',
      'Main $safeCaller Calling CRM team se bol raha/rahi hoon.',
      _openingForStatus(safeStatus),
      _goalForObType(safeObType),
      priorityLine,
      if (lifecycleLine.isNotEmpty) lifecycleLine,
      'Last outcome: $safeLastOutcome',
      'Call Mode: $modeLabel',
      'Quick discovery questions:',
      ..._questionsForObType(safeObType).map((q) => '- $q'),
      'Close line: Main summary save karke WhatsApp/update ke through next step confirm kar deta/deti hoon.',
    ];

    return CallingAgentBrief(
      script: lines.join('\n'),
      checklist: _defaultChecklist,
      objectionResponses: _objectionResponsesForObType(safeObType),
      dynamicQuickNotes: quickNotesForOutcome(
        outcome: safeStatus,
        obType: safeObType,
      ),
    );
  }
}
