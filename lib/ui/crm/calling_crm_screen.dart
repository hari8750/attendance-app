import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;

import 'package:call_log/call_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/employee_feature_permissions.dart';
import '../../services/calling_agent_service.dart';
import '../../services/calling_crm_service.dart';
import '../../services/crm_project_config_service.dart';
import '../../services/download_csv.dart';
import '../../services/interakt_whatsapp_service.dart';
import '../../services/smartflo_ai_agent_service.dart';
import '../../services/smartflo_click_to_call_service.dart';
import '../admin/crm_project_config_screen.dart';

class _BulkCsvParseResult {
  final List<Map<String, dynamic>> leads;
  final List<String> notices;

  const _BulkCsvParseResult({required this.leads, required this.notices});
}

class _AutoDialLead {
  final String leadId;
  final String customerName;
  final String phone;
  final Map<String, dynamic> leadContext;

  const _AutoDialLead({
    required this.leadId,
    required this.customerName,
    required this.phone,
    this.leadContext = const <String, dynamic>{},
  });
}

class _CallFlowResult {
  final bool dialed;
  final bool remarkSaved;

  const _CallFlowResult({required this.dialed, required this.remarkSaved});
}

class _SmartfloCallEnrichment {
  final String callId;
  final int durationSec;
  final String recordingUrl;
  final String recordingFileName;

  const _SmartfloCallEnrichment({
    this.callId = '',
    this.durationSec = 0,
    this.recordingUrl = '',
    this.recordingFileName = '',
  });

  bool get hasUsefulData =>
      callId.trim().isNotEmpty ||
      durationSec > 0 ||
      recordingUrl.trim().isNotEmpty;
}

class _LeadDocCache<T> {
  final String fingerprint;
  final T value;

  const _LeadDocCache({required this.fingerprint, required this.value});
}

class _DuplicateLeadCleanupPlan {
  final List<String> leadIdsToDelete;
  final int duplicateBuckets;

  const _DuplicateLeadCleanupPlan({
    this.leadIdsToDelete = const <String>[],
    this.duplicateBuckets = 0,
  });

  bool get hasDuplicates => leadIdsToDelete.isNotEmpty;
}

class _BulkUploadProgressState {
  final int processedRows;
  final int totalRows;

  const _BulkUploadProgressState({
    this.processedRows = 0,
    this.totalRows = 0,
  });

  double get progress {
    if (totalRows <= 0) {
      return 0;
    }
    final ratio = processedRows / totalRows;
    if (ratio.isNaN || ratio.isInfinite) {
      return 0;
    }
    return ratio.clamp(0, 1).toDouble();
  }

  int get percent => (progress * 100).round();
}

class _CrmDataOwnerFilterOption {
  final String uid;
  final String label;

  const _CrmDataOwnerFilterOption({required this.uid, required this.label});
}

class _MobileLeadSyncMeta {
  final bool complete;
  final int totalCount;
  final int lastLoadedCount;
  final DateTime? lastCompletedAt;

  const _MobileLeadSyncMeta({
    this.complete = false,
    this.totalCount = 0,
    this.lastLoadedCount = 0,
    this.lastCompletedAt,
  });
}

class _MobileLeadResumeState {
  final bool armed;
  final String ownerUid;
  final String statusFilter;
  final String assignmentCategoryFilter;
  final String obTypeFilter;
  final String postObRemarkFilter;
  final String searchQuery;

  const _MobileLeadResumeState({
    this.armed = false,
    this.ownerUid = '',
    this.statusFilter = 'ALL',
    this.assignmentCategoryFilter = 'ALL',
    this.obTypeFilter = 'ALL',
    this.postObRemarkFilter = 'ALL',
    this.searchQuery = '',
  });
}

class _LeadFinderComputedData {
  final int preObCount;
  final int preObZeptoCount;
  final int postObCount;
  final int trackerCount;
  final int unassignedLeadsCount;
  final int importantLeadsCount;
  final int preObAssignedCount;
  final int preObUnassignedCount;
  final int postObAssignedCount;
  final int postObUnassignedCount;
  final List<String> onboardingDateOptions;
  final List<String> firstOrderDateOptions;
  final List<String> creatorOptions;
  final List<String> lifecycleOptions;
  final List<String> g200OrderDateOptions;
  final List<String> lifetimeOrdersOptions;
  final List<String> preObIdOptions;
  final List<String> preObLeadExpireDateOptions;
  final List<String> preObNameOptions;
  final List<String> preObCityOptions;
  final List<String> preObStoreOptions;
  final List<String> preObCallingPriorityOptions;
  final List<String> preObUpfrontAmountOptions;
  final List<String> preObHealthyStoreOptions;
  final List<String> preObPanDetailsOptions;
  final List<String> preObChatClosedOptions;
  final List<String> preObReadOptions;
  final List<String> preObNtrestedOptions;
  final List<String> preObNotIntrestedOptions;
  final List<String> preObObDoneOptions;

  const _LeadFinderComputedData({
    this.preObCount = 0,
    this.preObZeptoCount = 0,
    this.postObCount = 0,
    this.trackerCount = 0,
    this.unassignedLeadsCount = 0,
    this.importantLeadsCount = 0,
    this.preObAssignedCount = 0,
    this.preObUnassignedCount = 0,
    this.postObAssignedCount = 0,
    this.postObUnassignedCount = 0,
    this.onboardingDateOptions = const <String>[],
    this.firstOrderDateOptions = const <String>[],
    this.creatorOptions = const <String>[],
    this.lifecycleOptions = const <String>[],
    this.g200OrderDateOptions = const <String>[],
    this.lifetimeOrdersOptions = const <String>[],
    this.preObIdOptions = const <String>[],
    this.preObLeadExpireDateOptions = const <String>[],
    this.preObNameOptions = const <String>[],
    this.preObCityOptions = const <String>[],
    this.preObStoreOptions = const <String>[],
    this.preObCallingPriorityOptions = const <String>[],
    this.preObUpfrontAmountOptions = const <String>[],
    this.preObHealthyStoreOptions = const <String>[],
    this.preObPanDetailsOptions = const <String>[],
    this.preObChatClosedOptions = const <String>[],
    this.preObReadOptions = const <String>[],
    this.preObNtrestedOptions = const <String>[],
    this.preObNotIntrestedOptions = const <String>[],
    this.preObObDoneOptions = const <String>[],
  });
}

class _LeadSummarySnapshot {
  final Map<String, int> statusCounts;
  final int fresh;
  final int dueFollowUps;
  final int connected;
  final int interestedCount;

  const _LeadSummarySnapshot({
    this.statusCounts = const <String, int>{},
    this.fresh = 0,
    this.dueFollowUps = 0,
    this.connected = 0,
    this.interestedCount = 0,
  });
}

class CallingCrmScreen extends StatefulWidget {
  const CallingCrmScreen({super.key});

  @override
  State<CallingCrmScreen> createState() => _CallingCrmScreenState();
}

class _CallingCrmScreenState extends State<CallingCrmScreen> {
  static const String _crmBuildTag = 'v2026-03-07-important-leads-highlight';
  static const String _allDataOwnerFilterUid = '__ALL_AGENT_DATA__';
  static const Duration _crmActionTimeout = Duration(seconds: 45);
  static const int _mobileCardInitialLimit = 30;
  static const int _desktopCardInitialLimit = 60;
  static const List<int> _cardRowsPerPageOptions = <int>[30, 60, 120, 240];
  static const int _mobileLeadsFirstPageSize = 120;
  static const int _mobileLeadsNextPageSize = 260;
  static const int _mobileLeadsUiBatchPages = 1;
  static const int _webLeadStreamInitialLimit = 800;
  static const Duration _webDeferredCountsCacheTtl = Duration(seconds: 25);
  static const int _webLeadCacheMaxDocs = 900;
  static const int _webLeadCacheHardLimit = 1200;
  static const String _defaultInteraktPreObTemplateName =
      'call_not_received_riminder';
  static const String _defaultPostObGoogleSheetUrl =
      'https://docs.google.com/spreadsheets/d/10-Uj8SazaED9Y3rDVzYSIrrIC9CtpDiHLS7oHetFNq0/edit?gid=0#gid=0';
  static const String _postObUploadHeaderCsv =
      'lead_date,user_id,creator,source,driver_id,driver_phone_number,name,runnr_city,blinkit_store_name,onboarding_date,onboarding_time,lifecycle_status,qc_status,qc_rejection_reason,bgv_status,bgv_completed_date,offline_verification_date,first_order_date,last_order_date,a_20_order_date,b_40_order_date,c_60_order_date,d_100_order_date,e_120_order_date,f_150_order_date,g_200_order_date,lifetime_orders';
  static const String _postObUploadSampleCsv = '$_postObUploadHeaderCsv\n'
      '2026-03-02,u001,admin,sheet,DR001,9876543210,Ravi Kumar,Delhi,Store A,2026-02-20,10:00,ACTIVE,PASS,-,CLEAR,2026-02-22,2026-02-21,2026-02-24,2026-03-01,2026-02-25,2026-02-26,2026-02-27,2026-02-28,2026-03-01,2026-03-02,2026-03-03,45';
  static const String _preObUploadHeaderCsv =
      'driver_phone_number,id,lead_expire_date,reffer_code,name,city_name,store_selected,calling_priority,upfront_amount,healthy_store,pan_details_belong_to_someone_else,chat_closed,read,ntrested,not_intrested,ob_done';
  static const String _preObUploadSampleCsv = '$_preObUploadHeaderCsv\n'
      '9876543210,PRE001,2026-03-31,REF-770427,Ravi Kumar,Delhi,Store A,MEDIUM,1000,YES,NO,NO,YES,YES,NO,NO';
  static const String _preObZeptoUploadHeaderCsv =
      'phone_number_pre_ob_zepto,current_status,lead_upload_date,days_remaining_for_submission,city_pre_ob_zepto,store_name_pre_ob_zepto,uploaded_vendor_ph_no_pre_ob_zepto';
  static const String _preObZeptoUploadSampleCsv =
      '$_preObZeptoUploadHeaderCsv\n'
      '9876543210,NEW,2026-03-10,5,Delhi,Dwarka Store,9898989898';
  static const List<String> _statusFilters = <String>[
    'ALL',
    'NEW',
    'IN_PROGRESS',
    'CONNECTED',
    'NO_ANSWER',
    'CALL_NOT_CONNECTED',
    'CALLBACK',
    'FOLLOW_UP',
    'INTERESTED',
    'NOT_INTERESTED',
  ];

  static const List<String> _priorityOptions = <String>[
    'LOW',
    'MEDIUM',
    'HIGH',
  ];

  static const List<String> _outcomeOptions = <String>[
    'CONNECTED',
    'NO_ANSWER',
    'CALL_NOT_CONNECTED',
    'CALLBACK',
    'FOLLOW_UP',
    'INTERESTED',
    'NOT_INTERESTED',
  ];

  static const List<String> _remarkQuickNotes = <String>[
    'Document already exist',
    'Driver already present for BLINKIT',
    'Driver already present for ZOMATO',
    'Interested',
    'Not interested',
  ];

  static const List<String> _defaultWhatsAppTemplates = <String>[
    'Hi AP ORDER START KARNE WALE THE ABHI TAK KIA NHI KAB KAROGE JOINING ...?',
    'GOOD EVENING ABHI TAK APNE ORDER START NHI KIA HAI KAB KAROGE JOINING AP VACANCY CLOSE HONE WALI H ..',
    'Good afternoon apne kl order start nhi kia ????',
    'Hi BLINKIT PARTNER APKI ID ACTIVE HO GAYE HAI AP KAB START KAROGE ORDER ..?',
    'Hi',
    'Hi sir aapki blinkit id active hain kaam kab se start kr rhe ho aapne abhi tak order complete kiya ya nhi ?',
    'HI APKI ID ACTIVATE HAI ABHI TAK ORDER KIYU NHI START KIA KAB KAROGE ORDER START',
    'HELLO APNE ABHI TAK ORDER START NHI KIA APKE STORE PAR VACANCY CLOSE HONE WALI HAI AJ HI ORDER START KIJIYE ..',
    'Hi sir aapne kaam kyu nhi start kiya hai interested ho ya nhi aap ?',
    'HELLO APKI BAHOT DIN SE ID ACTIVATE HAI ORDER KIYU NHI START KAR RAHE HO AP ?????? KAB KAREOGE ORDER START',
  ];

  static const List<String> _obTypeFilters = <String>[
    'ALL',
    'PRE_OB',
    'PRE_OB_ZEPTO',
    'POST_OB',
    'FOD_TRACKER',
  ];
  static const List<String> _assignmentCategoryFilters = <String>[
    'ALL',
    'UNASSIGNED',
    'IMPORTANT',
    'PRE_OB_ASSIGNED',
    'POST_OB_ASSIGNED',
    'PRE_OB_UNASSIGNED',
    'POST_OB_UNASSIGNED',
  ];
  static const List<int> _excelRowsPerPageOptions = <int>[50, 100, 200, 500];

  static const List<String> _postObFields = <String>[
    'lead_date',
    'user_id',
    'creator',
    'source',
    'driver_id',
    'driver_phone_number',
    'name',
    'runnr_city',
    'blinkit_store_name',
    'onboarding_date',
    'onboarding_time',
    'lifecycle_status',
    'qc_status',
    'qc_rejection_reason',
    'bgv_status',
    'bgv_completed_date',
    'offline_verification_date',
    'first_order_date',
    'last_order_date',
    'a_20_order_date',
    'b_40_order_date',
    'c_60_order_date',
    'd_100_order_date',
    'e_120_order_date',
    'f_150_order_date',
    'g_200_order_date',
    'lifetime_orders',
    'send_message',
    'type_message',
    'remark',
    'date',
    'follow_up_date',
    'ob_days',
  ];

  static const List<String> _postObInlineSequence = <String>[
    'lead_date',
    'user_id',
    'creator',
    'source',
    'driver_phone_number',
    'driver_id',
    'name',
    'runnr_city',
    'onboarding_date',
    'onboarding_time',
    'blinkit_store_name',
    'lifecycle_status',
    'qc_status',
    'qc_rejection_reason',
    'bgv_status',
    'bgv_completed_date',
    'offline_verification_date',
    'first_order_date',
    'last_order_date',
    'a_20_order_date',
    'b_40_order_date',
    'c_60_order_date',
    'd_100_order_date',
    'e_120_order_date',
    'f_150_order_date',
    'g_200_order_date',
    'lifetime_orders',
  ];

  static const List<String> _preObFields = <String>[
    'intersted',
    'id',
    'lead_expire_date',
    'reffer_code',
    'send_message',
    'type_message',
    'remark',
    'date',
    'follow_up_date',
    'name',
    'city_name',
    'store_selected',
    'calling_priority',
    'upfront_amount',
    'healthy_store',
    'pan_details_belong_to_someone_else',
    'chat_closed',
    'read',
    'ntrested',
    'not_intrested',
    'ob_done',
  ];
  static const List<String> _preObInlineSequence = <String>[
    'name',
    'city_name',
    'store_selected',
    'calling_priority',
    'upfront_amount',
    'lead_expire_date',
    'reffer_code',
    'date',
    'follow_up_date',
    'remark',
    'intersted',
    'ntrested',
    'not_intrested',
    'ob_done',
    'id',
  ];
  static const List<String> _preObZeptoFields = <String>[
    'phone_number_pre_ob_zepto',
    'current_status',
    'lead_upload_date',
    'days_remaining_for_submission',
    'city_pre_ob_zepto',
    'store_name_pre_ob_zepto',
    'uploaded_vendor_ph_no_pre_ob_zepto',
    'send_message',
    'type_message',
    'remark',
    'date',
    'follow_up_date',
  ];
  static const List<String> _preObZeptoInlineSequence = <String>[
    'phone_number_pre_ob_zepto',
    'uploaded_vendor_ph_no_pre_ob_zepto',
    'current_status',
    'lead_upload_date',
    'days_remaining_for_submission',
    'city_pre_ob_zepto',
    'store_name_pre_ob_zepto',
    'date',
    'follow_up_date',
    'remark',
  ];

  static const Set<String> _preObMarkerFields = <String>{
    'intersted',
    'id',
    'lead_expire_date',
    'store_selected',
    'not_intrested',
    'ob_done',
    'city_name',
  };
  static const Set<String> _preObZeptoMarkerFields = <String>{
    'phone_number_pre_ob_zepto',
    'current_status',
    'lead_upload_date',
    'days_remaining_for_submission',
    'city_pre_ob_zepto',
    'store_name_pre_ob_zepto',
    'uploaded_vendor_ph_no_pre_ob_zepto',
  };
  static const Set<String> _postObMarkerFields = <String>{
    'driver_phone_number',
    'onboarding_date',
    'blinkit_store_name',
    'lifecycle_status',
    'first_order_date',
    'lifetime_orders',
  };
  static const Set<String> _fodTrackerMarkerFields = <String>{
    'performance_status',
    'expected_orders_till_today',
    'pending_orders',
    'fod_order_tracker',
    'runnr_city',
  };

  static const List<String> _fodTrackerFields = <String>[
    'number',
    'performance_status',
    'expected_orders_till_today',
    'pending_days',
    'pending_orders',
    'lifetime_orders',
    'name',
    'runnr_city',
    'blinkit_store_name',
    'onboarding_date',
    'last_order_date',
    'total_days',
    'fe_id',
    'lifecycle_status',
    'qc_rejection_reason',
    'fod_order_tracker',
  ];
  static const List<String> _fodTrackerInlineSequence = <String>[
    'name',
    'runnr_city',
    'blinkit_store_name',
    'onboarding_date',
    'last_order_date',
    'performance_status',
    'expected_orders_till_today',
    'pending_days',
    'pending_orders',
    'lifetime_orders',
    'total_days',
    'fe_id',
    'lifecycle_status',
    'qc_rejection_reason',
    'fod_order_tracker',
  ];

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _loadingContext = true;
  bool _saving = false;
  final Set<String> _savingRemarkLeadIds = <String>{};
  final Set<String> _savingImportantLeadIds = <String>{};
  String _uid = '';
  String _role = 'employee';
  String _name = 'Agent';
  bool _canManageAll = false;
  bool _canWorkCrossEmployeeLeads = false;
  bool _crmCrossEmployeeWorkAll = true;
  Set<String> _crmCrossEmployeeWorkEmployeeIds = <String>{};
  String _sharedDataOwnerFilterUid = '';
  String _activeSharedDataOwnerUid = '';
  String _employeePhone = '';
  bool _smartfloEnabled = true;
  String _smartfloAgentNumber = '';
  String _smartfloCallerId = '';
  String _smartfloAuthToken = '';
  String _smartfloAuthHeaderName = 'Authorization';
  String _smartfloLoginEmail = '';
  String _smartfloLoginPassword = '';
  String _smartfloAuthLoginUrl = '';
  Map<String, String> _smartfloExtraHeaders = <String, String>{};
  Map<String, dynamic> _smartfloExtraPayload = <String, dynamic>{};
  bool _smartfloAiPhase1Enabled = false;
  String _smartfloAiPhase1StartUrl = '';
  String _smartfloAiPhase1ApiKey = '';
  String _smartfloAiPhase1VoiceId = '';
  String _smartfloAiPhase1VoiceName = '';
  String _smartfloAiPhase1Language = '';
  String _smartfloAiPhase1TtsProvider = '';
  String _interaktApiKey = '';
  String _interaktPreObTemplateName = _defaultInteraktPreObTemplateName;
  String _interaktTemplateLanguageCode = 'en';
  String _interaktApiEndpoint = InteraktWhatsAppService.defaultMessageApiUrl;
  String _callingAgentScriptTemplate = '';
  Map<String, String> _callingAgentProjectScripts = <String, String>{};
  Map<String, bool> _callingAgentProjectScriptEnabled = <String, bool>{};
  bool _smartfloAuthLoading = false;
  bool _smartfloRecordsLoading = false;
  bool _smartfloLiveCallsLoading = false;
  bool _smartfloRecordingsLoading = false;
  bool _smartfloHangupLoading = false;
  bool _showExcelView = false;
  String _statusFilter = 'ALL';
  String _obTypeFilter = 'ALL';
  String _assignmentCategoryFilter = 'ALL';
  String _postObRemarkFilter = 'ALL';
  String _obAccessType = 'ALL';
  String _crmProjectFilter = 'BLINKIT';
  String _activeProjectChipId = '';
  List<CrmProjectConfig> _crmProjects = <CrmProjectConfig>[];
  int _excelPage = 0;
  int _excelRowsPerPage = 100;
  int _cardPage = 0;
  int _cardRowsPerPage = 60;
  int _webLeadStreamLimit = _webLeadStreamInitialLimit;
  bool _webLazyLoadEnabled = kIsWeb;
  bool _webLeadQueryArmed = !kIsWeb;
  bool _webTotalLeadCountLoading = false;
  int _webTotalLeadCount = 0;
  bool _webFilterCountsLoading = false;
  int _webFilterCountsRequestId = 0;
  Map<String, int> _webStatusCounts = <String, int>{};
  Map<String, int> _webObTypeCounts = <String, int>{};
  Map<String, int> _webAssignmentCounts = <String, int>{};
  Map<String, int> _webProjectCounts = <String, int>{};
  Map<String, int> _webProjectChipCounts = <String, int>{};
  _LeadFinderComputedData _webDeferredFinderData =
      const _LeadFinderComputedData();
  String _webDeferredCountsCacheScopeKey = '';
  DateTime? _webDeferredCountsCachedAt;
  int _webDeferredCountsCachedTotal = 0;
  Map<String, int> _webDeferredCountsCachedStatus = <String, int>{};
  Map<String, int> _webDeferredCountsCachedObType = <String, int>{};
  Map<String, int> _webDeferredCountsCachedAssignment = <String, int>{};
  Map<String, int> _webDeferredCountsCachedProject = <String, int>{};
  Map<String, int> _webDeferredCountsCachedProjectChip = <String, int>{};
  _LeadFinderComputedData _webDeferredCountsCachedFinderData =
      const _LeadFinderComputedData();
  bool _sharedOwnerCountsLoading = false;
  int _sharedOwnerCountsRequestId = 0;
  Map<String, int> _sharedOwnerLeadCounts = <String, int>{};
  bool _webPagedLeadMode = false;
  bool _webPagedLeadLoading = false;
  String _webPagedLeadError = '';
  int _webPagedLeadLoadedCount = 0;
  int _webPagedLeadRequestId = 0;
  QueryDocumentSnapshot<Map<String, dynamic>>? _webPagedLeadCursor;
  bool _webPagedLeadHasMore = true;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _webPagedLeadDocs =
      <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  final Set<String> _webPagedLeadDocIds = <String>{};
  bool _mobilePagedLeadInitialLoading = false;
  bool _mobilePagedLeadLoadingMore = false;
  bool _mobilePagedLeadCountingTotal = false;
  bool _mobilePagedLeadUsingStoredData = false;
  String _mobilePagedLeadError = '';
  int _mobilePagedLeadEstimatedTotal = 0;
  DateTime? _mobilePagedLeadLastCompletedAt;
  int _mobilePagedLeadRequestId = 0;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _mobilePagedLeadDocs =
      <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  final Set<String> _mobilePagedLeadDocIds = <String>{};
  bool _mobileLeadQueryArmed = false;
  Set<String> _onboardingDateSelections = <String>{};
  Set<String> _firstOrderDateSelections = <String>{};
  Set<String> _creatorSelections = <String>{};
  Set<String> _lifecycleStatusSelections = <String>{};
  Set<String> _g200OrderDateSelections = <String>{};
  Set<String> _lifetimeOrdersSelections = <String>{};
  Set<String> _preObIdSelections = <String>{};
  Set<String> _preObLeadExpireDateSelections = <String>{};
  Set<String> _preObNameSelections = <String>{};
  Set<String> _preObCitySelections = <String>{};
  Set<String> _preObStoreSelections = <String>{};
  Set<String> _preObCallingPrioritySelections = <String>{};
  Set<String> _preObUpfrontAmountSelections = <String>{};
  Set<String> _preObHealthyStoreSelections = <String>{};
  Set<String> _preObPanDetailsSelections = <String>{};
  Set<String> _preObChatClosedSelections = <String>{};
  Set<String> _preObReadSelections = <String>{};
  Set<String> _preObNtrestedSelections = <String>{};
  Set<String> _preObNotIntrestedSelections = <String>{};
  Set<String> _preObObDoneSelections = <String>{};
  final Set<String> _expandedLeadIds = <String>{};
  final Set<String> _selectedLeadIds = <String>{};
  List<CrmAssigneeOption> _assignees = <CrmAssigneeOption>[];
  List<CrmWhatsAppTemplate> _whatsAppTemplates = <CrmWhatsAppTemplate>[];
  Set<String> _bulkSearchTokens = <String>{};
  String _bulkSearchRaw = '';
  Timer? _autoDialerTimer;
  bool _autoDialerRunning = false;
  bool _autoDialerTickBusy = false;
  int _autoDialCursor = 0;
  int _autoDialIntervalSec = 20;
  List<_AutoDialLead> _autoDialQueueSnapshot = <_AutoDialLead>[];
  final Set<String> _autoDialedPhones = <String>{};
  final Set<String> _autoDialProcessedPhoneKeys = <String>{};
  String _autoDialAwaitingRemarkLeadId = '';
  final Map<String, DateTime> _leadDialStartedAt = <String, DateTime>{};
  final Map<String, _LeadDocCache<Map<String, dynamic>>> _normalizedLeadCache =
      <String, _LeadDocCache<Map<String, dynamic>>>{};
  final Map<String, _LeadDocCache<String>> _obTypeCache =
      <String, _LeadDocCache<String>>{};
  final Map<String, _LeadDocCache<String>> _searchHaystackCache =
      <String, _LeadDocCache<String>>{};
  final Map<String, _LeadDocCache<int>> _leadSortScoreCache =
      <String, _LeadDocCache<int>>{};
  bool _webLeadCacheEnabled = true;
  QuerySnapshot<Map<String, dynamic>>? _leadFilterCacheSnapshot;
  String _leadFilterCacheKey = '';
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _leadFilterCacheResult =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  QuerySnapshot<Map<String, dynamic>>? _leadFinderComputedCacheSnapshot;
  String _leadFinderComputedCacheKey = '';
  _LeadFinderComputedData _leadFinderComputedCache =
      const _LeadFinderComputedData();
  String _sharedOwnerOptionsCacheKey = '';
  List<_CrmDataOwnerFilterOption> _sharedOwnerOptionsCache =
      const <_CrmDataOwnerFilterOption>[];
  String _leadSummaryCacheKey = '';
  _LeadSummarySnapshot _leadSummaryCache = const _LeadSummarySnapshot();
  String _lastPrunedLeadDocsCacheKey = '';
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _visibleCallLogsSnapshot =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  final ScrollController _excelHeaderHorizontalController = ScrollController();
  final ScrollController _excelBodyHorizontalController = ScrollController();
  bool _syncingExcelHorizontal = false;

  @override
  void initState() {
    super.initState();
    _excelHeaderHorizontalController.addListener(() {
      _syncExcelHorizontal(
        source: _excelHeaderHorizontalController,
        target: _excelBodyHorizontalController,
      );
    });
    _excelBodyHorizontalController.addListener(() {
      _syncExcelHorizontal(
        source: _excelBodyHorizontalController,
        target: _excelHeaderHorizontalController,
      );
    });
    _searchQuery = _searchController.text;
    _loadContext();
  }

  @override
  void dispose() {
    _mobilePagedLeadRequestId += 1;
    _autoDialerTimer?.cancel();
    _excelHeaderHorizontalController.dispose();
    _excelBodyHorizontalController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _syncExcelHorizontal({
    required ScrollController source,
    required ScrollController target,
  }) {
    if (_syncingExcelHorizontal) {
      return;
    }
    if (!source.hasClients || !target.hasClients) {
      return;
    }

    final targetPosition = target.position;
    final sourceOffset = source.offset;
    final clamped = sourceOffset.clamp(
      targetPosition.minScrollExtent,
      targetPosition.maxScrollExtent,
    );

    if ((target.offset - clamped).abs() < 0.5) {
      return;
    }

    _syncingExcelHorizontal = true;
    target.jumpTo(clamped);
    _syncingExcelHorizontal = false;
  }

  Future<T> _runWithTimeout<T>({
    required String actionName,
    Duration? timeout,
    required Future<T> Function() action,
  }) async {
    final effectiveTimeout = timeout ?? _crmActionTimeout;
    try {
      return await action().timeout(effectiveTimeout);
    } on TimeoutException {
      throw Exception(
        '$actionName timeout ho gaya. Internet check karke dubara try karein.',
      );
    }
  }

  Duration _estimateBulkAssignTimeout(int leadCount) {
    final estimatedSeconds =
        (math.max(1, (leadCount / 200).ceil()) * 8).clamp(120, 20 * 60);
    return Duration(seconds: estimatedSeconds);
  }

  Set<String> _selectedLeadIdsInScope(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  ) {
    if (_selectedLeadIds.isEmpty || leads.isEmpty) {
      return <String>{};
    }
    final leadIds = leads.map((doc) => doc.id).toSet();
    return _selectedLeadIds.where(leadIds.contains).toSet();
  }

  void _toggleLeadSelection(String leadId, bool shouldSelect) {
    final cleanLeadId = leadId.trim();
    if (cleanLeadId.isEmpty) {
      return;
    }
    setState(() {
      if (shouldSelect) {
        _selectedLeadIds.add(cleanLeadId);
      } else {
        _selectedLeadIds.remove(cleanLeadId);
      }
    });
  }

  void _selectLeadIds(Iterable<String> leadIds) {
    final cleanIds =
        leadIds.map((id) => id.trim()).where((id) => id.isNotEmpty);
    setState(() {
      _selectedLeadIds.addAll(cleanIds);
    });
  }

  void _clearLeadSelection({Iterable<String>? leadIds}) {
    setState(() {
      if (leadIds == null) {
        _selectedLeadIds.clear();
        return;
      }
      final cleanIds =
          leadIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
      _selectedLeadIds.removeWhere(cleanIds.contains);
    });
  }

  int _defaultCardRowsPerPage() {
    return _isNativeMobilePlatform
        ? _mobileCardInitialLimit
        : _desktopCardInitialLimit;
  }

  String _cardPagePrefsKeyForUid(String uid) => 'crm_card_page_${uid.trim()}';

  String _cardRowsPrefsKeyForUid(String uid) => 'crm_card_rows_${uid.trim()}';

  Future<void> _restoreCardPaginationPrefsForUid(String uid) async {
    final safeUid = uid.trim();
    if (safeUid.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPage = prefs.getInt(_cardPagePrefsKeyForUid(safeUid)) ?? 0;
      final defaultRows = _defaultCardRowsPerPage();
      final savedRows = prefs.getInt(_cardRowsPrefsKeyForUid(safeUid));
      final safeRows =
          savedRows != null && _cardRowsPerPageOptions.contains(savedRows)
              ? savedRows
              : defaultRows;
      if (!mounted || _uid.trim() != safeUid) {
        return;
      }
      setState(() {
        _cardPage = savedPage < 0 ? 0 : savedPage;
        _cardRowsPerPage = safeRows;
      });
    } catch (_) {}
  }

  Future<void> _persistCardPaginationPrefs() async {
    final safeUid = _uid.trim();
    if (safeUid.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_cardPagePrefsKeyForUid(safeUid), _cardPage);
      await prefs.setInt(_cardRowsPrefsKeyForUid(safeUid), _cardRowsPerPage);
    } catch (_) {}
  }

  void _setCardPage(int page) {
    final safePage = page < 0 ? 0 : page;
    if (_cardPage == safePage) {
      return;
    }
    setState(() {
      _cardPage = safePage;
    });
    unawaited(_persistCardPaginationPrefs());
  }

  void _setCardRowsPerPage(int rowsPerPage) {
    final safeRows = _cardRowsPerPageOptions.contains(rowsPerPage)
        ? rowsPerPage
        : _defaultCardRowsPerPage();
    if (_cardRowsPerPage == safeRows && _cardPage == 0) {
      return;
    }
    setState(() {
      _cardRowsPerPage = safeRows;
      _cardPage = 0;
    });
    unawaited(_persistCardPaginationPrefs());
  }

  Future<void> _openCardPageJumpDialog({required int totalPages}) async {
    if (totalPages <= 1) {
      return;
    }
    final controller = TextEditingController(text: '${_cardPage + 1}');
    final target = await showDialog<int>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Jump to page'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Page number',
              hintText: '1 - $totalPages',
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final input = int.tryParse(controller.text.trim());
                if (input == null) {
                  return;
                }
                Navigator.pop(context, input);
              },
              child: const Text('Go'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (target == null) {
      return;
    }
    final clamped = target.clamp(1, totalPages).toInt() - 1;
    _setCardPage(clamped);
  }

  String _mobileSyncCompletePrefsKeyForUid(String uid) =>
      'crm_mobile_sync_complete_${uid.trim()}';

  String _mobileSyncTotalPrefsKeyForUid(String uid) =>
      'crm_mobile_sync_total_${uid.trim()}';

  String _mobileSyncLoadedPrefsKeyForUid(String uid) =>
      'crm_mobile_sync_loaded_${uid.trim()}';

  String _mobileSyncAtPrefsKeyForUid(String uid) =>
      'crm_mobile_sync_at_${uid.trim()}';

  String _mobileResumeArmedPrefsKeyForUid(String uid) =>
      'crm_mobile_resume_armed_${uid.trim()}';

  String _mobileResumeOwnerPrefsKeyForUid(String uid) =>
      'crm_mobile_resume_owner_${uid.trim()}';

  String _mobileResumeStatusPrefsKeyForUid(String uid) =>
      'crm_mobile_resume_status_${uid.trim()}';

  String _mobileResumeAssignmentPrefsKeyForUid(String uid) =>
      'crm_mobile_resume_assignment_${uid.trim()}';

  String _mobileResumeObTypePrefsKeyForUid(String uid) =>
      'crm_mobile_resume_obtype_${uid.trim()}';

  String _mobileResumePostObRemarkPrefsKeyForUid(String uid) =>
      'crm_mobile_resume_postob_remark_${uid.trim()}';

  String _mobileResumeSearchPrefsKeyForUid(String uid) =>
      'crm_mobile_resume_search_${uid.trim()}';

  Future<_MobileLeadSyncMeta> _readMobileLeadSyncMetaForUid(String uid) async {
    final safeUid = uid.trim();
    if (safeUid.isEmpty) {
      return const _MobileLeadSyncMeta();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final complete =
          prefs.getBool(_mobileSyncCompletePrefsKeyForUid(safeUid)) ?? false;
      final total = prefs.getInt(_mobileSyncTotalPrefsKeyForUid(safeUid)) ?? 0;
      final loaded =
          prefs.getInt(_mobileSyncLoadedPrefsKeyForUid(safeUid)) ?? 0;
      final atMs = prefs.getInt(_mobileSyncAtPrefsKeyForUid(safeUid));
      return _MobileLeadSyncMeta(
        complete: complete,
        totalCount: total < 0 ? 0 : total,
        lastLoadedCount: loaded < 0 ? 0 : loaded,
        lastCompletedAt:
            atMs == null ? null : DateTime.fromMillisecondsSinceEpoch(atMs),
      );
    } catch (_) {
      return const _MobileLeadSyncMeta();
    }
  }

  Future<_MobileLeadResumeState> _readMobileLeadResumePrefsForUid(
    String uid,
  ) async {
    final safeUid = uid.trim();
    if (safeUid.isEmpty) {
      return const _MobileLeadResumeState();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      return _MobileLeadResumeState(
        armed:
            prefs.getBool(_mobileResumeArmedPrefsKeyForUid(safeUid)) ?? false,
        ownerUid:
            (prefs.getString(_mobileResumeOwnerPrefsKeyForUid(safeUid)) ?? '')
                .trim(),
        statusFilter:
            (prefs.getString(_mobileResumeStatusPrefsKeyForUid(safeUid)) ??
                    'ALL')
                .trim()
                .toUpperCase(),
        assignmentCategoryFilter:
            (prefs.getString(_mobileResumeAssignmentPrefsKeyForUid(safeUid)) ??
                    'ALL')
                .trim()
                .toUpperCase(),
        obTypeFilter: _safeObType(
          prefs.getString(_mobileResumeObTypePrefsKeyForUid(safeUid)) ?? 'ALL',
        ),
        postObRemarkFilter: (prefs.getString(
                    _mobileResumePostObRemarkPrefsKeyForUid(safeUid)) ??
                'ALL')
            .trim()
            .toUpperCase(),
        searchQuery:
            (prefs.getString(_mobileResumeSearchPrefsKeyForUid(safeUid)) ?? '')
                .trim(),
      );
    } catch (_) {
      return const _MobileLeadResumeState();
    }
  }

  Future<void> _persistMobileLeadSyncMeta({
    String? syncMetaUid,
    required bool complete,
    required int totalCount,
    required int loadedCount,
    DateTime? completedAt,
  }) async {
    final safeUid = (syncMetaUid ?? _uid).trim();
    if (safeUid.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_mobileSyncCompletePrefsKeyForUid(safeUid), complete);
      await prefs.setInt(
        _mobileSyncTotalPrefsKeyForUid(safeUid),
        totalCount < 0 ? 0 : totalCount,
      );
      await prefs.setInt(
        _mobileSyncLoadedPrefsKeyForUid(safeUid),
        loadedCount < 0 ? 0 : loadedCount,
      );
      await prefs.setInt(
        _mobileSyncAtPrefsKeyForUid(safeUid),
        (completedAt ?? DateTime.now()).millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  Future<void> _persistMobileLeadResumeState() async {
    if (!_isNativeMobilePlatform) {
      return;
    }
    final safeUid = _uid.trim();
    if (safeUid.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(
          _mobileResumeArmedPrefsKeyForUid(safeUid), _mobileLeadQueryArmed);
      await prefs.setString(
        _mobileResumeOwnerPrefsKeyForUid(safeUid),
        _currentSharedOwnerSelectionToken(),
      );
      await prefs.setString(
        _mobileResumeStatusPrefsKeyForUid(safeUid),
        _statusFilter.trim().toUpperCase(),
      );
      await prefs.setString(
        _mobileResumeAssignmentPrefsKeyForUid(safeUid),
        _assignmentCategoryFilter.trim().toUpperCase(),
      );
      await prefs.setString(
        _mobileResumeObTypePrefsKeyForUid(safeUid),
        _safeObType(_obTypeFilter),
      );
      await prefs.setString(
        _mobileResumePostObRemarkPrefsKeyForUid(safeUid),
        _postObRemarkFilter.trim().toUpperCase(),
      );
      await prefs.setString(
        _mobileResumeSearchPrefsKeyForUid(safeUid),
        _searchQuery.trim(),
      );
    } catch (_) {}
  }

  void _clearAllLeadFinderFilters() {
    setState(() {
      _statusFilter = 'ALL';
      _assignmentCategoryFilter = 'ALL';
      _obTypeFilter = _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
      _postObRemarkFilter = 'ALL';
      _activeProjectChipId = '';
      _searchController.clear();
      _searchQuery = '';
      _bulkSearchRaw = '';
      _bulkSearchTokens = <String>{};
      _excelPage = 0;
      _cardPage = 0;

      _onboardingDateSelections = <String>{};
      _firstOrderDateSelections = <String>{};
      _creatorSelections = <String>{};
      _lifecycleStatusSelections = <String>{};
      _g200OrderDateSelections = <String>{};
      _lifetimeOrdersSelections = <String>{};

      _preObIdSelections = <String>{};
      _preObLeadExpireDateSelections = <String>{};
      _preObNameSelections = <String>{};
      _preObCitySelections = <String>{};
      _preObStoreSelections = <String>{};
      _preObCallingPrioritySelections = <String>{};
      _preObUpfrontAmountSelections = <String>{};
      _preObHealthyStoreSelections = <String>{};
      _preObPanDetailsSelections = <String>{};
      _preObChatClosedSelections = <String>{};
      _preObReadSelections = <String>{};
      _preObNtrestedSelections = <String>{};
      _preObNotIntrestedSelections = <String>{};
      _preObObDoneSelections = <String>{};

      if (_isEmployeeMobileOnDemandMode) {
        _mobileLeadQueryArmed = false;
        _resetMobilePagedLeadState(loading: false);
        _mobilePagedLeadEstimatedTotal = _webTotalLeadCount;
        _mobilePagedLeadCountingTotal = false;
        if (!_employeeHasSharedDataAccess) {
          _sharedDataOwnerFilterUid = _uid;
          _activeSharedDataOwnerUid = _uid;
        }
      }

      if (_canManageAll) {
        _sharedDataOwnerFilterUid = _allDataOwnerFilterUid;
        _activeSharedDataOwnerUid = '';
      }
    });
    unawaited(_persistCardPaginationPrefs());
    if (_isEmployeeMobileOnDemandMode) {
      if (_employeeHasSharedDataAccess) {
        unawaited(_loadSharedOwnerLeadCounts());
      }
      unawaited(_loadWebDeferredFilterCounts(manual: true));
      unawaited(_persistMobileLeadResumeState());
    }
  }

  List<String> _visibleAssignmentCategoryFilters() {
    if (_canManageAll) {
      return _assignmentCategoryFilters.toList(growable: false);
    }
    return _assignmentCategoryFilters
        .where(
          (item) => item != 'PRE_OB_UNASSIGNED' && item != 'POST_OB_UNASSIGNED',
        )
        .toList(growable: false);
  }

  String _normalizedPhoneToken(String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return '';
    }
    if (digitsOnly.length <= 10) {
      return digitsOnly;
    }
    return digitsOnly.substring(digitsOnly.length - 10);
  }

  Set<String> _parseLeadNumberSearchTokens(String raw) {
    final tokenMap = <String, String>{};
    final rawTokens = raw
        .split(RegExp(r'[\s,\n;\t|]+'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty);
    for (final token in rawTokens) {
      final normalizedPhone = _normalizedPhoneToken(token);
      if (normalizedPhone.isNotEmpty) {
        tokenMap[normalizedPhone] = normalizedPhone;
      } else {
        tokenMap[token.toLowerCase()] = token.toLowerCase();
      }
    }
    return tokenMap.keys.toSet();
  }

  bool _leadMatchesNumberSearch(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Set<String> tokens,
  ) {
    if (tokens.isEmpty) {
      return false;
    }
    final leadId = doc.id.trim().toLowerCase();
    if (leadId.isNotEmpty && tokens.contains(leadId)) {
      return true;
    }
    final phoneRaw = _leadPrimaryPhone(doc.data());
    final normalizedPhone = _normalizedPhoneToken(phoneRaw);
    if (normalizedPhone.isNotEmpty && tokens.contains(normalizedPhone)) {
      return true;
    }
    final phoneClean = phoneRaw.trim().toLowerCase();
    return phoneClean.isNotEmpty && tokens.contains(phoneClean);
  }

  bool _leadMatchesBulkSearchTokens(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Set<String> tokens,
  ) {
    if (tokens.isEmpty) {
      return false;
    }
    final haystack = _searchHaystackForDoc(doc);
    final leadId = doc.id.trim().toLowerCase();
    final phoneRaw = _leadPrimaryPhone(doc.data());
    final phoneNormalized = _normalizedPhoneToken(phoneRaw);

    for (final rawToken in tokens) {
      final token = rawToken.trim().toLowerCase();
      if (token.isEmpty) {
        continue;
      }

      final normalizedToken = _normalizedPhoneToken(token);
      if (normalizedToken.length >= 7) {
        if (phoneNormalized.isNotEmpty && phoneNormalized == normalizedToken) {
          return true;
        }
        if (leadId.isNotEmpty && leadId == token) {
          return true;
        }
        continue;
      }

      if (leadId.isNotEmpty && leadId == token) {
        return true;
      }
      if (haystack.contains(token)) {
        return true;
      }
    }

    return false;
  }

  bool _shouldAutoSwitchSectionForSearch(
    String query,
    Set<String> tokens,
  ) {
    final clean = query.trim();
    if (clean.isEmpty || tokens.isEmpty) {
      return false;
    }
    if (tokens.length > 4) {
      return false;
    }
    final hasDigit = RegExp(r'\d').hasMatch(clean);
    if (!hasDigit) {
      return false;
    }
    final normalizedPhone = _normalizedPhoneToken(clean);
    if (normalizedPhone.length >= 7) {
      return true;
    }
    return !clean.contains(' ') && clean.length >= 6;
  }

  QueryDocumentSnapshot<Map<String, dynamic>>? _bestSearchMatchFromDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required String queryLower,
    required Set<String> tokens,
    required String selectedOwnerUid,
  }) {
    QueryDocumentSnapshot<Map<String, dynamic>>? bestDoc;
    var bestScore = -1;
    var bestIsExact = false;
    for (final doc in docs) {
      if (selectedOwnerUid.trim().isNotEmpty &&
          !_matchesSelectedOwnerForDoc(
            doc,
            selectedOwnerUid: selectedOwnerUid,
            obTypeFilter: 'ALL',
          )) {
        continue;
      }
      final exactMatch = _leadMatchesNumberSearch(doc, tokens);
      final textMatch = queryLower.isNotEmpty &&
          _searchHaystackForDoc(doc).contains(queryLower);
      if (!exactMatch && !textMatch) {
        continue;
      }
      final score = _leadSortScoreForDoc(doc);
      if (bestDoc == null) {
        bestDoc = doc;
        bestScore = score;
        bestIsExact = exactMatch;
        continue;
      }
      if (exactMatch && !bestIsExact) {
        bestDoc = doc;
        bestScore = score;
        bestIsExact = true;
        continue;
      }
      if (exactMatch == bestIsExact && score > bestScore) {
        bestDoc = doc;
        bestScore = score;
      }
    }
    return bestDoc;
  }

  Future<QueryDocumentSnapshot<Map<String, dynamic>>?> _findSearchMatchLeadDoc({
    required String query,
    required Set<String> tokens,
  }) async {
    final queryLower = query.trim().toLowerCase();
    final selectedOwnerUid = _selectedSharedDataOwnerUid();
    final localDocs = _isNativeMobilePlatform
        ? _mobilePagedLeadDocs
        : (kIsWeb && _webPagedLeadMode
            ? _webPagedLeadDocs
            : const <QueryDocumentSnapshot<Map<String, dynamic>>>[]);
    final localMatch = _bestSearchMatchFromDocs(
      localDocs,
      queryLower: queryLower,
      tokens: tokens,
      selectedOwnerUid: selectedOwnerUid,
    );
    if (localMatch != null) {
      return localMatch;
    }

    final uid = _effectiveLeadQueryUid(selectedOwnerUid: selectedOwnerUid);
    final includeUnassignedAccess = _shouldUseCollectionScopeForSharedOwner(
      selectedOwnerUid: selectedOwnerUid,
    )
        ? true
        : _includeUnassignedAccessForCurrentUser();
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    QueryDocumentSnapshot<Map<String, dynamic>>? bestDoc;
    var bestScore = -1;
    var bestIsExact = false;
    const maxScanPages = 28;

    for (var pageIndex = 0; pageIndex < maxScanPages; pageIndex++) {
      final page = await CallingCrmService.fetchLeadsPage(
        uid: uid,
        role: _role,
        canManageAllOverride: _canManageAll,
        includeUnassignedAccess: includeUnassignedAccess,
        pageSize: 800,
        startAfterDoc: cursor,
        source: Source.serverAndCache,
      );
      if (page.isEmpty) {
        break;
      }
      for (final doc in page) {
        if (selectedOwnerUid.trim().isNotEmpty &&
            !_matchesSelectedOwnerForDoc(
              doc,
              selectedOwnerUid: selectedOwnerUid,
              obTypeFilter: 'ALL',
            )) {
          continue;
        }
        final exactMatch = _leadMatchesNumberSearch(doc, tokens);
        final textMatch = queryLower.isNotEmpty &&
            _searchHaystackForDoc(doc).contains(queryLower);
        if (!exactMatch && !textMatch) {
          continue;
        }
        final score = _leadSortScoreForDoc(doc);
        if (bestDoc == null) {
          bestDoc = doc;
          bestScore = score;
          bestIsExact = exactMatch;
          continue;
        }
        if (exactMatch && !bestIsExact) {
          bestDoc = doc;
          bestScore = score;
          bestIsExact = true;
          continue;
        }
        if (exactMatch == bestIsExact && score > bestScore) {
          bestDoc = doc;
          bestScore = score;
        }
      }
      if (bestDoc != null && bestIsExact) {
        break;
      }
      cursor = page.last;
    }
    return bestDoc;
  }

  Future<bool> _autoSwitchSectionForSearchQuery(String query) async {
    final tokens = _parseLeadNumberSearchTokens(query);
    if (!_shouldAutoSwitchSectionForSearch(query, tokens)) {
      return false;
    }
    if (_employeeNeedsSharedDataSelection) {
      return false;
    }
    final matchedDoc =
        await _findSearchMatchLeadDoc(query: query, tokens: tokens);
    if (!mounted || matchedDoc == null) {
      return false;
    }
    var matchedObType = _detectObTypeForDoc(matchedDoc);
    if (!_obTypeMatchesFilterValue(
      actualObType: matchedObType,
      filterObType: _obAccessType,
      includePreObFamily: true,
    )) {
      matchedObType = _obAccessType;
    }
    if (matchedObType.trim().isEmpty) {
      matchedObType = _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
    }
    var changed = false;
    setState(() {
      if (_obTypeFilter != matchedObType) {
        _obTypeFilter = matchedObType;
        changed = true;
      }
      if (_assignmentCategoryFilter != 'ALL') {
        _assignmentCategoryFilter = 'ALL';
        changed = true;
      }
      if (_statusFilter != 'ALL') {
        _statusFilter = 'ALL';
        changed = true;
      }
      if (_postObRemarkFilter != 'ALL') {
        _postObRemarkFilter = 'ALL';
        changed = true;
      }
      if (_activeProjectChipId.isNotEmpty) {
        _activeProjectChipId = '';
        changed = true;
      }
      _excelPage = 0;
      _cardPage = 0;
    });
    return changed;
  }

  String _leadPrimaryPhone(Map<String, dynamic> data) {
    final normalized = _normalizedLeadData(data);
    final candidates = <String>[
      _valueFromNormalized(normalized, 'driver_phone_number'),
      _valueFromNormalized(normalized, 'phone'),
      _valueFromNormalized(normalized, 'phone_number'),
      _valueFromNormalized(normalized, 'mobile'),
      _valueFromNormalized(normalized, 'mobile_number'),
      _valueFromNormalized(normalized, 'contact_number'),
      _valueFromNormalized(normalized, 'number'),
    ];
    for (final candidate in candidates) {
      final phone = _dialPhone(candidate);
      if (phone.isNotEmpty) {
        return phone;
      }
    }
    return '';
  }

  String _text(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  String _fieldTextFromAny(dynamic value, {String fallback = ''}) {
    if (value is String) {
      final clean = value.trim();
      if (clean.isNotEmpty) {
        return clean;
      }
      return fallback;
    }
    if (value is num || value is bool) {
      final clean = value.toString().trim();
      if (clean.isNotEmpty) {
        return clean;
      }
    }
    return fallback;
  }

  int _intValue(dynamic value, {int fallback = 0}) {
    if (value is num) {
      return value.toInt();
    }
    return fallback;
  }

  bool _permissionEnabled(
    dynamic rawPermissions,
    String key, {
    bool fallback = false,
  }) {
    if (rawPermissions is Map && rawPermissions[key] is bool) {
      return rawPermissions[key] as bool;
    }
    return fallback;
  }

  bool _boolOrDefault(dynamic value, {bool fallback = true}) {
    if (value is bool) {
      return value;
    }
    return fallback;
  }

  bool _flagEnabled(dynamic value) {
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0;
    }
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized.isEmpty) {
        return false;
      }
      if (normalized == 'true' ||
          normalized == '1' ||
          normalized == 'yes' ||
          normalized == 'y' ||
          normalized == 'on' ||
          normalized == 'important' ||
          normalized == 'highlight') {
        return true;
      }
      if (normalized == 'false' ||
          normalized == '0' ||
          normalized == 'no' ||
          normalized == 'n' ||
          normalized == 'off') {
        return false;
      }
    }
    return false;
  }

  bool _isImportantLead(Map<String, dynamic> data) {
    final directFlags = <dynamic>[
      data['isImportantLead'],
      data['importantLead'],
      data['highlightLead'],
      data['is_important_lead'],
      data['important_lead'],
    ];
    for (final value in directFlags) {
      if (_flagEnabled(value)) {
        return true;
      }
    }
    final tag = _text(
      data['importantLeadTag'],
      fallback: _text(data['highlightLeadTag']),
    ).toLowerCase();
    return tag.contains('important') || tag.contains('highlight');
  }

  Set<String> _stringSet(dynamic value) {
    if (value is! Iterable) {
      return <String>{};
    }
    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet();
  }

  Map<String, String> _stringMap(dynamic value) {
    if (value is! Map) {
      return <String, String>{};
    }
    final output = <String, String>{};
    value.forEach((key, rawValue) {
      final cleanKey = key.toString().trim();
      final cleanValue = rawValue?.toString().trim() ?? '';
      if (cleanKey.isEmpty || cleanValue.isEmpty) {
        return;
      }
      output[cleanKey] = cleanValue;
    });
    return output;
  }

  String _normalizedCallingScriptProjectKey(String raw) {
    final normalized = raw
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (normalized.isEmpty || normalized == 'ALL') {
      return 'ALL';
    }
    if (normalized == 'PRE' || normalized == 'PRE_OB') {
      return 'PRE_OB';
    }
    if (normalized == 'PRE_OB_ZEPTO' ||
        normalized == 'PRE_ZEPTO' ||
        normalized == 'PREOBZEPTO' ||
        normalized == 'PREOB_ZEPTO' ||
        normalized == 'PRE_OBZEPTO' ||
        normalized == 'ZEPTO' ||
        normalized == 'ZEPTO_PRE_OB') {
      return 'PRE_OB_ZEPTO';
    }
    if (normalized == 'POST' || normalized == 'POST_OB') {
      return 'POST_OB';
    }
    if (normalized == 'FOD' ||
        normalized == 'TRACKER' ||
        normalized == 'FOD_TRACKER') {
      return 'FOD_TRACKER';
    }
    return normalized;
  }

  Map<String, String> _callingScriptMap(dynamic value) {
    final parsed = _stringMap(value);
    final output = <String, String>{};
    parsed.forEach((rawKey, rawTemplate) {
      final key = _normalizedCallingScriptProjectKey(rawKey);
      final template = rawTemplate.trim();
      if (template.isEmpty) {
        return;
      }
      output[key] = template;
    });
    return output;
  }

  Map<String, bool> _boolMap(dynamic value) {
    if (value is! Map) {
      return <String, bool>{};
    }
    final output = <String, bool>{};
    value.forEach((key, rawValue) {
      if (rawValue is! bool) {
        return;
      }
      final normalizedKey = _normalizedCallingScriptProjectKey(
        key.toString(),
      );
      if (normalizedKey.isEmpty) {
        return;
      }
      output[normalizedKey] = rawValue;
    });
    return output;
  }

  Map<String, dynamic> _dynamicMap(dynamic value) {
    if (value is! Map) {
      return <String, dynamic>{};
    }
    final output = <String, dynamic>{};
    value.forEach((key, rawValue) {
      final cleanKey = key.toString().trim();
      if (cleanKey.isEmpty) {
        return;
      }
      output[cleanKey] = rawValue;
    });
    return output;
  }

  bool get _supportsSharedDataOwnerFilter {
    if (_canManageAll) {
      return _assignees.isNotEmpty;
    }
    if (!_canWorkCrossEmployeeLeads) {
      return false;
    }
    return _crmCrossEmployeeWorkAll ||
        _crmCrossEmployeeWorkEmployeeIds.isNotEmpty;
  }

  bool get _employeeHasSharedDataAccess {
    if (_canManageAll) {
      return false;
    }
    if (!_canWorkCrossEmployeeLeads) {
      return false;
    }
    return _crmCrossEmployeeWorkAll ||
        _crmCrossEmployeeWorkEmployeeIds.isNotEmpty;
  }

  bool get _employeeNeedsSharedDataSelection =>
      _employeeHasSharedDataAccess &&
      _selectedSharedDataOwnerUid().trim().isEmpty;

  String _currentSharedOwnerSelectionToken() {
    final activeToken = _activeSharedDataOwnerUid.trim();
    if (activeToken.isNotEmpty) {
      return activeToken;
    }
    return _sharedDataOwnerFilterUid.trim();
  }

  String _normalizeOwnerToken(String raw) {
    return raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
  }

  String _resolveAssigneeUidToken(String raw) {
    final token = raw.trim();
    if (token.isEmpty) {
      return '';
    }
    final directIndex = _assignees.indexWhere((item) => item.uid == token);
    if (directIndex >= 0) {
      return _assignees[directIndex].uid;
    }
    final normalizedToken = _normalizeOwnerToken(token);
    if (normalizedToken.isEmpty) {
      return '';
    }
    final nameIndex = _assignees.indexWhere(
      (item) => _normalizeOwnerToken(item.name) == normalizedToken,
    );
    if (nameIndex >= 0) {
      return _assignees[nameIndex].uid;
    }
    return '';
  }

  String _selectedSharedDataOwnerUid() {
    final selectedToken = _currentSharedOwnerSelectionToken();
    if (selectedToken.isEmpty || selectedToken == _allDataOwnerFilterUid) {
      return '';
    }
    final resolvedUid = _resolveAssigneeUidToken(selectedToken);
    return resolvedUid.isNotEmpty ? resolvedUid : selectedToken;
  }

  String _effectiveLeadQueryUid({String? selectedOwnerUid}) {
    if (_canManageAll) {
      return _uid;
    }
    final selectedUid =
        (selectedOwnerUid ?? _selectedSharedDataOwnerUid()).trim();
    if (selectedUid.isNotEmpty) {
      final resolvedUid = _resolveAssigneeUidToken(selectedUid);
      if (resolvedUid.isNotEmpty) {
        return resolvedUid;
      }
      return selectedUid;
    }
    return _uid;
  }

  bool _shouldUseCollectionScopeForSharedOwner({String? selectedOwnerUid}) {
    return false;
  }

  bool _matchesSelectedOwnerForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    required String selectedOwnerUid,
    required String obTypeFilter,
  }) {
    final selectedToken = selectedOwnerUid.trim();
    if (selectedToken.isEmpty || selectedToken == _allDataOwnerFilterUid) {
      return true;
    }
    final resolvedSelectedUid = _resolveAssigneeUidToken(selectedToken);
    final scopedOwnerUid =
        resolvedSelectedUid.isNotEmpty ? resolvedSelectedUid : selectedToken;

    final selectedOwnerNameToken = _normalizeOwnerToken(
      _assigneeLabelByUid(
        scopedOwnerUid,
        fallback: selectedToken,
      ),
    );

    final safeObType = _safeObType(obTypeFilter);
    if (safeObType != 'ALL') {
      final contextualOwnerUid = _assignedUidForLeadDoc(
        doc,
        obTypeContext: safeObType,
      );
      if (contextualOwnerUid.isNotEmpty &&
          contextualOwnerUid == scopedOwnerUid) {
        return true;
      }
      if (_assignedUidForLeadDoc(doc) == scopedOwnerUid) {
        return true;
      }
      if (selectedOwnerNameToken.isEmpty) {
        return false;
      }
      final contextualOwnerName = _assignedNameForLeadDoc(
        doc,
        obTypeContext: safeObType,
      );
      final genericOwnerName = _assignedNameForLeadDoc(doc);
      final candidateNameTokens = <String>{
        _normalizeOwnerToken(contextualOwnerName),
        _normalizeOwnerToken(genericOwnerName),
      }..removeWhere((value) => value.isEmpty);
      return candidateNameTokens.contains(selectedOwnerNameToken);
    }

    final candidateOwnerUids = <String>{
      _assignedUidForLeadDoc(doc),
      _assignedUidForLeadDoc(doc, obTypeContext: 'PRE_OB'),
      _assignedUidForLeadDoc(doc, obTypeContext: 'POST_OB'),
      _assignedUidForLeadDoc(doc, obTypeContext: 'FOD_TRACKER'),
    }..removeWhere((uid) => uid.trim().isEmpty);
    if (candidateOwnerUids.contains(scopedOwnerUid)) {
      return true;
    }

    if (selectedOwnerNameToken.isEmpty) {
      return false;
    }
    final candidateOwnerNameTokens = <String>{
      _normalizeOwnerToken(_assignedNameForLeadDoc(doc)),
      _normalizeOwnerToken(
        _assignedNameForLeadDoc(doc, obTypeContext: 'PRE_OB'),
      ),
      _normalizeOwnerToken(
        _assignedNameForLeadDoc(doc, obTypeContext: 'POST_OB'),
      ),
      _normalizeOwnerToken(
        _assignedNameForLeadDoc(doc, obTypeContext: 'FOD_TRACKER'),
      ),
    }..removeWhere((value) => value.isEmpty);
    return candidateOwnerNameTokens.contains(selectedOwnerNameToken);
  }

  Set<String> _visibleSharedDataOwnerIds() {
    if (_canManageAll) {
      return _assignees
          .map((item) => item.uid.trim())
          .where((item) => item.isNotEmpty)
          .toSet();
    }
    final ids = <String>{_uid};
    if (_crmCrossEmployeeWorkAll) {
      ids.addAll(_assignees.map((item) => item.uid));
    } else {
      for (final token in _crmCrossEmployeeWorkEmployeeIds) {
        final cleanToken = token.trim();
        if (cleanToken.isEmpty) {
          continue;
        }
        final resolvedUid = _resolveAssigneeUidToken(cleanToken);
        ids.add(resolvedUid.isNotEmpty ? resolvedUid : cleanToken);
      }
    }
    ids.removeWhere((item) => item.trim().isEmpty);
    return ids;
  }

  String _assigneeLabelByUid(String uid, {String fallback = ''}) {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) {
      return fallback;
    }
    final index = _assignees.indexWhere((item) => item.uid == cleanUid);
    if (index >= 0) {
      return _assignees[index].name;
    }
    if (cleanUid == _uid) {
      return _name;
    }
    return fallback;
  }

  bool _isPlaceholderOwnerLabel(String label) {
    final normalized = label.trim().toLowerCase();
    if (normalized.isEmpty || normalized == '-') {
      return true;
    }
    return normalized == 'unassigned' ||
        normalized == 'hidden' ||
        normalized == 'employee' ||
        normalized == 'assigned';
  }

  String _obAssigneeUidField(String obTypeRaw) {
    final obType = _safeObType(obTypeRaw);
    if (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO') {
      return 'assignedToPreOb';
    }
    if (obType == 'POST_OB') {
      return 'assignedToPostOb';
    }
    if (obType == 'FOD_TRACKER') {
      return 'assignedToFodTracker';
    }
    return '';
  }

  String _obAssigneeNameField(String obTypeRaw) {
    final obType = _safeObType(obTypeRaw);
    if (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO') {
      return 'assignedToNamePreOb';
    }
    if (obType == 'POST_OB') {
      return 'assignedToNamePostOb';
    }
    if (obType == 'FOD_TRACKER') {
      return 'assignedToNameFodTracker';
    }
    return '';
  }

  List<String> _contextualAssigneeUidFallbackKeys(String obTypeRaw) {
    final obType = _safeObType(obTypeRaw);
    if (obType == 'PRE_OB') {
      return const <String>[
        'assignedToPreOb',
        'assigned_to_pre_ob',
        'assigned_to_preob',
        'assignedToUidPreOb',
        'assigned_to_uid_pre_ob',
        'assigned_to_uid_preob',
        'pre_ob_assigned_to',
        'pre_ob_assigned_uid',
        'assignedto_preob',
        'assignedtopreob',
      ];
    }
    if (obType == 'PRE_OB_ZEPTO') {
      return const <String>[
        'assignedToPreObZepto',
        'assigned_to_pre_ob_zepto',
        'assigned_to_preob_zepto',
        'assignedToUidPreObZepto',
        'assigned_to_uid_pre_ob_zepto',
        'pre_ob_zepto_assigned_to',
        'pre_ob_zepto_assigned_uid',
        'assignedto_preob_zepto',
        'assignedtopreobzepto',
        'assignedToPreOb',
        'assigned_to_pre_ob',
        'assigned_to_preob',
      ];
    }
    if (obType == 'POST_OB') {
      return const <String>[
        'assignedToPostOb',
        'assigned_to_post_ob',
        'assigned_to_postob',
        'assignedToUidPostOb',
        'assigned_to_uid_post_ob',
        'assigned_to_uid_postob',
        'post_ob_assigned_to',
        'post_ob_assigned_uid',
        'assignedto_postob',
        'assignedtopostob',
      ];
    }
    if (obType == 'FOD_TRACKER') {
      return const <String>[
        'assignedToFodTracker',
        'assigned_to_fod_tracker',
        'assignedToUidFodTracker',
        'assigned_to_uid_fod_tracker',
        'fod_tracker_assigned_to',
        'fod_tracker_assigned_uid',
        'assignedto_fod_tracker',
        'assignedtofodtracker',
      ];
    }
    return const <String>[];
  }

  List<String> _contextualAssigneeNameFallbackKeys(String obTypeRaw) {
    final obType = _safeObType(obTypeRaw);
    if (obType == 'PRE_OB') {
      return const <String>[
        'assignedToNamePreOb',
        'assigned_to_name_pre_ob',
        'assigned_to_name_preob',
        'pre_ob_assigned_to_name',
        'assignedtoname_preob',
        'assignedtonamepreob',
      ];
    }
    if (obType == 'PRE_OB_ZEPTO') {
      return const <String>[
        'assignedToNamePreObZepto',
        'assigned_to_name_pre_ob_zepto',
        'assigned_to_name_preob_zepto',
        'pre_ob_zepto_assigned_to_name',
        'assignedtoname_preob_zepto',
        'assignedtonamepreobzepto',
        'assignedToNamePreOb',
        'assigned_to_name_pre_ob',
      ];
    }
    if (obType == 'POST_OB') {
      return const <String>[
        'assignedToNamePostOb',
        'assigned_to_name_post_ob',
        'assigned_to_name_postob',
        'post_ob_assigned_to_name',
        'assignedtoname_postob',
        'assignedtonamepostob',
      ];
    }
    if (obType == 'FOD_TRACKER') {
      return const <String>[
        'assignedToNameFodTracker',
        'assigned_to_name_fod_tracker',
        'fod_tracker_assigned_to_name',
        'assignedtoname_fod_tracker',
        'assignedtonamefodtracker',
      ];
    }
    return const <String>[];
  }

  String _firstNonEmptyLeadField(
    Map<String, dynamic> data,
    List<String> keys, {
    Map<String, dynamic>? normalizedData,
  }) {
    for (final key in keys) {
      final directValue = _fieldTextFromAny(data[key]);
      if (directValue.isNotEmpty) {
        return directValue;
      }
      if (normalizedData != null) {
        final normalizedValue = _valueFromNormalized(normalizedData, key);
        if (normalizedValue.isNotEmpty) {
          return normalizedValue;
        }
      }
    }
    return '';
  }

  String _firstNonEmptyLeadFieldFromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    List<String> keys, {
    Map<String, dynamic>? normalizedData,
  }) {
    final data = doc.data();
    for (final key in keys) {
      final directValue = _fieldTextFromAny(data[key]);
      if (directValue.isNotEmpty) {
        return directValue;
      }
      if (normalizedData != null) {
        final normalizedValue = _valueFromNormalized(normalizedData, key);
        if (normalizedValue.isNotEmpty) {
          return normalizedValue;
        }
      }
    }
    return '';
  }

  Map<String, dynamic>? _latestAssignmentHistoryEntry(
    Map<String, dynamic> data,
  ) {
    final raw = data['assignmentHistory'];
    if (raw is! Iterable) {
      return null;
    }
    Map<String, dynamic>? latest;
    DateTime? latestAt;
    var latestIndex = -1;
    var index = 0;
    for (final item in raw) {
      if (item is! Map) {
        index += 1;
        continue;
      }
      final entry = <String, dynamic>{};
      item.forEach((key, value) {
        final cleanKey = key.toString().trim();
        if (cleanKey.isEmpty) {
          return;
        }
        entry[cleanKey] = value;
      });
      if (entry.isEmpty) {
        index += 1;
        continue;
      }
      final at = _toDate(entry['changedAt']) ??
          _toDate(entry['at']) ??
          _toDate(entry['createdAt']);
      final shouldUse = latest == null ||
          (at != null && (latestAt == null || at.isAfter(latestAt))) ||
          (at == null && latestAt == null && index > latestIndex);
      if (shouldUse) {
        latest = entry;
        latestAt = at;
        latestIndex = index;
      }
      index += 1;
    }
    return latest;
  }

  String _leadObContext(Map<String, dynamic> data) {
    if (_obTypeFilter != 'ALL') {
      return _obTypeFilter;
    }
    return _detectObType(data);
  }

  String _leadObContextForDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    if (_obTypeFilter != 'ALL') {
      return _obTypeFilter;
    }
    return _detectObTypeForDoc(doc);
  }

  String _assignedUidForLeadDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    String obTypeContext = '',
  }) {
    final contextObType = obTypeContext.trim().isEmpty
        ? _leadObContextForDoc(doc)
        : obTypeContext;
    final data = doc.data();
    final normalizedData = _normalizedLeadDataForDoc(doc);

    String pick(List<String> keys) {
      return _firstNonEmptyLeadFieldFromDoc(
        doc,
        keys,
        normalizedData: normalizedData,
      );
    }

    final contextualUid = pick(
      <String>[
        ..._contextualAssigneeUidFallbackKeys(contextObType),
        _obAssigneeUidField(contextObType),
      ],
    );
    if (contextualUid.isNotEmpty) {
      return contextualUid;
    }

    final genericUid = pick(const <String>[
      'assignedTo',
      'assigned_to',
      'assignedToUid',
      'assigned_to_uid',
      'assignedtouid',
      'assignee_uid',
      'owner_uid',
      'owner_id',
      'assigned_uid',
    ]);
    if (genericUid.isNotEmpty) {
      return genericUid;
    }

    final latestHistory = _latestAssignmentHistoryEntry(data);
    return _fieldTextFromAny(latestHistory?['toUid']);
  }

  String _assignedNameForLeadDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    String obTypeContext = '',
  }) {
    final contextObType = obTypeContext.trim().isEmpty
        ? _leadObContextForDoc(doc)
        : obTypeContext;
    final uid = _assignedUidForLeadDoc(
      doc,
      obTypeContext: contextObType,
    );
    final data = doc.data();
    final normalizedData = _normalizedLeadDataForDoc(doc);

    String pick(List<String> keys) {
      return _firstNonEmptyLeadFieldFromDoc(
        doc,
        keys,
        normalizedData: normalizedData,
      );
    }

    final contextualName = pick(
      <String>[
        ..._contextualAssigneeNameFallbackKeys(contextObType),
        _obAssigneeNameField(contextObType),
      ],
    );
    if (contextualName.isNotEmpty &&
        !_isPlaceholderOwnerLabel(contextualName)) {
      return contextualName;
    }

    final genericName = pick(const <String>[
      'assignedToName',
      'assigned_to_name',
      'assignee_name',
      'owner_name',
    ]);
    if (genericName.isNotEmpty && !_isPlaceholderOwnerLabel(genericName)) {
      return genericName;
    }

    final latestHistory = _latestAssignmentHistoryEntry(data);
    final historyName = _fieldTextFromAny(latestHistory?['toName']);
    if (historyName.isNotEmpty && !_isPlaceholderOwnerLabel(historyName)) {
      return historyName;
    }

    if (uid.isNotEmpty) {
      return _assigneeLabelByUid(uid, fallback: uid);
    }

    final directAssignedName = _fieldTextFromAny(data['assignedToName']);
    return directAssignedName.isNotEmpty ? directAssignedName : historyName;
  }

  String _assignedUidForLeadData(
    Map<String, dynamic> data, {
    String obTypeContext = '',
  }) {
    final contextObType =
        obTypeContext.trim().isEmpty ? _leadObContext(data) : obTypeContext;
    Map<String, dynamic>? normalizedData;

    String pick(List<String> keys) {
      if (keys.isEmpty) {
        return '';
      }
      final directValue = _firstNonEmptyLeadField(data, keys);
      if (directValue.isNotEmpty) {
        return directValue;
      }
      normalizedData ??= _normalizedLeadData(data);
      return _firstNonEmptyLeadField(
        data,
        keys,
        normalizedData: normalizedData,
      );
    }

    final contextualUid = pick(
      <String>[
        ..._contextualAssigneeUidFallbackKeys(contextObType),
        _obAssigneeUidField(contextObType),
      ],
    );
    if (contextualUid.isNotEmpty) {
      return contextualUid;
    }

    final genericUid = pick(const <String>[
      'assignedTo',
      'assigned_to',
      'assignedToUid',
      'assigned_to_uid',
      'assignedtouid',
      'assignee_uid',
      'owner_uid',
      'owner_id',
      'assigned_uid',
    ]);
    if (genericUid.isNotEmpty) {
      return genericUid;
    }

    final latestHistory = _latestAssignmentHistoryEntry(data);
    return _fieldTextFromAny(latestHistory?['toUid']);
  }

  String _assignedNameForLeadData(
    Map<String, dynamic> data, {
    String obTypeContext = '',
  }) {
    final contextObType =
        obTypeContext.trim().isEmpty ? _leadObContext(data) : obTypeContext;
    final uid = _assignedUidForLeadData(
      data,
      obTypeContext: contextObType,
    );
    Map<String, dynamic>? normalizedData;

    String pick(List<String> keys) {
      if (keys.isEmpty) {
        return '';
      }
      final directValue = _firstNonEmptyLeadField(data, keys);
      if (directValue.isNotEmpty) {
        return directValue;
      }
      normalizedData ??= _normalizedLeadData(data);
      return _firstNonEmptyLeadField(
        data,
        keys,
        normalizedData: normalizedData,
      );
    }

    final contextualName = pick(
      <String>[
        ..._contextualAssigneeNameFallbackKeys(contextObType),
        _obAssigneeNameField(contextObType),
      ],
    );
    if (contextualName.isNotEmpty &&
        !_isPlaceholderOwnerLabel(contextualName)) {
      return contextualName;
    }

    final genericName = pick(const <String>[
      'assignedToName',
      'assigned_to_name',
      'assignee_name',
      'owner_name',
    ]);
    if (genericName.isNotEmpty && !_isPlaceholderOwnerLabel(genericName)) {
      return genericName;
    }

    final latestHistory = _latestAssignmentHistoryEntry(data);
    final historyName = _fieldTextFromAny(latestHistory?['toName']);
    if (historyName.isNotEmpty && !_isPlaceholderOwnerLabel(historyName)) {
      return historyName;
    }

    if (uid.isNotEmpty) {
      return _assigneeLabelByUid(uid, fallback: uid);
    }

    final directAssignedName = _fieldTextFromAny(data['assignedToName']);
    return directAssignedName.isNotEmpty ? directAssignedName : historyName;
  }

  List<_CrmDataOwnerFilterOption> _buildSharedDataOwnerOptions(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final visibleOwnerIds = _visibleSharedDataOwnerIds()
        .map((token) {
          final resolvedUid = _resolveAssigneeUidToken(token);
          return resolvedUid.isNotEmpty ? resolvedUid : token.trim();
        })
        .where((token) => token.isNotEmpty)
        .toSet();
    final labelByUid = <String, String>{};

    for (final ownerUid in visibleOwnerIds) {
      labelByUid[ownerUid] = _assigneeLabelByUid(
        ownerUid,
        fallback: ownerUid,
      );
    }

    for (final doc in docs) {
      final rawOwnerUid = _assignedUidForLeadDoc(doc);
      final resolvedOwnerUid = _resolveAssigneeUidToken(rawOwnerUid);
      final ownerUid =
          resolvedOwnerUid.isNotEmpty ? resolvedOwnerUid : rawOwnerUid;
      if (ownerUid.isEmpty) {
        continue;
      }
      final isUnknownOwner = !visibleOwnerIds.contains(ownerUid);
      if (isUnknownOwner && !_canManageAll) {
        continue;
      }
      final ownerName = _assignedNameForLeadDoc(doc);
      final hasUsefulOwnerName = !_isPlaceholderOwnerLabel(ownerName);
      final currentLabel = labelByUid[ownerUid] ?? '';

      if (currentLabel.trim().isEmpty) {
        labelByUid[ownerUid] = hasUsefulOwnerName ? ownerName : ownerUid;
        continue;
      }
      if (_isPlaceholderOwnerLabel(currentLabel) && hasUsefulOwnerName) {
        labelByUid[ownerUid] = ownerName;
      }
    }

    final options = <_CrmDataOwnerFilterOption>[];
    if (_canManageAll) {
      options.add(
        const _CrmDataOwnerFilterOption(
          uid: _allDataOwnerFilterUid,
          label: 'All Agents Data',
        ),
      );
    }
    if (!_canManageAll && visibleOwnerIds.contains(_uid)) {
      final selfName = labelByUid[_uid] ?? _name;
      options.add(
        _CrmDataOwnerFilterOption(uid: _uid, label: 'My Data ($selfName)'),
      );
    }

    final others =
        labelByUid.entries.where((entry) => entry.key != _uid).toList()
          ..sort(
            (a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()),
          );
    for (final entry in others) {
      options.add(
        _CrmDataOwnerFilterOption(uid: entry.key, label: entry.value),
      );
    }
    return options;
  }

  String _effectiveSharedDataOwnerUid(List<_CrmDataOwnerFilterOption> options) {
    if (options.isEmpty) {
      return '';
    }
    if (_canManageAll) {
      final selectedIndex = options.indexWhere(
        (item) => item.uid == _sharedDataOwnerFilterUid,
      );
      if (selectedIndex >= 0) {
        return options[selectedIndex].uid;
      }
      final allIndex = options.indexWhere(
        (item) => item.uid == _allDataOwnerFilterUid,
      );
      if (allIndex >= 0) {
        return options[allIndex].uid;
      }
      return options.first.uid;
    }
    final selectedRawUid = _currentSharedOwnerSelectionToken();
    final selectedCanonicalUid = _resolveAssigneeUidToken(selectedRawUid);
    final selectedIndex = options.indexWhere(
      (item) =>
          item.uid == selectedRawUid ||
          (selectedCanonicalUid.isNotEmpty && item.uid == selectedCanonicalUid),
    );
    if (selectedIndex >= 0) {
      return options[selectedIndex].uid;
    }
    if (_employeeNeedsSharedDataSelection) {
      return '';
    }
    if (selectedRawUid.isNotEmpty) {
      return selectedCanonicalUid.isNotEmpty
          ? selectedCanonicalUid
          : selectedRawUid;
    }
    final allIndex = options.indexWhere(
      (item) => item.uid == _allDataOwnerFilterUid,
    );
    if (allIndex >= 0 && _supportsSharedDataOwnerFilter) {
      return options[allIndex].uid;
    }
    final selfIndex = options.indexWhere((item) => item.uid == _uid);
    if (selfIndex >= 0) {
      return options[selfIndex].uid;
    }
    return options.first.uid;
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filterBySharedDataOwner(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String ownerUid,
  ) {
    final cleanOwnerUid = ownerUid.trim();
    if (cleanOwnerUid.isEmpty || cleanOwnerUid == _allDataOwnerFilterUid) {
      return docs;
    }
    return docs
        .where(
          (doc) => _matchesSelectedOwnerForDoc(
            doc,
            selectedOwnerUid: cleanOwnerUid,
            obTypeFilter: _obTypeFilter,
          ),
        )
        .toList();
  }

  String _normalizeFieldKey(String raw) {
    var normalized = raw.trim().toLowerCase();
    normalized = normalized.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    normalized = normalized.replaceAll(RegExp(r'_+'), '_');
    while (normalized.startsWith('_')) {
      normalized = normalized.substring(1);
    }
    while (normalized.endsWith('_')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  String _safeObType(String raw) {
    final normalized = raw.trim().toUpperCase().replaceAll('-', '_');
    if (normalized == 'PRE' || normalized == 'PRE_OB') {
      return 'PRE_OB';
    }
    if (normalized == 'PRE_OB_ZEPTO' ||
        normalized == 'PRE_ZEPTO' ||
        normalized == 'PREOBZEPTO' ||
        normalized == 'PREOB_ZEPTO' ||
        normalized == 'PRE_OBZEPTO' ||
        normalized == 'ZEPTO' ||
        normalized == 'ZEPTO_PRE_OB') {
      return 'PRE_OB_ZEPTO';
    }
    if (normalized == 'POST' || normalized == 'POST_OB') {
      return 'POST_OB';
    }
    if (normalized == 'FOD' ||
        normalized == 'TRACKER' ||
        normalized == 'ORDER_TRACKER' ||
        normalized == 'FOD_TRACKER') {
      return 'FOD_TRACKER';
    }
    return 'ALL';
  }

  List<CrmProjectConfig> _enabledCrmProjects() {
    return _crmProjects
        .where((project) => project.enabled)
        .toList(growable: false);
  }

  String _effectiveProjectTypeForConfig(CrmProjectConfig project) {
    final configuredType = project.projectType.trim().toUpperCase();
    if (configuredType == 'BLINKIT' || configuredType == 'ZEPTO') {
      return configuredType;
    }
    return _projectTypeFromText('${project.id} ${project.name}');
  }

  bool _needsVirtualProjectType(String projectType) {
    final safeType = projectType.trim().toUpperCase();
    if (safeType != 'BLINKIT' && safeType != 'ZEPTO') {
      return false;
    }
    for (final project in _enabledCrmProjects()) {
      if (project.id == safeType) {
        return false;
      }
      if (_effectiveProjectTypeForConfig(project) == safeType) {
        return false;
      }
    }
    return true;
  }

  CrmProjectConfig? _crmProjectById(String projectId) {
    final safeId = projectId.trim().toUpperCase();
    if (safeId.isEmpty) {
      return null;
    }
    for (final project in _enabledCrmProjects()) {
      if (project.id == safeId) {
        return project;
      }
    }
    return null;
  }

  String _normalizeProjectId(String raw) {
    final clean = raw.trim().toUpperCase();
    if (clean.isEmpty) {
      return '';
    }
    return clean
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  String _projectIdForDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final normalized = _normalizedLeadDataForDoc(doc);
    final keys = <String>[
      'project_id',
      'projectid',
      'crm_project_id',
      'dataset_project_id',
      'project_key',
      'project_code',
    ];
    for (final key in keys) {
      final value = _valueFromNormalized(normalized, key);
      final id = _normalizeProjectId(value);
      if (id.isNotEmpty) {
        return id;
      }
    }
    return '';
  }

  List<CrmProjectChipConfig> _enabledChipsForProject(String projectId) {
    final project = _crmProjectById(projectId);
    if (project == null) {
      return const <CrmProjectChipConfig>[];
    }
    return project.chips.where((chip) => chip.enabled).toList(growable: false);
  }

  List<String> _uploadHeadersForProject(String projectId) {
    final project = _crmProjectById(projectId);
    if (project == null || project.uploadHeaders.isEmpty) {
      return const <String>[];
    }
    return project.uploadHeaders
        .map((item) => _normalizeFieldKey(item))
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  String _uploadObTypeForProject(String projectId) {
    final project = _crmProjectById(projectId);
    if (project == null) {
      return 'AUTO';
    }
    final obType = _safeObType(project.uploadObType);
    if (obType == 'ALL') {
      return 'AUTO';
    }
    return obType;
  }

  CrmProjectChipConfig? _activeProjectChipConfig() {
    final activeChipId = _activeProjectChipId.trim().toUpperCase();
    if (activeChipId.isEmpty) {
      return null;
    }
    final projectId = _normalizedCrmProjectFilter(_crmProjectFilter);
    for (final chip in _enabledChipsForProject(projectId)) {
      if (chip.id == activeChipId) {
        return chip;
      }
    }
    return null;
  }

  bool _matchesProjectRule({
    required CrmProjectFilterRule rule,
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Map<String, dynamic>? normalizedData,
  }) {
    final key = rule.fieldKey.trim();
    if (key.isEmpty) {
      return true;
    }
    final normalized = normalizedData ?? _normalizedLeadDataForDoc(doc);
    final fromNormalized = _valueFromNormalized(normalized, key);
    final fromRaw = _text(doc.data()[key]);
    final actual = fromNormalized.isNotEmpty ? fromNormalized : fromRaw;
    final expected = rule.value.trim();
    final operatorType = rule.operatorType.trim().toLowerCase();
    final actualLower = actual.toLowerCase();
    final expectedLower = expected.toLowerCase();

    if (operatorType == 'is_empty') {
      return actual.trim().isEmpty;
    }
    if (operatorType == 'is_not_empty') {
      return actual.trim().isNotEmpty;
    }
    if (operatorType == 'not_equals') {
      return actualLower != expectedLower;
    }
    if (operatorType == 'contains') {
      return actualLower.contains(expectedLower);
    }
    if (operatorType == 'not_contains') {
      return !actualLower.contains(expectedLower);
    }
    if (operatorType == 'starts_with') {
      return actualLower.startsWith(expectedLower);
    }
    if (operatorType == 'ends_with') {
      return actualLower.endsWith(expectedLower);
    }
    return actualLower == expectedLower;
  }

  bool _matchesProjectRuleSet({
    required List<CrmProjectFilterRule> rules,
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    Map<String, dynamic>? normalizedData,
  }) {
    if (rules.isEmpty) {
      return true;
    }
    final normalized = normalizedData ?? _normalizedLeadDataForDoc(doc);
    for (final rule in rules) {
      if (!_matchesProjectRule(
        rule: rule,
        doc: doc,
        normalizedData: normalized,
      )) {
        return false;
      }
    }
    return true;
  }

  bool _matchesAssignmentCategoryForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    required String assignmentCategoryFilter,
  }) {
    final category = assignmentCategoryFilter.trim().toUpperCase();
    if (category.isEmpty || category == 'ALL') {
      return true;
    }
    final data = doc.data();
    final assignedUid = _assignedUidForLeadData(data);
    final preAssignedUid = _assignedUidForLeadData(
      data,
      obTypeContext: 'PRE_OB',
    );
    final postAssignedUid = _assignedUidForLeadData(
      data,
      obTypeContext: 'POST_OB',
    );
    final isPreObLead = _leadHasObTypeForDoc(doc, 'PRE_OB');
    final isPostObLead = _leadHasObTypeForDoc(doc, 'POST_OB');
    if (category == 'UNASSIGNED') {
      return assignedUid.isEmpty;
    }
    if (category == 'ASSIGNED') {
      return assignedUid.isNotEmpty;
    }
    if (category == 'PRE_OB_ASSIGNED') {
      return isPreObLead && preAssignedUid.isNotEmpty;
    }
    if (category == 'POST_OB_ASSIGNED') {
      return isPostObLead && postAssignedUid.isNotEmpty;
    }
    if (category == 'PRE_OB_UNASSIGNED') {
      return isPreObLead && preAssignedUid.isEmpty;
    }
    if (category == 'POST_OB_UNASSIGNED') {
      return isPostObLead && postAssignedUid.isEmpty;
    }
    if (category == 'IMPORTANT') {
      return _isImportantLead(data);
    }
    return true;
  }

  bool _matchesProjectConfigForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    CrmProjectConfig project,
  ) {
    final explicitProjectId = _projectIdForDoc(doc);
    if (explicitProjectId.isNotEmpty) {
      return explicitProjectId == project.id;
    }
    final effectiveProjectType = _effectiveProjectTypeForConfig(project);
    if (effectiveProjectType.isNotEmpty) {
      if (_projectTypeForDoc(doc) != effectiveProjectType) {
        return false;
      }
    }
    if (project.rules.isEmpty) {
      return effectiveProjectType.isNotEmpty;
    }
    return _matchesProjectRuleSet(
      rules: project.rules,
      doc: doc,
    );
  }

  bool _matchesChipConfigForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    CrmProjectChipConfig chip,
  ) {
    final data = doc.data();
    final status = _normalizedStatus(_text(data['status'], fallback: 'NEW'));
    final chipStatus = _normalizedStatus(chip.statusFilter);
    if (chipStatus != 'ALL' && status != chipStatus) {
      return false;
    }
    final primaryObType = _detectObTypeForDoc(doc);
    if (!_obTypeMatchesFilterValue(
      actualObType: primaryObType,
      filterObType: chip.obTypeFilter,
      includePreObFamily: false,
    )) {
      return false;
    }
    if (!_matchesAssignmentCategoryForDoc(
      doc,
      assignmentCategoryFilter: chip.assignmentCategoryFilter,
    )) {
      return false;
    }
    final remarkFilter = chip.postObRemarkFilter.trim().toUpperCase();
    if (remarkFilter.isNotEmpty && remarkFilter != 'ALL') {
      if (!_leadHasObTypeForDoc(doc, 'POST_OB')) {
        return false;
      }
      final latestRemark = _latestPostObRemarkForLead(
        leadDoc: doc,
        remarkSequencesByLead: const <String, List<Map<String, dynamic>>>{},
      );
      if (_normalizePostObRemarkLabel(latestRemark) != remarkFilter) {
        return false;
      }
    }
    return _matchesProjectRuleSet(rules: chip.rules, doc: doc);
  }

  bool _matchesActiveProjectChipForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final chip = _activeProjectChipConfig();
    if (chip == null) {
      return true;
    }
    return _matchesChipConfigForDoc(doc, chip);
  }

  String _normalizedCrmProjectFilter(String raw) {
    final candidate = raw.trim().toUpperCase();
    if (candidate == 'BLINKIT' || candidate == 'ZEPTO') {
      return candidate;
    }
    final projects = _enabledCrmProjects();
    for (final project in projects) {
      if (project.id == candidate) {
        return project.id;
      }
    }
    if (projects.isNotEmpty) {
      if (_needsVirtualProjectType('BLINKIT')) {
        return 'BLINKIT';
      }
      return projects.first.id;
    }
    return candidate == 'ZEPTO' ? 'ZEPTO' : 'BLINKIT';
  }

  String _projectTypeFromText(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) {
      return '';
    }
    final hasZepto = normalized.contains('zepto');
    final hasBlinkit = normalized.contains('blinkit');
    if (hasZepto && !hasBlinkit) {
      return 'ZEPTO';
    }
    if (hasBlinkit && !hasZepto) {
      return 'BLINKIT';
    }
    return '';
  }

  String _projectTypeForDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final normalized = _normalizedLeadData(data);
    final explicitProjectKeys = <String>[
      'project_id',
      'projectid',
      'crm_project_id',
      'dataset_project_id',
      'project_type',
      'project',
      'project_name',
      'dataset_project',
      'client_project',
      'project_label',
      'projectType',
    ];
    for (final key in explicitProjectKeys) {
      final resolved =
          _projectTypeFromText(_valueFromNormalized(normalized, key));
      if (resolved.isNotEmpty) {
        return resolved;
      }
    }

    final sourceLikeKeys = <String>['source', 'company', 'client', 'brand'];
    for (final key in sourceLikeKeys) {
      final resolved =
          _projectTypeFromText(_valueFromNormalized(normalized, key));
      if (resolved.isNotEmpty) {
        return resolved;
      }
    }

    final explicitObType =
        _safeObType(_valueFromNormalized(normalized, 'ob_type'));
    if (explicitObType == 'PRE_OB_ZEPTO') {
      return 'ZEPTO';
    }

    int markerScore(Set<String> markers) {
      var score = 0;
      for (final marker in markers) {
        if (_hasMeaningfulNormalizedValue(normalized, marker)) {
          score += 1;
        }
      }
      return score;
    }

    final zeptoScore = markerScore(_preObZeptoMarkerFields);
    final blinkitScore = markerScore(_preObMarkerFields) +
        markerScore(_postObMarkerFields) +
        markerScore(_fodTrackerMarkerFields);
    if (zeptoScore > 0 && blinkitScore == 0) {
      return 'ZEPTO';
    }
    if (blinkitScore > 0) {
      return 'BLINKIT';
    }
    if (explicitObType != 'ALL') {
      return 'BLINKIT';
    }

    return _detectObTypeForDoc(doc) == 'PRE_OB_ZEPTO' ? 'ZEPTO' : 'BLINKIT';
  }

  bool _matchesProjectFilterForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    String? projectFilter,
  }) {
    final filter =
        _normalizedCrmProjectFilter(projectFilter ?? _crmProjectFilter);
    final configuredProject = _crmProjectById(filter);
    if (configuredProject != null) {
      return _matchesProjectConfigForDoc(doc, configuredProject);
    }
    return _projectTypeForDoc(doc) == filter;
  }

  bool _obTypeMatchesFilterValue({
    required String actualObType,
    required String filterObType,
    bool includePreObFamily = false,
  }) {
    final safeActual = _safeObType(actualObType);
    final safeFilter = _safeObType(filterObType);
    if (safeFilter == 'ALL') {
      return true;
    }
    if (safeActual == safeFilter) {
      return true;
    }
    if (includePreObFamily &&
        safeFilter == 'PRE_OB' &&
        safeActual == 'PRE_OB_ZEPTO') {
      return true;
    }
    return false;
  }

  String _resolvedSmartfloAuthLoginUrl(String rawUrl) {
    final fallback = SmartfloClickToCallService.defaultAuthLoginUrl;
    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) {
      return fallback;
    }
    try {
      final parsed = Uri.parse(cleanUrl);
      final path = parsed.path.toLowerCase();
      if (path.contains('/auth/login')) {
        return parsed.toString();
      }
    } catch (_) {}
    return fallback;
  }

  String _resolvedGoogleSheetCsvUrl(String rawUrl) {
    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) {
      return '';
    }
    try {
      final parsed = Uri.parse(cleanUrl);
      final host = parsed.host.toLowerCase();
      final path = parsed.path;
      final gid = parsed.queryParameters['gid'] ??
          (() {
            final fragment = parsed.fragment.trim();
            if (fragment.startsWith('gid=')) {
              return fragment.substring(4).trim();
            }
            return '';
          })();
      if (host != 'docs.google.com' || !path.contains('/spreadsheets/d/')) {
        return cleanUrl;
      }

      final idMatch =
          RegExp(r'/spreadsheets/d/([a-zA-Z0-9\-_]+)').firstMatch(path);
      final sheetId = idMatch?.group(1)?.trim() ?? '';
      if (sheetId.isEmpty) {
        return cleanUrl;
      }

      return Uri(
        scheme: 'https',
        host: 'docs.google.com',
        path: '/spreadsheets/d/$sheetId/export',
        queryParameters: <String, String>{
          'format': 'csv',
          if (gid.isNotEmpty) 'gid': gid,
        },
      ).toString();
    } catch (_) {
      return cleanUrl;
    }
  }

  String _googleSheetIdFromUrl(String rawUrl) {
    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) {
      return '';
    }
    try {
      final parsed = Uri.parse(cleanUrl);
      final idMatch =
          RegExp(r'/spreadsheets/d/([a-zA-Z0-9\-_]+)').firstMatch(parsed.path);
      return idMatch?.group(1)?.trim() ?? '';
    } catch (_) {
      return '';
    }
  }

  String _googleSheetGidFromUrl(String rawUrl) {
    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) {
      return '';
    }
    try {
      final parsed = Uri.parse(cleanUrl);
      final gidFromQuery = _text(parsed.queryParameters['gid']);
      if (gidFromQuery.isNotEmpty) {
        return gidFromQuery;
      }
      final fragment = parsed.fragment.trim();
      if (fragment.startsWith('gid=')) {
        return fragment.substring(4).trim();
      }
    } catch (_) {}
    return '';
  }

  Future<String> _fetchGoogleSheetCsvViaApi({
    required String sheetId,
    required String gid,
    required String oauthToken,
  }) async {
    final authHeaders = <String, String>{
      'accept': 'application/json',
      'authorization': 'Bearer $oauthToken',
    };

    final metaUri = Uri.https(
      'sheets.googleapis.com',
      '/v4/spreadsheets/$sheetId',
      const <String, String>{
        'fields': 'sheets(properties(sheetId,title,index))',
      },
    );
    final metaResponse = await http.get(metaUri, headers: authHeaders).timeout(
          const Duration(seconds: 45),
        );
    if (metaResponse.statusCode < 200 || metaResponse.statusCode >= 300) {
      throw Exception(
        'Private sheet auth failed (${metaResponse.statusCode}). Valid Google OAuth token do aur sheet access check karo.',
      );
    }
    final metaBody = utf8.decode(metaResponse.bodyBytes, allowMalformed: true);
    final metaJson = jsonDecode(metaBody);
    final sheets =
        (metaJson is Map ? metaJson['sheets'] : null) as List<dynamic>? ??
            const <dynamic>[];
    if (sheets.isEmpty) {
      throw Exception('Google Sheet metadata empty hai.');
    }

    Map<String, dynamic>? selectedSheet;
    if (gid.isNotEmpty) {
      final gidAsInt = int.tryParse(gid);
      if (gidAsInt != null) {
        for (final item in sheets) {
          if (item is! Map) {
            continue;
          }
          final properties = (item['properties'] is Map
                  ? item['properties']
                  : null) as Map<dynamic, dynamic>? ??
              const <dynamic, dynamic>{};
          final sheetIdValue = properties['sheetId'];
          if (sheetIdValue is num && sheetIdValue.toInt() == gidAsInt) {
            selectedSheet = <String, dynamic>{
              for (final entry in properties.entries)
                entry.key.toString(): entry.value,
            };
            break;
          }
        }
      }
    }

    selectedSheet ??= (sheets.first is Map
                ? ((sheets.first as Map)['properties'] as Map?)
                : null)
            ?.map(
          (key, value) => MapEntry(key.toString(), value),
        ) ??
        <String, dynamic>{};

    final title = _text(selectedSheet['title']);
    if (title.isEmpty) {
      throw Exception('Sheet title resolve nahi hua.');
    }

    final range = Uri.encodeComponent(title);
    final valuesUri = Uri.https(
      'sheets.googleapis.com',
      '/v4/spreadsheets/$sheetId/values/$range',
      const <String, String>{
        'majorDimension': 'ROWS',
        'valueRenderOption': 'FORMATTED_VALUE',
        'dateTimeRenderOption': 'FORMATTED_STRING',
      },
    );
    final valuesResponse =
        await http.get(valuesUri, headers: authHeaders).timeout(
              const Duration(seconds: 45),
            );
    if (valuesResponse.statusCode < 200 || valuesResponse.statusCode >= 300) {
      throw Exception(
        'Private sheet values fetch failed (${valuesResponse.statusCode}).',
      );
    }
    final valuesBody =
        utf8.decode(valuesResponse.bodyBytes, allowMalformed: true);
    final valuesJson = jsonDecode(valuesBody);
    final values =
        (valuesJson is Map ? valuesJson['values'] : null) as List<dynamic>? ??
            const <dynamic>[];
    if (values.isEmpty) {
      throw Exception('Private sheet me koi row data nahi mila.');
    }

    var maxColumns = 0;
    final rows = <List<String>>[];
    for (final rawRow in values) {
      if (rawRow is! List) {
        continue;
      }
      final row = rawRow.map((cell) => _textFromAny(cell)).toList();
      maxColumns = math.max(maxColumns, row.length);
      rows.add(row);
    }
    if (rows.isEmpty || maxColumns == 0) {
      throw Exception('Private sheet rows parse nahi hui.');
    }

    final buffer = StringBuffer();
    for (final row in rows) {
      final padded = List<String>.generate(
        maxColumns,
        (index) => index < row.length ? row[index] : '',
      );
      buffer.writeln(padded.map(_csvCell).join(','));
    }
    final csvText = buffer.toString().trim();
    if (csvText.isEmpty) {
      throw Exception('Private sheet CSV empty hai.');
    }
    return csvText;
  }

  Future<String> _fetchGoogleSheetCsvText(
    String rawUrl, {
    String oauthToken = '',
  }) async {
    final cleanToken = oauthToken.trim();
    final sheetId = _googleSheetIdFromUrl(rawUrl);
    if (cleanToken.isNotEmpty && sheetId.isNotEmpty) {
      final gid = _googleSheetGidFromUrl(rawUrl);
      return _fetchGoogleSheetCsvViaApi(
        sheetId: sheetId,
        gid: gid,
        oauthToken: cleanToken,
      );
    }

    final csvUrl = _resolvedGoogleSheetCsvUrl(rawUrl);
    if (csvUrl.isEmpty) {
      throw Exception('Google Sheet URL required hai.');
    }
    Uri uri;
    try {
      uri = Uri.parse(csvUrl);
    } catch (_) {
      throw Exception('Google Sheet URL invalid hai.');
    }

    final response = await http.get(
      uri,
      headers: const <String, String>{
        'accept': 'text/csv, text/plain, */*',
      },
    ).timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Google Sheet fetch failed (${response.statusCode}). Private sheet ke liye OAuth token use karo.',
      );
    }

    final csvText =
        utf8.decode(response.bodyBytes, allowMalformed: true).trim();
    if (csvText.isEmpty) {
      throw Exception('Google Sheet se koi CSV data nahi mila.');
    }
    final head = csvText.substring(0, math.min(120, csvText.length));
    if (head.toLowerCase().contains('<html') ||
        head.toLowerCase().contains('<!doctype')) {
      throw Exception(
        'Google Sheet private hai. OAuth token field me token dekar fetch karo.',
      );
    }
    return csvText;
  }

  Map<String, dynamic> _normalizedLeadData(Map<String, dynamic> data) {
    final normalized = <String, dynamic>{};
    data.forEach((key, value) {
      final normalizedKey = _normalizeFieldKey(key.toString());
      if (normalizedKey.isNotEmpty) {
        normalized[normalizedKey] = value;
      }
    });

    if (normalized.containsKey('followupodate') &&
        !normalized.containsKey('follow_up_date')) {
      normalized['follow_up_date'] = normalized['followupodate'];
    }
    if (normalized.containsKey('followup_date') &&
        !normalized.containsKey('follow_up_date')) {
      normalized['follow_up_date'] = normalized['followup_date'];
    }
    if (normalized.containsKey('leadexpiredate') &&
        !normalized.containsKey('lead_expire_date')) {
      normalized['lead_expire_date'] = normalized['leadexpiredate'];
    }
    if (normalized.containsKey('driverphonenumber') &&
        !normalized.containsKey('driver_phone_number')) {
      normalized['driver_phone_number'] = normalized['driverphonenumber'];
    }
    if (normalized.containsKey('number') &&
        !normalized.containsKey('driver_phone_number')) {
      normalized['driver_phone_number'] = normalized['number'];
    }
    if (normalized.containsKey('feid') && !normalized.containsKey('fe_id')) {
      normalized['fe_id'] = normalized['feid'];
    }
    if (normalized.containsKey('lifetimeorder') &&
        !normalized.containsKey('lifetime_orders')) {
      normalized['lifetime_orders'] = normalized['lifetimeorder'];
    }
    if (normalized.containsKey('lifetime_order') &&
        !normalized.containsKey('lifetime_orders')) {
      normalized['lifetime_orders'] = normalized['lifetime_order'];
    }
    if (normalized.containsKey('lifetimeorders') &&
        !normalized.containsKey('lifetime_orders')) {
      normalized['lifetime_orders'] = normalized['lifetimeorders'];
    }
    if (normalized.containsKey('life_time_orders') &&
        !normalized.containsKey('lifetime_orders')) {
      normalized['lifetime_orders'] = normalized['life_time_orders'];
    }

    return normalized;
  }

  String _textFromAny(dynamic raw) {
    if (raw == null) {
      return '';
    }
    if (raw is Timestamp) {
      return _dateTimeLabel(raw.toDate());
    }
    if (raw is DateTime) {
      return _dateTimeLabel(raw);
    }
    if (raw is num) {
      return raw.toString();
    }
    if (raw is bool) {
      return raw ? 'Yes' : 'No';
    }
    return raw.toString().trim();
  }

  String _valueFromNormalized(
    Map<String, dynamic> normalizedData,
    String fieldKey,
  ) {
    final key = _normalizeFieldKey(fieldKey);
    if (key.isEmpty) {
      return '';
    }
    return _textFromAny(normalizedData[key]);
  }

  bool _hasMeaningfulNormalizedValue(
    Map<String, dynamic> normalizedData,
    String fieldKey,
  ) {
    final value = _valueFromNormalized(normalizedData, fieldKey).trim();
    if (value.isEmpty) {
      return false;
    }
    final normalized = value.toLowerCase();
    return normalized != '-' &&
        normalized != 'null' &&
        normalized != 'na' &&
        normalized != 'n/a' &&
        normalized != 'none';
  }

  bool _isPhoneLikeField(String fieldKey) {
    final key = _normalizeFieldKey(fieldKey);
    return key == 'phone' ||
        key == 'phone_number' ||
        key == 'mobile' ||
        key == 'mobile_number' ||
        key == 'contact_number' ||
        key == 'driver_phone_number' ||
        key == 'number';
  }

  bool _looksLikePhoneValue(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 10;
  }

  String _displayPhoneHidden(String value) {
    if (value.trim().isEmpty || value.trim() == '-') {
      return '-';
    }
    return 'Hidden';
  }

  String _redactedValueForField({
    required String fieldKey,
    required String value,
  }) {
    if (_isPhoneLikeField(fieldKey)) {
      return _displayPhoneHidden(value);
    }
    return value;
  }

  String _detectObTypeFromNormalized(Map<String, dynamic> normalizedData) {
    final explicitType = _valueFromNormalized(normalizedData, 'ob_type');
    if (explicitType.isNotEmpty) {
      return _safeObType(explicitType);
    }

    final fallbackTypeFields = <String>[
      'ob_category',
      'dataset_type',
      'lead_type',
      'data_type',
      'pipeline_type',
    ];
    for (final field in fallbackTypeFields) {
      final rawType = _valueFromNormalized(normalizedData, field);
      final obType = _safeObType(rawType);
      if (obType != 'ALL') {
        return obType;
      }
    }

    var preZeptoCount = 0;
    for (final field in _preObZeptoFields) {
      if (_hasMeaningfulNormalizedValue(normalizedData, field)) {
        preZeptoCount += 1;
      }
    }

    var postCount = 0;
    for (final field in _postObFields) {
      if (_hasMeaningfulNormalizedValue(normalizedData, field)) {
        postCount += 1;
      }
    }

    var preCount = 0;
    for (final field in _preObFields) {
      if (_hasMeaningfulNormalizedValue(normalizedData, field)) {
        preCount += 1;
      }
    }

    var trackerCount = 0;
    for (final field in _fodTrackerFields) {
      if (_hasMeaningfulNormalizedValue(normalizedData, field)) {
        trackerCount += 1;
      }
    }

    if (postCount == 0 &&
        preCount == 0 &&
        preZeptoCount == 0 &&
        trackerCount == 0) {
      return 'ALL';
    }

    if (preZeptoCount >= trackerCount &&
        preZeptoCount >= postCount &&
        preZeptoCount >= preCount) {
      return 'PRE_OB_ZEPTO';
    }
    if (trackerCount >= postCount && trackerCount >= preCount) {
      return 'FOD_TRACKER';
    }
    if (postCount >= preCount && postCount >= trackerCount) {
      return 'POST_OB';
    }
    return 'PRE_OB';
  }

  String _detectObType(Map<String, dynamic> data) {
    final normalizedData = _normalizedLeadData(data);
    return _detectObTypeFromNormalized(normalizedData);
  }

  String _leadPrimaryObType(Map<String, dynamic> data) {
    final normalizedData = _normalizedLeadData(data);
    int markerScore(Set<String> markers) {
      var score = 0;
      for (final marker in markers) {
        if (_hasMeaningfulNormalizedValue(normalizedData, marker)) {
          score += 1;
        }
      }
      return score;
    }

    final preZeptoScore = markerScore(_preObZeptoMarkerFields);
    final preScore = markerScore(_preObMarkerFields);
    final postScore = markerScore(_postObMarkerFields);
    final fodScore = markerScore(_fodTrackerMarkerFields);
    final explicitType = _safeObType(
      _valueFromNormalized(normalizedData, 'ob_type'),
    );
    final tagsRaw = data['obTypeTags'];
    final tagSet = <String>{};
    if (tagsRaw is Iterable) {
      for (final item in tagsRaw) {
        final type = _safeObType(_text(item));
        if (type != 'ALL') {
          tagSet.add(type);
        }
      }
    }
    final singleTagType = tagSet.length == 1 ? tagSet.first : 'ALL';

    final inferredType = _detectObTypeFromNormalized(normalizedData);
    final maxScore = math.max(
      preZeptoScore,
      math.max(preScore, math.max(postScore, fodScore)),
    );
    if (maxScore > 0) {
      final candidates = <String>[];
      if (preZeptoScore == maxScore) {
        candidates.add('PRE_OB_ZEPTO');
      }
      if (preScore == maxScore) {
        candidates.add('PRE_OB');
      }
      if (postScore == maxScore) {
        candidates.add('POST_OB');
      }
      if (fodScore == maxScore) {
        candidates.add('FOD_TRACKER');
      }
      if (candidates.length == 1) {
        return candidates.first;
      }
      if (explicitType != 'ALL' && candidates.contains(explicitType)) {
        return explicitType;
      }
      if (singleTagType != 'ALL' && candidates.contains(singleTagType)) {
        return singleTagType;
      }
      if (inferredType != 'ALL' && candidates.contains(inferredType)) {
        return inferredType;
      }
      if (candidates.contains('PRE_OB_ZEPTO')) {
        return 'PRE_OB_ZEPTO';
      }
      if (candidates.contains('POST_OB')) {
        return 'POST_OB';
      }
      if (candidates.contains('PRE_OB')) {
        return 'PRE_OB';
      }
      if (candidates.contains('FOD_TRACKER')) {
        return 'FOD_TRACKER';
      }
    }

    if (explicitType != 'ALL') {
      return explicitType;
    }
    if (singleTagType != 'ALL') {
      return singleTagType;
    }
    if (inferredType != 'ALL') {
      return inferredType;
    }
    return 'ALL';
  }

  String _obFieldLabel(String key) {
    final words = _normalizeFieldKey(key)
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) {
      if (part == 'id' || part == 'ob' || part == 'qc' || part == 'pan') {
        return part.toUpperCase();
      }
      return part.substring(0, 1).toUpperCase() + part.substring(1);
    }).toList();
    return words.join(' ');
  }

  List<MapEntry<String, String>> _extractObFieldPairs(
    Map<String, dynamic> data, {
    int maxPairs = 8,
    bool redactValues = true,
  }) {
    final obType = _detectObType(data);
    if (obType == 'ALL') {
      return const <MapEntry<String, String>>[];
    }

    final normalizedData = _normalizedLeadData(data);
    final targetFields = obType == 'POST_OB'
        ? _postObFields
        : obType == 'FOD_TRACKER'
            ? _fodTrackerFields
            : obType == 'PRE_OB_ZEPTO'
                ? _preObZeptoFields
                : _preObFields;
    final pairs = <MapEntry<String, String>>[];
    for (final field in targetFields) {
      if (_isPhoneLikeField(field)) {
        continue;
      }
      final value = _valueFromNormalized(normalizedData, field);
      if (value.isEmpty || value == '-') {
        continue;
      }
      final displayValue = redactValues
          ? _redactedValueForField(fieldKey: field, value: value)
          : value;
      pairs.add(MapEntry<String, String>(_obFieldLabel(field), displayValue));
      if (maxPairs > 0 && pairs.length >= maxPairs) {
        break;
      }
    }
    return pairs;
  }

  List<String> _obInlineSequenceByType(String obType) {
    if (obType == 'POST_OB') {
      return _postObInlineSequence;
    }
    if (obType == 'FOD_TRACKER') {
      return _fodTrackerInlineSequence;
    }
    if (obType == 'PRE_OB_ZEPTO') {
      return _preObZeptoInlineSequence;
    }
    return _preObInlineSequence;
  }

  String _obSequenceTitle(String obType) {
    if (obType == 'POST_OB') {
      return 'Post OB Data (Sequence)';
    }
    if (obType == 'FOD_TRACKER') {
      return 'FOD Tracker Data (Sequence)';
    }
    if (obType == 'PRE_OB_ZEPTO') {
      return 'Pre OB Zepto Data (Sequence)';
    }
    return 'Pre OB Data (Sequence)';
  }

  List<MapEntry<String, String>> _obSequencePairs(
    Map<String, dynamic> data, {
    required String obType,
    bool redactValues = true,
  }) {
    if (obType == 'ALL') {
      return const <MapEntry<String, String>>[];
    }
    final normalizedData = _normalizedLeadData(data);
    final sequence = _obInlineSequenceByType(obType);
    final pairs = <MapEntry<String, String>>[];
    for (final field in sequence) {
      if (_isPhoneLikeField(field)) {
        continue;
      }
      final value = _valueFromNormalized(normalizedData, field);
      final safeValue = value.isEmpty
          ? '-'
          : redactValues
              ? _redactedValueForField(fieldKey: field, value: value)
              : value;
      pairs.add(MapEntry<String, String>(_obFieldLabel(field), safeValue));
    }
    return pairs;
  }

  String _obSequenceDataLine(
    Map<String, dynamic> data, {
    required String obType,
    bool redactValues = true,
  }) {
    final pairs = _obSequencePairs(
      data,
      obType: obType,
      redactValues: redactValues,
    );
    if (pairs.isEmpty) {
      return '-';
    }
    return pairs.map((entry) => '${entry.key}: ${entry.value}').join('   |   ');
  }

  String _postObInlineDataLine(
    Map<String, dynamic> data, {
    bool redactValues = true,
  }) {
    return _obSequenceDataLine(
      data,
      obType: 'POST_OB',
      redactValues: redactValues,
    );
  }

  DateTime? _toDate(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  String _dateTimeLabel(DateTime? value) {
    if (value == null) {
      return '-';
    }
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    final hh = value.hour.toString().padLeft(2, '0');
    final mm = value.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Color _statusColor(String statusRaw) {
    switch (statusRaw.toUpperCase()) {
      case 'NEW':
        return const Color(0xFF1D4ED8);
      case 'IN_PROGRESS':
        return const Color(0xFF7C3AED);
      case 'CONNECTED':
        return const Color(0xFF15803D);
      case 'NO_ANSWER':
        return const Color(0xFFB45309);
      case 'CALL_NOT_CONNECTED':
        return const Color(0xFFB45309);
      case 'CALLBACK':
        return const Color(0xFF0E7490);
      case 'FOLLOW_UP':
        return const Color(0xFF2563EB);
      case 'INTERESTED':
        return const Color(0xFF166534);
      case 'NOT_INTERESTED':
        return const Color(0xFFB91C1C);
      case 'CLOSED_WON':
        return const Color(0xFF166534);
      case 'CLOSED_LOST':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF475569);
    }
  }

  String _displayStatus(String statusRaw) {
    final status = _normalizedStatus(statusRaw);
    if (status.isEmpty) {
      return 'NEW';
    }
    return status.replaceAll('_', ' ');
  }

  String _normalizedStatus(String statusRaw) {
    final status = statusRaw.trim().toUpperCase();
    if (status == 'CLOSED_WON') {
      return 'INTERESTED';
    }
    if (status == 'CLOSED_LOST') {
      return 'NOT_INTERESTED';
    }
    if (status == 'NOT CONNECTED' || status == 'CALL NOT CONNECTED') {
      return 'CALL_NOT_CONNECTED';
    }
    if (status.isEmpty) {
      return 'NEW';
    }
    return status;
  }

  String _lifecycleStatusFromNormalized(Map<String, dynamic> normalized) {
    final lifecycleStatus = _valueFromNormalized(
      normalized,
      'lifecycle_status',
    );
    if (lifecycleStatus.isNotEmpty) {
      return lifecycleStatus;
    }
    return _valueFromNormalized(normalized, 'lifecycle');
  }

  bool _shouldShowObExtraFilters() {
    if (_obTypeFilter != 'ALL') {
      return _obTypeFilter == 'POST_OB' || _obTypeFilter == 'FOD_TRACKER';
    }
    return _assignmentCategoryFilter == 'POST_OB_ASSIGNED' ||
        _assignmentCategoryFilter == 'POST_OB_UNASSIGNED';
  }

  bool _shouldShowPreObExtraFilters() {
    if (_obTypeFilter != 'ALL') {
      return _obTypeFilter == 'PRE_OB';
    }
    return _assignmentCategoryFilter == 'PRE_OB_ASSIGNED' ||
        _assignmentCategoryFilter == 'PRE_OB_UNASSIGNED';
  }

  bool get _isNativeMobilePlatform {
    if (kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  bool _includeUnassignedAccessForCurrentUser() {
    if (!_canManageAll) {
      return false;
    }
    return _canWorkCrossEmployeeLeads &&
        (_crmCrossEmployeeWorkAll ||
            _crmCrossEmployeeWorkEmployeeIds.isNotEmpty);
  }

  int? _leadStreamLimitForCurrentUser() {
    if (_isNativeMobilePlatform) {
      return _mobileLeadsFirstPageSize;
    }
    if (kIsWeb) {
      return _webLeadStreamLimit;
    }
    return null;
  }

  bool get _shouldDeferWebLeadStreamLoad =>
      kIsWeb && _webLazyLoadEnabled && !_webLeadQueryArmed;

  void _markWebLoadRequested({bool resetLimit = false}) {
    if (!kIsWeb || !_webLazyLoadEnabled) {
      return;
    }
    _webLeadQueryArmed = true;
    if (resetLimit) {
      _webLeadStreamLimit = _webLeadStreamInitialLimit;
    }
  }

  void _requestWebLeadLoad({bool resetLimit = false}) {
    if (!kIsWeb || !_webLazyLoadEnabled) {
      return;
    }
    setState(() {
      _webPagedLeadError = '';
      _webPagedLeadMode = true;
      _webPagedLeadLoading = true;
      _markWebLoadRequested(resetLimit: resetLimit);
    });
    unawaited(_loadAllWebLeadsByPages(reset: true));
  }

  bool get _isEmployeeMobileOnDemandMode =>
      _isNativeMobilePlatform && !_canManageAll;

  bool get _shouldUseMobileDeferredCounts =>
      _isEmployeeMobileOnDemandMode && !_mobileLeadQueryArmed;

  int _expectedDeferredLoadTotalForFilters({
    required String assignmentCategoryFilter,
    required String statusFilter,
    required String obTypeFilter,
  }) {
    final activeChipId = _activeProjectChipId.trim().toUpperCase();
    if (activeChipId.isNotEmpty) {
      return _webProjectChipCounts[activeChipId] ?? 0;
    }
    if (assignmentCategoryFilter != 'ALL') {
      return _webAssignmentCounts[assignmentCategoryFilter] ?? 0;
    }
    if (statusFilter != 'ALL') {
      return _webStatusCounts[statusFilter] ?? 0;
    }
    if (obTypeFilter != 'ALL') {
      return _webObTypeCounts[obTypeFilter] ?? 0;
    }
    return _webTotalLeadCount;
  }

  String _deferredCountsScopeKey({
    required String queryUid,
    required String selectedOwnerUid,
    required bool includeUnassignedAccess,
  }) {
    return [
      queryUid.trim(),
      _role.trim().toLowerCase(),
      _canManageAll ? '1' : '0',
      includeUnassignedAccess ? '1' : '0',
      selectedOwnerUid.trim(),
      _normalizedCrmProjectFilter(_crmProjectFilter),
    ].join('|');
  }

  bool _applyDeferredCountsFromCache({
    required String cacheKey,
  }) {
    if (cacheKey.trim().isEmpty) {
      return false;
    }
    if (_webDeferredCountsCacheScopeKey != cacheKey) {
      return false;
    }
    final cachedAt = _webDeferredCountsCachedAt;
    if (cachedAt == null) {
      return false;
    }
    if (DateTime.now().difference(cachedAt) > _webDeferredCountsCacheTtl) {
      return false;
    }
    if (!mounted) {
      return true;
    }
    setState(() {
      _webStatusCounts = Map<String, int>.from(_webDeferredCountsCachedStatus);
      _webObTypeCounts = Map<String, int>.from(_webDeferredCountsCachedObType);
      _webAssignmentCounts =
          Map<String, int>.from(_webDeferredCountsCachedAssignment);
      _webProjectCounts =
          Map<String, int>.from(_webDeferredCountsCachedProject);
      _webProjectChipCounts =
          Map<String, int>.from(_webDeferredCountsCachedProjectChip);
      _webDeferredFinderData = _webDeferredCountsCachedFinderData;
      _webTotalLeadCount = _webDeferredCountsCachedTotal;
      _webTotalLeadCountLoading = false;
      _webFilterCountsLoading = false;
    });
    return true;
  }

  void _storeDeferredCountsInCache({
    required String cacheKey,
    required Map<String, int> statusCounts,
    required Map<String, int> obTypeCounts,
    required Map<String, int> assignmentCounts,
    required Map<String, int> projectCounts,
    required Map<String, int> projectChipCounts,
    required int totalCount,
    required _LeadFinderComputedData finderData,
  }) {
    _webDeferredCountsCacheScopeKey = cacheKey;
    _webDeferredCountsCachedAt = DateTime.now();
    _webDeferredCountsCachedTotal = totalCount < 0 ? 0 : totalCount;
    _webDeferredCountsCachedStatus = Map<String, int>.from(statusCounts);
    _webDeferredCountsCachedObType = Map<String, int>.from(obTypeCounts);
    _webDeferredCountsCachedAssignment =
        Map<String, int>.from(assignmentCounts);
    _webDeferredCountsCachedProject = Map<String, int>.from(projectCounts);
    _webDeferredCountsCachedProjectChip =
        Map<String, int>.from(projectChipCounts);
    _webDeferredCountsCachedFinderData = finderData;
  }

  void _requestMobileLeadLoadForCurrentFilters({
    bool forceRemoteSync = false,
  }) {
    if (!_isEmployeeMobileOnDemandMode) {
      return;
    }
    if (_employeeNeedsSharedDataSelection) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'पहले Employee Data Filter से employee select करें, फिर data load होगा.',
            ),
          ),
        );
      }
      return;
    }
    _startMobilePagedLeadRefresh(
      forceRemoteSync: forceRemoteSync,
      applyChipScopeOnly: true,
    );
  }

  void _applyConfiguredProjectChip(CrmProjectChipConfig chip) {
    final normalizedStatus = _normalizedStatus(chip.statusFilter);
    final nextStatusFilter =
        _statusFilters.contains(normalizedStatus) ? normalizedStatus : 'ALL';
    final nextObTypeFilter = _safeObType(chip.obTypeFilter);
    final rawAssignment = chip.assignmentCategoryFilter.trim().toUpperCase();
    final nextAssignmentFilter =
        _assignmentCategoryFilters.contains(rawAssignment)
            ? rawAssignment
            : 'ALL';
    final rawRemark = chip.postObRemarkFilter.trim().toUpperCase();
    final nextRemark = rawRemark.isEmpty ? 'ALL' : rawRemark;
    setState(() {
      _activeProjectChipId = chip.id;
      _statusFilter = nextStatusFilter;
      _obTypeFilter = nextObTypeFilter;
      _assignmentCategoryFilter = nextAssignmentFilter;
      _postObRemarkFilter = nextRemark;
      _excelPage = 0;
      _cardPage = 0;
    });
    if (kIsWeb && _webLazyLoadEnabled) {
      _requestWebLeadLoad(resetLimit: true);
    }
    if (_isEmployeeMobileOnDemandMode) {
      _requestMobileLeadLoadForCurrentFilters(forceRemoteSync: false);
    }
  }

  List<Widget> _buildConfiguredProjectChipWidgets({
    required bool suppressDefaultSelection,
    required bool useDeferredCounts,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leadDocs =
        const <QueryDocumentSnapshot<Map<String, dynamic>>>[],
  }) {
    final selectedProjectId = _normalizedCrmProjectFilter(_crmProjectFilter);
    final chips = _enabledChipsForProject(selectedProjectId);
    if (chips.isEmpty) {
      return const <Widget>[];
    }
    return chips.map((chip) {
      final selected = !suppressDefaultSelection &&
          _activeProjectChipId.trim().toUpperCase() == chip.id;
      final count = useDeferredCounts
          ? (_webProjectChipCounts[chip.id] ?? 0)
          : leadDocs.where((doc) => _matchesChipConfigForDoc(doc, chip)).length;
      return FilterChip(
        selected: selected,
        showCheckmark: false,
        avatar: const Icon(
          Icons.tune_rounded,
          size: 16,
          color: Color(0xFF1D4ED8),
        ),
        label: Text('${chip.label} ($count)'),
        selectedColor: const Color(0xFFDBEAFE),
        side: BorderSide(
          color: selected ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
        ),
        labelStyle: TextStyle(
          color: selected ? const Color(0xFF1D4ED8) : const Color(0xFF475569),
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
        onSelected: (_) => _applyConfiguredProjectChip(chip),
      );
    }).toList(growable: false);
  }

  int _webExpectedDeferredLoadTotal() {
    if (!kIsWeb) {
      return 0;
    }
    return _expectedDeferredLoadTotalForFilters(
      assignmentCategoryFilter: _assignmentCategoryFilter,
      statusFilter: _statusFilter,
      obTypeFilter: _obTypeFilter,
    );
  }

  Future<void> _loadSharedOwnerLeadCounts() async {
    if (!_employeeHasSharedDataAccess || _uid.trim().isEmpty) {
      return;
    }
    final ownerIds = _visibleSharedDataOwnerIds()
        .map((token) {
          final resolvedUid = _resolveAssigneeUidToken(token);
          return resolvedUid.isNotEmpty ? resolvedUid : token.trim();
        })
        .where((token) => token.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (ownerIds.isEmpty) {
      if (mounted) {
        setState(() {
          _sharedOwnerLeadCounts = <String, int>{};
          _sharedOwnerCountsLoading = false;
        });
      }
      return;
    }

    final requestId = ++_sharedOwnerCountsRequestId;
    if (mounted) {
      setState(() {
        _sharedOwnerCountsLoading = true;
      });
    }

    try {
      final counts = <String, int>{};
      for (final ownerUid in ownerIds) {
        var ownerCount = 0;
        try {
          ownerCount = await CallingCrmService.fetchLeadsCount(
            uid: ownerUid,
            role: _role,
            canManageAllOverride: false,
            includeUnassignedAccess: false,
          );
        } catch (_) {
          ownerCount = _sharedOwnerLeadCounts[ownerUid] ?? 0;
        }
        counts[ownerUid] = ownerCount < 0 ? 0 : ownerCount;
      }
      if (!mounted || requestId != _sharedOwnerCountsRequestId) {
        return;
      }
      setState(() {
        _sharedOwnerLeadCounts = counts;
        _sharedOwnerCountsLoading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _sharedOwnerCountsRequestId) {
        return;
      }
      setState(() {
        _sharedOwnerCountsLoading = false;
      });
    }
  }

  bool _matchesDeferredChipLoadForFilters(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    required String statusFilter,
    required String obTypeFilter,
    required String assignmentCategoryFilter,
    required String obAccessType,
    String selectedOwnerUid = '',
  }) {
    final data = doc.data();
    final status = _normalizedStatus(_text(data['status'], fallback: 'NEW'));
    if (statusFilter != 'ALL' && status != statusFilter) {
      return false;
    }

    final primaryObType = _detectObTypeForDoc(doc);
    if (!_obTypeMatchesFilterValue(
      actualObType: primaryObType,
      filterObType: obAccessType,
      includePreObFamily: true,
    )) {
      return false;
    }
    if (!_obTypeMatchesFilterValue(
      actualObType: primaryObType,
      filterObType: obTypeFilter,
    )) {
      return false;
    }
    if (!_matchesProjectFilterForDoc(doc)) {
      return false;
    }
    if (!_matchesSelectedOwnerForDoc(
      doc,
      selectedOwnerUid: selectedOwnerUid,
      obTypeFilter: obTypeFilter,
    )) {
      return false;
    }

    if (!_matchesAssignmentCategoryForDoc(
      doc,
      assignmentCategoryFilter: assignmentCategoryFilter,
    )) {
      return false;
    }
    if (!_matchesActiveProjectChipForDoc(doc)) {
      return false;
    }
    return true;
  }

  bool _matchesDeferredChipLoad(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    String selectedOwnerUid = '',
  }) {
    return _matchesDeferredChipLoadForFilters(
      doc,
      statusFilter: _statusFilter,
      obTypeFilter: _obTypeFilter,
      assignmentCategoryFilter: _assignmentCategoryFilter,
      obAccessType: _obAccessType,
      selectedOwnerUid: selectedOwnerUid,
    );
  }

  Future<void> _loadWebDeferredFilterCounts({bool manual = false}) async {
    final supportsDeferredCounts =
        kIsWeb || (_isNativeMobilePlatform && !_canManageAll);
    if (!supportsDeferredCounts || _uid.trim().isEmpty) {
      return;
    }
    final selectedOwnerUid = _selectedSharedDataOwnerUid();
    final queryUid = _effectiveLeadQueryUid(selectedOwnerUid: selectedOwnerUid);
    final includeUnassignedAccess = _shouldUseCollectionScopeForSharedOwner(
      selectedOwnerUid: selectedOwnerUid,
    )
        ? true
        : _includeUnassignedAccessForCurrentUser();
    final cacheKey = _deferredCountsScopeKey(
      queryUid: queryUid,
      selectedOwnerUid: selectedOwnerUid,
      includeUnassignedAccess: includeUnassignedAccess,
    );
    if (_applyDeferredCountsFromCache(cacheKey: cacheKey)) {
      return;
    }
    final requestId = ++_webFilterCountsRequestId;
    if (mounted) {
      setState(() {
        _webTotalLeadCountLoading = true;
        _webFilterCountsLoading = true;
      });
    }

    if (_isNativeMobilePlatform && !_canManageAll && !manual) {
      try {
        final count = await CallingCrmService.fetchLeadsCount(
          uid: queryUid,
          role: _role,
          canManageAllOverride: _canManageAll,
          includeUnassignedAccess: includeUnassignedAccess,
        );
        if (!mounted || requestId != _webFilterCountsRequestId) {
          return;
        }
        final safeCount = count < 0 ? 0 : count;
        final nextAssignmentCounts =
            Map<String, int>.from(_webAssignmentCounts);
        nextAssignmentCounts['ALL'] = safeCount;
        setState(() {
          _webTotalLeadCount = safeCount;
          _webAssignmentCounts = nextAssignmentCounts;
          _webTotalLeadCountLoading = false;
          _webFilterCountsLoading = false;
          _mobilePagedLeadEstimatedTotal = safeCount;
          _mobilePagedLeadCountingTotal = false;
        });
        _storeDeferredCountsInCache(
          cacheKey: cacheKey,
          statusCounts: _webStatusCounts,
          obTypeCounts: _webObTypeCounts,
          assignmentCounts: nextAssignmentCounts,
          projectCounts: _webProjectCounts,
          projectChipCounts: _webProjectChipCounts,
          totalCount: safeCount,
          finderData: _webDeferredFinderData,
        );
      } catch (_) {
        if (!mounted || requestId != _webFilterCountsRequestId) {
          return;
        }
        setState(() {
          _webTotalLeadCountLoading = false;
          _webFilterCountsLoading = false;
          _mobilePagedLeadCountingTotal = false;
        });
      }
      return;
    }

    final statusCounts = <String, int>{};
    for (final status in _statusFilters) {
      if (status != 'ALL') {
        statusCounts[status] = 0;
      }
    }
    final obTypeCounts = <String, int>{
      'PRE_OB': 0,
      'PRE_OB_ZEPTO': 0,
      'POST_OB': 0,
      'FOD_TRACKER': 0,
    };
    final assignmentCounts = <String, int>{
      'ALL': 0,
      'UNASSIGNED': 0,
      'ASSIGNED': 0,
      'IMPORTANT': 0,
      'PRE_OB_ASSIGNED': 0,
      'POST_OB_ASSIGNED': 0,
      'PRE_OB_UNASSIGNED': 0,
      'POST_OB_UNASSIGNED': 0,
    };
    final configuredProjects = _enabledCrmProjects();
    final projectCounts = <String, int>{
      for (final project in configuredProjects) project.id: 0,
      if (configuredProjects.isEmpty || _needsVirtualProjectType('BLINKIT'))
        'BLINKIT': 0,
      if (configuredProjects.isEmpty || _needsVirtualProjectType('ZEPTO'))
        'ZEPTO': 0,
    };
    final selectedProjectId = _normalizedCrmProjectFilter(_crmProjectFilter);
    final selectedProjectChips = _enabledChipsForProject(selectedProjectId);
    final projectChipCounts = <String, int>{
      for (final chip in selectedProjectChips) chip.id: 0,
    };
    final onboardingDateSet = <String>{};
    final firstOrderDateSet = <String>{};
    final creatorSet = <String>{};
    final lifecycleStatusSet = <String>{};
    final g200OrderDateSet = <String>{};
    final lifetimeOrdersSet = <String>{};
    final preObIdSet = <String>{};
    final preObLeadExpireDateSet = <String>{};
    final preObNameSet = <String>{};
    final preObCitySet = <String>{};
    final preObStoreSet = <String>{};
    final preObCallingPrioritySet = <String>{};
    final preObUpfrontAmountSet = <String>{};
    final preObHealthyStoreSet = <String>{};
    final preObPanDetailsSet = <String>{};
    final preObChatClosedSet = <String>{};
    final preObReadSet = <String>{};
    final preObNtrestedSet = <String>{};
    final preObNotIntrestedSet = <String>{};
    final preObObDoneSet = <String>{};

    void addFilterOption(Set<String> target, String value) {
      target.add(value.trim());
    }

    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    try {
      while (true) {
        final page = await CallingCrmService.fetchLeadsPage(
          uid: queryUid,
          role: _role,
          canManageAllOverride: _canManageAll,
          includeUnassignedAccess: includeUnassignedAccess,
          pageSize: 1000,
          startAfterDoc: cursor,
          source: Source.serverAndCache,
        );

        if (!mounted || requestId != _webFilterCountsRequestId) {
          return;
        }
        if (page.isEmpty) {
          break;
        }

        for (final doc in page) {
          if (!_matchesSelectedOwnerForDoc(
            doc,
            selectedOwnerUid: selectedOwnerUid,
            obTypeFilter: 'ALL',
          )) {
            continue;
          }
          final data = doc.data();
          final obType = _leadPrimaryObType(data);
          if (!_obTypeMatchesFilterValue(
            actualObType: obType,
            filterObType: _obAccessType,
            includePreObFamily: true,
          )) {
            continue;
          }
          if (projectCounts.containsKey('BLINKIT') &&
              _matchesProjectFilterForDoc(doc, projectFilter: 'BLINKIT')) {
            projectCounts['BLINKIT'] = (projectCounts['BLINKIT'] ?? 0) + 1;
          }
          if (projectCounts.containsKey('ZEPTO') &&
              _matchesProjectFilterForDoc(doc, projectFilter: 'ZEPTO')) {
            projectCounts['ZEPTO'] = (projectCounts['ZEPTO'] ?? 0) + 1;
          }
          if (configuredProjects.isNotEmpty) {
            for (final project in configuredProjects) {
              if (_matchesProjectFilterForDoc(
                doc,
                projectFilter: project.id,
              )) {
                projectCounts[project.id] =
                    (projectCounts[project.id] ?? 0) + 1;
              }
            }
          }
          if (!_matchesProjectFilterForDoc(doc)) {
            continue;
          }
          assignmentCounts['ALL'] = (assignmentCounts['ALL'] ?? 0) + 1;
          if (selectedProjectChips.isNotEmpty) {
            for (final chip in selectedProjectChips) {
              if (_matchesChipConfigForDoc(doc, chip)) {
                projectChipCounts[chip.id] =
                    (projectChipCounts[chip.id] ?? 0) + 1;
              }
            }
          }

          final status = _normalizedStatus(
            _text(data['status'], fallback: 'NEW'),
          );
          if (statusCounts.containsKey(status)) {
            statusCounts[status] = (statusCounts[status] ?? 0) + 1;
          }

          if (obTypeCounts.containsKey(obType)) {
            obTypeCounts[obType] = (obTypeCounts[obType] ?? 0) + 1;
          }

          final normalizedData = _normalizedLeadData(data);
          String normalizedValue(String key) =>
              _valueFromNormalized(normalizedData, key);
          addFilterOption(
              onboardingDateSet, normalizedValue('onboarding_date'));
          addFilterOption(
              firstOrderDateSet, normalizedValue('first_order_date'));
          addFilterOption(
              g200OrderDateSet, normalizedValue('g_200_order_date'));
          addFilterOption(
              lifetimeOrdersSet, normalizedValue('lifetime_orders'));
          var creator = normalizedValue('creator');
          if (creator.isEmpty) {
            creator = normalizedValue('created_by');
          }
          if (creator.isEmpty) {
            creator = normalizedValue('createdby');
          }
          addFilterOption(creatorSet, creator);
          addFilterOption(
            lifecycleStatusSet,
            _lifecycleStatusFromNormalized(normalizedData),
          );

          final assignedUid = _assignedUidForLeadData(data);
          if (assignedUid.isEmpty) {
            assignmentCounts['UNASSIGNED'] =
                (assignmentCounts['UNASSIGNED'] ?? 0) + 1;
          } else {
            assignmentCounts['ASSIGNED'] =
                (assignmentCounts['ASSIGNED'] ?? 0) + 1;
          }

          if (_isImportantLead(data)) {
            assignmentCounts['IMPORTANT'] =
                (assignmentCounts['IMPORTANT'] ?? 0) + 1;
          }

          if (obType == 'PRE_OB') {
            final preAssignedUid = _assignedUidForLeadData(
              data,
              obTypeContext: 'PRE_OB',
            );
            if (preAssignedUid.isEmpty) {
              assignmentCounts['PRE_OB_UNASSIGNED'] =
                  (assignmentCounts['PRE_OB_UNASSIGNED'] ?? 0) + 1;
            } else {
              assignmentCounts['PRE_OB_ASSIGNED'] =
                  (assignmentCounts['PRE_OB_ASSIGNED'] ?? 0) + 1;
            }
            addFilterOption(preObIdSet, normalizedValue('id'));
            addFilterOption(
              preObLeadExpireDateSet,
              normalizedValue('lead_expire_date'),
            );
            var preObName = normalizedValue('name');
            if (preObName.isEmpty) {
              preObName = _text(data['customerName']);
            }
            addFilterOption(preObNameSet, preObName);
            addFilterOption(preObCitySet, normalizedValue('city_name'));
            addFilterOption(preObStoreSet, normalizedValue('store_selected'));
            addFilterOption(
              preObCallingPrioritySet,
              normalizedValue('calling_priority'),
            );
            addFilterOption(
                preObUpfrontAmountSet, normalizedValue('upfront_amount'));
            addFilterOption(
                preObHealthyStoreSet, normalizedValue('healthy_store'));
            addFilterOption(
              preObPanDetailsSet,
              normalizedValue('pan_details_belong_to_someone_else'),
            );
            addFilterOption(preObChatClosedSet, normalizedValue('chat_closed'));
            addFilterOption(preObReadSet, normalizedValue('read'));
            addFilterOption(preObNtrestedSet, normalizedValue('ntrested'));
            addFilterOption(
              preObNotIntrestedSet,
              normalizedValue('not_intrested'),
            );
            addFilterOption(preObObDoneSet, normalizedValue('ob_done'));
          } else if (obType == 'POST_OB') {
            final postAssignedUid = _assignedUidForLeadData(
              data,
              obTypeContext: 'POST_OB',
            );
            if (postAssignedUid.isEmpty) {
              assignmentCounts['POST_OB_UNASSIGNED'] =
                  (assignmentCounts['POST_OB_UNASSIGNED'] ?? 0) + 1;
            } else {
              assignmentCounts['POST_OB_ASSIGNED'] =
                  (assignmentCounts['POST_OB_ASSIGNED'] ?? 0) + 1;
            }
          }
        }

        cursor = page.last;
        if (page.length < 1000) {
          break;
        }
      }

      if (!mounted || requestId != _webFilterCountsRequestId) {
        return;
      }
      final deferredFinderData = _LeadFinderComputedData(
        preObCount: obTypeCounts['PRE_OB'] ?? 0,
        preObZeptoCount: obTypeCounts['PRE_OB_ZEPTO'] ?? 0,
        postObCount: obTypeCounts['POST_OB'] ?? 0,
        trackerCount: obTypeCounts['FOD_TRACKER'] ?? 0,
        unassignedLeadsCount: assignmentCounts['UNASSIGNED'] ?? 0,
        importantLeadsCount: assignmentCounts['IMPORTANT'] ?? 0,
        preObAssignedCount: assignmentCounts['PRE_OB_ASSIGNED'] ?? 0,
        preObUnassignedCount: assignmentCounts['PRE_OB_UNASSIGNED'] ?? 0,
        postObAssignedCount: assignmentCounts['POST_OB_ASSIGNED'] ?? 0,
        postObUnassignedCount: assignmentCounts['POST_OB_UNASSIGNED'] ?? 0,
        onboardingDateOptions: _sortedFilterOptions(onboardingDateSet),
        firstOrderDateOptions: _sortedFilterOptions(firstOrderDateSet),
        creatorOptions: _sortedFilterOptions(creatorSet),
        lifecycleOptions: _sortedFilterOptions(lifecycleStatusSet),
        g200OrderDateOptions: _sortedFilterOptions(g200OrderDateSet),
        lifetimeOrdersOptions: _sortedFilterOptions(lifetimeOrdersSet),
        preObIdOptions: _sortedFilterOptions(preObIdSet),
        preObLeadExpireDateOptions:
            _sortedFilterOptions(preObLeadExpireDateSet),
        preObNameOptions: _sortedFilterOptions(preObNameSet),
        preObCityOptions: _sortedFilterOptions(preObCitySet),
        preObStoreOptions: _sortedFilterOptions(preObStoreSet),
        preObCallingPriorityOptions:
            _sortedFilterOptions(preObCallingPrioritySet),
        preObUpfrontAmountOptions: _sortedFilterOptions(preObUpfrontAmountSet),
        preObHealthyStoreOptions: _sortedFilterOptions(preObHealthyStoreSet),
        preObPanDetailsOptions: _sortedFilterOptions(preObPanDetailsSet),
        preObChatClosedOptions: _sortedFilterOptions(preObChatClosedSet),
        preObReadOptions: _sortedFilterOptions(preObReadSet),
        preObNtrestedOptions: _sortedFilterOptions(preObNtrestedSet),
        preObNotIntrestedOptions: _sortedFilterOptions(preObNotIntrestedSet),
        preObObDoneOptions: _sortedFilterOptions(preObObDoneSet),
      );
      setState(() {
        _webStatusCounts = statusCounts;
        _webObTypeCounts = obTypeCounts;
        _webAssignmentCounts = assignmentCounts;
        _webProjectCounts = projectCounts;
        _webProjectChipCounts = projectChipCounts;
        _webDeferredFinderData = deferredFinderData;
        _webTotalLeadCount = assignmentCounts['ALL'] ?? _webTotalLeadCount;
        if (selectedOwnerUid.trim().isNotEmpty &&
            selectedOwnerUid != _allDataOwnerFilterUid) {
          _sharedOwnerLeadCounts[selectedOwnerUid] =
              assignmentCounts['ALL'] ?? 0;
        }
        _webTotalLeadCountLoading = false;
        _webFilterCountsLoading = false;
      });
      _storeDeferredCountsInCache(
        cacheKey: cacheKey,
        statusCounts: statusCounts,
        obTypeCounts: obTypeCounts,
        assignmentCounts: assignmentCounts,
        projectCounts: projectCounts,
        projectChipCounts: projectChipCounts,
        totalCount: assignmentCounts['ALL'] ?? 0,
        finderData: deferredFinderData,
      );
    } catch (_) {
      if (!mounted || requestId != _webFilterCountsRequestId) {
        return;
      }
      setState(() {
        _webTotalLeadCountLoading = false;
        _webFilterCountsLoading = false;
      });
    }
  }

  Future<void> _loadAllWebLeadsByPages({bool reset = false}) async {
    if (!kIsWeb || _uid.trim().isEmpty || _isNativeMobilePlatform) {
      return;
    }
    if (_webPagedLeadLoading && !reset) {
      return;
    }
    if (!reset && !_webPagedLeadHasMore) {
      return;
    }

    final requestId =
        reset ? _webPagedLeadRequestId + 1 : _webPagedLeadRequestId;
    final newlyLoadedDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    final newlyLoadedDocIds = <String>{};
    var loadedCount = reset ? 0 : _webPagedLeadDocs.length;
    final expectedTotal = _webExpectedDeferredLoadTotal();
    if (mounted) {
      setState(() {
        _webPagedLeadMode = true;
        _webPagedLeadLoading = true;
        _webPagedLeadError = '';
        _webPagedLeadRequestId = requestId;
        if (reset) {
          _webPagedLeadDocs.clear();
          _webPagedLeadDocIds.clear();
          _webPagedLeadCursor = null;
          _webPagedLeadHasMore = true;
          _webPagedLeadLoadedCount = 0;
        }
      });
    }

    const pageSize = 400;
    final selectedOwnerUid = _selectedSharedDataOwnerUid();
    final queryUid = _effectiveLeadQueryUid(selectedOwnerUid: selectedOwnerUid);
    final includeUnassignedAccess = _shouldUseCollectionScopeForSharedOwner(
      selectedOwnerUid: selectedOwnerUid,
    )
        ? true
        : _includeUnassignedAccessForCurrentUser();
    try {
      String? lastCursorId;
      while (true) {
        List<QueryDocumentSnapshot<Map<String, dynamic>>> page;
        try {
          page = await CallingCrmService.fetchLeadsPageForChipLoad(
            uid: queryUid,
            role: _role,
            canManageAllOverride: _canManageAll,
            includeUnassignedAccess: includeUnassignedAccess,
            statusFilter: _statusFilter,
            assignmentCategoryFilter: _assignmentCategoryFilter,
            obTypeFilter: _obTypeFilter,
            pageSize: pageSize,
            startAfterDoc: _webPagedLeadCursor,
            source: Source.server,
          );
        } catch (_) {
          page = await CallingCrmService.fetchLeadsPageForChipLoad(
            uid: queryUid,
            role: _role,
            canManageAllOverride: _canManageAll,
            includeUnassignedAccess: includeUnassignedAccess,
            statusFilter: _statusFilter,
            assignmentCategoryFilter: _assignmentCategoryFilter,
            obTypeFilter: _obTypeFilter,
            pageSize: pageSize,
            startAfterDoc: _webPagedLeadCursor,
            source: Source.serverAndCache,
          );
        }

        if (!mounted || requestId != _webPagedLeadRequestId) {
          return;
        }

        if (page.isEmpty) {
          _webPagedLeadHasMore = false;
          break;
        }

        for (final doc in page) {
          if (!_matchesDeferredChipLoad(
            doc,
            selectedOwnerUid: selectedOwnerUid,
          )) {
            continue;
          }
          final docId = doc.id;
          if (_webPagedLeadDocIds.contains(docId) ||
              newlyLoadedDocIds.contains(docId)) {
            continue;
          }
          newlyLoadedDocIds.add(docId);
          newlyLoadedDocs.add(doc);
          loadedCount += 1;
        }

        final cursorDocId = page.last.id;
        if (lastCursorId == cursorDocId) {
          _webPagedLeadHasMore = false;
          break;
        }
        lastCursorId = cursorDocId;
        _webPagedLeadCursor = page.last;

        final reachedQueryEnd = page.length < pageSize;
        if (expectedTotal > 0) {
          _webPagedLeadHasMore = loadedCount < expectedTotal;
        } else {
          _webPagedLeadHasMore = !reachedQueryEnd;
        }

        if (!reset) {
          break;
        }
        if (newlyLoadedDocs.isNotEmpty) {
          break;
        }
        if (!_webPagedLeadHasMore || reachedQueryEnd) {
          break;
        }
      }

      if (!mounted || requestId != _webPagedLeadRequestId) {
        return;
      }
      setState(() {
        if (reset) {
          _webPagedLeadDocs.clear();
          _webPagedLeadDocIds.clear();
        }
        if (newlyLoadedDocs.isNotEmpty) {
          _webPagedLeadDocs.addAll(newlyLoadedDocs);
          _webPagedLeadDocIds.addAll(newlyLoadedDocIds);
        }
        _webPagedLeadLoadedCount = _webPagedLeadDocs.length;
        _webPagedLeadLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _webPagedLeadRequestId) {
        return;
      }
      setState(() {
        _webPagedLeadLoading = false;
        _webPagedLeadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _webPanelAssignableLeads() {
    var leads = _applyLeadFilters(_webPagedLeadDocs);
    if (_postObRemarkFilter != 'ALL') {
      final selectedRemark = _postObRemarkFilter;
      leads = leads.where((doc) {
        if (!_leadHasObTypeForDoc(doc, 'POST_OB')) {
          return false;
        }
        final latestRemark = _latestPostObRemarkForLead(
          leadDoc: doc,
          remarkSequencesByLead: const <String, List<Map<String, dynamic>>>{},
        );
        return _normalizePostObRemarkLabel(latestRemark) == selectedRemark;
      }).toList();
    }
    return leads;
  }

  void _handleLazyDataLoadOnScroll(ScrollNotification notification) {
    if (!kIsWeb ||
        !_webPagedLeadMode ||
        !_webLeadQueryArmed ||
        !_webPagedLeadHasMore ||
        _webPagedLeadLoading) {
      return;
    }

    if (notification is! ScrollUpdateNotification) {
      return;
    }
    if (notification.depth != 0) {
      return;
    }
    final delta = notification.scrollDelta ?? 0;
    if (delta <= 0) {
      return;
    }

    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical || metrics.maxScrollExtent <= 0) {
      return;
    }

    final remaining = metrics.maxScrollExtent - metrics.pixels;
    final nearBottom = remaining <= 220;
    final inLowerViewport = metrics.pixels >= (metrics.maxScrollExtent * 0.6);
    if (!nearBottom || !inLowerViewport) {
      return;
    }

    unawaited(_loadAllWebLeadsByPages(reset: false));
  }

  Future<void> _openBulkAssignFromWebPanel() async {
    if (!_canManageAll || _saving) {
      return;
    }
    if (!kIsWeb || !_webLazyLoadEnabled) {
      return;
    }

    if (_webPagedLeadLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Data abhi load ho raha hai. Thoda wait karke dubara try karein.'),
        ),
      );
      return;
    }
    final hasSearchFilter = _searchQuery.trim().isNotEmpty ||
        _bulkSearchRaw.trim().isNotEmpty ||
        _bulkSearchTokens.isNotEmpty;
    final hasChipFilter = _assignmentCategoryFilter != 'ALL' ||
        _statusFilter != 'ALL' ||
        _obTypeFilter != 'ALL' ||
        _postObRemarkFilter != 'ALL';
    final hasExtraFilters =
        _hasPreObExtraSelections() || _hasPostObExtraSelections();
    final hasScopedFilter = hasSearchFilter || hasChipFilter || hasExtraFilters;

    if (_webPagedLeadDocs.isEmpty || !_webLeadQueryArmed) {
      if (!hasScopedFilter) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'ALL data par direct bulk assign block hai. Pehle chip/filter/search select karein, fir Bulk Assign karein.',
            ),
          ),
        );
        return;
      }
      try {
        await _loadAllWebLeadsByPages(reset: true);
      } catch (_) {}
      if (!mounted) {
        return;
      }
    }

    final leads = _webPanelAssignableLeads();
    if (leads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Current search/filter me assign ya tag karne layak leads nahi mili.',
          ),
        ),
      );
      return;
    }

    await _openBulkAssignDialog(leads: leads);
  }

  void _resetMobilePagedLeadState({required bool loading}) {
    _mobilePagedLeadDocs.clear();
    _mobilePagedLeadDocIds.clear();
    _mobilePagedLeadInitialLoading = loading;
    _mobilePagedLeadLoadingMore = false;
    _mobilePagedLeadCountingTotal = loading;
    _mobilePagedLeadUsingStoredData = false;
    _mobilePagedLeadError = '';
    _mobilePagedLeadEstimatedTotal = 0;
    _mobilePagedLeadLastCompletedAt = null;
  }

  void _startMobilePagedLeadRefresh({
    bool forceRemoteSync = false,
    bool applyChipScopeOnly = false,
  }) {
    if (!_isNativeMobilePlatform) {
      return;
    }
    if (_uid.trim().isEmpty) {
      return;
    }
    final shouldUseChipScope =
        applyChipScopeOnly && _isEmployeeMobileOnDemandMode;
    final expectedTotal = shouldUseChipScope
        ? _expectedDeferredLoadTotalForFilters(
            assignmentCategoryFilter: _assignmentCategoryFilter,
            statusFilter: _statusFilter,
            obTypeFilter: _obTypeFilter,
          )
        : 0;
    final requestId = ++_mobilePagedLeadRequestId;
    setState(() {
      _resetMobilePagedLeadState(loading: true);
      _mobileLeadQueryArmed = true;
      if (expectedTotal > 0) {
        _mobilePagedLeadEstimatedTotal = expectedTotal;
        _mobilePagedLeadCountingTotal = false;
      }
    });
    unawaited(_persistMobileLeadResumeState());
    unawaited(
      _loadAllMobileLeadPages(
        requestId: requestId,
        forceRemoteSync: forceRemoteSync,
        applyChipScopeOnly: shouldUseChipScope,
      ),
    );
  }

  Future<void> _loadAllMobileLeadPages({
    required int requestId,
    bool forceRemoteSync = false,
    bool applyChipScopeOnly = false,
  }) async {
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    final selectedOwnerUid = _selectedSharedDataOwnerUid();
    final uid = _effectiveLeadQueryUid(selectedOwnerUid: selectedOwnerUid);
    final role = _role;
    final canManageAll = _canManageAll;
    final includeUnassignedAccess = _shouldUseCollectionScopeForSharedOwner(
      selectedOwnerUid: selectedOwnerUid,
    )
        ? true
        : _includeUnassignedAccessForCurrentUser();
    final statusFilter = _statusFilter;
    final assignmentCategoryFilter = _assignmentCategoryFilter;
    final obTypeFilter = _obTypeFilter;
    final obAccessType = _obAccessType;
    final syncMetaUid =
        '${uid.trim()}__${canManageAll ? 'employer' : 'employee'}';
    final cachedMeta = await _readMobileLeadSyncMetaForUid(syncMetaUid);
    var useStoredCacheOnly = !forceRemoteSync && cachedMeta.complete;
    var expectedScopedTotal = 0;
    var pageIndex = 0;
    final bufferedDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];

    if (!mounted || requestId != _mobilePagedLeadRequestId) {
      return;
    }

    if (useStoredCacheOnly) {
      setState(() {
        _mobilePagedLeadUsingStoredData = true;
        _mobilePagedLeadEstimatedTotal = math.max(
          cachedMeta.totalCount,
          cachedMeta.lastLoadedCount,
        );
        _mobilePagedLeadLastCompletedAt = cachedMeta.lastCompletedAt;
        _mobilePagedLeadCountingTotal = false;
      });
    } else if (!applyChipScopeOnly) {
      unawaited(
        _loadMobileLeadTotalCount(
          requestId: requestId,
          uid: uid,
          role: role,
          canManageAll: canManageAll,
          includeUnassignedAccess: includeUnassignedAccess,
        ),
      );
    } else {
      final expectedTotal = _expectedDeferredLoadTotalForFilters(
        assignmentCategoryFilter: assignmentCategoryFilter,
        statusFilter: statusFilter,
        obTypeFilter: obTypeFilter,
      );
      setState(() {
        _mobilePagedLeadCountingTotal = false;
        if (expectedTotal > 0) {
          expectedScopedTotal = expectedTotal;
          _mobilePagedLeadEstimatedTotal = expectedTotal;
        }
      });
    }

    try {
      while (mounted && requestId == _mobilePagedLeadRequestId) {
        if (applyChipScopeOnly &&
            expectedScopedTotal > 0 &&
            _mobilePagedLeadDocIds.length >= expectedScopedTotal) {
          break;
        }
        final pageSize = pageIndex == 0
            ? _mobileLeadsFirstPageSize
            : _mobileLeadsNextPageSize;
        final page = applyChipScopeOnly
            ? await CallingCrmService.fetchLeadsPageForChipLoad(
                uid: uid,
                role: role,
                canManageAllOverride: canManageAll,
                includeUnassignedAccess: includeUnassignedAccess,
                statusFilter: statusFilter,
                assignmentCategoryFilter: assignmentCategoryFilter,
                obTypeFilter: obTypeFilter,
                pageSize: pageSize,
                startAfterDoc: cursor,
                source:
                    useStoredCacheOnly ? Source.cache : Source.serverAndCache,
              )
            : await CallingCrmService.fetchLeadsPage(
                uid: uid,
                role: role,
                canManageAllOverride: canManageAll,
                includeUnassignedAccess: includeUnassignedAccess,
                pageSize: pageSize,
                startAfterDoc: cursor,
                source:
                    useStoredCacheOnly ? Source.cache : Source.serverAndCache,
              );

        if (!mounted || requestId != _mobilePagedLeadRequestId) {
          return;
        }

        if (page.isEmpty) {
          if (useStoredCacheOnly && pageIndex == 0) {
            useStoredCacheOnly = false;
            setState(() {
              _mobilePagedLeadUsingStoredData = false;
              _mobilePagedLeadCountingTotal = true;
              _mobilePagedLeadEstimatedTotal = 0;
              _mobilePagedLeadLastCompletedAt = null;
            });
            unawaited(
              _loadMobileLeadTotalCount(
                requestId: requestId,
                uid: uid,
                role: role,
                canManageAll: canManageAll,
                includeUnassignedAccess: includeUnassignedAccess,
              ),
            );
            continue;
          }
          break;
        }

        pageIndex += 1;
        for (final doc in page) {
          if (applyChipScopeOnly &&
              !_matchesDeferredChipLoadForFilters(
                doc,
                statusFilter: statusFilter,
                obTypeFilter: obTypeFilter,
                assignmentCategoryFilter: assignmentCategoryFilter,
                obAccessType: obAccessType,
                selectedOwnerUid: selectedOwnerUid,
              )) {
            continue;
          }
          if (_mobilePagedLeadDocIds.add(doc.id)) {
            bufferedDocs.add(doc);
          }
        }

        final shouldFlushToUi =
            pageIndex == 1 || pageIndex % _mobileLeadsUiBatchPages == 0;
        if (shouldFlushToUi && bufferedDocs.isNotEmpty) {
          setState(() {
            _mobilePagedLeadDocs.addAll(bufferedDocs);
            bufferedDocs.clear();
            _mobilePagedLeadInitialLoading = false;
            _mobilePagedLeadLoadingMore = true;
          });
        }

        cursor = page.last;
        if (page.length < pageSize) {
          break;
        }
      }

      if (!mounted || requestId != _mobilePagedLeadRequestId) {
        return;
      }

      setState(() {
        if (bufferedDocs.isNotEmpty) {
          _mobilePagedLeadDocs.addAll(bufferedDocs);
          bufferedDocs.clear();
        }
        _mobilePagedLeadInitialLoading = false;
        _mobilePagedLeadLoadingMore = false;
        final loadedCount = _mobilePagedLeadDocs.length;
        if (useStoredCacheOnly) {
          _mobilePagedLeadEstimatedTotal = loadedCount;
        } else if (_mobilePagedLeadEstimatedTotal <= 0 ||
            _mobilePagedLeadEstimatedTotal < loadedCount) {
          _mobilePagedLeadEstimatedTotal = loadedCount;
        }
        if (_mobilePagedLeadLastCompletedAt == null) {
          _mobilePagedLeadLastCompletedAt = DateTime.now();
        }
        if (selectedOwnerUid.trim().isNotEmpty &&
            selectedOwnerUid != _allDataOwnerFilterUid) {
          _sharedOwnerLeadCounts[selectedOwnerUid] = loadedCount;
        }
      });

      final loadedCount = _mobilePagedLeadDocs.length;
      final selectedOwnerCountHint = selectedOwnerUid.trim().isNotEmpty
          ? (_sharedOwnerLeadCounts[selectedOwnerUid] ?? 0)
          : 0;
      final shouldFallbackToRemote = useStoredCacheOnly &&
          applyChipScopeOnly &&
          !forceRemoteSync &&
          loadedCount == 0 &&
          (expectedScopedTotal > 0 || selectedOwnerCountHint > 0);
      if (shouldFallbackToRemote) {
        _startMobilePagedLeadRefresh(
          forceRemoteSync: true,
          applyChipScopeOnly: true,
        );
        return;
      }
      unawaited(_persistMobileLeadResumeState());
      final totalCount = useStoredCacheOnly
          ? loadedCount
          : math.max(_mobilePagedLeadEstimatedTotal, loadedCount);
      if (!applyChipScopeOnly) {
        await _persistMobileLeadSyncMeta(
          syncMetaUid: syncMetaUid,
          complete: true,
          totalCount: totalCount,
          loadedCount: loadedCount,
          completedAt: _mobilePagedLeadLastCompletedAt ?? DateTime.now(),
        );
      }
    } catch (e) {
      if (!mounted || requestId != _mobilePagedLeadRequestId) {
        return;
      }
      setState(() {
        _mobilePagedLeadInitialLoading = false;
        _mobilePagedLeadLoadingMore = false;
        _mobilePagedLeadCountingTotal = false;
        _mobilePagedLeadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadMobileLeadTotalCount({
    required int requestId,
    required String uid,
    required String role,
    required bool canManageAll,
    required bool includeUnassignedAccess,
  }) async {
    try {
      final count = await CallingCrmService.fetchLeadsCount(
        uid: uid,
        role: role,
        canManageAllOverride: canManageAll,
        includeUnassignedAccess: includeUnassignedAccess,
      );
      if (!mounted || requestId != _mobilePagedLeadRequestId) {
        return;
      }
      setState(() {
        _mobilePagedLeadEstimatedTotal = count < 0 ? 0 : count;
        _mobilePagedLeadCountingTotal = false;
      });
    } catch (_) {
      if (!mounted || requestId != _mobilePagedLeadRequestId) {
        return;
      }
      setState(() {
        _mobilePagedLeadCountingTotal = false;
      });
    }
  }

  List<String> _sortedFilterOptions(Set<String> values) {
    if (values.isEmpty) {
      return const <String>[];
    }
    final sorted = values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  DateTime? _tryParseLooseDateToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    DateTime? buildDate({
      required int? year,
      required int? month,
      required int? day,
    }) {
      if (year == null || month == null || day == null) {
        return null;
      }
      if (month < 1 || month > 12 || day < 1 || day > 31) {
        return null;
      }
      final built = DateTime(year, month, day);
      if (built.year != year || built.month != month || built.day != day) {
        return null;
      }
      return built;
    }

    final clean = trimmed.replaceAll(RegExp(r'\s+'), ' ').trim();
    final datePart = clean.split(' ').first.trim();

    final yearFirstMatch = RegExp(
      r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:$|[ T])',
    ).firstMatch(clean);
    if (yearFirstMatch != null) {
      final parsed = buildDate(
        year: int.tryParse(yearFirstMatch.group(1)!),
        month: int.tryParse(yearFirstMatch.group(2)!),
        day: int.tryParse(yearFirstMatch.group(3)!),
      );
      if (parsed != null) {
        return parsed;
      }
    }

    final dayFirstMatch = RegExp(
      r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})(?:$|[ T])',
    ).firstMatch(clean);
    if (dayFirstMatch != null) {
      final first = int.tryParse(dayFirstMatch.group(1)!);
      final second = int.tryParse(dayFirstMatch.group(2)!);
      final year = int.tryParse(dayFirstMatch.group(3)!);
      if (first != null && second != null && first <= 12 && second > 12) {
        final parsed = buildDate(year: year, month: first, day: second);
        if (parsed != null) {
          return parsed;
        }
      }
      final parsed = buildDate(year: year, month: second, day: first);
      if (parsed != null) {
        return parsed;
      }
    }

    final serial = double.tryParse(datePart.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (serial != null && serial >= 20000 && serial <= 90000) {
      final base = DateTime(1899, 12, 30);
      final parsed = base.add(Duration(days: serial.floor()));
      return DateTime(parsed.year, parsed.month, parsed.day);
    }

    final parsed = DateTime.tryParse(datePart) ?? DateTime.tryParse(clean);
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return null;
  }

  String _dateToken(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _normalizedFilterToken(String value) {
    return value.trim().toLowerCase();
  }

  Set<String> _normalizedDateFilterTokens(String value) {
    final clean = value.trim().toLowerCase();
    if (clean.isEmpty) {
      return const <String>{''};
    }
    final tokens = <String>{clean};
    final parsed = _tryParseLooseDateToken(clean);
    if (parsed != null) {
      tokens.add(_dateToken(parsed));
    }

    final ambiguousMatch = RegExp(
      r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})(?:$|[ T])',
    ).firstMatch(clean);
    if (ambiguousMatch != null) {
      final first = int.tryParse(ambiguousMatch.group(1)!);
      final second = int.tryParse(ambiguousMatch.group(2)!);
      final year = int.tryParse(ambiguousMatch.group(3)!);
      if (first != null &&
          second != null &&
          year != null &&
          first >= 1 &&
          first <= 12 &&
          second >= 1 &&
          second <= 12) {
        final asDayFirst = DateTime.tryParse(
          '${year.toString().padLeft(4, '0')}-${second.toString().padLeft(2, '0')}-${first.toString().padLeft(2, '0')}',
        );
        final asMonthFirst = DateTime.tryParse(
          '${year.toString().padLeft(4, '0')}-${first.toString().padLeft(2, '0')}-${second.toString().padLeft(2, '0')}',
        );
        if (asDayFirst != null) {
          tokens.add(_dateToken(asDayFirst));
        }
        if (asMonthFirst != null) {
          tokens.add(_dateToken(asMonthFirst));
        }
      }
    }
    return tokens;
  }

  Set<String> _normalizedFilterSet(Set<String> selected) {
    return selected.map((item) => _normalizedFilterToken(item)).toSet();
  }

  Set<String> _normalizedDateFilterSet(Set<String> selected) {
    final normalized = <String>{};
    for (final item in selected) {
      normalized.addAll(_normalizedDateFilterTokens(item));
    }
    return normalized;
  }

  bool _hasPostObExtraSelections() {
    return _onboardingDateSelections.isNotEmpty ||
        _firstOrderDateSelections.isNotEmpty ||
        _creatorSelections.isNotEmpty ||
        _lifecycleStatusSelections.isNotEmpty ||
        _g200OrderDateSelections.isNotEmpty ||
        _lifetimeOrdersSelections.isNotEmpty;
  }

  bool _hasPreObExtraSelections() {
    return _preObIdSelections.isNotEmpty ||
        _preObLeadExpireDateSelections.isNotEmpty ||
        _preObNameSelections.isNotEmpty ||
        _preObCitySelections.isNotEmpty ||
        _preObStoreSelections.isNotEmpty ||
        _preObCallingPrioritySelections.isNotEmpty ||
        _preObUpfrontAmountSelections.isNotEmpty ||
        _preObHealthyStoreSelections.isNotEmpty ||
        _preObPanDetailsSelections.isNotEmpty ||
        _preObChatClosedSelections.isNotEmpty ||
        _preObReadSelections.isNotEmpty ||
        _preObNtrestedSelections.isNotEmpty ||
        _preObNotIntrestedSelections.isNotEmpty ||
        _preObObDoneSelections.isNotEmpty;
  }

  bool _matchesMultiSelectNormalized({
    required String value,
    required Set<String> normalizedSelected,
    bool dateAware = false,
  }) {
    if (normalizedSelected.isEmpty) {
      return true;
    }
    if (dateAware) {
      final valueTokens = _normalizedDateFilterTokens(value);
      return valueTokens.any(normalizedSelected.contains);
    }
    final normalizedValue = _normalizedFilterToken(value);
    return normalizedSelected.contains(normalizedValue);
  }

  Future<void> _loadContext({bool forceRemoteSync = false}) async {
    setState(() {
      _loadingContext = true;
    });

    try {
      final profile = await CallingCrmService.fetchCurrentUserProfile();
      final uid = _text(profile['uid']);
      final role = _text(profile['role'], fallback: 'employee').toLowerCase();
      final name = _text(profile['name'], fallback: uid);
      var employeePhone = _text(profile['phone']);
      final canManage = CallingCrmService.canManageAllForRole(role) ||
          profile['canManageAll'] == true ||
          profile['isAdmin'] == true;
      final canWorkCrossEmployeeLeadsFromProfile = _permissionEnabled(
        profile['featurePermissions'],
        EmployeeFeaturePermissions.crmCrossEmployeeWork,
      );
      final canWorkCrossEmployeeLeads = canWorkCrossEmployeeLeadsFromProfile;
      final smartfloEnabled = _boolOrDefault(profile['smartfloEnabled']);
      final smartfloAgentNumber = _text(profile['smartfloAgentNumber']);
      final smartfloCallerId = _text(profile['smartfloCallerId']);
      final smartfloAuthToken = _text(
        profile['smartfloAuthToken'],
        fallback: _text(
          profile['smartfloAuthorization'],
          fallback: _text(profile['smartfloApiToken']),
        ),
      );
      final smartfloAuthHeaderName = _text(
        profile['smartfloAuthHeaderName'],
        fallback: 'Authorization',
      );
      final smartfloLoginEmail = _text(
        profile['smartfloLoginEmail'],
        fallback: _text(profile['smartfloEmail']),
      );
      final smartfloLoginPassword = _text(
        profile['smartfloLoginPassword'],
        fallback: _text(profile['smartfloPassword']),
      );
      final smartfloAuthLoginUrl = _resolvedSmartfloAuthLoginUrl(
        _text(
          profile['smartfloAuthLoginUrl'],
          fallback: SmartfloClickToCallService.defaultAuthLoginUrl,
        ),
      );
      final smartfloExtraHeaders = _stringMap(profile['smartfloExtraHeaders']);
      final smartfloExtraPayload = _dynamicMap(profile['smartfloExtraPayload']);
      final smartfloAiPhase1Enabled =
          profile['smartfloAiPhase1Enabled'] == true ||
              profile['aiCallingAgentEnabled'] == true;
      final smartfloAiPhase1StartUrl = _text(
        profile['smartfloAiPhase1StartUrl'],
        fallback: _text(
          profile['smartfloAiAgentStartUrl'],
          fallback: _text(profile['aiCallingAgentStartUrl']),
        ),
      );
      final smartfloAiPhase1ApiKey = _text(
        profile['smartfloAiPhase1ApiKey'],
        fallback: _text(
          profile['smartfloAiAgentApiKey'],
          fallback: _text(profile['aiCallingAgentApiKey']),
        ),
      );
      final smartfloAiPhase1VoiceId = _text(
        profile['smartfloAiPhase1VoiceId'],
        fallback: _text(profile['aiCallingAgentVoiceId']),
      );
      final smartfloAiPhase1VoiceName = _text(
        profile['smartfloAiPhase1VoiceName'],
        fallback: _text(profile['aiCallingAgentVoiceName']),
      );
      final smartfloAiPhase1Language = _text(
        profile['smartfloAiPhase1Language'],
        fallback: _text(profile['aiCallingAgentLanguage']),
      );
      final smartfloAiPhase1TtsProvider = _text(
        profile['smartfloAiPhase1TtsProvider'],
        fallback: _text(profile['aiCallingAgentTtsProvider']),
      );
      final interaktApiKey = _text(
        profile['interaktApiKey'],
        fallback: _text(profile['interaktSecretKey']),
      );
      final interaktPreObTemplateName = _text(
        profile['interaktPreObTemplateName'],
        fallback: _text(
          profile['interaktTemplateName'],
          fallback: _defaultInteraktPreObTemplateName,
        ),
      );
      final interaktTemplateLanguageCode = _text(
        profile['interaktTemplateLanguageCode'],
        fallback: _text(profile['interaktLanguageCode'], fallback: 'en'),
      );
      final interaktApiEndpoint = _text(
        profile['interaktApiEndpoint'],
        fallback: _text(
          profile['interaktMessageApiEndpoint'],
          fallback: InteraktWhatsAppService.defaultMessageApiUrl,
        ),
      );
      final callingAgentScriptTemplate = _text(
        profile['callingAgentScriptTemplate'],
        fallback: _text(
          profile['callingScriptTemplate'],
          fallback: _text(profile['aiCallingAgentScriptTemplate']),
        ),
      );
      final callingAgentProjectScripts = _callingScriptMap(
        profile['callingAgentProjectScripts'],
      );
      final callingAgentProjectScriptEnabled = _boolMap(
        profile['callingAgentProjectScriptEnabled'],
      );
      final crmCrossEmployeeWorkAllFromProfile = _boolOrDefault(
        profile['crmCrossEmployeeWorkAll'],
      );
      final crmCrossEmployeeWorkEmployeeIds = _stringSet(
        profile['crmCrossEmployeeWorkEmployeeIds'],
      );
      crmCrossEmployeeWorkEmployeeIds.remove(uid);
      final crmCrossEmployeeWorkAll = canWorkCrossEmployeeLeads
          ? crmCrossEmployeeWorkAllFromProfile
          : false;
      final effectiveCrmCrossEmployeeWorkEmployeeIds = canWorkCrossEmployeeLeads
          ? crmCrossEmployeeWorkEmployeeIds
          : <String>{};
      final profileObAccess = _safeObType(
        _text(profile['obAccessType'], fallback: 'ALL'),
      );
      final effectiveObAccess = canManage ? 'ALL' : profileObAccess;
      final defaultObFilter =
          effectiveObAccess == 'ALL' ? _obTypeFilter : effectiveObAccess;
      final shouldLoadDeferredCounts =
          kIsWeb || (_isNativeMobilePlatform && !canManage);
      final employeeHasSharedScope = !canManage &&
          canWorkCrossEmployeeLeads &&
          (crmCrossEmployeeWorkAll ||
              effectiveCrmCrossEmployeeWorkEmployeeIds.isNotEmpty);
      List<CrmProjectConfig> configuredProjects = <CrmProjectConfig>[];
      try {
        final projectConfigBundle = await CrmProjectConfigService.fetchConfig();
        configuredProjects = projectConfigBundle.projects
            .where((item) => item.enabled)
            .toList(growable: false);
      } catch (_) {
        configuredProjects = <CrmProjectConfig>[];
      }

      var assignees = await CallingCrmService.fetchAssigneeOptions();

      if (!assignees.any((item) => item.uid == uid)) {
        assignees = <CrmAssigneeOption>[
          CrmAssigneeOption(uid: uid, name: name, role: role, phone: ''),
          ...assignees,
        ];
      }
      if (employeePhone.isEmpty) {
        final selfAssigneeIndex = assignees.indexWhere(
          (item) => item.uid == uid,
        );
        if (selfAssigneeIndex >= 0) {
          employeePhone = assignees[selfAssigneeIndex].phone;
        }
      }
      final normalizedCrossEmployeeWorkEmployeeIds = <String>{};
      for (final token in effectiveCrmCrossEmployeeWorkEmployeeIds) {
        final cleanToken = token.trim();
        if (cleanToken.isEmpty) {
          continue;
        }
        final directIndex = assignees.indexWhere(
          (item) => item.uid == cleanToken,
        );
        if (directIndex >= 0) {
          normalizedCrossEmployeeWorkEmployeeIds
              .add(assignees[directIndex].uid);
          continue;
        }
        final normalizedToken = _normalizeOwnerToken(cleanToken);
        final nameIndex = assignees.indexWhere(
          (item) => _normalizeOwnerToken(item.name) == normalizedToken,
        );
        if (nameIndex >= 0) {
          normalizedCrossEmployeeWorkEmployeeIds.add(assignees[nameIndex].uid);
          continue;
        }
        normalizedCrossEmployeeWorkEmployeeIds.add(cleanToken);
      }
      normalizedCrossEmployeeWorkEmployeeIds.remove(uid);

      final resumeState = (_isNativeMobilePlatform && !canManage)
          ? await _readMobileLeadResumePrefsForUid(uid)
          : const _MobileLeadResumeState();
      final visibleOwnerIdsForResume = <String>{uid};
      if (crmCrossEmployeeWorkAll) {
        visibleOwnerIdsForResume.addAll(
          assignees
              .map((item) => item.uid.trim())
              .where((item) => item.isNotEmpty),
        );
      } else {
        visibleOwnerIdsForResume.addAll(
          normalizedCrossEmployeeWorkEmployeeIds
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty),
        );
      }
      var resumedOwnerUid = '';
      if (employeeHasSharedScope) {
        final resumeOwnerRaw = resumeState.ownerUid.trim();
        if (resumeOwnerRaw.isNotEmpty &&
            resumeOwnerRaw != _allDataOwnerFilterUid) {
          final resolvedResumeOwner = _resolveAssigneeUidToken(resumeOwnerRaw);
          final candidateOwner = resolvedResumeOwner.isNotEmpty
              ? resolvedResumeOwner
              : resumeOwnerRaw;
          if (visibleOwnerIdsForResume.contains(candidateOwner)) {
            resumedOwnerUid = candidateOwner;
          }
        }
      } else {
        resumedOwnerUid = uid;
      }
      var resumedStatusFilter =
          _statusFilters.contains(resumeState.statusFilter)
              ? resumeState.statusFilter
              : 'ALL';
      var resumedAssignmentFilter = _assignmentCategoryFilters
              .contains(resumeState.assignmentCategoryFilter)
          ? resumeState.assignmentCategoryFilter
          : 'ALL';
      if (!canManage &&
          (resumedAssignmentFilter == 'PRE_OB_UNASSIGNED' ||
              resumedAssignmentFilter == 'POST_OB_UNASSIGNED')) {
        resumedAssignmentFilter = 'ALL';
      }
      var resumedObTypeFilter = _safeObType(resumeState.obTypeFilter);
      if (effectiveObAccess != 'ALL') {
        resumedObTypeFilter = effectiveObAccess;
      } else if (resumedObTypeFilter.isEmpty) {
        resumedObTypeFilter = 'ALL';
      }
      final resumedPostObRemarkFilter =
          resumeState.postObRemarkFilter.trim().isEmpty
              ? 'ALL'
              : resumeState.postObRemarkFilter;
      final resumedSearchQuery = resumeState.searchQuery.trim();
      final canResumeMobileQuery = _isNativeMobilePlatform &&
          !canManage &&
          resumeState.armed &&
          (!employeeHasSharedScope || resumedOwnerUid.isNotEmpty);
      if (!canResumeMobileQuery) {
        resumedStatusFilter = 'ALL';
        resumedAssignmentFilter = 'ALL';
      }
      var effectiveObTypeFilterForUi =
          canResumeMobileQuery ? resumedObTypeFilter : defaultObFilter;
      var effectiveProjectFilter = 'BLINKIT';
      if (effectiveObTypeFilterForUi == 'PRE_OB_ZEPTO' ||
          effectiveObAccess == 'PRE_OB_ZEPTO') {
        effectiveProjectFilter = 'ZEPTO';
      }
      if (configuredProjects.isNotEmpty) {
        final matchedProject = configuredProjects.where((project) {
          if (project.id == effectiveProjectFilter) {
            return true;
          }
          final effectiveProjectType = _effectiveProjectTypeForConfig(project);
          if (effectiveProjectType == 'ZEPTO' &&
              (effectiveProjectFilter == 'ZEPTO' ||
                  effectiveObTypeFilterForUi == 'PRE_OB_ZEPTO')) {
            return true;
          }
          if (effectiveProjectType == 'BLINKIT' &&
              effectiveProjectFilter == 'BLINKIT') {
            return true;
          }
          return false;
        }).toList(growable: false);
        if (matchedProject.isNotEmpty) {
          effectiveProjectFilter = matchedProject.first.id;
        }
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _uid = uid;
        _role = role;
        _name = name;
        _cardPage = 0;
        _cardRowsPerPage = _defaultCardRowsPerPage();
        _canManageAll = canManage;
        _canWorkCrossEmployeeLeads = canWorkCrossEmployeeLeads;
        _crmCrossEmployeeWorkAll = crmCrossEmployeeWorkAll;
        _crmCrossEmployeeWorkEmployeeIds =
            normalizedCrossEmployeeWorkEmployeeIds;
        _sharedDataOwnerFilterUid = canManage
            ? ''
            : employeeHasSharedScope
                ? resumedOwnerUid
                : uid;
        _activeSharedDataOwnerUid = canManage
            ? ''
            : employeeHasSharedScope
                ? resumedOwnerUid
                : uid;
        _statusFilter = resumedStatusFilter;
        _employeePhone = employeePhone;
        _smartfloEnabled = smartfloEnabled;
        _smartfloAgentNumber = smartfloAgentNumber;
        _smartfloCallerId = smartfloCallerId;
        _smartfloAuthToken = smartfloAuthToken;
        _smartfloAuthHeaderName = smartfloAuthHeaderName;
        _smartfloLoginEmail = smartfloLoginEmail;
        _smartfloLoginPassword = smartfloLoginPassword;
        _smartfloAuthLoginUrl = smartfloAuthLoginUrl;
        _smartfloExtraHeaders = smartfloExtraHeaders;
        _smartfloExtraPayload = smartfloExtraPayload;
        _smartfloAiPhase1Enabled =
            smartfloAiPhase1Enabled && smartfloAiPhase1StartUrl.isNotEmpty;
        _smartfloAiPhase1StartUrl = smartfloAiPhase1StartUrl;
        _smartfloAiPhase1ApiKey = smartfloAiPhase1ApiKey;
        _smartfloAiPhase1VoiceId = smartfloAiPhase1VoiceId;
        _smartfloAiPhase1VoiceName = smartfloAiPhase1VoiceName;
        _smartfloAiPhase1Language = smartfloAiPhase1Language;
        _smartfloAiPhase1TtsProvider = smartfloAiPhase1TtsProvider;
        _interaktApiKey = interaktApiKey;
        _interaktPreObTemplateName = interaktPreObTemplateName;
        _interaktTemplateLanguageCode = interaktTemplateLanguageCode;
        _interaktApiEndpoint = interaktApiEndpoint;
        _callingAgentScriptTemplate = callingAgentScriptTemplate;
        _callingAgentProjectScripts = callingAgentProjectScripts;
        _callingAgentProjectScriptEnabled = callingAgentProjectScriptEnabled;
        _obAccessType = effectiveObAccess;
        _obTypeFilter = effectiveObTypeFilterForUi;
        _crmProjectFilter = effectiveProjectFilter;
        _crmProjects = configuredProjects;
        _activeProjectChipId = '';
        _assignmentCategoryFilter = resumedAssignmentFilter;
        _postObRemarkFilter =
            canResumeMobileQuery ? resumedPostObRemarkFilter : 'ALL';
        _searchQuery = canResumeMobileQuery ? resumedSearchQuery : '';
        _searchController.value = TextEditingValue(
          text: _searchQuery,
          selection: TextSelection.collapsed(offset: _searchQuery.length),
        );
        _webLeadStreamLimit = _webLeadStreamInitialLimit;
        _webLeadQueryArmed = !kIsWeb || !_webLazyLoadEnabled;
        _webTotalLeadCountLoading = shouldLoadDeferredCounts;
        _webTotalLeadCount = 0;
        _webFilterCountsLoading = shouldLoadDeferredCounts;
        _webStatusCounts = <String, int>{};
        _webObTypeCounts = <String, int>{};
        _webAssignmentCounts = <String, int>{};
        _webProjectCounts = <String, int>{};
        _webProjectChipCounts = <String, int>{};
        _webDeferredFinderData = const _LeadFinderComputedData();
        _webDeferredCountsCacheScopeKey = '';
        _webDeferredCountsCachedAt = null;
        _webDeferredCountsCachedTotal = 0;
        _webDeferredCountsCachedStatus = <String, int>{};
        _webDeferredCountsCachedObType = <String, int>{};
        _webDeferredCountsCachedAssignment = <String, int>{};
        _webDeferredCountsCachedProject = <String, int>{};
        _webDeferredCountsCachedProjectChip = <String, int>{};
        _webDeferredCountsCachedFinderData = const _LeadFinderComputedData();
        _webFilterCountsRequestId += 1;
        _webPagedLeadMode = false;
        _webPagedLeadLoading = false;
        _webPagedLeadError = '';
        _webPagedLeadLoadedCount = 0;
        _webPagedLeadRequestId += 1;
        _webPagedLeadCursor = null;
        _webPagedLeadHasMore = true;
        _webPagedLeadDocs.clear();
        _webPagedLeadDocIds.clear();
        _mobileLeadQueryArmed = canManage || canResumeMobileQuery;
        _assignees = assignees;
      });

      await _restoreCardPaginationPrefsForUid(uid);

      if (_isNativeMobilePlatform) {
        if (_canManageAll) {
          _startMobilePagedLeadRefresh(forceRemoteSync: forceRemoteSync);
        } else {
          setState(() {
            _resetMobilePagedLeadState(loading: false);
            _mobileLeadQueryArmed = canResumeMobileQuery;
            _mobilePagedLeadCountingTotal = !canResumeMobileQuery;
          });
          if (employeeHasSharedScope) {
            unawaited(_loadSharedOwnerLeadCounts());
          } else {
            setState(() {
              _sharedOwnerLeadCounts = <String, int>{};
              _sharedOwnerCountsLoading = false;
            });
          }
          if (canResumeMobileQuery) {
            unawaited(_loadWebDeferredFilterCounts(manual: true));
            _startMobilePagedLeadRefresh(
              forceRemoteSync: false,
              applyChipScopeOnly: true,
            );
          } else if (shouldLoadDeferredCounts) {
            unawaited(_loadWebDeferredFilterCounts(manual: true));
          }
        }
      } else {
        _mobilePagedLeadRequestId += 1;
        if (shouldLoadDeferredCounts) {
          unawaited(_loadWebDeferredFilterCounts());
        }
      }

      await _refreshWhatsAppTemplates(showError: false);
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
          _loadingContext = false;
        });
      }
    }
  }

  Widget _webDeferredLoadPanel() {
    final isCompact = MediaQuery.sizeOf(context).width < 760;
    final countsLoading = _webTotalLeadCountLoading || _webFilterCountsLoading;
    final visibleAssignmentFilters = _visibleAssignmentCategoryFilters();
    final projectFilter = _normalizedCrmProjectFilter(_crmProjectFilter);
    final selectedProjectConfig = _crmProjectById(projectFilter);
    final projectTypeGuard =
        selectedProjectConfig?.projectType ?? projectFilter;
    final allowedObFilters = _obTypeFilters.where((type) {
      if (projectTypeGuard == 'BLINKIT' && type == 'PRE_OB_ZEPTO') {
        return false;
      }
      if (projectTypeGuard == 'ZEPTO' &&
          type != 'ALL' &&
          type != 'PRE_OB_ZEPTO') {
        return false;
      }
      return _obTypeMatchesFilterValue(
        actualObType: type,
        filterObType: _obAccessType,
        includePreObFamily: true,
      );
    }).toList();
    final configuredProjectChips = _buildConfiguredProjectChipWidgets(
      suppressDefaultSelection: false,
      useDeferredCounts: true,
    );

    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'On-demand Data Load',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 15 : 17,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'कुल काउंट दिख रहा है। डेटा केवल चयनित फ़िल्टर पर ही लोड होगा।',
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: isCompact ? 12 : 13,
            ),
          ),
          if (_webPagedLeadLoading) ...[
            const SizedBox(height: 8),
            Text(
              'Loading: $_webPagedLeadLoadedCount / ${_webExpectedDeferredLoadTotal() <= 0 ? '-' : _webExpectedDeferredLoadTotal()}',
              style: const TextStyle(
                color: Color(0xFF1D4ED8),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (_webPagedLeadError.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _webPagedLeadError,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: countsLoading
                      ? const Row(
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Counts loading...',
                              style: TextStyle(
                                color: Color(0xFF1E3A8A),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'Total Leads: $_webTotalLeadCount',
                          style: const TextStyle(
                            color: Color(0xFF1E3A8A),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Refresh count',
                onPressed: countsLoading ? null : _loadWebDeferredFilterCounts,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: visibleAssignmentFilters.map((category) {
              final selected = _assignmentCategoryFilter == category;
              final label = category == 'PRE_OB_ASSIGNED'
                  ? 'PRE OB ASSIGNED'
                  : category == 'POST_OB_ASSIGNED'
                      ? 'POST OB ASSIGNED'
                      : category == 'PRE_OB_UNASSIGNED'
                          ? 'PRE OB UNASSIGNED'
                          : category == 'POST_OB_UNASSIGNED'
                              ? 'POST OB UNASSIGNED'
                              : category;
              final count = _webAssignmentCounts[category] ?? 0;
              return FilterChip(
                selected: selected,
                showCheckmark: false,
                label: Text('${label.replaceAll('_', ' ')} ($count)'),
                onSelected: (_) {
                  setState(() {
                    _assignmentCategoryFilter = category;
                    _statusFilter = 'ALL';
                    _obTypeFilter =
                        _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
                    _postObRemarkFilter = 'ALL';
                    _activeProjectChipId = '';
                    _excelPage = 0;
                    _cardPage = 0;
                  });
                  _requestWebLeadLoad(resetLimit: true);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _statusFilters.map((status) {
              final selected = _statusFilter == status;
              final count = status == 'ALL'
                  ? _webTotalLeadCount
                  : (_webStatusCounts[status] ?? 0);
              return FilterChip(
                selected: selected,
                showCheckmark: false,
                label: Text('${_displayStatus(status)} ($count)'),
                onSelected: (_) {
                  setState(() {
                    _statusFilter = status;
                    _assignmentCategoryFilter = 'ALL';
                    _obTypeFilter =
                        _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
                    _postObRemarkFilter = 'ALL';
                    _activeProjectChipId = '';
                    _excelPage = 0;
                    _cardPage = 0;
                  });
                  _requestWebLeadLoad(resetLimit: true);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: allowedObFilters.map((type) {
              final selected = _obTypeFilter == type;
              final count = type == 'ALL'
                  ? _webTotalLeadCount
                  : (_webObTypeCounts[type] ?? 0);
              return FilterChip(
                selected: selected,
                showCheckmark: false,
                label: Text('${type.replaceAll('_', ' ')} ($count)'),
                onSelected: (_) {
                  setState(() {
                    _obTypeFilter = type;
                    _statusFilter = 'ALL';
                    _assignmentCategoryFilter = 'ALL';
                    _postObRemarkFilter = 'ALL';
                    _activeProjectChipId = '';
                    _excelPage = 0;
                    _cardPage = 0;
                  });
                  _requestWebLeadLoad(resetLimit: true);
                },
              );
            }).toList(),
          ),
          if (configuredProjectChips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: configuredProjectChips,
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'चिप चुनने पर पहला डेटा-सेट लोड होगा। नीचे स्क्रॉल करने पर अगला डेटा-सेट अपने आप लोड होगा।',
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: isCompact ? 12 : 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_canManageAll)
                OutlinedButton.icon(
                  onPressed: _webPagedLeadLoading || _saving
                      ? null
                      : _openBulkAssignFromWebPanel,
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Bulk Assign'),
                ),
              OutlinedButton.icon(
                onPressed: _clearAllLeadFinderFilters,
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('Reset Filters'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _webDeferredLoadCard() {
    final configuredProjects = _enabledCrmProjects();
    final projectCounts = <String, int>{};
    projectCounts.addAll(_webProjectCounts);
    if (projectCounts.isEmpty) {
      for (final project in configuredProjects) {
        projectCounts[project.id] = 0;
      }
      if (configuredProjects.isEmpty || _needsVirtualProjectType('BLINKIT')) {
        final zeptoCount = _webObTypeCounts['PRE_OB_ZEPTO'] ?? 0;
        final blinkitCount = math.max(0, _webTotalLeadCount - zeptoCount);
        projectCounts['BLINKIT'] = blinkitCount;
      }
      if (configuredProjects.isEmpty || _needsVirtualProjectType('ZEPTO')) {
        projectCounts['ZEPTO'] = _webObTypeCounts['PRE_OB_ZEPTO'] ?? 0;
      }
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        _crmProjectSwitchCard(projectCounts: projectCounts),
        const SizedBox(height: 8),
        _webDeferredLoadPanel(),
      ],
    );
  }

  Widget? _mobileLeadSyncProgressCard() {
    if (!_isNativeMobilePlatform || !_canManageAll) {
      return null;
    }
    final loaded = _mobilePagedLeadDocs.length;
    final total = _mobilePagedLeadEstimatedTotal;
    final isSyncing = _mobilePagedLeadInitialLoading ||
        _mobilePagedLeadLoadingMore ||
        _mobilePagedLeadCountingTotal;
    if (!isSyncing && loaded == 0) {
      return null;
    }

    final hasTotal = total > 0;
    final safeLoaded = hasTotal ? math.min(loaded, total) : loaded;
    final progress =
        hasTotal ? (safeLoaded / total).clamp(0, 1).toDouble() : null;
    final percent = progress == null ? null : (progress * 100).round();
    final roleLabel = _canManageAll ? 'Employer' : 'Employee';
    final title =
        isSyncing ? '$roleLabel Sync in Progress' : '$roleLabel Sync Complete';
    final subtitle = hasTotal
        ? '$safeLoaded / $total leads loaded'
        : '$safeLoaded leads loaded';
    final statusColor =
        isSyncing ? const Color(0xFF1D4ED8) : const Color(0xFF15803D);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isSyncing
                    ? Icons.downloading_rounded
                    : Icons.cloud_done_rounded,
                size: 18,
                color: statusColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  percent == null ? '...' : '$percent%',
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: const TextStyle(
              color: Color(0xFF475569),
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          if (_mobilePagedLeadUsingStoredData) ...[
            const SizedBox(height: 6),
            Text(
              'Stored data mode: app reopen par full resync skip hoga.',
              style: TextStyle(
                color: statusColor,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ],
          const SizedBox(height: 8),
          LinearProgressIndicator(
            minHeight: 7,
            value: progress,
            color: statusColor,
            backgroundColor: const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(999),
          ),
        ],
      ),
    );
  }

  Widget? _mobileOnDemandDataLoadCard() {
    if (!_isNativeMobilePlatform || _canManageAll) {
      return null;
    }
    final loading = _mobilePagedLeadInitialLoading ||
        _mobilePagedLeadLoadingMore ||
        _mobilePagedLeadCountingTotal;
    final requiresSelection = _employeeNeedsSharedDataSelection;
    final loaded = _mobilePagedLeadDocs.length;
    final total = _mobilePagedLeadEstimatedTotal;
    final subtitle = requiresSelection
        ? 'Employee Data Filter se employee select karein. Selection ke baad hi data load hoga.'
        : _mobileLeadQueryArmed
            ? total > 0
                ? 'Loaded $loaded / $total leads (selected chip)'
                : loaded > 0
                    ? 'Loaded $loaded leads (selected chip)'
                    : 'Chip par tap karte hi selected chip ka data load hoga.'
            : total > 0
                ? 'Assigned leads: $total. Chip par tap karte hi sirf us chip ka data load hoga.'
                : 'Assigned leads count load ho raha hai. Chip par tap karke selected data load karein.';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'On-demand Data Load',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (_mobilePagedLeadError.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _mobilePagedLeadError,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (!requiresSelection) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: loading || _saving
                  ? null
                  : () => unawaited(_loadWebDeferredFilterCounts(manual: true)),
              icon: loading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
              label: Text(loading ? 'Refreshing...' : 'Refresh Counts'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _mobileSyncingLightweightBody() {
    final progressCard = _mobileLeadSyncProgressCard();
    final loaded = _mobilePagedLeadDocs.length;
    final total = _mobilePagedLeadEstimatedTotal;
    final hasTotal = total > 0;
    final safeLoaded = hasTotal ? math.min(loaded, total) : loaded;
    final pending = hasTotal ? math.max(0, total - safeLoaded) : 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        if (progressCard != null) ...[
          progressCard,
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDCE6F7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Employer full sync chal raha hai',
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasTotal
                    ? '$safeLoaded loaded • $pending pending'
                    : '$safeLoaded leads loaded',
                style: const TextStyle(
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              const LinearProgressIndicator(
                minHeight: 3,
                color: Color(0xFF1D4ED8),
                backgroundColor: Color(0xFFE2E8F0),
              ),
              const SizedBox(height: 10),
              const Text(
                'Sync ke dauran lightweight mode active hai taaki app hang/crash na ho.',
                style: TextStyle(
                  color: Color(0xFF1E3A8A),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  int _leadSortScore(Map<String, dynamic> data) {
    final updatedAt = _toDate(data['updatedAt']) ?? _toDate(data['createdAt']);
    return updatedAt?.millisecondsSinceEpoch ?? 0;
  }

  int _leadSortScoreForDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    if (!_webLeadCacheEnabled && kIsWeb) {
      return _leadSortScore(doc.data());
    }
    final fingerprint = _leadFingerprint(doc);
    final cached = _leadSortScoreCache[doc.id];
    if (cached != null && cached.fingerprint == fingerprint) {
      return cached.value;
    }

    final score = _leadSortScore(doc.data());
    _leadSortScoreCache[doc.id] = _LeadDocCache<int>(
      fingerprint: fingerprint,
      value: score,
    );
    if (kIsWeb) {
      _trimLeadDocCacheToLimit(_leadSortScoreCache, _webLeadCacheHardLimit);
    }
    return score;
  }

  String _leadFingerprint(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final updatedAt = _toDate(data['updatedAt']) ?? _toDate(data['createdAt']);
    final stamp = updatedAt?.millisecondsSinceEpoch ?? 0;
    final status = _text(data['status']);
    final callCount = data['callCount']?.toString() ?? '';
    final lastOutcome = _text(data['lastOutcome']);
    return '$stamp|$status|$callCount|$lastOutcome|${data.length}';
  }

  void _pruneLeadCaches(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final activeIds = docs.map((doc) => doc.id).toSet();
    _normalizedLeadCache.removeWhere((id, _) => !activeIds.contains(id));
    _obTypeCache.removeWhere((id, _) => !activeIds.contains(id));
    _searchHaystackCache.removeWhere((id, _) => !activeIds.contains(id));
    _leadSortScoreCache.removeWhere((id, _) => !activeIds.contains(id));

    if (kIsWeb) {
      _trimLeadDocCacheToLimit(_normalizedLeadCache, _webLeadCacheHardLimit);
      _trimLeadDocCacheToLimit(_obTypeCache, _webLeadCacheHardLimit);
      _trimLeadDocCacheToLimit(_searchHaystackCache, _webLeadCacheHardLimit);
      _trimLeadDocCacheToLimit(_leadSortScoreCache, _webLeadCacheHardLimit);
    }
  }

  void _trimLeadDocCacheToLimit<T>(
    Map<String, _LeadDocCache<T>> cache,
    int maxEntries,
  ) {
    if (!kIsWeb || maxEntries <= 0) {
      return;
    }
    if (cache.length <= maxEntries) {
      return;
    }
    final overflow = cache.length - maxEntries;
    final keys = cache.keys.toList();
    for (var i = 0; i < overflow; i++) {
      cache.remove(keys[i]);
    }
  }

  bool _isWebLeadCacheEnabled(int leadCount) {
    return !kIsWeb || leadCount <= _webLeadCacheMaxDocs;
  }

  void _syncWebLeadCachePolicy(int leadCount) {
    final shouldEnable = _isWebLeadCacheEnabled(leadCount);
    if (_webLeadCacheEnabled == shouldEnable) {
      return;
    }
    _webLeadCacheEnabled = shouldEnable;
    if (!_webLeadCacheEnabled) {
      _normalizedLeadCache.clear();
      _obTypeCache.clear();
      _searchHaystackCache.clear();
      _leadSortScoreCache.clear();
      _leadFilterCacheResult =
          const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
      _leadFilterCacheKey = '';
      _leadFilterCacheSnapshot = null;
      _leadFinderComputedCache = const _LeadFinderComputedData();
      _leadFinderComputedCacheKey = '';
      _leadFinderComputedCacheSnapshot = null;
      _leadSummaryCache = const _LeadSummarySnapshot();
      _leadSummaryCacheKey = '';
    }
  }

  Map<String, dynamic> _normalizedLeadDataForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    if (!_webLeadCacheEnabled && kIsWeb) {
      return _normalizedLeadData(doc.data());
    }
    final fingerprint = _leadFingerprint(doc);
    final cached = _normalizedLeadCache[doc.id];
    if (cached != null && cached.fingerprint == fingerprint) {
      return cached.value;
    }

    final normalized = _normalizedLeadData(doc.data());
    _normalizedLeadCache[doc.id] = _LeadDocCache<Map<String, dynamic>>(
      fingerprint: fingerprint,
      value: normalized,
    );
    if (kIsWeb) {
      _trimLeadDocCacheToLimit(_normalizedLeadCache, _webLeadCacheHardLimit);
    }
    return normalized;
  }

  String _detectObTypeForDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    if (!_webLeadCacheEnabled && kIsWeb) {
      return _leadPrimaryObType(doc.data());
    }
    final fingerprint = _leadFingerprint(doc);
    final cached = _obTypeCache[doc.id];
    if (cached != null && cached.fingerprint == fingerprint) {
      return cached.value;
    }

    final obType = _leadPrimaryObType(doc.data());
    _obTypeCache[doc.id] = _LeadDocCache<String>(
      fingerprint: fingerprint,
      value: obType,
    );
    if (kIsWeb) {
      _trimLeadDocCacheToLimit(_obTypeCache, _webLeadCacheHardLimit);
    }
    return obType;
  }

  bool _leadHasObTypeForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String obTypeRaw,
  ) {
    final obType = _safeObType(obTypeRaw);
    if (obType == 'ALL') {
      return true;
    }
    return _detectObTypeForDoc(doc) == obType;
  }

  String _obFieldsHaystackFromNormalized(
    Map<String, dynamic> normalizedData,
    String obType,
  ) {
    if (obType == 'ALL') {
      return '';
    }

    final fields = obType == 'POST_OB'
        ? _postObFields
        : obType == 'FOD_TRACKER'
            ? _fodTrackerFields
            : obType == 'PRE_OB_ZEPTO'
                ? _preObZeptoFields
                : _preObFields;

    final parts = <String>[];
    for (final field in fields) {
      final value = _valueFromNormalized(normalizedData, field);
      if (value.isEmpty || value == '-') {
        continue;
      }
      parts.add(field);
      parts.add(_redactedValueForField(fieldKey: field, value: value));
    }
    return parts.join(' ');
  }

  String _searchHaystackForDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    if (!_webLeadCacheEnabled && kIsWeb) {
      final data = doc.data();
      final normalizedData = _normalizedLeadData(data);
      final status = _normalizedStatus(_text(data['status'], fallback: 'NEW'));
      final obType = _detectObTypeForDoc(doc);
      final onboardingDate = _valueFromNormalized(
        normalizedData,
        'onboarding_date',
      );
      final lifecycleStatus = _lifecycleStatusFromNormalized(normalizedData);
      final firstOrderDate = _valueFromNormalized(
        normalizedData,
        'first_order_date',
      );
      final g200OrderDate = _valueFromNormalized(
        normalizedData,
        'g_200_order_date',
      );
      final lifetimeOrders = _valueFromNormalized(
        normalizedData,
        'lifetime_orders',
      );
      var creator = _valueFromNormalized(normalizedData, 'creator');
      if (creator.isEmpty) {
        creator = _valueFromNormalized(normalizedData, 'created_by');
      }
      if (creator.isEmpty) {
        creator = _valueFromNormalized(normalizedData, 'createdby');
      }

      final customerName = _text(data['customerName']);
      final phone = _text(data['phone']);
      final company = _text(data['company']);
      final leadId = _text(data['leadId'], fallback: doc.id);
      final assignedToName = _assignedNameForLeadData(data);
      final obFieldsHaystack = _obFieldsHaystackFromNormalized(
        normalizedData,
        obType,
      );

      return '$customerName $phone $company $leadId ${doc.id} $assignedToName $status $obType '
              '$obFieldsHaystack $onboardingDate $lifecycleStatus $firstOrderDate $creator '
              '$g200OrderDate $lifetimeOrders'
          .toLowerCase();
    }
    final fingerprint = _leadFingerprint(doc);
    final cached = _searchHaystackCache[doc.id];
    if (cached != null && cached.fingerprint == fingerprint) {
      return cached.value;
    }

    final data = doc.data();
    final normalizedData = _normalizedLeadDataForDoc(doc);
    final status = _normalizedStatus(_text(data['status'], fallback: 'NEW'));
    final obType = _detectObTypeForDoc(doc);
    final onboardingDate = _valueFromNormalized(
      normalizedData,
      'onboarding_date',
    );
    final lifecycleStatus = _lifecycleStatusFromNormalized(normalizedData);
    final firstOrderDate = _valueFromNormalized(
      normalizedData,
      'first_order_date',
    );
    final g200OrderDate = _valueFromNormalized(
      normalizedData,
      'g_200_order_date',
    );
    final lifetimeOrders = _valueFromNormalized(
      normalizedData,
      'lifetime_orders',
    );
    var creator = _valueFromNormalized(normalizedData, 'creator');
    if (creator.isEmpty) {
      creator = _valueFromNormalized(normalizedData, 'created_by');
    }
    if (creator.isEmpty) {
      creator = _valueFromNormalized(normalizedData, 'createdby');
    }

    final customerName = _text(data['customerName']);
    final phone = _text(data['phone']);
    final company = _text(data['company']);
    final leadId = _text(data['leadId'], fallback: doc.id);
    final assignedToName = _assignedNameForLeadData(data);
    final obFieldsHaystack = _obFieldsHaystackFromNormalized(
      normalizedData,
      obType,
    );

    final haystack =
        '$customerName $phone $company $leadId ${doc.id} $assignedToName $status $obType '
                '$obFieldsHaystack $onboardingDate $lifecycleStatus $firstOrderDate $creator '
                '$g200OrderDate $lifetimeOrders'
            .toLowerCase();

    _searchHaystackCache[doc.id] = _LeadDocCache<String>(
      fingerprint: fingerprint,
      value: haystack,
    );
    if (kIsWeb) {
      _trimLeadDocCacheToLimit(_searchHaystackCache, _webLeadCacheHardLimit);
    }
    return haystack;
  }

  int _logSortScore(Map<String, dynamic> data) {
    final callAt = _toDate(data['callAt']) ?? _toDate(data['createdAt']);
    return callAt?.millisecondsSinceEpoch ?? 0;
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _applyLeadFilters(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    QuerySnapshot<Map<String, dynamic>>? sourceSnapshot,
  }) {
    final query = _searchQuery.trim().toLowerCase();
    final applyExtraObFilters =
        _shouldShowObExtraFilters() && _hasPostObExtraSelections();
    final applyPreObExtraFilters =
        _shouldShowPreObExtraFilters() && _hasPreObExtraSelections();
    final canUseFilterCache = _isWebLeadCacheEnabled(docs.length);
    final filterCacheKey = _leadFilterStateCacheKey(
      docs: docs,
      query: query,
      applyExtraObFilters: applyExtraObFilters,
      applyPreObExtraFilters: applyPreObExtraFilters,
    );
    final canReuseCachedFilter = canUseFilterCache &&
        _leadFilterCacheKey == filterCacheKey &&
        ((sourceSnapshot != null &&
                identical(_leadFilterCacheSnapshot, sourceSnapshot)) ||
            (sourceSnapshot == null && _leadFilterCacheSnapshot == null));
    if (canReuseCachedFilter) {
      return _leadFilterCacheResult;
    }
    if (!canUseFilterCache && (_leadFilterCacheKey.isNotEmpty)) {
      _leadFilterCacheKey = '';
      _leadFilterCacheSnapshot = null;
      _leadFilterCacheResult =
          const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    }

    final onboardingDateSelected = applyExtraObFilters
        ? _normalizedDateFilterSet(_onboardingDateSelections)
        : const <String>{};
    final firstOrderDateSelected = applyExtraObFilters
        ? _normalizedDateFilterSet(_firstOrderDateSelections)
        : const <String>{};
    final lifecycleSelected = applyExtraObFilters
        ? _normalizedFilterSet(_lifecycleStatusSelections)
        : const <String>{};
    final creatorSelected = applyExtraObFilters
        ? _normalizedFilterSet(_creatorSelections)
        : const <String>{};
    final g200OrderDateSelected = applyExtraObFilters
        ? _normalizedDateFilterSet(_g200OrderDateSelections)
        : const <String>{};
    final lifetimeOrdersSelected = applyExtraObFilters
        ? _normalizedFilterSet(_lifetimeOrdersSelections)
        : const <String>{};
    final preObIdSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObIdSelections)
        : const <String>{};
    final preObLeadExpireDateSelected = applyPreObExtraFilters
        ? _normalizedDateFilterSet(_preObLeadExpireDateSelections)
        : const <String>{};
    final preObNameSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObNameSelections)
        : const <String>{};
    final preObCitySelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObCitySelections)
        : const <String>{};
    final preObStoreSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObStoreSelections)
        : const <String>{};
    final preObCallingPrioritySelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObCallingPrioritySelections)
        : const <String>{};
    final preObUpfrontAmountSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObUpfrontAmountSelections)
        : const <String>{};
    final preObHealthyStoreSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObHealthyStoreSelections)
        : const <String>{};
    final preObPanDetailsSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObPanDetailsSelections)
        : const <String>{};
    final preObChatClosedSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObChatClosedSelections)
        : const <String>{};
    final preObReadSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObReadSelections)
        : const <String>{};
    final preObNtrestedSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObNtrestedSelections)
        : const <String>{};
    final preObNotIntrestedSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObNotIntrestedSelections)
        : const <String>{};
    final preObObDoneSelected = applyPreObExtraFilters
        ? _normalizedFilterSet(_preObObDoneSelections)
        : const <String>{};
    final hasSearchQuery = query.isNotEmpty;
    final hasBulkSearchTokens = _bulkSearchTokens.isNotEmpty;
    final requiresNormalizedLeadData =
        applyExtraObFilters || applyPreObExtraFilters;

    final filtered = docs.where((doc) {
      final data = doc.data();
      final status = _normalizedStatus(_text(data['status'], fallback: 'NEW'));
      if (_statusFilter != 'ALL' && status != _statusFilter) {
        return false;
      }
      final primaryObType = _detectObTypeForDoc(doc);
      if (!_obTypeMatchesFilterValue(
        actualObType: primaryObType,
        filterObType: _obAccessType,
        includePreObFamily: true,
      )) {
        return false;
      }
      if (!_obTypeMatchesFilterValue(
        actualObType: primaryObType,
        filterObType: _obTypeFilter,
      )) {
        return false;
      }
      if (!_matchesAssignmentCategoryForDoc(
        doc,
        assignmentCategoryFilter: _assignmentCategoryFilter,
      )) {
        return false;
      }
      if (!_matchesActiveProjectChipForDoc(doc)) {
        return false;
      }

      if (!requiresNormalizedLeadData &&
          !hasSearchQuery &&
          !hasBulkSearchTokens) {
        return true;
      }

      Map<String, dynamic>? normalizedData;
      Map<String, dynamic> ensureNormalizedData() =>
          normalizedData ??= _normalizedLeadDataForDoc(doc);
      String normalizedValue(String key) =>
          _valueFromNormalized(ensureNormalizedData(), key);

      if (applyExtraObFilters) {
        final onboardingDate = normalizedValue('onboarding_date');
        final firstOrderDate = normalizedValue('first_order_date');
        final g200OrderDate = normalizedValue('g_200_order_date');
        final lifetimeOrders = normalizedValue('lifetime_orders');
        final lifecycleStatus =
            _lifecycleStatusFromNormalized(ensureNormalizedData());
        var creator = normalizedValue('creator');
        if (creator.isEmpty) {
          creator = normalizedValue('created_by');
        }
        if (creator.isEmpty) {
          creator = normalizedValue('createdby');
        }
        if (!_matchesMultiSelectNormalized(
          value: onboardingDate,
          normalizedSelected: onboardingDateSelected,
          dateAware: true,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: firstOrderDate,
          normalizedSelected: firstOrderDateSelected,
          dateAware: true,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: lifecycleStatus,
          normalizedSelected: lifecycleSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: creator,
          normalizedSelected: creatorSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: g200OrderDate,
          normalizedSelected: g200OrderDateSelected,
          dateAware: true,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: lifetimeOrders,
          normalizedSelected: lifetimeOrdersSelected,
        )) {
          return false;
        }
      }

      if (applyPreObExtraFilters) {
        final preObId = normalizedValue('id');
        final preObLeadExpireDate = normalizedValue('lead_expire_date');
        var preObName = normalizedValue('name');
        if (preObName.isEmpty) {
          preObName = _text(data['customerName']);
        }
        final preObCity = normalizedValue('city_name');
        final preObStore = normalizedValue('store_selected');
        final preObCallingPriority = normalizedValue('calling_priority');
        final preObUpfrontAmount = normalizedValue('upfront_amount');
        final preObHealthyStore = normalizedValue('healthy_store');
        final preObPanDetails =
            normalizedValue('pan_details_belong_to_someone_else');
        final preObChatClosed = normalizedValue('chat_closed');
        final preObRead = normalizedValue('read');
        final preObNtrested = normalizedValue('ntrested');
        final preObNotIntrested = normalizedValue('not_intrested');
        final preObObDone = normalizedValue('ob_done');
        if (!_matchesMultiSelectNormalized(
          value: preObId,
          normalizedSelected: preObIdSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObLeadExpireDate,
          normalizedSelected: preObLeadExpireDateSelected,
          dateAware: true,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObName,
          normalizedSelected: preObNameSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObCity,
          normalizedSelected: preObCitySelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObStore,
          normalizedSelected: preObStoreSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObCallingPriority,
          normalizedSelected: preObCallingPrioritySelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObUpfrontAmount,
          normalizedSelected: preObUpfrontAmountSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObHealthyStore,
          normalizedSelected: preObHealthyStoreSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObPanDetails,
          normalizedSelected: preObPanDetailsSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObChatClosed,
          normalizedSelected: preObChatClosedSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObRead,
          normalizedSelected: preObReadSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObNtrested,
          normalizedSelected: preObNtrestedSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObNotIntrested,
          normalizedSelected: preObNotIntrestedSelected,
        )) {
          return false;
        }
        if (!_matchesMultiSelectNormalized(
          value: preObObDone,
          normalizedSelected: preObObDoneSelected,
        )) {
          return false;
        }
      }

      if (!hasSearchQuery && !hasBulkSearchTokens) {
        return true;
      }

      final haystack = _searchHaystackForDoc(doc);
      if (hasSearchQuery && !haystack.contains(query)) {
        return false;
      }

      if (hasBulkSearchTokens) {
        final tokenMatch = _leadMatchesBulkSearchTokens(doc, _bulkSearchTokens);
        if (!tokenMatch) {
          return false;
        }
      }

      return true;
    }).toList();

    filtered.sort(
      (a, b) => _leadSortScoreForDoc(b).compareTo(_leadSortScoreForDoc(a)),
    );
    if (canUseFilterCache) {
      _leadFilterCacheSnapshot = sourceSnapshot;
      _leadFilterCacheKey = filterCacheKey;
      _leadFilterCacheResult = filtered;
    }
    return filtered;
  }

  String _selectionStateCacheKey(Set<String> values) {
    if (values.isEmpty) {
      return '';
    }
    final sorted = values.map((item) => item.trim()).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted.join('\u0001');
  }

  String _bulkTokensCacheKey(Set<String> values) {
    if (values.isEmpty) {
      return '';
    }
    final sorted = values.toList()..sort();
    return sorted.join('\u0001');
  }

  String _docsListCacheKey(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    if (docs.isEmpty) {
      return '0';
    }
    final firstId = docs.first.id;
    final midId = docs[docs.length ~/ 2].id;
    final lastId = docs.last.id;
    return '${docs.length}|$firstId|$midId|$lastId';
  }

  String _leadFilterStateCacheKey({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    required String query,
    required bool applyExtraObFilters,
    required bool applyPreObExtraFilters,
  }) {
    return <String>[
      _docsListCacheKey(docs),
      _statusFilter,
      _obTypeFilter,
      _obAccessType,
      _assignmentCategoryFilter,
      _normalizedCrmProjectFilter(_crmProjectFilter),
      _activeProjectChipId.trim().toUpperCase(),
      _currentSharedOwnerSelectionToken(),
      query,
      _bulkTokensCacheKey(_bulkSearchTokens),
      applyExtraObFilters ? '1' : '0',
      applyExtraObFilters
          ? _selectionStateCacheKey(_onboardingDateSelections)
          : '',
      applyExtraObFilters
          ? _selectionStateCacheKey(_firstOrderDateSelections)
          : '',
      applyExtraObFilters ? _selectionStateCacheKey(_creatorSelections) : '',
      applyExtraObFilters
          ? _selectionStateCacheKey(_lifecycleStatusSelections)
          : '',
      applyExtraObFilters
          ? _selectionStateCacheKey(_g200OrderDateSelections)
          : '',
      applyExtraObFilters
          ? _selectionStateCacheKey(_lifetimeOrdersSelections)
          : '',
      applyPreObExtraFilters ? '1' : '0',
      applyPreObExtraFilters ? _selectionStateCacheKey(_preObIdSelections) : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObLeadExpireDateSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObNameSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObCitySelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObStoreSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObCallingPrioritySelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObUpfrontAmountSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObHealthyStoreSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObPanDetailsSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObChatClosedSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObReadSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObNtrestedSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObNotIntrestedSelections)
          : '',
      applyPreObExtraFilters
          ? _selectionStateCacheKey(_preObObDoneSelections)
          : '',
    ].join('|');
  }

  Set<String> _parseBulkSearchTokens(String raw) {
    return raw
        .toLowerCase()
        .split(RegExp(r'[\n,;|\t ]+'))
        .map((token) => token.trim())
        .where((token) => token.length >= 2)
        .toSet();
  }

  Future<void> _applySearchFromInput() async {
    final value = _searchController.text.trim();
    final current = _searchQuery.trim();
    final searchChanged = value != current;
    if (searchChanged) {
      setState(() {
        _searchQuery = value;
        _excelPage = 0;
        _cardPage = 0;
        if (value.isNotEmpty) {
          _markWebLoadRequested(resetLimit: true);
        }
      });
    }

    var autoSwitchedSection = false;
    if (value.isNotEmpty) {
      autoSwitchedSection = await _autoSwitchSectionForSearchQuery(value);
    }

    if (kIsWeb && _webLazyLoadEnabled) {
      _requestWebLeadLoad(
        resetLimit: searchChanged || autoSwitchedSection || value.isNotEmpty,
      );
    }
    if (_isEmployeeMobileOnDemandMode) {
      _requestMobileLeadLoadForCurrentFilters(
        forceRemoteSync: autoSwitchedSection,
      );
    }
  }

  void _clearSearchInputAndResults() {
    if (_searchController.text.trim().isEmpty && _searchQuery.trim().isEmpty) {
      return;
    }
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _excelPage = 0;
      _cardPage = 0;
      if (_isEmployeeMobileOnDemandMode) {
        _mobileLeadQueryArmed = false;
        _resetMobilePagedLeadState(loading: false);
        _mobilePagedLeadEstimatedTotal = _webTotalLeadCount;
        _mobilePagedLeadCountingTotal = false;
        if (!_employeeHasSharedDataAccess) {
          _sharedDataOwnerFilterUid = _uid;
          _activeSharedDataOwnerUid = _uid;
        }
      }
    });
    if (_isEmployeeMobileOnDemandMode) {
      if (_employeeHasSharedDataAccess) {
        unawaited(_loadSharedOwnerLeadCounts());
      }
      unawaited(_loadWebDeferredFilterCounts(manual: true));
      unawaited(_persistMobileLeadResumeState());
    }
  }

  Future<Set<String>?> _openMultiSelectFilterDialog({
    required String title,
    required List<String> options,
    required Set<String> selected,
  }) async {
    final allOptions = <String>{...options, ...selected}
        .map((item) => item.trim())
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final tempSelected = selected.toSet();
    final searchController = TextEditingController();
    final conditionController = TextEditingController();
    var sortAscending = true;
    var conditionType = 'CONTAINS';

    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            DateTime? parseDateLoose(String raw) {
              return _tryParseLooseDateToken(raw);
            }

            int compareValues(String left, String right) {
              final leftNum = double.tryParse(left.trim());
              final rightNum = double.tryParse(right.trim());
              if (leftNum != null && rightNum != null) {
                return leftNum.compareTo(rightNum);
              }

              final leftDate = parseDateLoose(left);
              final rightDate = parseDateLoose(right);
              if (leftDate != null && rightDate != null) {
                return leftDate.compareTo(rightDate);
              }

              return left.trim().toLowerCase().compareTo(
                    right.trim().toLowerCase(),
                  );
            }

            bool matchesCondition(String value) {
              final rawQuery = conditionController.text.trim();
              final query = rawQuery.toLowerCase();
              if (query.isEmpty) {
                return true;
              }
              final sourceRaw = value.trim();
              final source = sourceRaw.toLowerCase();
              switch (conditionType) {
                case 'GREATER_THAN':
                  return compareValues(sourceRaw, rawQuery) > 0;
                case 'GREATER_OR_EQUAL':
                  return compareValues(sourceRaw, rawQuery) >= 0;
                case 'LESS_THAN':
                  return compareValues(sourceRaw, rawQuery) < 0;
                case 'LESS_OR_EQUAL':
                  return compareValues(sourceRaw, rawQuery) <= 0;
                case 'EQUAL_TO':
                  return compareValues(sourceRaw, rawQuery) == 0;
                case 'NOT_EQUAL_TO':
                  return compareValues(sourceRaw, rawQuery) != 0;
                case 'BETWEEN':
                case 'NOT_BETWEEN':
                  final parts = rawQuery
                      .split(RegExp(r'\s*,\s*|\s*\.\.\s*'))
                      .map((item) => item.trim())
                      .where((item) => item.isNotEmpty)
                      .toList();
                  if (parts.length < 2) {
                    return true;
                  }
                  final low = parts[0];
                  final high = parts[1];
                  final inRange = compareValues(sourceRaw, low) >= 0 &&
                      compareValues(sourceRaw, high) <= 0;
                  return conditionType == 'BETWEEN' ? inRange : !inRange;
                case 'CONTAINS':
                default:
                  if (source.isEmpty && query == 'blank') {
                    return true;
                  }
                  return source.contains(query);
              }
            }

            String optionLabel(String value) {
              if (value.trim().isEmpty) {
                return '(Blank)';
              }
              return value;
            }

            final searchQuery = searchController.text.trim().toLowerCase();
            final visibleOptions = allOptions.where((item) {
              if (searchQuery.isNotEmpty) {
                final itemText = item.toLowerCase();
                final labelText = optionLabel(item).toLowerCase();
                final matchesBlankAlias =
                    itemText.isEmpty && searchQuery.contains('blank');
                if (!itemText.contains(searchQuery) &&
                    !labelText.contains(searchQuery) &&
                    !matchesBlankAlias) {
                  return false;
                }
              }
              return matchesCondition(item);
            }).toList()
              ..sort((a, b) {
                final x = a.toLowerCase();
                final y = b.toLowerCase();
                return sortAscending ? x.compareTo(y) : y.compareTo(x);
              });

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 460,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.82,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisSize: MainAxisSize.max,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                sortAscending = true;
                              });
                            },
                            child: const Text('Sort A to Z'),
                          ),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                sortAscending = false;
                              });
                            },
                            child: const Text('Sort Z to A'),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const Text(
                            'Filter by condition',
                            style: TextStyle(
                              color: Color(0xFF334155),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: conditionType,
                              isDense: true,
                              items: const [
                                DropdownMenuItem(
                                  value: 'CONTAINS',
                                  child: Text('Contains'),
                                ),
                                DropdownMenuItem(
                                  value: 'GREATER_THAN',
                                  child: Text('Greater than'),
                                ),
                                DropdownMenuItem(
                                  value: 'GREATER_OR_EQUAL',
                                  child: Text('Greater than or equal to'),
                                ),
                                DropdownMenuItem(
                                  value: 'LESS_THAN',
                                  child: Text('Less than'),
                                ),
                                DropdownMenuItem(
                                  value: 'LESS_OR_EQUAL',
                                  child: Text('Less than or equal to'),
                                ),
                                DropdownMenuItem(
                                  value: 'EQUAL_TO',
                                  child: Text('Is equal to'),
                                ),
                                DropdownMenuItem(
                                  value: 'NOT_EQUAL_TO',
                                  child: Text('Is not equal to'),
                                ),
                                DropdownMenuItem(
                                  value: 'BETWEEN',
                                  child: Text('Is between'),
                                ),
                                DropdownMenuItem(
                                  value: 'NOT_BETWEEN',
                                  child: Text('Is not between'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value == null) {
                                  return;
                                }
                                setDialogState(() {
                                  conditionType = value;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: conditionController,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Condition value',
                          hintText: 'Between ke liye: min,max',
                          prefixIcon: Icon(Icons.filter_list_alt),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton(
                            onPressed: visibleOptions.isEmpty
                                ? null
                                : () {
                                    setDialogState(() {
                                      tempSelected
                                        ..clear()
                                        ..addAll(visibleOptions);
                                    });
                                  },
                            child: const Text('Select All'),
                          ),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                tempSelected.clear();
                              });
                            },
                            child: const Text('Clear'),
                          ),
                          const Spacer(),
                          Flexible(
                            child: Text(
                              'Displaying ${visibleOptions.length} • ${tempSelected.length} selected',
                              textAlign: TextAlign.end,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF475569),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      TextField(
                        controller: searchController,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Filter by values',
                          hintText: 'Search values',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: visibleOptions.isEmpty
                            ? const Center(
                                child: Text(
                                  'No values available for current filter.',
                                  style: TextStyle(color: Color(0xFF64748B)),
                                ),
                              )
                            : ListView.builder(
                                itemCount: visibleOptions.length,
                                itemBuilder: (context, index) {
                                  final option = visibleOptions[index];
                                  final checked = tempSelected.contains(option);
                                  return CheckboxListTile(
                                    dense: true,
                                    value: checked,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      optionLabel(option),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onChanged: (value) {
                                      setDialogState(() {
                                        if (value == true) {
                                          tempSelected.add(option);
                                        } else {
                                          tempSelected.remove(option);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () =>
                                Navigator.pop(context, tempSelected),
                            child: const Text('Apply'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    searchController.dispose();
    conditionController.dispose();
    return result;
  }

  Widget _multiSelectFilterField({
    required String label,
    required IconData icon,
    required List<String> options,
    required Set<String> selected,
    required ValueChanged<Set<String>> onApply,
    double width = 220,
  }) {
    final selectedCount = selected.length;
    final valueText = selectedCount == 0 ? 'ALL' : '$selectedCount selected';
    final canOpen = options.isNotEmpty || selected.isNotEmpty;

    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: !canOpen
            ? null
            : () async {
                final picked = await _openMultiSelectFilterDialog(
                  title: label,
                  options: options,
                  selected: selected,
                );
                if (picked == null) {
                  return;
                }
                onApply(picked);
                if (_statusFilter != 'ALL') {
                  setState(() {
                    _statusFilter = 'ALL';
                  });
                  if (mounted) {
                    final messenger = ScaffoldMessenger.of(context);
                    messenger.hideCurrentSnackBar();
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Status filter auto ALL ho gaya, taki selected filter ka data visible rahe.',
                        ),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                }
              },
        child: InputDecorator(
          decoration: InputDecoration(
            isDense: true,
            labelText: label,
            prefixIcon: Icon(icon),
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: Text(
            valueText,
            style: TextStyle(
              color:
                  canOpen ? const Color(0xFF0F172A) : const Color(0xFF94A3B8),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openBulkSearchDialog({
    List<QueryDocumentSnapshot<Map<String, dynamic>>> sourceLeads =
        const <QueryDocumentSnapshot<Map<String, dynamic>>>[],
  }) async {
    if (!_canManageAll) {
      return;
    }

    final controller = TextEditingController(
      text: _bulkSearchRaw.isEmpty ? _searchQuery.trim() : _bulkSearchRaw,
    );
    var assignMatchedLeads = false;
    var updateAssignedLeads = true;
    var markImportantAfterAssign = false;
    var selectedAssigneeUid =
        _assignees.isNotEmpty ? _assignees.first.uid : _uid;

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Bulk Search (Admin)'),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Names ya phone numbers ko comma/new line me paste karo. Matching leads ek saath filter ho jayengi.',
                      style: TextStyle(color: Color(0xFF475569)),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: controller,
                      minLines: 6,
                      maxLines: 12,
                      decoration: const InputDecoration(
                        hintText: 'Ex:\nAmit\n9876543210\nRohan, 9910010020',
                        alignLabelWithHint: true,
                      ),
                    ),
                    if (_assignees.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SwitchListTile.adaptive(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: assignMatchedLeads,
                        title: const Text('Bulk assign matched leads'),
                        subtitle: const Text(
                          'ON par bulk search result ko selected agent ko assign karega.',
                          style: TextStyle(fontSize: 12),
                        ),
                        onChanged: (value) {
                          setDialogState(() {
                            assignMatchedLeads = value;
                          });
                        },
                      ),
                      if (assignMatchedLeads) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: selectedAssigneeUid,
                          decoration: const InputDecoration(
                            labelText: 'Assign To Agent',
                          ),
                          items: _assignees
                              .map(
                                (item) => DropdownMenuItem<String>(
                                  value: item.uid,
                                  child: Text('${item.name} (${item.role})'),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value == null) {
                              return;
                            }
                            setDialogState(() {
                              selectedAssigneeUid = value;
                            });
                          },
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile.adaptive(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: updateAssignedLeads,
                          title: const Text('Assigned leads update/reassign'),
                          subtitle: const Text(
                            'ON: already assigned leads bhi selected agent ko update hongi.',
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (value) {
                            setDialogState(() {
                              updateAssignedLeads = value;
                            });
                          },
                        ),
                        const SizedBox(height: 4),
                        SwitchListTile.adaptive(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: markImportantAfterAssign,
                          title: const Text('Important tag bhi lagao'),
                          subtitle: const Text(
                            'ON par assigned leads Important bucket me bhi mark hongi.',
                            style: TextStyle(fontSize: 12),
                          ),
                          onChanged: (value) {
                            setDialogState(() {
                              markImportantAfterAssign = value;
                            });
                          },
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, <String, dynamic>{
                    'raw': '',
                    'assignMatchedLeads': false,
                    'assigneeUid': selectedAssigneeUid,
                    'updateAssignedLeads': true,
                    'markImportantAfterAssign': false,
                  }),
                  child: const Text('Clear'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, <String, dynamic>{
                    'raw': controller.text,
                    'assignMatchedLeads': assignMatchedLeads,
                    'assigneeUid': selectedAssigneeUid,
                    'updateAssignedLeads': updateAssignedLeads,
                    'markImportantAfterAssign': markImportantAfterAssign,
                  }),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();

    if (payload == null) {
      return;
    }

    final raw = _text(payload['raw']);
    final tokens = _parseBulkSearchTokens(raw);
    final shouldAssignMatchedLeads =
        _boolOrDefault(payload['assignMatchedLeads'], fallback: false);
    final selectedAgentUid = _text(payload['assigneeUid']);
    final shouldUpdateAssignedLeads =
        _boolOrDefault(payload['updateAssignedLeads'], fallback: true);
    final shouldMarkImportantAfterAssign =
        _boolOrDefault(payload['markImportantAfterAssign'], fallback: false);

    setState(() {
      _bulkSearchRaw = raw;
      _bulkSearchTokens = tokens;
    });

    if (raw.isNotEmpty && tokens.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bulk search ke liye kam se kam 2 character wale terms dein.',
          ),
        ),
      );
      return;
    }

    if (tokens.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bulk search applied: ${tokens.length} terms')),
      );
    }

    if (!shouldAssignMatchedLeads) {
      return;
    }
    if (tokens.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bulk assign ke liye bulk search terms dena zaroori hai.',
          ),
        ),
      );
      return;
    }

    List<QueryDocumentSnapshot<Map<String, dynamic>>> assignSourceLeads;
    if (sourceLeads.isNotEmpty) {
      assignSourceLeads = sourceLeads;
    } else if (kIsWeb && _webLazyLoadEnabled) {
      assignSourceLeads = _webPagedLeadDocs;
    } else if (_isNativeMobilePlatform) {
      assignSourceLeads = _mobilePagedLeadDocs;
    } else {
      assignSourceLeads = const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    }

    if (assignSourceLeads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bulk assign ke liye visible leads nahi hain. Pehle filtered data load karein.',
          ),
        ),
      );
      return;
    }

    final assignee = _resolveAssignee(selectedAgentUid);
    if (assignee.uid.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assign agent select karein.')),
      );
      return;
    }

    final matchedLeads = _applyLeadFilters(assignSourceLeads);
    if (matchedLeads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bulk search terms se koi matching lead nahi mili.'),
        ),
      );
      return;
    }

    final assignableLeads = shouldUpdateAssignedLeads
        ? matchedLeads
        : matchedLeads
            .where((doc) => _assignedUidForLeadData(doc.data()).isEmpty)
            .toList();
    final skippedAssignedCount = matchedLeads.length - assignableLeads.length;
    if (assignableLeads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shouldUpdateAssignedLeads
                ? 'Assign ke liye leads nahi mili.'
                : 'All matched leads already assigned hain. Toggle ON karke reassign karein.',
          ),
        ),
      );
      return;
    }

    final leadIds = assignableLeads
        .map((doc) => doc.id.trim())
        .where((id) {
          return id.isNotEmpty;
        })
        .toSet()
        .toList();
    if (leadIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assignable lead ids nahi mile.')),
      );
      return;
    }

    final previousAssignmentByLeadId = <String, Map<String, String>>{};
    for (final doc in assignableLeads) {
      final data = doc.data();
      final previousUid = _assignedUidForLeadData(data);
      final previousName = _text(
        _assignedNameForLeadData(data),
        fallback: _assigneeLabelByUid(previousUid, fallback: previousUid),
      );
      previousAssignmentByLeadId[doc.id] = <String, String>{
        'uid': previousUid,
        'name': previousName,
      };
    }

    setState(() {
      _saving = true;
    });

    try {
      final result = await _runWithTimeout(
        actionName: 'Bulk search assign',
        timeout: _estimateBulkAssignTimeout(leadIds.length),
        action: () => CallingCrmService.bulkReassignLeads(
          leadIds: leadIds,
          assignedTo: assignee.uid,
          assignedToName: assignee.name,
          previousAssignmentByLeadId: previousAssignmentByLeadId,
          obTypeContext: _obTypeFilter,
        ),
      );

      var importantTagError = '';
      if (shouldMarkImportantAfterAssign && leadIds.isNotEmpty) {
        try {
          await _runWithTimeout(
            actionName: 'Bulk important tag',
            timeout: _estimateBulkAssignTimeout(leadIds.length),
            action: () => CallingCrmService.bulkSetLeadImportantFlags(
              leadIds: leadIds,
              isImportant: true,
              tag: 'IMPORTANT_LEAD',
            ),
          );
        } catch (e) {
          importantTagError = e.toString().replaceFirst('Exception: ', '');
        }
      }

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Bulk search assign done: ${result.updatedCount}/${result.requestedCount} -> ${assignee.name}'
            '${!shouldUpdateAssignedLeads && skippedAssignedCount > 0 ? ' | Skipped assigned: $skippedAssignedCount' : ''}'
            '${shouldMarkImportantAfterAssign && importantTagError.isEmpty ? ' | Important tag applied' : ''}'
            '${importantTagError.isNotEmpty ? ' | Important tag failed: $importantTagError' : ''}',
          ),
        ),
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
          _saving = false;
        });
      }
    }
  }

  Future<void> _openCreateLeadDialog() async {
    if (_saving) {
      return;
    }

    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final companyController = TextEditingController();
    final sourceController = TextEditingController(text: 'Manual');
    final notesController = TextEditingController();

    var selectedPriority = 'MEDIUM';
    var selectedAssignee = _assignees.isNotEmpty ? _assignees.first.uid : _uid;

    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Create Calling Lead'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Customer Name',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: phoneController,
                      decoration: const InputDecoration(labelText: 'Phone'),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: companyController,
                      decoration: const InputDecoration(
                        labelText: 'Company (optional)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: sourceController,
                      decoration: const InputDecoration(
                        labelText: 'Lead Source',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedPriority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: _priorityOptions
                          .map(
                            (p) => DropdownMenuItem<String>(
                              value: p,
                              child: Text(p),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedPriority = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedAssignee,
                      decoration: const InputDecoration(labelText: 'Assign To'),
                      items: _assignees
                          .map(
                            (item) => DropdownMenuItem<String>(
                              value: item.uid,
                              child: Text('${item.name} (${item.role})'),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedAssignee = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Notes'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final customerName = nameController.text.trim();
                    final phone = phoneController.text.trim();
                    if (customerName.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Customer name required hai.'),
                        ),
                      );
                      return;
                    }
                    if (phone.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Phone required hai.')),
                      );
                      return;
                    }

                    Navigator.pop(context, {
                      'customerName': customerName,
                      'phone': phone,
                      'company': companyController.text.trim(),
                      'source': sourceController.text.trim(),
                      'priority': selectedPriority,
                      'assignedTo': selectedAssignee,
                      'notes': notesController.text.trim(),
                    });
                  },
                  child: const Text('Create Lead'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    phoneController.dispose();
    companyController.dispose();
    sourceController.dispose();
    notesController.dispose();

    if (payload == null) {
      return;
    }

    final assigneeIndex = _assignees.indexWhere(
      (item) => item.uid == payload['assignedTo'],
    );
    final assignee = assigneeIndex >= 0 ? _assignees[assigneeIndex] : null;
    if (assignee == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Assignee not found.')));
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      await _runWithTimeout(
        actionName: 'Lead create',
        action: () => CallingCrmService.createLead(
          customerName: payload['customerName']!,
          phone: payload['phone']!,
          source: payload['source'] ?? 'Manual',
          company: payload['company'] ?? '',
          assignedTo: assignee.uid,
          assignedToName: assignee.name,
          notes: payload['notes'] ?? '',
          priority: payload['priority'] ?? 'MEDIUM',
        ),
      );

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lead created successfully.')),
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
          _saving = false;
        });
      }
    }
  }

  Future<void> _openReassignDialog({
    required String leadId,
    required String currentAssigneeId,
  }) async {
    if (_assignees.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Assignee list load nahi hui. Refresh karo.'),
        ),
      );
      return;
    }

    var selectedAssignee = currentAssigneeId;
    if (!_assignees.any((item) => item.uid == selectedAssignee)) {
      selectedAssignee = _assignees.first.uid;
    }

    final selected = await showDialog<String>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Reassign Lead'),
              content: DropdownButtonFormField<String>(
                initialValue: selectedAssignee,
                decoration: const InputDecoration(labelText: 'Assign To'),
                items: _assignees
                    .map(
                      (item) => DropdownMenuItem<String>(
                        value: item.uid,
                        child: Text('${item.name} (${item.role})'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }
                  setDialogState(() {
                    selectedAssignee = value;
                  });
                },
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, selectedAssignee),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (selected == null) {
      return;
    }

    final assigneeIndex = _assignees.indexWhere((item) => item.uid == selected);
    if (assigneeIndex < 0) {
      return;
    }

    try {
      await CallingCrmService.reassignLead(
        leadId: leadId,
        assignedTo: _assignees[assigneeIndex].uid,
        assignedToName: _assignees[assigneeIndex].name,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Lead reassigned.')));
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _setLeadImportantFlag({
    required String leadId,
    required String customerName,
    required bool isImportant,
  }) async {
    if (!_canManageAll) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Important lead mark karne ka access nahi hai.'),
        ),
      );
      return;
    }
    final safeLeadId = leadId.trim();
    if (safeLeadId.isEmpty ||
        _saving ||
        _savingImportantLeadIds.contains(safeLeadId)) {
      return;
    }

    setState(() {
      _savingImportantLeadIds.add(safeLeadId);
    });

    try {
      await _runWithTimeout(
        actionName:
            isImportant ? 'Important lead mark' : 'Important lead unmark',
        action: () => CallingCrmService.setLeadImportantFlag(
          leadId: safeLeadId,
          isImportant: isImportant,
        ),
      );
      if (!mounted) {
        return;
      }
      final safeName =
          customerName.trim().isEmpty ? 'Lead' : customerName.trim();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isImportant
                ? '"$safeName" ko Important Lead mark kar diya.'
                : '"$safeName" ko Important Lead list se hata diya.',
          ),
        ),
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
          _savingImportantLeadIds.remove(safeLeadId);
        });
      }
    }
  }

  Future<bool> _openLogCallDialog({
    required String leadId,
    String leadCustomerName = '',
    String leadPhone = '',
    String initialOutcome = 'CONNECTED',
    String initialSmartfloCallId = '',
    bool allowSmartfloLookupByPhone = false,
    Map<String, dynamic> leadContext = const <String, dynamic>{},
  }) async {
    if (_savingRemarkLeadIds.contains(leadId)) {
      return false;
    }

    final signals = _callingAgentSignals(leadContext: leadContext);
    final safeInitialOutcome = _safeStatusText(initialOutcome);
    var selectedOutcome = _outcomeOptions.contains(safeInitialOutcome)
        ? safeInitialOutcome
        : 'CONNECTED';
    final notesController = TextEditingController();
    DateTime? followUpDate;
    TimeOfDay? followUpTime;
    final smartfloCallIdController = TextEditingController(
      text: initialSmartfloCallId.trim(),
    );

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isCompactDialog = MediaQuery.sizeOf(context).width < 420;
            void appendNote(String template) {
              final currentText = notesController.text.trim();
              if (currentText.isEmpty) {
                notesController.text = template;
              } else {
                final exists =
                    currentText.toLowerCase().contains(template.toLowerCase());
                if (!exists) {
                  notesController.text = '$currentText | $template';
                }
              }
              notesController.selection = TextSelection.fromPosition(
                TextPosition(offset: notesController.text.length),
              );
            }

            final dynamicQuickNotes = CallingAgentService.quickNotesForOutcome(
              outcome: selectedOutcome,
              obType: signals['obType'] ?? 'ALL',
            );
            final quickNotes = <String>{
              ..._remarkQuickNotes,
              ...dynamicQuickNotes,
            }.toList();
            return AlertDialog(
              title: const Text('Add Remark'),
              content: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isCompactDialog ? 360 : 520,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selectedOutcome,
                        decoration: const InputDecoration(labelText: 'Outcome'),
                        items: _outcomeOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item,
                                child: Text(item.replaceAll('_', ' ')),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setDialogState(() {
                            selectedOutcome = value;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: notesController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        enableSuggestions: false,
                        autocorrect: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        minLines: isCompactDialog ? 1 : 2,
                        maxLines: isCompactDialog ? 3 : 4,
                        decoration: const InputDecoration(
                          labelText: 'Call Notes',
                        ),
                      ),
                      if (_smartfloEnabled) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: smartfloCallIdController,
                          decoration: const InputDecoration(
                            labelText: 'Smartflo Call ID (optional)',
                            hintText: 'Auto-filled if available',
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Quick Notes',
                          style: TextStyle(
                            color: const Color(0xFF334155),
                            fontWeight: FontWeight.w700,
                            fontSize: isCompactDialog ? 12 : 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: quickNotes.map((template) {
                          return ActionChip(
                            label: Text(
                              template,
                              style: TextStyle(
                                fontSize: isCompactDialog ? 11 : 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () => appendNote(template),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: isCompactDialog ? 170 : 260,
                            child: Text(
                              followUpDate == null
                                  ? 'Next Follow Up: Not set'
                                  : 'Next Follow Up: ${_dateTimeLabel(DateTime(followUpDate!.year, followUpDate!.month, followUpDate!.day, followUpTime?.hour ?? 10, followUpTime?.minute ?? 0))}',
                              style: const TextStyle(color: Color(0xFF475569)),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              final pickedDate = await showDatePicker(
                                context: context,
                                initialDate: DateTime.now(),
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(
                                  const Duration(days: 365),
                                ),
                              );
                              if (pickedDate == null) {
                                return;
                              }
                              final pickedTime = await showTimePicker(
                                context: context,
                                initialTime:
                                    const TimeOfDay(hour: 10, minute: 0),
                              );
                              setDialogState(() {
                                followUpDate = pickedDate;
                                followUpTime = pickedTime;
                              });
                            },
                            child: const Text('Set'),
                          ),
                          if (followUpDate != null)
                            TextButton(
                              onPressed: () {
                                setDialogState(() {
                                  followUpDate = null;
                                  followUpTime = null;
                                });
                              },
                              child: const Text('Clear'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if ((selectedOutcome == 'CALLBACK' ||
                            selectedOutcome == 'FOLLOW_UP') &&
                        followUpDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Callback/follow-up ke liye next date set karo.',
                          ),
                        ),
                      );
                      return;
                    }

                    DateTime? nextFollowUpAt;
                    if (followUpDate != null) {
                      nextFollowUpAt = DateTime(
                        followUpDate!.year,
                        followUpDate!.month,
                        followUpDate!.day,
                        followUpTime?.hour ?? 10,
                        followUpTime?.minute ?? 0,
                      );
                    }

                    Navigator.pop(context, {
                      'outcome': selectedOutcome,
                      'durationSec': 0,
                      'notes': notesController.text.trim(),
                      'nextFollowUpAt': nextFollowUpAt,
                      'smartfloCallId': smartfloCallIdController.text.trim(),
                    });
                  },
                  child: const Text('Save Remark'),
                ),
              ],
            );
          },
        );
      },
    );

    notesController.dispose();
    smartfloCallIdController.dispose();

    if (payload == null) {
      return false;
    }

    setState(() {
      _savingRemarkLeadIds.add(leadId);
    });

    var durationSec = payload['durationSec'] as int;
    final dialStartedAt = _leadDialStartedAt[leadId];
    if (!_smartfloEnabled && leadPhone.trim().isNotEmpty) {
      final exactDuration = await _resolveExactDurationFromDeviceCallLog(
        phoneRaw: leadPhone,
        dialStartedAt: dialStartedAt,
      );
      if (exactDuration > 0) {
        durationSec = exactDuration;
      }
    }
    if (durationSec <= 0 && dialStartedAt != null) {
      final estimatedDuration =
          DateTime.now().difference(dialStartedAt).inSeconds;
      if (estimatedDuration > 0) {
        durationSec = estimatedDuration;
      }
    }
    var notes = payload['notes'] as String;
    var smartfloCallId = _text(payload['smartfloCallId']);
    final canTrySmartfloSync = _smartfloEnabled &&
        leadPhone.trim().isNotEmpty &&
        (smartfloCallId.trim().isNotEmpty || allowSmartfloLookupByPhone);
    var saved = false;
    String? savedCallLogId;
    try {
      savedCallLogId = await _saveRemarkToServerWithRetry(
        leadId: leadId,
        outcome: payload['outcome'] as String,
        durationSec: durationSec,
        notes: notes,
        nextFollowUpAt: payload['nextFollowUpAt'] as DateTime?,
        leadCustomerName: leadCustomerName,
        leadPhone: leadPhone,
      );

      saved = true;
      final smartfloEnrichmentLogId = savedCallLogId.trim();
      if (canTrySmartfloSync && smartfloEnrichmentLogId.isNotEmpty) {
        unawaited(
          _syncSmartfloRemarkMetadata(
            leadId: leadId,
            callLogId: smartfloEnrichmentLogId,
            leadPhone: leadPhone,
            smartfloCallId: smartfloCallId,
            fallbackDurationSec: durationSec,
          ),
        );
      }
      if (!mounted) {
        return true;
      }
      const syncMessage = 'Remark saved.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(syncMessage)),
      );
      _handleAutoDialRemarkSaved(leadId);
      _leadDialStartedAt.remove(leadId);
    } catch (e) {
      if (!mounted) {
        return false;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _savingRemarkLeadIds.remove(leadId);
        });
      }
    }
    return saved;
  }

  Future<String> _saveRemarkToServerWithRetry({
    required String leadId,
    required String outcome,
    required int durationSec,
    required String notes,
    required DateTime? nextFollowUpAt,
    required String leadCustomerName,
    required String leadPhone,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt += 1) {
      try {
        return await _runWithTimeout(
          actionName: 'Remark save',
          action: () => CallingCrmService.logCall(
            leadId: leadId,
            outcome: outcome,
            durationSec: durationSec,
            notes: notes,
            nextFollowUpAt: nextFollowUpAt,
            agentName: _name,
            leadCustomerName: leadCustomerName,
            leadPhone: leadPhone,
          ),
        );
      } catch (error) {
        lastError = error;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
      }
    }
    throw Exception(
      (lastError?.toString() ?? 'Remark save failed')
          .replaceFirst('Exception: ', ''),
    );
  }

  Future<int> _resolveExactDurationFromDeviceCallLog({
    required String phoneRaw,
    DateTime? dialStartedAt,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return 0;
    }
    final normalizedTarget = _normalizedPhoneToken(phoneRaw);
    if (normalizedTarget.isEmpty) {
      return 0;
    }

    final baseStartAt =
        (dialStartedAt ?? DateTime.now().subtract(const Duration(minutes: 10)))
            .subtract(const Duration(seconds: 45));
    final dateFrom = baseStartAt.millisecondsSinceEpoch;

    for (var attempt = 0; attempt < 4; attempt += 1) {
      try {
        final entries = await CallLog.query(
          dateFrom: dateFrom,
          dateTo: DateTime.now()
              .add(const Duration(minutes: 2))
              .millisecondsSinceEpoch,
        );
        final matched = entries.where((entry) {
          final numberToken = _normalizedPhoneToken(entry.number ?? '');
          if (numberToken.isEmpty) {
            return false;
          }
          final matchesTarget = numberToken == normalizedTarget ||
              numberToken.endsWith(normalizedTarget) ||
              normalizedTarget.endsWith(numberToken);
          if (!matchesTarget) {
            return false;
          }

          final type = entry.callType;
          final isOutgoing =
              type == CallType.outgoing || type == CallType.wifiOutgoing;
          if (!isOutgoing) {
            return false;
          }

          final ts = entry.timestamp ?? 0;
          return ts >= (dateFrom - const Duration(minutes: 2).inMilliseconds);
        }).toList()
          ..sort((a, b) => (b.timestamp ?? 0).compareTo(a.timestamp ?? 0));

        for (final entry in matched) {
          final duration = entry.duration ?? 0;
          if (duration > 0) {
            return duration;
          }
        }
      } catch (_) {
        return 0;
      }

      if (attempt < 3) {
        await Future<void>.delayed(const Duration(milliseconds: 850));
      }
    }

    return 0;
  }

  Future<void> _syncSmartfloRemarkMetadata({
    required String leadId,
    required String callLogId,
    required String leadPhone,
    required String smartfloCallId,
    required int fallbackDurationSec,
  }) async {
    if (leadId.trim().isEmpty || callLogId.trim().isEmpty) {
      return;
    }
    if (!_smartfloEnabled || leadPhone.trim().isEmpty) {
      return;
    }

    try {
      final enrichment = await _fetchSmartfloCallEnrichment(
        leadPhone: leadPhone,
        callId: smartfloCallId,
      );
      if (enrichment == null) {
        return;
      }

      final durationSec = enrichment.durationSec > 0
          ? enrichment.durationSec
          : fallbackDurationSec;
      final recordingUrl = enrichment.recordingUrl;
      final recordingFileName = enrichment.recordingFileName;
      var resolvedCallId = _text(smartfloCallId);
      if (resolvedCallId.isEmpty && enrichment.callId.isNotEmpty) {
        resolvedCallId = enrichment.callId;
      }

      if (durationSec <= 0 &&
          recordingUrl.isEmpty &&
          recordingFileName.isEmpty &&
          resolvedCallId.isEmpty) {
        return;
      }

      await CallingCrmService.enrichCallLog(
        leadId: leadId,
        callLogId: callLogId,
        durationSec: durationSec,
        recordingUrl: recordingUrl,
        recordingFileName: recordingFileName,
        smartfloCallId: resolvedCallId,
      );
    } catch (_) {}
  }

  String _safePriorityText(String raw) {
    final value = raw.trim().toUpperCase();
    if (value == 'LOW' || value == 'MEDIUM' || value == 'HIGH') {
      return value;
    }
    return 'MEDIUM';
  }

  String _safeStatusText(String raw) {
    final normalized = raw
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (normalized.isEmpty) {
      return 'NEW';
    }
    if (normalized == 'NEW') {
      return 'NEW';
    }
    if (normalized == 'IN PROGRESS') {
      return 'IN_PROGRESS';
    }
    if (normalized == 'CONNECTED') {
      return 'CONNECTED';
    }
    if (normalized == 'NO ANSWER') {
      return 'NO_ANSWER';
    }
    if (normalized == 'CALL NOT CONNECTED' || normalized == 'NOT CONNECTED') {
      return 'CALL_NOT_CONNECTED';
    }
    if (normalized == 'CALLBACK' || normalized == 'CALL BACK') {
      return 'CALLBACK';
    }
    if (normalized == 'FOLLOW UP') {
      return 'FOLLOW_UP';
    }
    if (normalized == 'INTERESTED' ||
        normalized == 'INTRESTED' ||
        normalized == 'INTERSTED' ||
        normalized == 'NTRESTED') {
      return 'INTERESTED';
    }
    if (normalized == 'NOT INTERESTED' ||
        normalized == 'NOT INTRESTED' ||
        normalized == 'NOT INTERSTED') {
      return 'NOT_INTERESTED';
    }
    if (normalized == 'CLOSED WON') {
      return 'CLOSED_WON';
    }
    if (normalized == 'CLOSED LOST') {
      return 'CLOSED_LOST';
    }
    return 'NEW';
  }

  String _dialPhone(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    return cleaned;
  }

  String _whatsappPhone(String raw) {
    var digits = raw.trim().replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return '';
    }

    if (digits.startsWith('00') && digits.length > 2) {
      digits = digits.substring(2);
    }

    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    if (digits.length == 10) {
      digits = '91$digits';
    }

    return digits;
  }

  String _smartfloPhone(String raw) {
    var digits = raw.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) {
      return '';
    }
    if (digits.startsWith('+')) {
      digits = digits.substring(1);
    }
    if (digits.startsWith('00') && digits.length > 2) {
      digits = digits.substring(2);
    }
    if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length == 10) {
      digits = '91$digits';
    }
    return digits;
  }

  String _autoDialPhoneKey(String phoneRaw) {
    final token = _normalizedPhoneToken(phoneRaw);
    if (token.isNotEmpty) {
      return token;
    }
    return _dialPhone(phoneRaw);
  }

  String _maskPhoneToLast4(String raw) {
    final digits = raw.trim().replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return '-';
    }
    if (digits.length <= 4) {
      return digits;
    }
    return '******${digits.substring(digits.length - 4)}';
  }

  String _resolvedSmartfloAgentNumber() {
    if (_smartfloAgentNumber.trim().isNotEmpty) {
      return _smartfloAgentNumber;
    }
    if (_employeePhone.trim().isNotEmpty) {
      return _employeePhone;
    }
    final selfAssigneeIndex = _assignees.indexWhere((item) => item.uid == _uid);
    if (selfAssigneeIndex >= 0) {
      return _assignees[selfAssigneeIndex].phone;
    }
    return '';
  }

  Future<bool> _callLeadViaDeviceDialer(String phone) async {
    final normalizedPhone = phone.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (normalizedPhone.isEmpty) {
      if (!mounted) {
        return false;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
          const SnackBar(content: Text('Phone number valid nahi mila.')));
      return false;
    }

    final candidates = <Uri>[
      Uri(scheme: 'tel', path: normalizedPhone),
      Uri.parse('tel:$normalizedPhone'),
    ];

    for (final uri in candidates) {
      try {
        if (await canLaunchUrl(uri)) {
          final launched =
              await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (launched) {
            return true;
          }
        }
      } catch (_) {}
    }

    for (final uri in candidates) {
      try {
        final launched =
            await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (launched) {
          return true;
        }
      } catch (_) {}
    }

    if (!mounted) {
      return false;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Dialer open nahi hua.')));
    return false;
  }

  Map<String, String> _callingAgentSignals({
    required Map<String, dynamic> leadContext,
    String fallbackStatus = 'NEW',
    String fallbackPriority = 'MEDIUM',
    String fallbackObType = 'ALL',
    String fallbackLastOutcome = 'NEW',
  }) {
    if (leadContext.isEmpty) {
      return <String, String>{
        'status': _safeStatusText(fallbackStatus),
        'priority': _safePriorityText(fallbackPriority),
        'obType': _safeObType(fallbackObType),
        'lastOutcome': _safeStatusText(fallbackLastOutcome),
        'lifecycleStatus': '',
      };
    }

    final normalized = _normalizedLeadData(leadContext);
    final statusRaw = _valueFromNormalized(normalized, 'status');
    final priorityRaw = _valueFromNormalized(normalized, 'priority');
    final lastOutcomeRaw = _valueFromNormalized(normalized, 'last_outcome');
    final obTypeRaw = _valueFromNormalized(normalized, 'ob_type');
    final obTypeDetected = _detectObType(leadContext);
    final lifecycleStatus = _lifecycleStatusFromNormalized(normalized);

    return <String, String>{
      'status': _safeStatusText(
        statusRaw.isEmpty ? fallbackStatus : statusRaw,
      ),
      'priority': _safePriorityText(
        priorityRaw.isEmpty ? fallbackPriority : priorityRaw,
      ),
      'obType': _safeObType(
        obTypeDetected == 'ALL'
            ? (obTypeRaw.isEmpty ? fallbackObType : obTypeRaw)
            : obTypeDetected,
      ),
      'lastOutcome': _safeStatusText(
        lastOutcomeRaw.isEmpty ? fallbackLastOutcome : lastOutcomeRaw,
      ),
      'lifecycleStatus': lifecycleStatus,
    };
  }

  String _callingScriptProjectKey({
    required Map<String, dynamic> leadContext,
    required Map<String, String> signals,
  }) {
    final signalObType = _normalizedCallingScriptProjectKey(
      signals['obType'] ?? 'ALL',
    );
    if (signalObType != 'ALL') {
      return signalObType;
    }
    if (leadContext.isEmpty) {
      return 'ALL';
    }
    final normalized = _normalizedLeadData(leadContext);
    final projectRaw = _valueFromNormalized(normalized, 'project');
    final projectNameRaw = _valueFromNormalized(normalized, 'project_name');
    final sourceRaw = _valueFromNormalized(normalized, 'source');
    final resolvedProject = projectRaw.isNotEmpty
        ? projectRaw
        : projectNameRaw.isNotEmpty
            ? projectNameRaw
            : sourceRaw;
    return _normalizedCallingScriptProjectKey(resolvedProject);
  }

  String _resolvedCallingScriptTemplateForProject(String projectKeyRaw) {
    final projectKey = _normalizedCallingScriptProjectKey(projectKeyRaw);
    final projectEnabled = _callingAgentProjectScriptEnabled[projectKey];
    final allEnabled = _callingAgentProjectScriptEnabled['ALL'];
    if (projectEnabled == false) {
      return '';
    }
    if (projectEnabled == null && allEnabled == false) {
      return '';
    }

    final projectTemplate =
        (_callingAgentProjectScripts[projectKey] ?? '').trim();
    if (projectTemplate.isNotEmpty) {
      return projectTemplate;
    }

    final fallbackTemplate = _callingAgentScriptTemplate.trim();
    if (fallbackTemplate.isEmpty) {
      return '';
    }
    if (allEnabled == false) {
      return '';
    }
    return fallbackTemplate;
  }

  CallingAgentBrief _callingAgentBrief({
    required String customerName,
    required String callerName,
    required String modeLabel,
    required Map<String, dynamic> leadContext,
  }) {
    final signals = _callingAgentSignals(leadContext: leadContext);
    final builtBrief = CallingAgentService.buildBrief(
      greeting: _greetingText(),
      customerName: customerName,
      callerName: callerName,
      modeLabel: modeLabel,
      status: signals['status'] ?? 'NEW',
      priority: signals['priority'] ?? 'MEDIUM',
      obType: signals['obType'] ?? 'ALL',
      lifecycleStatus: signals['lifecycleStatus'] ?? '',
      lastOutcome: signals['lastOutcome'] ?? 'NEW',
    );
    final projectKey = _callingScriptProjectKey(
      leadContext: leadContext,
      signals: signals,
    );
    final template = _resolvedCallingScriptTemplateForProject(projectKey);
    if (template.isEmpty) {
      return builtBrief;
    }

    final safeCustomerName =
        customerName.trim().isEmpty ? 'Customer' : customerName.trim();
    final safeCallerName = callerName.trim().isEmpty ? 'Agent' : callerName;
    final safeLifecycle = (signals['lifecycleStatus'] ?? '').trim();
    final replacements = <String, String>{
      '{greeting}': _greetingText(),
      '{customerName}': safeCustomerName,
      '{firstName}': _firstName(safeCustomerName),
      '{callerName}': safeCallerName,
      '{mode}': modeLabel.trim().isEmpty ? '-' : modeLabel.trim(),
      '{project}': projectKey,
      '{status}': signals['status'] ?? 'NEW',
      '{priority}': signals['priority'] ?? 'MEDIUM',
      '{obType}': signals['obType'] ?? 'ALL',
      '{lifecycleStatus}': safeLifecycle,
      '{lastOutcome}': signals['lastOutcome'] ?? 'NEW',
    };

    var script = template;
    replacements.forEach((placeholder, value) {
      script = script.replaceAll(placeholder, value);
    });
    script = script.trim();
    if (script.isEmpty) {
      return builtBrief;
    }

    return CallingAgentBrief(
      script: script,
      checklist: builtBrief.checklist,
      objectionResponses: builtBrief.objectionResponses,
      dynamicQuickNotes: builtBrief.dynamicQuickNotes,
    );
  }

  Future<bool> _confirmCallAction({
    required String customerName,
    required String customerPhone,
    String leadId = '',
    Map<String, dynamic> leadContext = const <String, dynamic>{},
  }) async {
    if (!mounted) {
      return false;
    }

    final safeCustomerName =
        customerName.trim().isEmpty ? 'Unknown Lead' : customerName.trim();
    final safeLeadId = leadId.trim().isEmpty ? '-' : leadId.trim();
    final callerName = _name.trim().isEmpty ? 'Agent' : _name.trim();
    final callerPhone = _smartfloEnabled
        ? _smartfloPhone(_resolvedSmartfloAgentNumber())
        : _dialPhone(_employeePhone);
    final safeCallerPhone = callerPhone.trim().isEmpty ? '-' : callerPhone;
    final maskedCustomerPhone = _maskPhoneToLast4(customerPhone);
    final modeLabel = _smartfloEnabled
        ? (_smartfloAiPhase1Enabled
            ? 'Smartflo AI Agent (Phase-1)'
            : 'Smartflo Click-to-call')
        : 'Device Dialer';
    final callingBrief = _callingAgentBrief(
      customerName: safeCustomerName,
      callerName: callerName,
      modeLabel: modeLabel,
      leadContext: leadContext,
    );
    final callScript = callingBrief.script;
    final checklistItems = callingBrief.checklist;
    final objectionResponses = callingBrief.objectionResponses;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final media = MediaQuery.of(dialogContext);
        final isCompact = media.size.width < 420;

        Widget detailTile({
          required IconData icon,
          required String label,
          required String value,
          bool emphasize = false,
        }) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: const Color(0xFF334155)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFF0F172A),
                          fontSize: 13,
                          fontWeight:
                              emphasize ? FontWeight.w800 : FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return AlertDialog(
          insetPadding: EdgeInsets.symmetric(
            horizontal: isCompact ? 12 : 24,
            vertical: isCompact ? 16 : 24,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          title: const Row(
            children: [
              Icon(Icons.phone_forwarded_rounded, color: Color(0xFF1D4ED8)),
              SizedBox(width: 8),
              Text(
                'Confirm Call',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 460,
              maxHeight: media.size.height * (isCompact ? 0.72 : 0.78),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: const Text(
                      'Call start karne se pehle details verify kar lein.',
                      style: TextStyle(
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  detailTile(
                    icon: Icons.person_outline_rounded,
                    label: 'Customer',
                    value: safeCustomerName,
                    emphasize: true,
                  ),
                  const SizedBox(height: 6),
                  detailTile(
                    icon: Icons.phone_iphone_rounded,
                    label: 'Customer Mobile',
                    value: maskedCustomerPhone,
                  ),
                  const SizedBox(height: 6),
                  detailTile(
                    icon: Icons.badge_outlined,
                    label: 'Lead ID',
                    value: safeLeadId,
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  detailTile(
                    icon: Icons.support_agent_rounded,
                    label: 'Calling Agent',
                    value: callerName,
                  ),
                  const SizedBox(height: 6),
                  detailTile(
                    icon: Icons.call_outlined,
                    label: 'Caller Number',
                    value: safeCallerPhone,
                  ),
                  const SizedBox(height: 6),
                  detailTile(
                    icon: Icons.settings_phone_rounded,
                    label: 'Mode',
                    value: modeLabel,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Calling Agent Assist',
                                style: TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy script',
                              onPressed: () => _copyDataToClipboard(
                                callScript,
                                successMessage:
                                    'Calling script clipboard me copy ho gaya.',
                              ),
                              icon: const Icon(
                                Icons.content_copy_rounded,
                                size: 18,
                              ),
                              visualDensity: VisualDensity.compact,
                              style: IconButton.styleFrom(
                                minimumSize: const Size(28, 28),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.all(4),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          callScript,
                          style: const TextStyle(
                            color: Color(0xFF1E293B),
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: checklistItems
                              .map(
                                (item) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: Text(
                                    item,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF334155),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                        if (objectionResponses.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          const Text(
                            'Objection Replies',
                            style: TextStyle(
                              color: Color(0xFF475569),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: objectionResponses
                                .map(
                                  (item) => ActionChip(
                                    label: Text(item),
                                    onPressed: () => _copyDataToClipboard(
                                      item,
                                      successMessage:
                                          'Objection reply clipboard me copy ho gaya.',
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.call_outlined),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
              ),
              label: const Text('Start Call'),
            ),
          ],
        );
      },
    );

    return confirmed == true;
  }

  Future<_CallFlowResult> _callLead(
    String phoneRaw, {
    String leadId = '',
    String leadCustomerName = '',
    bool openRemarkAfterDial = true,
    Map<String, dynamic> leadContext = const <String, dynamic>{},
    bool skipConfirmation = false,
  }) async {
    final phone = _dialPhone(phoneRaw);
    final safeLeadId = leadId.trim();
    if (phone.isEmpty) {
      if (!mounted) {
        return const _CallFlowResult(dialed: false, remarkSaved: false);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valid phone number nahi mila.')),
      );
      return const _CallFlowResult(dialed: false, remarkSaved: false);
    }

    if (!skipConfirmation) {
      final confirmed = await _confirmCallAction(
        customerName: leadCustomerName,
        customerPhone: phone,
        leadId: leadId,
        leadContext: leadContext,
      );
      if (!confirmed) {
        return const _CallFlowResult(dialed: false, remarkSaved: false);
      }
    }

    if (safeLeadId.isNotEmpty) {
      _leadDialStartedAt[safeLeadId] = DateTime.now();
    }

    var dialed = false;
    var smartfloCallId = '';

    if (_smartfloEnabled) {
      final customerNumber = _smartfloPhone(phone);
      final agentNumber = _smartfloPhone(_resolvedSmartfloAgentNumber());
      final callerId = _smartfloPhone(_smartfloCallerId);

      if (customerNumber.isEmpty) {
        if (!mounted) {
          return const _CallFlowResult(dialed: false, remarkSaved: false);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Customer number Smartflo format me nahi mila.'),
          ),
        );
        return const _CallFlowResult(dialed: false, remarkSaved: false);
      }
      if (agentNumber.isEmpty) {
        if (!mounted) {
          return const _CallFlowResult(dialed: false, remarkSaved: false);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Smartflo agent number missing hai. Employee phone set karein.',
            ),
          ),
        );
        return const _CallFlowResult(dialed: false, remarkSaved: false);
      }
      if (_smartfloAiPhase1Enabled &&
          _smartfloAiPhase1StartUrl.trim().isNotEmpty) {
        final endpoint = Uri.tryParse(_smartfloAiPhase1StartUrl.trim());
        if (endpoint == null) {
          if (!mounted) {
            return const _CallFlowResult(dialed: false, remarkSaved: false);
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Smartflo AI Phase-1 start URL invalid hai.'),
            ),
          );
          return const _CallFlowResult(dialed: false, remarkSaved: false);
        }

        final signals = _callingAgentSignals(leadContext: leadContext);
        final aiResult = await SmartfloAiAgentService.startPhase1Call(
          endpoint: endpoint,
          apiKey: _smartfloAiPhase1ApiKey,
          payload: SmartfloAiPhase1StartRequest(
            leadId: leadId,
            customerName: leadCustomerName,
            customerNumber: customerNumber,
            agentNumber: agentNumber,
            callerId: callerId,
            agentUid: _uid,
            agentName: _name,
            obType: signals['obType'] ?? 'ALL',
            status: signals['status'] ?? 'NEW',
            priority: signals['priority'] ?? 'MEDIUM',
            voiceId: _smartfloAiPhase1VoiceId,
            voiceName: _smartfloAiPhase1VoiceName,
            language: _smartfloAiPhase1Language,
            ttsProvider: _smartfloAiPhase1TtsProvider,
          ),
        );
        if (!mounted) {
          return const _CallFlowResult(dialed: false, remarkSaved: false);
        }
        if (!aiResult.success) {
          final statusSuffix =
              aiResult.statusCode == null ? '' : ' (${aiResult.statusCode})';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'AI phase-1 call failed$statusSuffix: ${aiResult.message}',
              ),
            ),
          );
          return const _CallFlowResult(dialed: false, remarkSaved: false);
        }

        dialed = true;
        smartfloCallId = aiResult.callId.trim();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(aiResult.message)));

        if (!openRemarkAfterDial || leadId.trim().isEmpty || !mounted) {
          return _CallFlowResult(dialed: true, remarkSaved: false);
        }
        return const _CallFlowResult(dialed: true, remarkSaved: true);
      }
      final hasAuthorizationHeader = _smartfloExtraHeaders.keys.any(
        (key) => key.toLowerCase() == 'authorization',
      );
      var authToken = _smartfloAuthToken.trim();
      if (authToken.isEmpty && !hasAuthorizationHeader) {
        authToken = await _resolveSmartfloAuthToken();
      }
      if (authToken.isEmpty && !hasAuthorizationHeader) {
        if (!mounted) {
          return const _CallFlowResult(dialed: false, remarkSaved: false);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Smartflo Authorization missing hai. smartfloAuthToken set karein ya smartflo login credentials add karein.',
            ),
          ),
        );
        return const _CallFlowResult(dialed: false, remarkSaved: false);
      }

      final result = await SmartfloClickToCallService.initiateCall(
        config: SmartfloClickToCallConfig(
          endpoint: Uri.parse(SmartfloClickToCallService.defaultClickToCallUrl),
          agentNumber: agentNumber,
          customerNumber: customerNumber,
          callerId: callerId,
          authToken: authToken,
          authHeaderName: _smartfloAuthHeaderName,
          extraHeaders: _smartfloExtraHeaders,
          extraPayload: _smartfloExtraPayload,
        ),
      );

      if (!mounted) {
        return const _CallFlowResult(dialed: false, remarkSaved: false);
      }
      if (result.success) {
        dialed = true;
        smartfloCallId = _extractSmartfloCallIdFromBody(result.responseBody);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result.message)));
      } else {
        final statusSuffix =
            result.statusCode == null ? '' : ' (${result.statusCode})';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('CRM call failed$statusSuffix: ${result.message}'),
          ),
        );
      }
    } else {
      dialed = await _callLeadViaDeviceDialer(phone);
    }

    if (!dialed || !openRemarkAfterDial || safeLeadId.isEmpty || !mounted) {
      if (!dialed && safeLeadId.isNotEmpty) {
        _leadDialStartedAt.remove(safeLeadId);
      }
      return _CallFlowResult(dialed: dialed, remarkSaved: false);
    }

    final remarkSaved = await _openLogCallDialog(
      leadId: leadId,
      leadCustomerName: leadCustomerName,
      leadPhone: phone,
      leadContext: leadContext,
      initialSmartfloCallId: smartfloCallId,
      allowSmartfloLookupByPhone: true,
    );
    return _CallFlowResult(dialed: true, remarkSaved: remarkSaved);
  }

  Future<void> _openLeadDialPad({
    required String leadCustomerName,
    required String seedPhone,
  }) async {
    var dialValue = _dialPhone(seedPhone);
    var validationError = '';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            void appendToken(String token) {
              setDialogState(() {
                validationError = '';
                dialValue = '$dialValue$token';
              });
            }

            void removeLast() {
              setDialogState(() {
                validationError = '';
                if (dialValue.isEmpty) {
                  return;
                }
                dialValue = dialValue.substring(0, dialValue.length - 1);
              });
            }

            Widget key({
              String? label,
              IconData? icon,
              required VoidCallback onPressed,
            }) {
              return SizedBox(
                width: 72,
                height: 42,
                child: OutlinedButton(
                  onPressed: onPressed,
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: icon == null
                      ? Text(
                          label ?? '',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : Icon(icon),
                ),
              );
            }

            final displayValue = dialValue.isEmpty ? 'Enter number' : dialValue;
            return AlertDialog(
              title: Text('Dial Pad - $leadCustomerName'),
              content: SizedBox(
                width: math.min(
                  320,
                  MediaQuery.of(dialogContext).size.width * 0.9,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Text(
                        displayValue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: dialValue.isEmpty
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    if (validationError.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          validationError,
                          style: const TextStyle(
                            color: Color(0xFFB91C1C),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        key(label: '1', onPressed: () => appendToken('1')),
                        key(label: '2', onPressed: () => appendToken('2')),
                        key(label: '3', onPressed: () => appendToken('3')),
                        key(label: '4', onPressed: () => appendToken('4')),
                        key(label: '5', onPressed: () => appendToken('5')),
                        key(label: '6', onPressed: () => appendToken('6')),
                        key(label: '7', onPressed: () => appendToken('7')),
                        key(label: '8', onPressed: () => appendToken('8')),
                        key(label: '9', onPressed: () => appendToken('9')),
                        key(label: '+', onPressed: () => appendToken('+')),
                        key(label: '0', onPressed: () => appendToken('0')),
                        key(
                          icon: Icons.backspace_outlined,
                          onPressed: removeLast,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                validationError = '';
                                dialValue = '';
                              });
                            },
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('Clear'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              setDialogState(() {
                                validationError = '';
                                dialValue = _dialPhone(seedPhone);
                              });
                            },
                            icon: const Icon(Icons.person_outline_rounded),
                            label: const Text('Lead Number'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final number = _dialPhone(dialValue);
                    if (number.isEmpty) {
                      setDialogState(() {
                        validationError = 'Number required.';
                      });
                      return;
                    }
                    Navigator.pop(dialogContext);
                    await _callLead(
                      number,
                      leadCustomerName: leadCustomerName,
                      openRemarkAfterDial: false,
                    );
                  },
                  icon: const Icon(Icons.phone_in_talk_outlined),
                  label: const Text('Call'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  SmartfloClickToCallConfig _smartfloConfigForEndpoint(
    Uri endpoint, {
    String authToken = '',
    Duration timeout = const Duration(seconds: 15),
  }) {
    return SmartfloClickToCallConfig(
      endpoint: endpoint,
      agentNumber: _smartfloPhone(_resolvedSmartfloAgentNumber()),
      customerNumber: '',
      callerId: _smartfloPhone(_smartfloCallerId),
      authToken: authToken.trim().isEmpty ? _smartfloAuthToken : authToken,
      authHeaderName: _smartfloAuthHeaderName,
      extraHeaders: _smartfloExtraHeaders,
      extraPayload: _smartfloExtraPayload,
      timeout: timeout,
    );
  }

  String _extractSmartfloCallIdFromBody(Map<String, dynamic>? body) {
    if (body == null || body.isEmpty) {
      return '';
    }
    String pick(Map<String, dynamic> source) {
      for (final key in const <String>[
        'call_id',
        'callId',
        'id',
        'uuid',
        'cdr_id',
      ]) {
        final value = _text(source[key]);
        if (value.isNotEmpty) {
          return value;
        }
      }
      return '';
    }

    final direct = pick(body);
    if (direct.isNotEmpty) {
      return direct;
    }

    for (final key in const <String>['data', 'result', 'response', 'payload']) {
      final nested = body[key];
      if (nested is Map) {
        final nestedCallId = pick(nested.cast<String, dynamic>());
        if (nestedCallId.isNotEmpty) {
          return nestedCallId;
        }
      }
    }
    return '';
  }

  String _digitsOnly(String raw) {
    return raw.trim().replaceAll(RegExp(r'[^0-9]'), '');
  }

  bool _phoneTokenMatches(String first, String second) {
    final firstDigits = _digitsOnly(first);
    final secondDigits = _digitsOnly(second);
    if (firstDigits.isEmpty || secondDigits.isEmpty) {
      return false;
    }
    if (firstDigits == secondDigits) {
      return true;
    }
    final firstLast10 = firstDigits.length > 10
        ? firstDigits.substring(firstDigits.length - 10)
        : firstDigits;
    final secondLast10 = secondDigits.length > 10
        ? secondDigits.substring(secondDigits.length - 10)
        : secondDigits;
    return firstLast10 == secondLast10;
  }

  String _extractUrlLikeValue(dynamic raw) {
    if (raw is String) {
      final url = raw.trim();
      if (url.startsWith('http://') || url.startsWith('https://')) {
        return url;
      }
      return '';
    }
    if (raw is Map) {
      final map = raw.cast<String, dynamic>();
      for (final key in const <String>[
        'url',
        'file_url',
        'fileUrl',
        'recording_url',
        'recordingUrl',
        'media_url',
        'download_url',
        'downloadUrl',
      ]) {
        final url = _extractUrlLikeValue(map[key]);
        if (url.isNotEmpty) {
          return url;
        }
      }
    }
    return '';
  }

  String _extractSmartfloRecordingUrl(Map<String, dynamic> raw) {
    for (final key in const <String>[
      'recording_url',
      'recordingUrl',
      'recording',
      'recording_file',
      'recording_file_url',
      'recordingFileUrl',
      'file_url',
      'media_url',
      'url',
      'file',
    ]) {
      final url = _extractUrlLikeValue(raw[key]);
      if (url.isNotEmpty) {
        return url;
      }
    }
    for (final key in const <String>['data', 'result', 'payload']) {
      final nested = raw[key];
      if (nested is Map) {
        final url =
            _extractSmartfloRecordingUrl(nested.cast<String, dynamic>());
        if (url.isNotEmpty) {
          return url;
        }
      }
    }
    return '';
  }

  String _extractSmartfloRecordingFileName({
    required String recordingUrl,
    Map<String, dynamic>? raw,
  }) {
    if (raw != null) {
      for (final key in const <String>[
        'recording_file_name',
        'recordingFileName',
        'filename',
        'file_name',
        'name',
      ]) {
        final value = _text(raw[key]);
        if (value.isNotEmpty) {
          return value;
        }
      }
    }
    final uri = Uri.tryParse(recordingUrl.trim());
    if (uri == null || uri.pathSegments.isEmpty) {
      return '';
    }
    return uri.pathSegments.last;
  }

  SmartfloCallRecord? _pickSmartfloRecord({
    required List<SmartfloCallRecord> records,
    required String leadPhone,
    String callId = '',
  }) {
    if (records.isEmpty) {
      return null;
    }
    final cleanCallId = callId.trim();
    if (cleanCallId.isNotEmpty) {
      final byId = records.where((record) => record.recordId == cleanCallId);
      if (byId.isNotEmpty) {
        return byId.first;
      }
    }

    final matchedByPhone = records.where((record) {
      return _phoneTokenMatches(record.toNumber, leadPhone) ||
          _phoneTokenMatches(record.fromNumber, leadPhone);
    }).toList();
    if (matchedByPhone.isEmpty) {
      return null;
    }

    matchedByPhone.sort((first, second) {
      final firstAt = first.startedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final secondAt =
          second.startedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return secondAt.compareTo(firstAt);
    });
    return matchedByPhone.first;
  }

  Future<_SmartfloCallEnrichment?> _fetchSmartfloCallEnrichment({
    required String leadPhone,
    String callId = '',
  }) async {
    if (!_smartfloEnabled) {
      return null;
    }
    final cleanLeadPhone = leadPhone.trim();
    if (cleanLeadPhone.isEmpty) {
      return null;
    }

    var authToken = _smartfloAuthToken.trim();
    final hasAuthorizationHeader = _smartfloExtraHeaders.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      authToken = await _resolveSmartfloAuthToken(showError: false);
    }
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      return null;
    }

    final callRecordsResult = await SmartfloClickToCallService.fetchCallRecords(
      config: _smartfloConfigForEndpoint(
        Uri.parse(SmartfloClickToCallService.defaultCallRecordsUrl),
        authToken: authToken,
        timeout: const Duration(seconds: 12),
      ),
    );
    if (!callRecordsResult.success || callRecordsResult.records.isEmpty) {
      return null;
    }

    final matchedRecord = _pickSmartfloRecord(
      records: callRecordsResult.records,
      leadPhone: cleanLeadPhone,
      callId: callId,
    );
    if (matchedRecord == null) {
      return null;
    }

    var durationSec = matchedRecord.durationSec;
    final resolvedCallId = matchedRecord.recordId.trim().isEmpty
        ? callId.trim()
        : matchedRecord.recordId.trim();
    var recordingUrl = _extractSmartfloRecordingUrl(matchedRecord.raw);
    Map<String, dynamic>? matchedRecordingRaw;

    if (recordingUrl.isEmpty) {
      final recordingsResult = await SmartfloClickToCallService.fetchRecordings(
        config: _smartfloConfigForEndpoint(
          Uri.parse(SmartfloClickToCallService.defaultRecordingsUrl),
          authToken: authToken,
          timeout: const Duration(seconds: 12),
        ),
      );
      if (recordingsResult.success && recordingsResult.records.isNotEmpty) {
        final recordingMatch = _pickSmartfloRecord(
          records: recordingsResult.records,
          leadPhone: cleanLeadPhone,
          callId: resolvedCallId,
        );
        if (recordingMatch != null) {
          matchedRecordingRaw = recordingMatch.raw;
          recordingUrl = _extractSmartfloRecordingUrl(recordingMatch.raw);
          if (durationSec <= 0 && recordingMatch.durationSec > 0) {
            durationSec = recordingMatch.durationSec;
          }
        }
      }
    }

    final recordingFileName = recordingUrl.isEmpty
        ? ''
        : _extractSmartfloRecordingFileName(
            recordingUrl: recordingUrl,
            raw: matchedRecordingRaw ?? matchedRecord.raw,
          );
    final enrichment = _SmartfloCallEnrichment(
      callId: resolvedCallId,
      durationSec: durationSec,
      recordingUrl: recordingUrl,
      recordingFileName: recordingFileName,
    );
    return enrichment.hasUsefulData ? enrichment : null;
  }

  Future<String> _resolveSmartfloAuthToken({bool showError = true}) async {
    if (_smartfloAuthToken.trim().isNotEmpty) {
      return _smartfloAuthToken.trim();
    }
    if (_smartfloAuthLoading) {
      return '';
    }
    if (_smartfloLoginEmail.trim().isEmpty ||
        _smartfloLoginPassword.trim().isEmpty) {
      return '';
    }

    setState(() {
      _smartfloAuthLoading = true;
    });
    try {
      final loginEndpoint = Uri.parse(
        _resolvedSmartfloAuthLoginUrl(_smartfloAuthLoginUrl),
      );
      final authResult =
          await SmartfloClickToCallService.loginWithEmailPassword(
        endpoint: loginEndpoint,
        email: _smartfloLoginEmail,
        password: _smartfloLoginPassword,
      );
      if (!mounted) {
        return '';
      }
      if (!authResult.success || authResult.token.trim().isEmpty) {
        if (showError) {
          final statusSuffix = authResult.statusCode == null
              ? ''
              : ' (${authResult.statusCode})';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Smartflo auth failed$statusSuffix: ${authResult.message}',
              ),
            ),
          );
        }
        return '';
      }

      setState(() {
        _smartfloAuthToken = authResult.token.trim();
      });
      return authResult.token.trim();
    } catch (e) {
      if (showError && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
      return '';
    } finally {
      if (mounted) {
        setState(() {
          _smartfloAuthLoading = false;
        });
      }
    }
  }

  Future<void> _fetchSmartfloCallRecords() async {
    if (_smartfloRecordsLoading) {
      return;
    }
    var authToken = _smartfloAuthToken.trim();
    final hasAuthorizationHeader = _smartfloExtraHeaders.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      authToken = await _resolveSmartfloAuthToken();
    }
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Smartflo Authorization missing hai. smartfloAuthToken set karein ya smartflo login credentials add karein.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _smartfloRecordsLoading = true;
    });

    try {
      final result = await SmartfloClickToCallService.fetchCallRecords(
        config: _smartfloConfigForEndpoint(
          Uri.parse(SmartfloClickToCallService.defaultCallRecordsUrl),
          authToken: authToken,
        ),
      );
      if (!mounted) {
        return;
      }

      if (!result.success) {
        final statusSuffix =
            result.statusCode == null ? '' : ' (${result.statusCode})';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Call records failed$statusSuffix: ${result.message}',
            ),
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Smartflo records fetched: ${result.records.length}'),
        ),
      );
      await _openSmartfloRecordsDialog(
        result.records,
        title: 'Smartflo Call Records',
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
          _smartfloRecordsLoading = false;
        });
      }
    }
  }

  Future<void> _fetchSmartfloLiveCalls() async {
    if (_smartfloLiveCallsLoading) {
      return;
    }
    var authToken = _smartfloAuthToken.trim();
    final hasAuthorizationHeader = _smartfloExtraHeaders.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      authToken = await _resolveSmartfloAuthToken();
    }
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Smartflo Authorization missing hai. smartfloAuthToken set karein ya smartflo login credentials add karein.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _smartfloLiveCallsLoading = true;
    });

    try {
      final result = await SmartfloClickToCallService.fetchLiveCalls(
        config: _smartfloConfigForEndpoint(
          Uri.parse(SmartfloClickToCallService.defaultLiveCallsUrl),
          authToken: authToken,
        ),
      );
      if (!mounted) {
        return;
      }

      if (!result.success) {
        final statusSuffix =
            result.statusCode == null ? '' : ' (${result.statusCode})';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Live calls failed$statusSuffix: ${result.message}',
            ),
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Smartflo live calls fetched: ${result.records.length}'),
        ),
      );
      await _openSmartfloRecordsDialog(
        result.records,
        title: 'Smartflo Live Calls',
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
          _smartfloLiveCallsLoading = false;
        });
      }
    }
  }

  Future<void> _fetchSmartfloRecordings() async {
    if (_smartfloRecordingsLoading) {
      return;
    }
    var authToken = _smartfloAuthToken.trim();
    final hasAuthorizationHeader = _smartfloExtraHeaders.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      authToken = await _resolveSmartfloAuthToken();
    }
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Smartflo Authorization missing hai. smartfloAuthToken set karein ya smartflo login credentials add karein.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _smartfloRecordingsLoading = true;
    });

    try {
      final result = await SmartfloClickToCallService.fetchRecordings(
        config: _smartfloConfigForEndpoint(
          Uri.parse(SmartfloClickToCallService.defaultRecordingsUrl),
          authToken: authToken,
        ),
      );
      if (!mounted) {
        return;
      }

      if (!result.success) {
        final statusSuffix =
            result.statusCode == null ? '' : ' (${result.statusCode})';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Recordings failed$statusSuffix: ${result.message}',
            ),
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Smartflo recordings fetched: ${result.records.length}',
          ),
        ),
      );
      await _openSmartfloRecordsDialog(
        result.records,
        title: 'Smartflo Recordings',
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
          _smartfloRecordingsLoading = false;
        });
      }
    }
  }

  Future<void> _openSmartfloRecordsDialog(List<SmartfloCallRecord> records,
      {String title = 'Smartflo Call Records'}) async {
    if (!mounted) {
      return;
    }
    final sortedRecords = records.toList()
      ..sort((a, b) {
        final first = a.startedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final second = b.startedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return second.compareTo(first);
      });

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('$title (${sortedRecords.length})'),
          content: SizedBox(
            width: math.min(
              640,
              MediaQuery.of(dialogContext).size.width * 0.92,
            ),
            child: sortedRecords.isEmpty
                ? const Center(child: Text('No call records returned.'))
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedRecords.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final item = sortedRecords[index];
                      final title =
                          '${item.fromNumber.isEmpty ? '-' : item.fromNumber} -> ${item.toNumber.isEmpty ? '-' : item.toNumber}';
                      final callId =
                          item.recordId.isEmpty ? '-' : item.recordId;
                      final duration = _durationLabel(item.durationSec);
                      final status = item.status.isEmpty ? '-' : item.status;
                      final startedAt = _dateTimeLabel(item.startedAt);
                      return ListTile(
                        dense: true,
                        title: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        subtitle: Text(
                          'ID: $callId\nStatus: $status | Duration: $duration\nStart: $startedAt',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: IconButton(
                          tooltip: 'Copy Call ID',
                          onPressed: item.recordId.isEmpty
                              ? null
                              : () {
                                  _copyDataToClipboard(
                                    item.recordId,
                                    successMessage: 'Call ID copied.',
                                  );
                                },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openSmartfloHangupDialog() async {
    if (_smartfloHangupLoading) {
      return;
    }
    final callIdController = TextEditingController();
    var validationError = '';

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Smartflo Hangup'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: callIdController,
                    decoration: InputDecoration(
                      labelText: 'Call ID',
                      hintText: 'Enter Smartflo call_id',
                      errorText:
                          validationError.isEmpty ? null : validationError,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Tip: Call Records se call ID copy karke yahan paste karein.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final callId = callIdController.text.trim();
                    if (callId.isEmpty) {
                      setDialogState(() {
                        validationError = 'Call ID required.';
                      });
                      return;
                    }
                    Navigator.pop(dialogContext);
                    await _hangupSmartfloCall(callId);
                  },
                  icon: const Icon(Icons.call_end_rounded),
                  label: const Text('Hangup'),
                ),
              ],
            );
          },
        );
      },
    );

    callIdController.dispose();
  }

  Future<void> _hangupSmartfloCall(String callId) async {
    if (_smartfloHangupLoading) {
      return;
    }
    var authToken = _smartfloAuthToken.trim();
    final hasAuthorizationHeader = _smartfloExtraHeaders.keys.any(
      (key) => key.toLowerCase() == 'authorization',
    );
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      authToken = await _resolveSmartfloAuthToken();
    }
    if (authToken.isEmpty && !hasAuthorizationHeader) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Smartflo Authorization missing hai. smartfloAuthToken set karein ya smartflo login credentials add karein.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _smartfloHangupLoading = true;
    });

    try {
      final result = await SmartfloClickToCallService.hangupCall(
        config: _smartfloConfigForEndpoint(
          Uri.parse(SmartfloClickToCallService.defaultHangupUrl),
          authToken: authToken,
        ),
        callId: callId,
      );
      if (!mounted) {
        return;
      }

      final statusSuffix =
          result.statusCode == null ? '' : ' (${result.statusCode})';
      if (result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Hangup done$statusSuffix: ${result.message}'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Hangup failed$statusSuffix: ${result.message}'),
          ),
        );
      }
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
          _smartfloHangupLoading = false;
        });
      }
    }
  }

  String _defaultWhatsAppMessage(String customerName) {
    final safeName =
        customerName.trim().isEmpty ? 'there' : customerName.trim();
    return 'Hi $safeName, aapke enquiry ke liye call kar raha tha. Kripya available hone par reply karein.';
  }

  List<String> _resolvedWhatsAppTemplates({required String customerName}) {
    final remoteMessages = _whatsAppTemplates
        .map((item) => item.message.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    if (remoteMessages.isNotEmpty) {
      return remoteMessages;
    }

    final defaults = _defaultWhatsAppTemplates
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
    if (defaults.isNotEmpty) {
      return defaults;
    }

    return <String>[_defaultWhatsAppMessage(customerName)];
  }

  Future<void> _refreshWhatsAppTemplates({bool showError = true}) async {
    try {
      await CallingCrmService.ensureWhatsAppTemplates(
        defaultMessages: _defaultWhatsAppTemplates,
      );

      final templates = await CallingCrmService.fetchWhatsAppTemplates();
      if (!mounted) {
        return;
      }
      setState(() {
        _whatsAppTemplates = templates;
      });
    } catch (e) {
      if (!showError || !mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _openWhatsAppTemplateManager() async {
    final templateController = TextEditingController();
    var templates = List<CrmWhatsAppTemplate>.from(_whatsAppTemplates);
    var editingTemplateId = '';
    var busy = false;
    var changed = false;

    Future<void> reloadTemplates(StateSetter setDialogState) async {
      setDialogState(() {
        busy = true;
      });

      try {
        final latest = await CallingCrmService.fetchWhatsAppTemplates();
        if (!mounted) {
          return;
        }
        setDialogState(() {
          templates = latest;
        });
      } catch (e) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      } finally {
        if (mounted) {
          setDialogState(() {
            busy = false;
          });
        }
      }
    }

    Future<void> saveTemplate(StateSetter setDialogState) async {
      final message = templateController.text.trim();
      if (message.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Template message empty nahi ho sakta.'),
          ),
        );
        return;
      }

      setDialogState(() {
        busy = true;
      });

      try {
        if (editingTemplateId.isEmpty) {
          await CallingCrmService.createWhatsAppTemplate(message: message);
        } else {
          await CallingCrmService.updateWhatsAppTemplate(
            templateId: editingTemplateId,
            message: message,
          );
        }

        changed = true;
        templateController.clear();
        setDialogState(() {
          editingTemplateId = '';
        });
        await reloadTemplates(setDialogState);
      } catch (e) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      } finally {
        if (mounted) {
          setDialogState(() {
            busy = false;
          });
        }
      }
    }

    Future<void> deleteTemplate({
      required StateSetter setDialogState,
      required CrmWhatsAppTemplate template,
    }) async {
      final shouldDelete = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete Template'),
          content: const Text(
            'Kya aap is WhatsApp template ko delete karna chahte hain?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ],
        ),
      );

      if (shouldDelete != true) {
        return;
      }

      setDialogState(() {
        busy = true;
      });

      try {
        await CallingCrmService.deleteWhatsAppTemplate(
          templateId: template.templateId,
        );
        changed = true;
        if (editingTemplateId == template.templateId) {
          templateController.clear();
          editingTemplateId = '';
        }
        await reloadTemplates(setDialogState);
      } catch (e) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      } finally {
        if (mounted) {
          setDialogState(() {
            busy = false;
          });
        }
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Manage WhatsApp Templates'),
              content: SizedBox(
                width: 640,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: templateController,
                      minLines: 3,
                      maxLines: 6,
                      decoration: InputDecoration(
                        labelText: editingTemplateId.isEmpty
                            ? 'New Template Message'
                            : 'Update Template Message',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: busy
                              ? null
                              : () {
                                  saveTemplate(setDialogState);
                                },
                          icon: Icon(
                            editingTemplateId.isEmpty
                                ? Icons.add_rounded
                                : Icons.save_rounded,
                          ),
                          label: Text(
                            editingTemplateId.isEmpty
                                ? 'Add Template'
                                : 'Update Template',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () {
                                  templateController.clear();
                                  setDialogState(() {
                                    editingTemplateId = '';
                                  });
                                },
                          icon: const Icon(Icons.close_rounded),
                          label: const Text('Clear'),
                        ),
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () {
                                  reloadTemplates(setDialogState);
                                },
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Refresh'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: templates.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text(
                                  'Koi template available nahi hai. Naya template add karein.',
                                  style: TextStyle(color: Color(0xFF64748B)),
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: templates.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final item = templates[index];
                                final selected =
                                    editingTemplateId == item.templateId;

                                return Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFFEFF6FF)
                                        : const Color(0xFFF8FAFF),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: selected
                                          ? const Color(0xFF93C5FD)
                                          : const Color(0xFFDBE5F3),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.message,
                                          style: const TextStyle(
                                            color: Color(0xFF0F172A),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        tooltip: 'Edit',
                                        onPressed: busy
                                            ? null
                                            : () {
                                                templateController.text =
                                                    item.message;
                                                setDialogState(() {
                                                  editingTemplateId =
                                                      item.templateId;
                                                });
                                              },
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          color: Color(0xFF1D4ED8),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Delete',
                                        onPressed: busy
                                            ? null
                                            : () {
                                                deleteTemplate(
                                                  setDialogState:
                                                      setDialogState,
                                                  template: item,
                                                );
                                              },
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Color(0xFFDC2626),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );

    templateController.dispose();

    if (changed) {
      await _refreshWhatsAppTemplates(showError: false);
    }
  }

  Future<void> _openWhatsAppMessageDialog({
    required String customerName,
    required String phoneRaw,
    required String obType,
  }) async {
    final normalizedObType = _safeObType(obType);
    final isPreOb =
        normalizedObType == 'PRE_OB' || normalizedObType == 'PRE_OB_ZEPTO';

    await _refreshWhatsAppTemplates(showError: false);

    final templateMessages = _resolvedWhatsAppTemplates(
      customerName: customerName,
    );
    final templateSeed = templateMessages.first;
    final controller = TextEditingController(text: templateSeed);
    var selectedTemplateIndex = templateMessages.isNotEmpty ? 0 : -1;
    final safeCustomerName =
        customerName.trim().isEmpty ? 'Unknown Customer' : customerName.trim();
    final maskedPhone = _maskPhoneToLast4(phoneRaw);
    const manageTemplatesSignal = '__manage_templates__';

    final payload = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final viewportWidth = MediaQuery.sizeOf(dialogContext).width;
        final isCompactDialog = viewportWidth < 430;
        final dialogWidth = math.min(viewportWidth * 0.92, 620.0);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              title: Row(
                children: [
                  const Icon(Icons.chat_rounded, color: Color(0xFF16A34A)),
                  const SizedBox(width: 8),
                  Text(
                    isPreOb ? 'WhatsApp Message (PRE OB)' : 'WhatsApp Message',
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: dialogWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFDCE6F5)),
                      ),
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.person_outline_rounded,
                                size: 16,
                                color: Color(0xFF475569),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                safeCustomerName,
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.phone_iphone_rounded,
                                size: 16,
                                color: Color(0xFF475569),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                maskedPhone,
                                style: const TextStyle(
                                  color: Color(0xFF334155),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Template',
                      style: TextStyle(
                        color: Color(0xFF334155),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (templateMessages.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        initialValue: selectedTemplateIndex >= 0
                            ? selectedTemplateIndex
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Select Template',
                          prefixIcon: Icon(Icons.auto_awesome_rounded),
                        ),
                        items: List<DropdownMenuItem<int>>.generate(
                          templateMessages.length,
                          (index) {
                            final text = templateMessages[index]
                                .replaceAll('\n', ' ')
                                .trim();
                            final preview = text.length > 64
                                ? '${text.substring(0, 64)}...'
                                : text;
                            return DropdownMenuItem<int>(
                              value: index,
                              child: Text('Template ${index + 1}: $preview'),
                            );
                          },
                        ),
                        onChanged: (value) {
                          if (value == null || value < 0) {
                            return;
                          }
                          setDialogState(() {
                            selectedTemplateIndex = value;
                            controller.text = templateMessages[value];
                          });
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            Navigator.pop(dialogContext, manageTemplatesSignal),
                        icon: const Icon(Icons.settings_outlined, size: 18),
                        label: const Text('Manage Templates'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: controller,
                      minLines: isCompactDialog ? 4 : 5,
                      maxLines: isCompactDialog ? 8 : 10,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Message',
                        hintText:
                            'Type or edit WhatsApp message before sending',
                        alignLabelWithHint: true,
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(bottom: 82),
                          child: Icon(Icons.chat_bubble_outline_rounded),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${controller.text.trim().length} chars',
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isPreOb) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Interakt template: ${_interaktPreObTemplateName.trim().isEmpty ? '(not set)' : _interaktPreObTemplateName.trim()}',
                        style: const TextStyle(
                          color: Color(0xFF1E3A8A),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton.icon(
                  onPressed: () =>
                      Navigator.pop(dialogContext, controller.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded),
                  label: Text(
                    isPreOb ? 'Send via Interakt' : 'Send on WhatsApp',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();

    if (payload == null) {
      return;
    }

    if (payload == manageTemplatesSignal) {
      await _openWhatsAppTemplateManager();
      if (!mounted) {
        return;
      }
      await _openWhatsAppMessageDialog(
        customerName: customerName,
        phoneRaw: phoneRaw,
        obType: obType,
      );
      return;
    }

    final message = payload.trim();
    if (message.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message empty nahi hona chahiye.')),
      );
      return;
    }

    if (isPreOb) {
      await _sendInteraktPreObMessage(
        customerName: customerName,
        phoneRaw: phoneRaw,
        manualMessage: message,
      );
      return;
    }

    await _sendNormalWhatsAppMessage(
      customerName: customerName,
      phoneRaw: phoneRaw,
      manualMessage: message,
    );
  }

  Future<void> _sendInteraktPreObMessage({
    required String customerName,
    required String phoneRaw,
    required String manualMessage,
  }) async {
    final phone = _whatsappPhone(phoneRaw);
    if (phone.length < 10) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Interakt ke liye valid phone number nahi mila.'),
        ),
      );
      return;
    }

    final apiKey = _interaktApiKey.trim();
    final templateName = _interaktPreObTemplateName.trim();
    final safeMessage = manualMessage.trim().isEmpty
        ? _defaultWhatsAppMessage(customerName)
        : manualMessage.trim();
    if (apiKey.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Interakt API key missing hai. Employee Management > Smartflo/Login settings me Interakt key save karein.',
          ),
        ),
      );
      return;
    }
    if (templateName.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Interakt PRE OB template name missing hai. Pehle template set karein.',
          ),
        ),
      );
      return;
    }

    final templateCandidates = <String>{
      templateName,
      templateName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_'),
    }.where((item) => item.trim().isNotEmpty).toList();

    try {
      InteraktSendResult? result;
      var usedTemplate = templateName;
      for (final candidate in templateCandidates) {
        final attempt = await InteraktWhatsAppService.sendTemplateMessage(
          apiKey: apiKey,
          phoneNumber: phone,
          templateName: candidate,
          languageCode: _interaktTemplateLanguageCode,
          bodyValues: <String>[safeMessage],
          callbackData: 'crm-pre-ob',
          endpoint: _interaktApiEndpoint,
        );
        result = attempt;
        usedTemplate = candidate;
        if (attempt.success) {
          break;
        }
      }
      if (result == null) {
        throw Exception('Interakt response empty mila.');
      }
      if (!mounted) {
        return;
      }
      if (result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isEmpty
                  ? 'Interakt WhatsApp template sent ($usedTemplate).'
                  : result.message,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Interakt send failed (${result.statusCode}): ${result.message.isEmpty ? result.responseBody : result.message}',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Interakt send error: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    }
  }

  Future<void> _sendNormalWhatsAppMessage({
    required String customerName,
    required String phoneRaw,
    required String manualMessage,
  }) async {
    final phone = _whatsappPhone(phoneRaw);
    if (phone.length < 10) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valid WhatsApp number nahi mila.')),
      );
      return;
    }

    final safeMessage = manualMessage.trim().isEmpty
        ? _defaultWhatsAppMessage(customerName)
        : manualMessage.trim();
    final encodedMessage = Uri.encodeComponent(safeMessage);
    final links = <Uri>[
      Uri.parse('https://wa.me/$phone?text=$encodedMessage'),
      Uri.parse(
          'https://api.whatsapp.com/send?phone=$phone&text=$encodedMessage'),
    ];

    for (final uri in links) {
      try {
        if (await canLaunchUrl(uri)) {
          final launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          if (launched) {
            return;
          }
        }
      } catch (_) {}
    }

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('WhatsApp open nahi hua. Phone me app check karein.'),
      ),
    );
  }

  Future<void> _openCallRecording(String recordingUrl) async {
    final url = recordingUrl.trim();
    if (url.isEmpty) {
      return;
    }

    final uri = Uri.tryParse(url);
    if (uri == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recording URL valid nahi hai.')),
      );
      return;
    }

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}

    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Recording open nahi hui. Link clipboard me copy kar diya.',
        ),
      ),
    );
  }

  List<_AutoDialLead> _buildAutoDialQueue(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  ) {
    final queue = <_AutoDialLead>[];
    for (final doc in leads) {
      final data = doc.data();
      final phone = _leadPrimaryPhone(data);
      if (phone.isEmpty) {
        continue;
      }
      queue.add(
        _AutoDialLead(
          leadId: doc.id,
          customerName: _text(data['customerName'], fallback: doc.id),
          phone: phone,
          leadContext: data,
        ),
      );
    }
    return queue;
  }

  int _currentDialableQueueIndex(List<_AutoDialLead> queue) {
    if (queue.isEmpty) {
      return -1;
    }
    final start = _normalizedAutoDialCursor(queue.length);
    if (!_autoDialProcessedPhoneKeys.contains(
      _autoDialPhoneKey(queue[start].phone),
    )) {
      return start;
    }
    for (var step = 1; step <= queue.length; step++) {
      final idx = (start + step) % queue.length;
      if (!_autoDialProcessedPhoneKeys.contains(
        _autoDialPhoneKey(queue[idx].phone),
      )) {
        return idx;
      }
    }
    return -1;
  }

  int _nextUndialedQueueIndex({
    required List<_AutoDialLead> queue,
    required int fromIndex,
  }) {
    if (queue.isEmpty) {
      return -1;
    }
    for (var step = 1; step <= queue.length; step++) {
      final idx = (fromIndex + step) % queue.length;
      if (!_autoDialProcessedPhoneKeys.contains(
        _autoDialPhoneKey(queue[idx].phone),
      )) {
        return idx;
      }
    }
    return -1;
  }

  int _normalizedAutoDialCursor(int queueLength) {
    if (queueLength <= 0) {
      return 0;
    }
    if (_autoDialCursor < 0) {
      return 0;
    }
    if (_autoDialCursor >= queueLength) {
      return queueLength - 1;
    }
    return _autoDialCursor;
  }

  void _moveAutoDialCursor({required int delta, required int queueLength}) {
    if (queueLength <= 0) {
      return;
    }
    final current = _normalizedAutoDialCursor(queueLength);
    var next = (current + delta) % queueLength;
    if (next < 0) {
      next += queueLength;
    }
    if (!mounted) {
      _autoDialCursor = next;
      return;
    }
    setState(() {
      _autoDialCursor = next;
    });
  }

  void _stopAutoDialer({String? reason}) {
    _autoDialerTimer?.cancel();
    _autoDialerTimer = null;
    _autoDialerTickBusy = false;
    _autoDialAwaitingRemarkLeadId = '';
    if (!_autoDialerRunning) {
      return;
    }

    if (mounted) {
      setState(() {
        _autoDialerRunning = false;
      });
      if (reason != null && reason.trim().isNotEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(reason.trim())));
      }
      return;
    }

    _autoDialerRunning = false;
  }

  Future<void> _dialCurrentFromQueue({
    required List<_AutoDialLead> queue,
    required bool advanceCursor,
    bool showDialingToast = false,
  }) async {
    if (queue.isEmpty) {
      return;
    }
    if (_autoDialAwaitingRemarkLeadId.trim().isNotEmpty) {
      return;
    }

    final index = _currentDialableQueueIndex(queue);
    if (index < 0) {
      _stopAutoDialer(
        reason: 'Auto dialer completed: sab numbers dial ho chuke hain.',
      );
      return;
    }
    final lead = queue[index];

    if (mounted && _autoDialCursor != index) {
      setState(() {
        _autoDialCursor = index;
      });
    } else if (!mounted) {
      _autoDialCursor = index;
    }

    if (showDialingToast && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Dialing: ${lead.customerName} (Phone: Hidden)'),
          duration: const Duration(seconds: 2),
        ),
      );
    }

    final dialResult = await _callLead(
      lead.phone,
      leadId: lead.leadId,
      leadCustomerName: lead.customerName,
      openRemarkAfterDial: true,
      leadContext: lead.leadContext,
      skipConfirmation: true,
    );
    final phoneKey = _autoDialPhoneKey(lead.phone);

    if (mounted) {
      setState(() {
        if (phoneKey.trim().isNotEmpty) {
          _autoDialProcessedPhoneKeys.add(phoneKey);
        }
        if (dialResult.dialed) {
          _autoDialedPhones.add(lead.phone);
        }
      });
    } else {
      if (phoneKey.trim().isNotEmpty) {
        _autoDialProcessedPhoneKeys.add(phoneKey);
      }
      if (dialResult.dialed) {
        _autoDialedPhones.add(lead.phone);
      }
    }

    if (!dialResult.dialed) {
      if (!advanceCursor) {
        return;
      }
      final nextIndex = _nextUndialedQueueIndex(queue: queue, fromIndex: index);
      if (nextIndex < 0) {
        _stopAutoDialer(
          reason: 'Auto dialer completed: sab numbers attempt ho chuke hain.',
        );
        return;
      }
      if (!mounted) {
        _autoDialCursor = nextIndex;
        return;
      }
      setState(() {
        _autoDialCursor = nextIndex;
      });
      return;
    }

    if (!dialResult.remarkSaved) {
      if (mounted) {
        setState(() {
          _autoDialAwaitingRemarkLeadId = lead.leadId;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Auto dialer paused: pehle current lead ka remark save karein.',
            ),
          ),
        );
      } else {
        _autoDialAwaitingRemarkLeadId = lead.leadId;
      }
      return;
    }

    if (!advanceCursor) {
      return;
    }

    final nextIndex = _nextUndialedQueueIndex(queue: queue, fromIndex: index);
    if (nextIndex < 0) {
      _stopAutoDialer(
        reason: 'Auto dialer completed: sab numbers dial ho chuke hain.',
      );
      return;
    }
    if (!mounted) {
      _autoDialCursor = nextIndex;
      return;
    }
    setState(() {
      _autoDialCursor = nextIndex;
    });
  }

  Future<void> _runAutoDialerTick() async {
    if (!_autoDialerRunning || _autoDialerTickBusy) {
      return;
    }
    if (_autoDialAwaitingRemarkLeadId.trim().isNotEmpty) {
      return;
    }
    if (_autoDialQueueSnapshot.isEmpty) {
      _stopAutoDialer(reason: 'Auto dialer stopped: queue empty.');
      return;
    }

    _autoDialerTickBusy = true;
    try {
      await _dialCurrentFromQueue(
        queue: _autoDialQueueSnapshot,
        advanceCursor: true,
      );
    } finally {
      _autoDialerTickBusy = false;
    }
  }

  Future<void> _startAutoDialer(List<_AutoDialLead> liveQueue) async {
    if (_autoDialerRunning) {
      return;
    }
    if (liveQueue.isEmpty) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Auto dialer ke liye dialable leads nahi mili.'),
        ),
      );
      return;
    }

    final currentIndex = _normalizedAutoDialCursor(liveQueue.length);
    _autoDialQueueSnapshot = List<_AutoDialLead>.from(liveQueue);

    if (!mounted) {
      _autoDialCursor = currentIndex;
      _autoDialerRunning = true;
      _autoDialedPhones.clear();
      _autoDialProcessedPhoneKeys.clear();
      _autoDialAwaitingRemarkLeadId = '';
    } else {
      setState(() {
        _autoDialCursor = currentIndex;
        _autoDialerRunning = true;
        _autoDialedPhones.clear();
        _autoDialProcessedPhoneKeys.clear();
        _autoDialAwaitingRemarkLeadId = '';
      });
    }

    await _dialCurrentFromQueue(
      queue: _autoDialQueueSnapshot,
      advanceCursor: true,
      showDialingToast: true,
    );

    if (!_autoDialerRunning) {
      return;
    }

    _autoDialerTimer?.cancel();
    _autoDialerTimer = Timer.periodic(Duration(seconds: _autoDialIntervalSec), (
      _,
    ) {
      _runAutoDialerTick();
    });
  }

  void _handleAutoDialRemarkSaved(String leadId) {
    if (leadId.trim().isEmpty || _autoDialAwaitingRemarkLeadId != leadId) {
      return;
    }
    _autoDialAwaitingRemarkLeadId = '';
    if (!_autoDialerRunning || _autoDialQueueSnapshot.isEmpty) {
      return;
    }

    final currentIndex = _autoDialQueueSnapshot.indexWhere(
      (item) => item.leadId == leadId,
    );
    final fallbackIndex =
        _normalizedAutoDialCursor(_autoDialQueueSnapshot.length);
    final nextIndex = _nextUndialedQueueIndex(
      queue: _autoDialQueueSnapshot,
      fromIndex: currentIndex >= 0 ? currentIndex : fallbackIndex,
    );
    if (nextIndex < 0) {
      _stopAutoDialer(
        reason: 'Auto dialer completed: sab numbers dial ho chuke hain.',
      );
      return;
    }

    if (mounted) {
      setState(() {
        _autoDialCursor = nextIndex;
      });
    } else {
      _autoDialCursor = nextIndex;
    }

    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 250),
        _runAutoDialerTick,
      ),
    );
  }

  Widget _autoDialerSection(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  ) {
    final liveQueue = _buildAutoDialQueue(leads);
    final activeQueue = _autoDialerRunning ? _autoDialQueueSnapshot : liveQueue;
    final queueLength = activeQueue.length;
    final hasQueue = queueLength > 0;
    final cursor = _normalizedAutoDialCursor(queueLength);
    final currentLead = hasQueue ? activeQueue[cursor] : null;
    final dialedCount = _autoDialedPhones.length;
    final processedCount = _autoDialProcessedPhoneKeys.length;
    final remainingCount = activeQueue
        .where(
          (lead) => !_autoDialProcessedPhoneKeys.contains(
            _autoDialPhoneKey(lead.phone),
          ),
        )
        .length;
    final awaitingRemarkLead = _autoDialAwaitingRemarkLeadId.trim().isEmpty
        ? null
        : activeQueue
                .where((item) => item.leadId == _autoDialAwaitingRemarkLeadId)
                .isEmpty
            ? null
            : activeQueue.firstWhere(
                (item) => item.leadId == _autoDialAwaitingRemarkLeadId,
              );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _autoDialerRunning
              ? const Color(0xFF93C5FD)
              : const Color(0xFFDBE5F3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.settings_phone, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Auto Dialer',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _autoDialerRunning
                      ? const Color(0xFFDBEAFE)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _autoDialerRunning ? 'RUNNING' : 'READY',
                  style: TextStyle(
                    color: _autoDialerRunning
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFF334155),
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _autoDialerRunning
                ? 'Locked queue: ${_autoDialQueueSnapshot.length} | Processed: $processedCount | Dialed: $dialedCount | Remaining: $remainingCount | Interval: ${_autoDialIntervalSec}s'
                : 'Filtered dialable leads: ${liveQueue.length}',
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
          if (awaitingRemarkLead != null) ...[
            const SizedBox(height: 6),
            Text(
              'Paused: "${awaitingRemarkLead.customerName}" ka remark save pending hai.',
              style: const TextStyle(
                color: Color(0xFFB45309),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (currentLead != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDBE5F3)),
              ),
              child: Text(
                'Current: ${cursor + 1}/$queueLength • ${currentLead.customerName} • Phone: Hidden',
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            const Text(
              'Current: -',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 130,
                child: DropdownButtonFormField<int>(
                  initialValue: _autoDialIntervalSec,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Interval',
                  ),
                  items: const [10, 15, 20, 30, 45, 60]
                      .map(
                        (sec) => DropdownMenuItem<int>(
                          value: sec,
                          child: Text('${sec}s'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setState(() {
                      _autoDialIntervalSec = value;
                    });

                    if (_autoDialerRunning) {
                      _autoDialerTimer?.cancel();
                      _autoDialerTimer = Timer.periodic(
                        Duration(seconds: _autoDialIntervalSec),
                        (_) {
                          _runAutoDialerTick();
                        },
                      );
                    }
                  },
                ),
              ),
              FilledButton.icon(
                onPressed: _autoDialerRunning
                    ? null
                    : () => _startAutoDialer(liveQueue),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4ED8),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Start'),
              ),
              OutlinedButton.icon(
                onPressed: _autoDialerRunning
                    ? () => _stopAutoDialer(reason: 'Auto dialer stopped.')
                    : null,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop'),
              ),
              OutlinedButton.icon(
                onPressed: !hasQueue
                    ? null
                    : () => _dialCurrentFromQueue(
                          queue: activeQueue,
                          advanceCursor: false,
                          showDialingToast: true,
                        ),
                icon: const Icon(Icons.phone_in_talk_outlined),
                label: const Text('Dial Now'),
              ),
              OutlinedButton.icon(
                onPressed: !hasQueue
                    ? null
                    : () => _moveAutoDialCursor(
                          delta: -1,
                          queueLength: queueLength,
                        ),
                icon: const Icon(Icons.skip_previous_rounded),
                label: const Text('Prev'),
              ),
              OutlinedButton.icon(
                onPressed: !hasQueue
                    ? null
                    : () => _moveAutoDialCursor(
                          delta: 1,
                          queueLength: queueLength,
                        ),
                icon: const Icon(Icons.skip_next_rounded),
                label: const Text('Next'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<String> _splitCsvRow(String row) {
    final values = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < row.length; i++) {
      final ch = row[i];
      if (ch == '"') {
        final hasEscapedQuote =
            inQuotes && i + 1 < row.length && row[i + 1] == '"';
        if (hasEscapedQuote) {
          buffer.write('"');
          i++;
          continue;
        }
        inQuotes = !inQuotes;
        continue;
      }

      if (ch == ',' && !inQuotes) {
        values.add(buffer.toString().trim());
        buffer.clear();
        continue;
      }

      buffer.write(ch);
    }

    values.add(buffer.toString().trim());

    return values.map((raw) {
      var value = raw.trim();
      if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1).trim();
      }
      return value;
    }).toList();
  }

  String _csvCell(dynamic value) {
    final text = _textFromAny(
      value,
    ).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (text.contains(',') || text.contains('"') || text.contains('\n')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  List<String> _leadExportHeaders(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  ) {
    const priorityKeys = <String>[
      'leadId',
      'driver_phone_number',
      'customerName',
      'company',
      'source',
      'status',
      'priority',
      'assignedTo',
      'assignedToName',
      'notes',
      'callCount',
      'lastOutcome',
      'lastCallNotes',
      'lastCallDurationSec',
      'lastCallAt',
      'nextFollowUpAt',
      'createdBy',
      'createdAt',
      'updatedAt',
      'ob_type',
      'creator',
      'onboarding_date',
      'lifecycle_status',
      'first_order_date',
      'g_200_order_date',
      'lifetime_orders',
    ];

    final discoveredKeys = <String>{};
    for (final doc in leads) {
      discoveredKeys.addAll(doc.data().keys);
    }

    final headers = <String>[];
    for (final key in priorityKeys) {
      if (key == 'leadId' ||
          key == 'driver_phone_number' ||
          discoveredKeys.contains(key)) {
        headers.add(key);
      }
    }

    final extras = discoveredKeys
        .where((key) => !headers.contains(key) && !_isPhoneLikeField(key))
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    headers.addAll(extras);
    return headers;
  }

  String _leadExportValue({
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    required String key,
  }) {
    final data = doc.data();
    if (key == 'leadId') {
      return _text(data['leadId'], fallback: doc.id);
    }
    if (key == 'driver_phone_number') {
      final normalized = _normalizedLeadDataForDoc(doc);
      final driverPhone =
          _valueFromNormalized(normalized, 'driver_phone_number');
      if (driverPhone.isNotEmpty && driverPhone != '-') {
        return driverPhone;
      }
      return _text(data['phone']);
    }

    final value = data[key];
    if (value is Timestamp) {
      return _dateTimeLabel(value.toDate());
    }
    if (value is DateTime) {
      return _dateTimeLabel(value);
    }
    return _textFromAny(value);
  }

  Future<void> _exportFilteredLeadsCsv({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  }) async {
    if (!_canManageAll || _saving) {
      return;
    }

    if (leads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Export ke liye leads nahi mili.')),
      );
      return;
    }

    final headers = _leadExportHeaders(leads);
    final buffer = StringBuffer();
    buffer.writeln(headers.map(_csvCell).join(','));
    for (final doc in leads) {
      final row = headers
          .map((key) => _csvCell(_leadExportValue(doc: doc, key: key)))
          .join(',');
      buffer.writeln(row);
    }

    final now = DateTime.now();
    final stamp =
        '${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final fileName = 'crm_filtered_export_$stamp.csv';
    final csvContent = buffer.toString();

    if (kIsWeb) {
      final downloaded = await downloadCsvFile(
        fileName: fileName,
        content: csvContent,
      );
      if (downloaded) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bulk export started (${leads.length} leads).'),
          ),
        );
        return;
      }
    }

    await Clipboard.setData(ClipboardData(text: csvContent));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('CSV clipboard me copy ho gaya (${leads.length} leads).'),
      ),
    );
  }

  bool _looksLikeHeaderRow(List<String> cells) {
    if (cells.isEmpty) {
      return false;
    }

    final normalized = cells
        .map((item) => _normalizeFieldKey(item))
        .where((item) => item.isNotEmpty)
        .toList();

    if (normalized.isEmpty) {
      return false;
    }

    final knownHeaders = <String>{
      'customername',
      'customer_name',
      'customer',
      'phone',
      'phone_number',
      'mobile',
      'mobile_number',
      'driver_phone_number',
      'name',
      'source',
      'data_source',
      'priority',
      'reffer_status',
      'refer_status',
      'reffer_code',
      'refer_code',
      'referrer_code',
      'reference_code',
      'assignedtouid',
      'assigned_to_uid',
      'lead_date',
      'user_id',
      'creator',
      'runnr_city',
      'driver_id',
      'blinkit_store_name',
      'lifecycle_status',
      'qc_status',
      'qc_rejection_reason',
      'bgv_status',
      'bgv_completed_date',
      'offline_verification_date',
      'onboarding_date',
      'onboarding_time',
      'first_order_date',
      'last_order_date',
      'a_20_order_date',
      'b_40_order_date',
      'c_60_order_date',
      'd_100_order_date',
      'e_120_order_date',
      'f_150_order_date',
      'g_200_order_date',
      'lifetime_orders',
      'phone_number_pre_ob_zepto',
      'current_status',
      'lead_upload_date',
      'days_remaining_for_submission',
      'city_pre_ob_zepto',
      'store_name_pre_ob_zepto',
      'uploaded_vendor_ph_no_pre_ob_zepto',
    };

    final matched = normalized.where(knownHeaders.contains).length;
    if (matched >= 2) {
      return true;
    }

    final first = normalized.first;
    return first == 'customername' ||
        first == 'customer_name' ||
        first == 'lead_date' ||
        first == 'name' ||
        first == 'driver_phone_number' ||
        first == 'phone_number_pre_ob_zepto';
  }

  Map<String, String> _csvRowToNormalizedMap({
    required List<String> headers,
    required List<String> cells,
  }) {
    final mapped = <String, String>{};
    for (var idx = 0; idx < headers.length; idx++) {
      final normalizedKey = _normalizeFieldKey(headers[idx]);
      if (normalizedKey.isEmpty) {
        continue;
      }
      final value = idx < cells.length ? cells[idx].trim() : '';
      if (value.isEmpty) {
        continue;
      }
      mapped.putIfAbsent(normalizedKey, () => value);
    }
    return mapped;
  }

  String _pickFirstCsvValue(Map<String, String> rowData, List<String> keys) {
    for (final key in keys) {
      final normalizedKey = _normalizeFieldKey(key);
      final value = rowData[normalizedKey]?.trim() ?? '';
      if (value.isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  CrmAssigneeOption _resolveAssignee(String uid) {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) {
      return const CrmAssigneeOption(
        uid: '',
        name: 'Unassigned',
        role: 'unassigned',
        phone: '',
      );
    }
    final index = _assignees.indexWhere((item) => item.uid == cleanUid);
    if (index >= 0) {
      return _assignees[index];
    }
    return CrmAssigneeOption(uid: _uid, name: _name, role: _role, phone: '');
  }

  _BulkCsvParseResult _parseBulkCsv({
    required String csvText,
    required CrmAssigneeOption defaultAssignee,
    String forceObType = '',
  }) {
    final leads = <Map<String, dynamic>>[];
    final notices = <String>[];
    final lines = csvText.split(RegExp(r'\r?\n'));
    final assigneeByUid = <String, CrmAssigneeOption>{
      for (final assignee in _assignees) assignee.uid: assignee,
    };

    var headerChecked = false;
    List<String>? headerCells;

    for (var i = 0; i < lines.length; i++) {
      final rawLine = lines[i].trim();
      if (rawLine.isEmpty) {
        continue;
      }

      final rowNo = i + 1;
      final cells = _splitCsvRow(rawLine);
      if (cells.isNotEmpty) {
        cells[0] = cells[0].replaceFirst('\ufeff', '').trim();
      }

      if (!headerChecked) {
        headerChecked = true;
        if (_looksLikeHeaderRow(cells)) {
          headerCells = cells;
          continue;
        }
      }

      Map<String, String> normalizedData;
      if (headerCells != null) {
        normalizedData = _csvRowToNormalizedMap(
          headers: headerCells,
          cells: cells,
        );
      } else {
        normalizedData = <String, String>{
          'customername': cells.isNotEmpty ? cells[0].trim() : '',
          'phone': cells.length > 1 ? cells[1].trim() : '',
          'company': cells.length > 2 ? cells[2].trim() : '',
          'source': cells.length > 3 ? cells[3].trim() : '',
          'priority': cells.length > 4 ? cells[4].trim() : '',
          'assignedtouid': cells.length > 5 ? cells[5].trim() : '',
          'notes': cells.length > 6 ? cells.sublist(6).join(',').trim() : '',
        };
      }

      final phone = _pickFirstCsvValue(normalizedData, const [
        'phone',
        'phone_number',
        'phone_number_pre_ob_zepto',
        'mobile',
        'mobile_number',
        'contact_number',
        'number',
        'driver_phone_number',
        'uploaded_vendor_ph_no_pre_ob_zepto',
      ]);
      if (phone.isEmpty) {
        notices.add('Line $rowNo skipped: Phone missing.');
        continue;
      }

      var customerName = _pickFirstCsvValue(normalizedData, const [
        'customerName',
        'customer_name',
        'customer',
        'name',
        'company_name',
        'company',
        'driver_name',
        'candidate_name',
      ]);
      final hasCustomerName = customerName.isNotEmpty;

      final company = _pickFirstCsvValue(normalizedData, const [
        'company',
        'company_name',
        'reffer_company_name',
        'refer_company_name',
        'referrer_company_name',
        'blinkit_store_name',
        'store_selected',
        'runnr_city',
        'city_name',
      ]);

      final source = _pickFirstCsvValue(normalizedData, const [
        'source',
        'data_source',
        'lead_source',
        'creator',
        'user_id',
      ]);

      final priority = _safePriorityText(
        _pickFirstCsvValue(normalizedData, const [
          'priority',
          'calling_priority',
        ]),
      );
      final status = _safeStatusText(
        _pickFirstCsvValue(normalizedData, const [
          'status',
          'reffer_status',
          'refer_status',
          'lead_status',
        ]),
      );
      final refferCode = _pickFirstCsvValue(normalizedData, const [
        'reffer_code',
        'refer_code',
        'referrer_code',
        'reference_code',
      ]);

      final assigneeUid = _pickFirstCsvValue(normalizedData, const [
        'assignedToUid',
        'assigned_to_uid',
        'assignedTo',
        'assigned_to',
        'assignee_uid',
        'owner_uid',
      ]);
      final assignee = assigneeUid.isNotEmpty
          ? (assigneeByUid[assigneeUid] ?? defaultAssignee)
          : defaultAssignee;

      if (assigneeUid.isNotEmpty && assigneeByUid[assigneeUid] == null) {
        notices.add(
          'Line $rowNo: assignee "$assigneeUid" nahi mila, ${defaultAssignee.uid.trim().isEmpty ? 'unassigned' : 'default assignee'} use hua.',
        );
      }

      final notes = _pickFirstCsvValue(normalizedData, const [
        'notes',
        'note',
        'remark',
        'comments',
      ]);

      final extraFields = <String, dynamic>{
        for (final entry in normalizedData.entries)
          if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
      };

      final forcedObType = _safeObType(forceObType);
      if (forcedObType != 'ALL') {
        extraFields['ob_type'] = forcedObType;
      } else {
        final inferredObType = _detectObType(extraFields);
        if (inferredObType != 'ALL') {
          extraFields['ob_type'] = inferredObType;
        }
      }

      leads.add({
        'customerName': customerName,
        'hasCustomerName': hasCustomerName,
        'phone': phone,
        'company': company,
        'source': source.isEmpty ? 'Bulk Upload' : source,
        if (refferCode.isNotEmpty) 'reffer_code': refferCode,
        'status': status,
        'priority': priority,
        'assignedTo': assignee.uid,
        'assignedToName':
            assignee.uid.trim().isEmpty ? 'Unassigned' : assignee.name,
        'notes': notes,
        ...extraFields,
      });
    }

    return _BulkCsvParseResult(leads: leads, notices: notices);
  }

  Future<CrmBulkCreateResult> _runBulkUploadWithProgress({
    required List<Map<String, dynamic>> leads,
    required bool keepAssignmentAndStoreUnassigned,
    String targetProjectId = '',
    String targetProjectName = '',
    String targetProjectType = '',
  }) async {
    final progressNotifier = ValueNotifier<_BulkUploadProgressState>(
      _BulkUploadProgressState(
        processedRows: 0,
        totalRows: leads.length,
      ),
    );
    var progressDialogShown = false;

    if (mounted) {
      progressDialogShown = true;
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return PopScope(
              canPop: false,
              child: AlertDialog(
                title: const Text('Bulk Upload In Progress'),
                content: SizedBox(
                  width: 420,
                  child: ValueListenableBuilder<_BulkUploadProgressState>(
                    valueListenable: progressNotifier,
                    builder: (context, progress, _) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${progress.percent}% complete',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: progress.progress,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(999),
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF1D4ED8),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Processed rows: ${progress.processedRows}/${progress.totalRows}',
                            style: const TextStyle(
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Please wait... upload complete hone par dialog auto close hoga.',
                            style: TextStyle(color: Color(0xFF64748B)),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    try {
      final result = await _runWithTimeout(
        actionName: 'Bulk upload',
        timeout: const Duration(minutes: 20),
        action: () => CallingCrmService.createLeadsBulk(
          leads: leads,
          keepAssignmentAndStoreUnassigned: keepAssignmentAndStoreUnassigned,
          targetProjectId: targetProjectId,
          targetProjectName: targetProjectName,
          targetProjectType: targetProjectType,
          onProgress: (processedRows, totalRows) {
            progressNotifier.value = _BulkUploadProgressState(
              processedRows: processedRows,
              totalRows: totalRows <= 0 ? leads.length : totalRows,
            );
          },
        ),
      );
      return result;
    } finally {
      progressNotifier.dispose();
      if (progressDialogShown && mounted) {
        final rootNavigator = Navigator.of(context, rootNavigator: true);
        if (rootNavigator.canPop()) {
          rootNavigator.pop();
        }
      }
    }
  }

  Future<void> _deleteLatestUploadedRunData() async {
    if (!_canManageAll || _saving) {
      return;
    }

    CrmBulkUploadRunInfo? latestRun;
    try {
      latestRun = await CallingCrmService.fetchLatestBulkUploadRun(
        onlyCurrentUser: true,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
      return;
    }

    if (latestRun == null) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aapka latest upload run nahi mila.'),
        ),
      );
      return;
    }

    final createdAtLabel = _dateTimeLabel(latestRun.createdAt);
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Latest Uploaded Data'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Run: ${latestRun?.runId ?? '-'}',
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Uploaded: $createdAtLabel',
                  style: const TextStyle(
                    color: Color(0xFF475569),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Created: ${latestRun?.createdCount ?? 0}, Updated: ${latestRun?.updatedCount ?? 0}, Skipped: ${latestRun?.skippedCount ?? 0}',
                  style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Delete se sirf latest upload run ki CREATED leads remove hongi. Updated existing leads rollback nahi hongi.',
                  style: TextStyle(color: Color(0xFF92400E)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Delete Latest Data'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    setState(() {
      _saving = true;
    });
    try {
      final result = await _runWithTimeout(
        actionName: 'Delete latest upload data',
        timeout: const Duration(minutes: 12),
        action: () => CallingCrmService.deleteLatestBulkUploadData(
          deleteRelatedLogs: false,
          onlyCurrentUser: true,
        ),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Latest upload delete done: ${result.deletedLeadsCount}/${result.requestedCount} leads removed.',
          ),
        ),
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
          _saving = false;
        });
      }
    }
  }

  Future<void> _openBulkUploadDialog() async {
    if (!_canManageAll || _saving) {
      return;
    }

    final selectedProjectId = _normalizedCrmProjectFilter(_crmProjectFilter);
    final selectedProjectConfig = _crmProjectById(selectedProjectId);
    final selectedProjectName =
        (selectedProjectConfig?.name.trim().isNotEmpty ?? false)
            ? selectedProjectConfig!.name.trim()
            : selectedProjectId;
    final selectedProjectUploadHeaders =
        _uploadHeadersForProject(selectedProjectId);
    final selectedProjectUploadHeaderCsv =
        selectedProjectUploadHeaders.join(',');
    final selectedProjectUploadObType =
        _uploadObTypeForProject(selectedProjectId);
    final selectedProjectTypeGuard =
        selectedProjectConfig?.projectType.trim().toUpperCase() ?? '';
    final selectedProjectType = selectedProjectTypeGuard == 'BLINKIT' ||
            selectedProjectTypeGuard == 'ZEPTO'
        ? selectedProjectTypeGuard
        : (() {
            final fromId = _projectTypeFromText(selectedProjectId);
            if (fromId.isNotEmpty) {
              return fromId;
            }
            final fromName = _projectTypeFromText(selectedProjectName);
            return fromName;
          })();

    final defaultCsvText = selectedProjectUploadHeaderCsv.isNotEmpty
        ? '$selectedProjectUploadHeaderCsv\n'
        : 'customerName,phone,company,source,priority,assignedToUid,notes\nAmit Sharma,9876543210,Acme Pvt Ltd,Website,HIGH,,Interested customer';

    final csvController = TextEditingController(text: defaultCsvText);
    final googleSheetController = TextEditingController(
      text: _defaultPostObGoogleSheetUrl,
    );
    final googleSheetOauthTokenController = TextEditingController();

    final uploadAssigneeOptions = <CrmAssigneeOption>[
      const CrmAssigneeOption(
        uid: '',
        name: 'Unassigned',
        role: 'unassigned',
        phone: '',
      ),
      ..._assignees,
    ];
    var selectedAssigneeUid = '';
    var pickingFile = false;
    var fetchingSheet = false;
    var uploadObType = selectedProjectUploadObType != 'AUTO'
        ? selectedProjectUploadObType
        : (_obTypeFilter != 'ALL' ? _obTypeFilter : 'AUTO');
    var keepAssignmentAndStoreUnassigned = false;

    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Bulk Lead Upload (Admin)'),
              content: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFDCE6F5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Target Project: $selectedProjectName ($selectedProjectId)',
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'इस upload का data सिर्फ इसी project में save/update होगा, दूसरे project में move नहीं होगा.',
                              style: TextStyle(
                                color: Color(0xFF475569),
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            if (selectedProjectUploadHeaders.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Configured headers: ${selectedProjectUploadHeaders.length} • Default OB: $selectedProjectUploadObType',
                                style: const TextStyle(
                                  color: Color(0xFF1D4ED8),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'CSV format supported:\n'
                        '1) customerName,phone,company,source,priority,assignedToUid,notes\n'
                        '2) Header based CRM CSV\n'
                        '3) POST OB: lead_date,user_id,creator,source,driver_id,driver_phone_number,...\n'
                        '4) PRE OB: driver_phone_number,id,lead_expire_date,reffer_code,name,city_name,...\n'
                        '5) PRE OB ZEPTO: phone_number_pre_ob_zepto,current_status,lead_upload_date,...',
                        style: TextStyle(color: Color(0xFF475569)),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: selectedAssigneeUid,
                        decoration: const InputDecoration(
                          labelText: 'Default Assignee',
                        ),
                        items: uploadAssigneeOptions
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item.uid,
                                child: Text('${item.name} (${item.role})'),
                              ),
                            )
                            .toList(),
                        onChanged: keepAssignmentAndStoreUnassigned
                            ? null
                            : (value) {
                                if (value == null) {
                                  return;
                                }
                                setDialogState(() {
                                  selectedAssigneeUid = value;
                                });
                              },
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: keepAssignmentAndStoreUnassigned,
                        onChanged: (value) {
                          setDialogState(() {
                            keepAssignmentAndStoreUnassigned = value;
                          });
                        },
                        title: const Text(
                          'Upload only, assignment same rahe',
                        ),
                        subtitle: const Text(
                          'ON: Assigned lead update hogi. Unassigned/new lead unassigned section me jayegi. Default assignee ignore hoga.',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: pickingFile || fetchingSheet
                                ? null
                                : () async {
                                    setDialogState(() {
                                      pickingFile = true;
                                    });
                                    try {
                                      final result =
                                          await FilePicker.platform.pickFiles(
                                        type: FileType.custom,
                                        allowedExtensions: const [
                                          'csv',
                                          'txt',
                                        ],
                                        withData: true,
                                      );
                                      if (result == null ||
                                          result.files.isEmpty ||
                                          result.files.first.bytes == null) {
                                        return;
                                      }
                                      final content = utf8.decode(
                                        result.files.first.bytes!,
                                        allowMalformed: true,
                                      );
                                      setDialogState(() {
                                        csvController.text = content;
                                      });
                                    } catch (e) {
                                      if (!mounted) {
                                        return;
                                      }
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'File read failed: ${e.toString()}',
                                          ),
                                        ),
                                      );
                                    } finally {
                                      setDialogState(() {
                                        pickingFile = false;
                                      });
                                    }
                                  },
                            icon: pickingFile
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.upload_file_outlined),
                            label: Text(
                              pickingFile ? 'Reading...' : 'Pick CSV',
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (selectedProjectUploadHeaderCsv.isNotEmpty) ...[
                            TextButton(
                              onPressed: () {
                                setDialogState(() {
                                  csvController.text =
                                      '$selectedProjectUploadHeaderCsv\n';
                                  if (selectedProjectUploadObType != 'AUTO') {
                                    uploadObType = selectedProjectUploadObType;
                                  }
                                });
                              },
                              child: const Text('Use Project Header'),
                            ),
                            const SizedBox(width: 8),
                          ],
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                csvController.text = _postObUploadSampleCsv;
                                uploadObType = 'POST_OB';
                              });
                            },
                            child: const Text('Use POST OB Header'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                csvController.text = _preObUploadSampleCsv;
                                uploadObType = 'PRE_OB';
                              });
                            },
                            child: const Text('Use PRE OB Header'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                csvController.text = _preObZeptoUploadSampleCsv;
                                uploadObType = 'PRE_OB_ZEPTO';
                              });
                            },
                            child: const Text('Use PRE OB ZEPTO Header'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                csvController.text =
                                    'customerName,phone,company,source,priority,assignedToUid,notes\nAmit Sharma,9876543210,Acme Pvt Ltd,Website,HIGH,,Interested customer';
                                uploadObType = 'AUTO';
                              });
                            },
                            child: const Text('Use Basic Sample'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: googleSheetController,
                        minLines: 1,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Google Sheet URL (POST OB)',
                          hintText:
                              'https://docs.google.com/spreadsheets/d/.../edit?gid=0',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: pickingFile || fetchingSheet
                                ? null
                                : () async {
                                    setDialogState(() {
                                      fetchingSheet = true;
                                    });
                                    try {
                                      final csvText =
                                          await _fetchGoogleSheetCsvText(
                                        googleSheetController.text,
                                        oauthToken:
                                            googleSheetOauthTokenController
                                                .text,
                                      );
                                      setDialogState(() {
                                        csvController.text = csvText;
                                      });
                                      if (!mounted) {
                                        return;
                                      }
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            googleSheetOauthTokenController.text
                                                    .trim()
                                                    .isNotEmpty
                                                ? 'Private Google Sheet data load ho gaya.'
                                                : 'Google Sheet data CSV box me load ho gaya.',
                                          ),
                                        ),
                                      );
                                    } catch (e) {
                                      if (!mounted) {
                                        return;
                                      }
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            e.toString().replaceFirst(
                                                  'Exception: ',
                                                  '',
                                                ),
                                          ),
                                        ),
                                      );
                                    } finally {
                                      setDialogState(() {
                                        fetchingSheet = false;
                                      });
                                    }
                                  },
                            icon: fetchingSheet
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.cloud_download_outlined),
                            label: Text(
                              fetchingSheet
                                  ? 'Fetching...'
                                  : 'Fetch from Google Sheet',
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              googleSheetController.text =
                                  _defaultPostObGoogleSheetUrl;
                            },
                            child: const Text('Use POST OB Sheet'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: googleSheetOauthTokenController,
                        minLines: 1,
                        maxLines: 2,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Google OAuth Access Token (Private)',
                          hintText:
                              'Private sheet ke liye token paste karein. Public sheet me blank chhod sakte hain.',
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: uploadObType,
                        decoration: const InputDecoration(
                          labelText: 'Upload OB Type',
                        ),
                        items: const [
                          DropdownMenuItem<String>(
                            value: 'AUTO',
                            child: Text('AUTO (detect from columns)'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'PRE_OB',
                            child: Text('PRE OB'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'PRE_OB_ZEPTO',
                            child: Text('PRE OB ZEPTO'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'POST_OB',
                            child: Text('POST OB'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'FOD_TRACKER',
                            child: Text('FOD TRACKER'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setDialogState(() {
                            uploadObType = value;
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: csvController,
                        minLines: 8,
                        maxLines: 14,
                        decoration: const InputDecoration(
                          labelText: 'CSV Data',
                          alignLabelWithHint: true,
                          hintText: 'Paste CSV rows here...',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                OutlinedButton.icon(
                  onPressed: pickingFile || fetchingSheet
                      ? null
                      : () {
                          Navigator.pop(context, {
                            'action': 'deleteLatestUpload',
                          });
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                  ),
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('Delete Latest Uploaded Data'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  onPressed: pickingFile || fetchingSheet
                      ? null
                      : () {
                          Navigator.pop(context, {
                            'action': 'upload',
                            'csvText': csvController.text,
                            'defaultAssigneeUid': selectedAssigneeUid,
                            'forceObType':
                                uploadObType == 'AUTO' ? '' : uploadObType,
                            'keepAssignmentAndStoreUnassigned':
                                keepAssignmentAndStoreUnassigned,
                            'targetProjectId': selectedProjectId,
                            'targetProjectName': selectedProjectName,
                            'targetProjectType': selectedProjectType,
                          });
                        },
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Upload'),
                ),
              ],
            );
          },
        );
      },
    );

    csvController.dispose();
    googleSheetController.dispose();
    googleSheetOauthTokenController.dispose();

    if (payload == null) {
      return;
    }

    final dialogAction = _text(payload['action'], fallback: 'upload');
    if (dialogAction == 'deleteLatestUpload') {
      await _deleteLatestUploadedRunData();
      return;
    }

    final defaultAssignee = _resolveAssignee(
      _text(payload['defaultAssigneeUid']),
    );
    final keepAssignmentsOnExistingAndStoreUnassigned = _boolOrDefault(
      payload['keepAssignmentAndStoreUnassigned'],
      fallback: false,
    );
    final parsed = _parseBulkCsv(
      csvText: _text(payload['csvText']),
      defaultAssignee: defaultAssignee,
      forceObType: _text(payload['forceObType']),
    );

    if (parsed.leads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valid rows nahi mili. CSV check karo.')),
      );
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final result = await _runBulkUploadWithProgress(
        leads: parsed.leads,
        keepAssignmentAndStoreUnassigned:
            keepAssignmentsOnExistingAndStoreUnassigned,
        targetProjectId: _text(payload['targetProjectId']),
        targetProjectName: _text(payload['targetProjectName']),
        targetProjectType: _text(payload['targetProjectType']),
      );

      if (!mounted) {
        return;
      }

      final allNotices = <String>[...parsed.notices, ...result.skippedRows];

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Bulk upload complete: ${result.createdCount} created, ${result.updatedCount} updated.',
          ),
        ),
      );

      if (allNotices.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Bulk Upload Notes'),
              content: SizedBox(
                width: 520,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: allNotices.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(allNotices[index]),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      }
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

  Future<void> _openCrmProjectBuilder() async {
    if (!_canManageAll || !mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const CrmProjectConfigScreen(),
      ),
    );
    if (!mounted) {
      return;
    }
    await _loadContext(forceRemoteSync: true);
  }

  Future<void> _openBulkAssignDialog({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
    Set<String> selectedLeadIds = const <String>{},
    bool startWithUnassigned = false,
  }) async {
    if (!_canManageAll || _saving) {
      return;
    }

    if (_assignees.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Assignee list load nahi hui. Refresh karo.'),
        ),
      );
      return;
    }

    if (leads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bulk assign ke liye koi lead available nahi hai.'),
        ),
      );
      return;
    }

    const assignScopeAllFiltered = '__ASSIGN_SCOPE_ALL_FILTERED__';
    const assignScopeSelectedOnly = '__ASSIGN_SCOPE_SELECTED_ONLY__';
    const assignScopeUnassignedOnly = '__ASSIGN_SCOPE_UNASSIGNED_ONLY__';
    const assignScopeBulkSearchFound = '__ASSIGN_SCOPE_BULK_SEARCH_FOUND__';
    const assignScopeNumberSearch = '__ASSIGN_SCOPE_NUMBER_SEARCH__';
    const assignCountAll = '__ASSIGN_COUNT_ALL__';
    const assignCountCustom = '__ASSIGN_COUNT_CUSTOM__';
    const allOwnersFilter = '__ALL_OWNERS__';
    const unassignedOwnersFilter = '__UNASSIGNED_OWNERS__';

    bool _matchesSourceOwner(
      QueryDocumentSnapshot<Map<String, dynamic>> doc,
      String selectedSourceOwner,
    ) {
      if (selectedSourceOwner == allOwnersFilter) {
        return true;
      }
      final ownerUid = _assignedUidForLeadData(doc.data());
      if (selectedSourceOwner == unassignedOwnersFilter) {
        return ownerUid.isEmpty;
      }
      return ownerUid == selectedSourceOwner;
    }

    List<QueryDocumentSnapshot<Map<String, dynamic>>> _scopeLeadsFor({
      required String scope,
      required Set<String> numberTokens,
      required List<QueryDocumentSnapshot<Map<String, dynamic>>> filteredLeads,
      required List<QueryDocumentSnapshot<Map<String, dynamic>>> selectedLeads,
    }) {
      if (scope == assignScopeSelectedOnly) {
        return selectedLeads;
      }
      if (scope == assignScopeUnassignedOnly) {
        return filteredLeads
            .where((doc) => _assignedUidForLeadData(doc.data()).isEmpty)
            .toList();
      }
      if (scope == assignScopeNumberSearch) {
        if (numberTokens.isEmpty) {
          return <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        }
        return filteredLeads
            .where((doc) => _leadMatchesNumberSearch(doc, numberTokens))
            .toList();
      }
      if (scope == assignScopeBulkSearchFound) {
        if (_bulkSearchTokens.isEmpty) {
          return <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        }
        return filteredLeads
            .where(
                (doc) => _leadMatchesBulkSearchTokens(doc, _bulkSearchTokens))
            .toList();
      }
      return filteredLeads;
    }

    int _resolveAssignCountLimit({
      required String mode,
      required String customRaw,
      required int availableCount,
    }) {
      final safeAvailable = availableCount < 0 ? 0 : availableCount;
      if (safeAvailable == 0) {
        return 0;
      }
      if (mode == assignCountAll) {
        return safeAvailable;
      }
      if (mode == '10') {
        return math.min(10, safeAvailable);
      }
      if (mode == '20') {
        return math.min(20, safeAvailable);
      }
      if (mode == '50') {
        return math.min(50, safeAvailable);
      }
      if (mode == assignCountCustom) {
        final parsed = int.tryParse(customRaw.trim()) ?? 0;
        if (parsed <= 0) {
          return 0;
        }
        return math.min(parsed, safeAvailable);
      }
      return safeAvailable;
    }

    final selectedLeadIdSet = selectedLeadIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    final selectedScopedLeads =
        leads.where((doc) => selectedLeadIdSet.contains(doc.id)).toList();

    final roleSet = <String>{'ALL'};
    for (final assignee in _assignees) {
      roleSet.add(assignee.role.toLowerCase());
    }
    final roleOptions = roleSet.toList()..sort();

    var selectedAssignScope = startWithUnassigned
        ? assignScopeUnassignedOnly
        : selectedScopedLeads.isNotEmpty
            ? assignScopeSelectedOnly
            : _bulkSearchTokens.isNotEmpty
                ? assignScopeBulkSearchFound
                : assignScopeAllFiltered;
    var numberSearchRaw = '';
    var numberSearchTokens = <String>{};
    var selectedSourceOwner = selectedAssignScope == assignScopeUnassignedOnly
        ? unassignedOwnersFilter
        : allOwnersFilter;
    var selectedRoleFilter = 'all';
    var selectedAssigneeUid = _assignees.first.uid;
    var multiAssigneeMode = false;
    var selectedAssigneeUids = <String>{_assignees.first.uid};
    var selectedAssignCountMode = assignCountAll;
    var assignCountCustomRaw = '';
    var markImportantAfterAssignSelection = false;

    final payload = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            List<CrmAssigneeOption> filteredAssignees = _assignees;
            if (selectedRoleFilter != 'all') {
              filteredAssignees = _assignees
                  .where(
                    (item) => item.role.toLowerCase() == selectedRoleFilter,
                  )
                  .toList();
            }

            if (filteredAssignees.isEmpty) {
              filteredAssignees = _assignees;
              selectedRoleFilter = 'all';
            }

            if (!filteredAssignees.any(
              (item) => item.uid == selectedAssigneeUid,
            )) {
              selectedAssigneeUid = filteredAssignees.first.uid;
            }

            selectedAssigneeUids = selectedAssigneeUids
                .where(
                    (uid) => filteredAssignees.any((item) => item.uid == uid))
                .toSet();
            if (selectedAssigneeUids.isEmpty) {
              selectedAssigneeUids = <String>{selectedAssigneeUid};
            }

            final scopeLeads = _scopeLeadsFor(
              scope: selectedAssignScope,
              numberTokens: numberSearchTokens,
              filteredLeads: leads,
              selectedLeads: selectedScopedLeads,
            );
            final bulkSearchFoundLeads = _scopeLeadsFor(
              scope: assignScopeBulkSearchFound,
              numberTokens: const <String>{},
              filteredLeads: leads,
              selectedLeads: selectedScopedLeads,
            );
            final unassignedScopedLeads = _scopeLeadsFor(
              scope: assignScopeUnassignedOnly,
              numberTokens: const <String>{},
              filteredLeads: leads,
              selectedLeads: selectedScopedLeads,
            );
            final sourceOwnerCountByUid = <String, int>{};
            final sourceOwnerLabelByUid = <String, String>{};
            var unassignedOwnerCount = 0;
            for (final doc in scopeLeads) {
              final data = doc.data();
              final ownerUid = _assignedUidForLeadData(data);
              final ownerNameFromLead = _assignedNameForLeadData(data);
              if (ownerUid.isEmpty) {
                unassignedOwnerCount += 1;
                continue;
              }
              sourceOwnerCountByUid[ownerUid] =
                  (sourceOwnerCountByUid[ownerUid] ?? 0) + 1;
              if (ownerNameFromLead.isNotEmpty) {
                sourceOwnerLabelByUid[ownerUid] = ownerNameFromLead;
              } else {
                sourceOwnerLabelByUid[ownerUid] = _assigneeLabelByUid(
                  ownerUid,
                  fallback: 'Employee',
                );
              }
            }

            final ownerEntries = sourceOwnerCountByUid.entries.toList()
              ..sort((a, b) {
                final labelA = sourceOwnerLabelByUid[a.key] ?? 'Employee';
                final labelB = sourceOwnerLabelByUid[b.key] ?? 'Employee';
                return labelA.toLowerCase().compareTo(labelB.toLowerCase());
              });

            final sourceOwnerOptions = <MapEntry<String, String>>[
              MapEntry(
                allOwnersFilter,
                selectedAssignScope == assignScopeSelectedOnly
                    ? 'All selected (${scopeLeads.length})'
                    : selectedAssignScope == assignScopeUnassignedOnly
                        ? 'All unassigned (${scopeLeads.length})'
                        : selectedAssignScope == assignScopeBulkSearchFound
                            ? 'All bulk-search found (${scopeLeads.length})'
                            : selectedAssignScope == assignScopeNumberSearch
                                ? 'All matched (${scopeLeads.length})'
                                : 'All filtered (${scopeLeads.length})',
              ),
              ...ownerEntries.map(
                (entry) => MapEntry(
                  entry.key,
                  '${sourceOwnerLabelByUid[entry.key] ?? 'Employee'} (${entry.value})',
                ),
              ),
              if (unassignedOwnerCount > 0)
                MapEntry(
                  unassignedOwnersFilter,
                  'Unassigned ($unassignedOwnerCount)',
                ),
            ];

            if (!sourceOwnerOptions.any(
              (item) => item.key == selectedSourceOwner,
            )) {
              selectedSourceOwner =
                  selectedAssignScope == assignScopeUnassignedOnly
                      ? unassignedOwnersFilter
                      : allOwnersFilter;
            }

            final sourceScopedLeads = scopeLeads
                .where(
                  (doc) => _matchesSourceOwner(doc, selectedSourceOwner),
                )
                .toList();
            final assignCountLimit = _resolveAssignCountLimit(
              mode: selectedAssignCountMode,
              customRaw: assignCountCustomRaw,
              availableCount: sourceScopedLeads.length,
            );
            final invalidAssignCount =
                selectedAssignCountMode == assignCountCustom &&
                    sourceScopedLeads.isNotEmpty &&
                    assignCountLimit <= 0;
            final processingScopedLeads = sourceScopedLeads
                .take(assignCountLimit <= 0 ? 0 : assignCountLimit)
                .toList();
            final cappedOutCount =
                sourceScopedLeads.length - processingScopedLeads.length;
            final selectedAssignee = _resolveAssignee(selectedAssigneeUid);
            final selectedAssignees = filteredAssignees
                .where((item) => selectedAssigneeUids.contains(item.uid))
                .toList();
            final assignableScopedCount = multiAssigneeMode
                ? processingScopedLeads.length
                : processingScopedLeads.where((doc) {
                    final data = doc.data();
                    return _assignedUidForLeadData(data) !=
                            selectedAssignee.uid ||
                        _assignedNameForLeadData(data) != selectedAssignee.name;
                  }).length;
            final skippedScopedCount = multiAssigneeMode
                ? 0
                : processingScopedLeads.length - assignableScopedCount;
            final isNumberSearchScope =
                selectedAssignScope == assignScopeNumberSearch;
            final isUnassignedOnlyScope =
                selectedAssignScope == assignScopeUnassignedOnly;

            return AlertDialog(
              title: const Text('Bulk Assign Leads'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Filtered leads: ${leads.length} | Selected: ${selectedScopedLeads.length}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Current filtered leads ko admin ya employee kisi bhi assignee ko assign kar sakte hain.',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedAssignScope,
                      decoration: const InputDecoration(
                        labelText: 'Assign Scope',
                      ),
                      items: [
                        DropdownMenuItem<String>(
                          value: assignScopeAllFiltered,
                          child: Text('All filtered (${leads.length})'),
                        ),
                        DropdownMenuItem<String>(
                          value: assignScopeSelectedOnly,
                          child: Text(
                            'Selected only (${selectedScopedLeads.length})',
                          ),
                        ),
                        DropdownMenuItem<String>(
                          value: assignScopeUnassignedOnly,
                          child: Text(
                            'Unassigned only (${unassignedScopedLeads.length})',
                          ),
                        ),
                        if (_bulkSearchTokens.isNotEmpty)
                          DropdownMenuItem<String>(
                            value: assignScopeBulkSearchFound,
                            child: Text(
                              'Bulk search found (${bulkSearchFoundLeads.length})',
                            ),
                          ),
                        const DropdownMenuItem<String>(
                          value: assignScopeNumberSearch,
                          child: Text('Number search'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedAssignScope = value;
                          selectedSourceOwner =
                              value == assignScopeUnassignedOnly
                                  ? unassignedOwnersFilter
                                  : allOwnersFilter;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    if (isNumberSearchScope) ...[
                      TextField(
                        minLines: 2,
                        maxLines: 4,
                        onChanged: (value) {
                          setDialogState(() {
                            numberSearchRaw = value;
                            numberSearchTokens =
                                _parseLeadNumberSearchTokens(value);
                          });
                        },
                        decoration: const InputDecoration(
                          labelText: 'Phone / Lead ID Search List',
                          hintText:
                              'Numbers ya lead IDs comma/newline se paste karein',
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        numberSearchTokens.isEmpty
                            ? 'Number list empty hai.'
                            : 'Matched in filtered leads: ${scopeLeads.length}',
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    DropdownButtonFormField<String>(
                      initialValue: selectedAssignCountMode,
                      decoration: const InputDecoration(
                        labelText: 'Assign Quantity',
                      ),
                      items: const [
                        DropdownMenuItem<String>(
                          value: assignCountAll,
                          child: Text('All available'),
                        ),
                        DropdownMenuItem<String>(
                          value: '10',
                          child: Text('10 leads'),
                        ),
                        DropdownMenuItem<String>(
                          value: '20',
                          child: Text('20 leads'),
                        ),
                        DropdownMenuItem<String>(
                          value: '50',
                          child: Text('50 leads'),
                        ),
                        DropdownMenuItem<String>(
                          value: assignCountCustom,
                          child: Text('Custom count'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedAssignCountMode = value;
                        });
                      },
                    ),
                    if (selectedAssignCountMode == assignCountCustom) ...[
                      const SizedBox(height: 8),
                      TextField(
                        keyboardType: TextInputType.number,
                        onChanged: (value) {
                          setDialogState(() {
                            assignCountCustomRaw = value;
                          });
                        },
                        decoration: InputDecoration(
                          labelText: 'Custom lead count',
                          hintText: '10, 20, 50 ya koi bhi positive number',
                          errorText: invalidAssignCount
                              ? 'Valid count enter karein (1 ya usse bada).'
                              : null,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedSourceOwner,
                      decoration: const InputDecoration(
                        labelText: 'From Agent Data',
                      ),
                      items: sourceOwnerOptions
                          .map(
                            (option) => DropdownMenuItem<String>(
                              value: option.key,
                              child: Text(option.value),
                            ),
                          )
                          .toList(),
                      onChanged: isUnassignedOnlyScope
                          ? null
                          : (value) {
                              if (value == null) {
                                return;
                              }
                              setDialogState(() {
                                selectedSourceOwner = value;
                              });
                            },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRoleFilter,
                      decoration: const InputDecoration(
                        labelText: 'Assignee Role Filter',
                      ),
                      items: roleOptions
                          .map(
                            (role) => DropdownMenuItem<String>(
                              value: role.toLowerCase(),
                              child: Text(
                                role.toUpperCase() == 'ALL'
                                    ? 'ALL'
                                    : role.toUpperCase(),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          selectedRoleFilter = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: multiAssigneeMode,
                      title: const Text('Share to multiple employees'),
                      subtitle: const Text(
                        'ON par leads selected employees me round-robin split hongi.',
                        style: TextStyle(fontSize: 12),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          multiAssigneeMode = value;
                          if (!multiAssigneeMode) {
                            selectedAssigneeUids = <String>{
                              selectedAssigneeUid
                            };
                          } else {
                            selectedAssigneeUids = <String>{
                              selectedAssigneeUid
                            };
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    if (!multiAssigneeMode)
                      DropdownButtonFormField<String>(
                        initialValue: selectedAssigneeUid,
                        decoration:
                            const InputDecoration(labelText: 'Assign To'),
                        items: filteredAssignees
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item.uid,
                                child: Text('${item.name} (${item.role})'),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }
                          setDialogState(() {
                            selectedAssigneeUid = value;
                            selectedAssigneeUids = <String>{value};
                          });
                        },
                      )
                    else ...[
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDialog<Set<String>>(
                            context: context,
                            builder: (context) {
                              var temp = selectedAssigneeUids.toSet();
                              return StatefulBuilder(
                                builder: (context, setMultiState) {
                                  return AlertDialog(
                                    title: const Text('Select Employees'),
                                    content: SizedBox(
                                      width: 420,
                                      child: ListView(
                                        shrinkWrap: true,
                                        children:
                                            filteredAssignees.map((assignee) {
                                          final checked =
                                              temp.contains(assignee.uid);
                                          return CheckboxListTile(
                                            dense: true,
                                            value: checked,
                                            title: Text(
                                              '${assignee.name} (${assignee.role})',
                                            ),
                                            onChanged: (value) {
                                              setMultiState(() {
                                                if (value == true) {
                                                  temp.add(assignee.uid);
                                                } else {
                                                  temp.remove(assignee.uid);
                                                }
                                              });
                                            },
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () =>
                                            Navigator.pop(context, temp),
                                        child: const Text('Apply'),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          );
                          if (picked == null) {
                            return;
                          }
                          setDialogState(() {
                            selectedAssigneeUids = picked
                                .where(
                                  (uid) => filteredAssignees.any(
                                    (item) => item.uid == uid,
                                  ),
                                )
                                .toSet();
                            if (selectedAssigneeUids.isEmpty) {
                              selectedAssigneeUids = <String>{
                                filteredAssignees.first.uid,
                              };
                            }
                            selectedAssigneeUid = selectedAssigneeUids.first;
                          });
                        },
                        icon: const Icon(Icons.groups_rounded, size: 18),
                        label: Text(
                          'Select Employees (${selectedAssignees.length})',
                        ),
                      ),
                      if (selectedAssignees.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: selectedAssignees
                              .map(
                                (item) => Chip(
                                  label: Text(
                                    item.name,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                    ],
                    const SizedBox(height: 6),
                    SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: markImportantAfterAssignSelection,
                      title: const Text('Assign ke saath Important tag lagao'),
                      subtitle: const Text(
                        'ON hone par selected leads Important bucket me bhi aa jayengi.',
                        style: TextStyle(fontSize: 12),
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          markImportantAfterAssignSelection = value;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Source leads: ${sourceScopedLeads.length} | Processing: ${processingScopedLeads.length} | Assignable: $assignableScopedCount | Skip: $skippedScopedCount',
                      style: const TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (cappedOutCount > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Assign quantity ke hisaab se $cappedOutCount leads abhi include nahi hongi.',
                        style: const TextStyle(
                          color: Color(0xFFB45309),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  onPressed: (processingScopedLeads.isEmpty ||
                          invalidAssignCount ||
                          (isNumberSearchScope && numberSearchTokens.isEmpty) ||
                          (multiAssigneeMode && selectedAssignees.isEmpty))
                      ? null
                      : () {
                          Navigator.pop(context, {
                            'assignScope': selectedAssignScope,
                            'sourceOwner': selectedSourceOwner,
                            'assigneeUid': selectedAssigneeUid,
                            'assignMode':
                                multiAssigneeMode ? 'multi' : 'single',
                            'assigneeUids': selectedAssigneeUids.join(','),
                            'numberSearch': numberSearchRaw,
                            'assignCountMode': selectedAssignCountMode,
                            'assignCountCustom': assignCountCustomRaw,
                            'markImportantAfterAssign':
                                markImportantAfterAssignSelection
                                    ? 'true'
                                    : 'false',
                          });
                        },
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Assign'),
                ),
              ],
            );
          },
        );
      },
    );

    if (payload == null) {
      return;
    }

    final assignMode = _text(payload['assignMode'], fallback: 'single');
    final isMultiAssignMode = assignMode == 'multi';
    final parsedAssigneeUids = _text(payload['assigneeUids'])
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toSet()
        .toList();
    final primaryAssignee = _resolveAssignee(_text(payload['assigneeUid']));
    final targetAssignees = isMultiAssignMode
        ? parsedAssigneeUids
            .map(_resolveAssignee)
            .where((item) => item.uid.trim().isNotEmpty)
            .toList()
        : <CrmAssigneeOption>[primaryAssignee];
    if (targetAssignees.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Multiple share ke liye kam se kam 1 employee select karein.'),
        ),
      );
      return;
    }
    final selectedAssignScopeValue = _text(
      payload['assignScope'],
      fallback: assignScopeAllFiltered,
    );
    final numberSearchTokensFinal =
        _parseLeadNumberSearchTokens(_text(payload['numberSearch']));
    final markImportantAfterAssign =
        _text(payload['markImportantAfterAssign']).toLowerCase() == 'true';
    if (selectedAssignScopeValue == assignScopeNumberSearch &&
        numberSearchTokensFinal.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Assign Scope "Number search" ke liye number list do.'),
        ),
      );
      return;
    }
    final scopeLeads = _scopeLeadsFor(
      scope: selectedAssignScopeValue,
      numberTokens: numberSearchTokensFinal,
      filteredLeads: leads,
      selectedLeads: selectedScopedLeads,
    );
    if (scopeLeads.isEmpty) {
      final scopeLabel = selectedAssignScopeValue == assignScopeSelectedOnly
          ? 'Selected only'
          : selectedAssignScopeValue == assignScopeUnassignedOnly
              ? 'Unassigned only'
              : selectedAssignScopeValue == assignScopeBulkSearchFound
                  ? 'Bulk search found'
                  : selectedAssignScopeValue == assignScopeNumberSearch
                      ? 'Number search'
                      : 'All filtered';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$scopeLabel scope me assign karne ke liye leads nahi hain.',
          ),
        ),
      );
      return;
    }

    final sourceOwnerCountByUid = <String, int>{};
    final sourceOwnerLabelByUid = <String, String>{};
    var unassignedOwnerCount = 0;
    for (final doc in scopeLeads) {
      final data = doc.data();
      final ownerUid = _assignedUidForLeadData(data);
      final ownerNameFromLead = _assignedNameForLeadData(data);
      if (ownerUid.isEmpty) {
        unassignedOwnerCount += 1;
        continue;
      }
      sourceOwnerCountByUid[ownerUid] =
          (sourceOwnerCountByUid[ownerUid] ?? 0) + 1;
      if (ownerNameFromLead.isNotEmpty) {
        sourceOwnerLabelByUid[ownerUid] = ownerNameFromLead;
      } else {
        sourceOwnerLabelByUid[ownerUid] = _assigneeLabelByUid(
          ownerUid,
          fallback: 'Employee',
        );
      }
    }

    final ownerEntries = sourceOwnerCountByUid.entries.toList()
      ..sort((a, b) {
        final labelA = sourceOwnerLabelByUid[a.key] ?? 'Employee';
        final labelB = sourceOwnerLabelByUid[b.key] ?? 'Employee';
        return labelA.toLowerCase().compareTo(labelB.toLowerCase());
      });
    final sourceOwnerOptions = <MapEntry<String, String>>[
      MapEntry(
        allOwnersFilter,
        selectedAssignScopeValue == assignScopeSelectedOnly
            ? 'All selected (${scopeLeads.length})'
            : selectedAssignScopeValue == assignScopeUnassignedOnly
                ? 'All unassigned (${scopeLeads.length})'
                : selectedAssignScopeValue == assignScopeBulkSearchFound
                    ? 'All bulk-search found (${scopeLeads.length})'
                    : selectedAssignScopeValue == assignScopeNumberSearch
                        ? 'All matched (${scopeLeads.length})'
                        : 'All filtered (${scopeLeads.length})',
      ),
      ...ownerEntries.map(
        (entry) => MapEntry(
          entry.key,
          '${sourceOwnerLabelByUid[entry.key] ?? 'Employee'} (${entry.value})',
        ),
      ),
      if (unassignedOwnerCount > 0)
        MapEntry(unassignedOwnersFilter, 'Unassigned ($unassignedOwnerCount)'),
    ];
    final sourceOwnerLabelLookup = <String, String>{
      for (final item in sourceOwnerOptions) item.key: item.value,
    };

    final selectedSourceOwnerFilter = _text(
      payload['sourceOwner'],
      fallback: allOwnersFilter,
    );
    final sourceScopedLeads = scopeLeads
        .where((doc) => _matchesSourceOwner(doc, selectedSourceOwnerFilter))
        .toList();

    if (sourceScopedLeads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selected source agent ke leads nahi mile.'),
        ),
      );
      return;
    }

    final selectedAssignCountModeValue = _text(
      payload['assignCountMode'],
      fallback: assignCountAll,
    );
    final selectedAssignCountCustomRaw = _text(payload['assignCountCustom']);
    final assignCountLimit = _resolveAssignCountLimit(
      mode: selectedAssignCountModeValue,
      customRaw: selectedAssignCountCustomRaw,
      availableCount: sourceScopedLeads.length,
    );
    if (selectedAssignCountModeValue == assignCountCustom &&
        sourceScopedLeads.isNotEmpty &&
        assignCountLimit <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Custom count ke liye valid positive number enter karein.'),
        ),
      );
      return;
    }

    final processingScopedLeads = sourceScopedLeads
        .take(assignCountLimit <= 0 ? 0 : assignCountLimit)
        .toList();
    if (processingScopedLeads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Assign quantity ke hisaab se assign karne ke liye leads nahi mili.'),
        ),
      );
      return;
    }

    final leadIds = processingScopedLeads
        .where((doc) {
          if (isMultiAssignMode) {
            return true;
          }
          final data = doc.data();
          return _assignedUidForLeadData(data) != primaryAssignee.uid ||
              _assignedNameForLeadData(data) != primaryAssignee.name;
        })
        .map((doc) => doc.id)
        .toList();

    if (leadIds.isEmpty) {
      final sourceLabel = sourceOwnerLabelLookup[selectedSourceOwnerFilter] ??
          'selected source';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No assignable leads in $sourceLabel. Sab leads already ${primaryAssignee.name} ko assigned hain.',
          ),
        ),
      );
      return;
    }

    final leadIdSet = leadIds.toSet();
    final previousAssignmentByLeadId = <String, Map<String, String>>{};
    for (final doc in processingScopedLeads) {
      if (!leadIdSet.contains(doc.id)) {
        continue;
      }
      final data = doc.data();
      final previousUid = _assignedUidForLeadData(data);
      final previousName = _text(
        _assignedNameForLeadData(data),
        fallback: _assigneeLabelByUid(previousUid, fallback: previousUid),
      );
      previousAssignmentByLeadId[doc.id] = <String, String>{
        'uid': previousUid,
        'name': previousName,
      };
    }

    setState(() {
      _saving = true;
    });

    try {
      late final CrmBulkAssignResult result;
      if (!isMultiAssignMode) {
        result = await _runWithTimeout(
          actionName: 'Bulk assign',
          timeout: _estimateBulkAssignTimeout(leadIds.length),
          action: () => CallingCrmService.bulkReassignLeads(
            leadIds: leadIds,
            assignedTo: primaryAssignee.uid,
            assignedToName: primaryAssignee.name,
            previousAssignmentByLeadId: previousAssignmentByLeadId,
            obTypeContext: _obTypeFilter,
          ),
        );
      } else {
        final buckets = <String, List<String>>{
          for (final assignee in targetAssignees) assignee.uid: <String>[],
        };
        for (var i = 0; i < leadIds.length; i++) {
          final assignee = targetAssignees[i % targetAssignees.length];
          buckets[assignee.uid]!.add(leadIds[i]);
        }

        final summary = await _runWithTimeout(
          actionName: 'Bulk share assign',
          timeout: _estimateBulkAssignTimeout(leadIds.length),
          action: () async {
            var requestedCount = 0;
            var updatedCount = 0;
            for (final assignee in targetAssignees) {
              final assignedLeadIds = buckets[assignee.uid] ?? const <String>[];
              if (assignedLeadIds.isEmpty) {
                continue;
              }
              final partialPreviousAssignmentByLeadId =
                  <String, Map<String, String>>{
                for (final leadId in assignedLeadIds)
                  if (previousAssignmentByLeadId.containsKey(leadId))
                    leadId: previousAssignmentByLeadId[leadId]!,
              };
              final partial = await CallingCrmService.bulkReassignLeads(
                leadIds: assignedLeadIds,
                assignedTo: assignee.uid,
                assignedToName: assignee.name,
                previousAssignmentByLeadId: partialPreviousAssignmentByLeadId,
                obTypeContext: _obTypeFilter,
              );
              requestedCount += partial.requestedCount;
              updatedCount += partial.updatedCount;
            }
            return <String, int>{
              'requested': requestedCount,
              'updated': updatedCount,
            };
          },
        );

        result = CrmBulkAssignResult(
          requestedCount: summary['requested'] ?? leadIds.length,
          updatedCount: summary['updated'] ?? leadIds.length,
        );
      }

      var importantTagError = '';
      if (markImportantAfterAssign && leadIds.isNotEmpty) {
        try {
          await _runWithTimeout(
            actionName: 'Bulk important tag',
            timeout: _estimateBulkAssignTimeout(leadIds.length),
            action: () => CallingCrmService.bulkSetLeadImportantFlags(
              leadIds: leadIds,
              isImportant: true,
              tag: 'IMPORTANT_LEAD',
            ),
          );
        } catch (e) {
          importantTagError = e.toString().replaceFirst('Exception: ', '');
        }
      }

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${isMultiAssignMode ? 'Bulk share done: ${result.updatedCount}/${result.requestedCount} leads -> ${targetAssignees.length} employees' : 'Bulk assign done: ${result.updatedCount}/${result.requestedCount} leads -> ${primaryAssignee.name}'}'
            '${markImportantAfterAssign && importantTagError.isEmpty ? ' | Important tag applied' : ''}'
            '${importantTagError.isNotEmpty ? ' | Important tag failed: $importantTagError' : ''}',
          ),
        ),
      );
      if (selectedAssignScopeValue == assignScopeSelectedOnly) {
        _clearLeadSelection(leadIds: leadIds);
      }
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

  Future<void> _openBulkDeleteDialog({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  }) async {
    if (!_canManageAll || _saving) {
      return;
    }

    if (leads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bulk delete ke liye koi lead available nahi hai.'),
        ),
      );
      return;
    }

    final confirmController = TextEditingController();
    var confirmInput = '';

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final canDelete = confirmInput.trim().toUpperCase() == 'DELETE';
            return AlertDialog(
              title: const Text('Bulk Delete Leads'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aap ${leads.length} filtered leads permanently delete karne wale hain.',
                      style: const TextStyle(
                        color: Color(0xFF991B1B),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Fast delete mode me leads turant remove hongi. Call logs alag se cleanup kiye ja sakte hain.',
                      style: TextStyle(color: Color(0xFF475569)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmController,
                      onChanged: (value) {
                        setDialogState(() {
                          confirmInput = value;
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: 'Confirmation',
                        hintText: 'DELETE type karke confirm karein',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  onPressed:
                      canDelete ? () => Navigator.pop(context, true) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.delete_forever),
                  label: const Text('Delete Leads'),
                ),
              ],
            );
          },
        );
      },
    );

    confirmController.dispose();

    if (shouldDelete != true) {
      return;
    }

    final leadIds = leads.map((doc) => doc.id).toList();

    setState(() {
      _saving = true;
    });

    try {
      final result = await CallingCrmService.bulkDeleteLeads(
        leadIds: leadIds,
        deleteRelatedLogs: false,
      );

      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fast delete done: ${result.deletedLeadsCount}/${result.requestedCount} leads removed.',
          ),
        ),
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
          _saving = false;
        });
      }
    }
  }

  _DuplicateLeadCleanupPlan _buildDuplicateLeadCleanupPlan({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  }) {
    final bucketMap =
        <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};

    for (final doc in leads) {
      final data = doc.data();
      final phoneToken = _normalizedPhoneToken(_text(data['phone']));
      if (phoneToken.isEmpty) {
        continue;
      }
      final obType = _leadPrimaryObType(data);
      final bucketKey = '$phoneToken|$obType';
      bucketMap.putIfAbsent(bucketKey, () => []).add(doc);
    }

    final leadIdsToDelete = <String>[];
    var duplicateBuckets = 0;
    for (final docs in bucketMap.values) {
      if (docs.length <= 1) {
        continue;
      }
      duplicateBuckets += 1;
      docs.sort(
        (a, b) => _leadSortScoreForDoc(b).compareTo(_leadSortScoreForDoc(a)),
      );
      for (var i = 1; i < docs.length; i += 1) {
        leadIdsToDelete.add(docs[i].id);
      }
    }

    return _DuplicateLeadCleanupPlan(
      leadIdsToDelete: leadIdsToDelete,
      duplicateBuckets: duplicateBuckets,
    );
  }

  Future<void> _openDuplicateCleanupDialog({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  }) async {
    if (!_canManageAll || _saving) {
      return;
    }

    final cleanupPlan = _buildDuplicateLeadCleanupPlan(leads: leads);
    if (!cleanupPlan.hasDuplicates) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Duplicate numbers nahi mile.'),
        ),
      );
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Remove Duplicate Numbers'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${cleanupPlan.duplicateBuckets} duplicate number groups me '
                  '${cleanupPlan.leadIdsToDelete.length} extra leads milin.',
                  style: const TextStyle(
                    color: Color(0xFF92400E),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Har duplicate group me latest lead rakhi jayegi, baaki extra leads delete ho jayengi.',
                  style: TextStyle(color: Color(0xFF475569)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.cleaning_services_outlined),
              label: const Text('Remove Duplicates'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final result = await CallingCrmService.bulkDeleteLeads(
        leadIds: cleanupPlan.leadIdsToDelete,
        deleteRelatedLogs: false,
      );

      if (!mounted) {
        return;
      }
      _clearLeadSelection(leadIds: cleanupPlan.leadIdsToDelete);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Duplicate cleanup done: ${result.deletedLeadsCount}/${result.requestedCount} extra leads removed.',
          ),
        ),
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
          _saving = false;
        });
      }
    }
  }

  Color _priorityColor(String priorityRaw) {
    switch (priorityRaw.toUpperCase()) {
      case 'HIGH':
        return const Color(0xFFB91C1C);
      case 'LOW':
        return const Color(0xFF166534);
      default:
        return const Color(0xFFB45309);
    }
  }

  IconData _statusIcon(String statusRaw) {
    switch (statusRaw.toUpperCase()) {
      case 'NEW':
        return Icons.fiber_new_outlined;
      case 'IN_PROGRESS':
        return Icons.pending_actions_outlined;
      case 'CONNECTED':
        return Icons.call_outlined;
      case 'NO_ANSWER':
        return Icons.phone_missed_outlined;
      case 'CALL_NOT_CONNECTED':
        return Icons.phone_missed_outlined;
      case 'CALLBACK':
        return Icons.call_received_outlined;
      case 'FOLLOW_UP':
        return Icons.follow_the_signs_outlined;
      case 'INTERESTED':
        return Icons.thumb_up_alt_outlined;
      case 'NOT_INTERESTED':
        return Icons.thumb_down_alt_outlined;
      case 'CLOSED_WON':
        return Icons.check_circle_outline;
      case 'CLOSED_LOST':
        return Icons.cancel_outlined;
      default:
        return Icons.flag_outlined;
    }
  }

  String _greetingText() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'Good Morning';
    }
    if (hour < 17) {
      return 'Good Afternoon';
    }
    return 'Good Evening';
  }

  String _firstName(String value) {
    final clean = value.trim();
    if (clean.isEmpty) {
      return 'Customer';
    }
    final parts = clean.split(RegExp(r'\s+'));
    final first = parts.isEmpty ? clean : parts.first.trim();
    return first.isEmpty ? clean : first;
  }

  String _durationLabel(int seconds) {
    final safeSeconds = seconds < 0 ? 0 : seconds;
    final min = safeSeconds ~/ 60;
    final sec = safeSeconds % 60;
    if (min == 0) {
      return '${sec}s';
    }
    if (min < 60) {
      return '${min}m ${sec}s';
    }
    final hr = min ~/ 60;
    final remMin = min % 60;
    return '${hr}h ${remMin}m';
  }

  Widget _infoCard({
    required IconData icon,
    required String title,
    required String subtitle,
    Color color = const Color(0xFF1D4ED8),
  }) {
    final isMobileCompact = MediaQuery.sizeOf(context).width < 420;
    return Container(
      padding: EdgeInsets.all(isMobileCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isMobileCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiTile({
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
    bool compact = false,
  }) {
    return Container(
      padding: EdgeInsets.all(compact ? 9 : 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: compact ? 16 : 19),
          SizedBox(width: compact ? 6 : 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFDBEAFE),
                    fontSize: compact ? 10 : 11,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 15 : 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard({
    required int total,
    required int fresh,
    required int dueFollowUps,
    required int todayCalls,
    required int connected,
    required int interestedCount,
    required double conversionRate,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    return Container(
      padding: EdgeInsets.all(isCompact ? 12 : 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1D4ED8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(isCompact ? 16 : 20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F0F172A),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_greetingText()}, $_name',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: isCompact ? 16 : 20,
                      ),
                    ),
                    SizedBox(height: isCompact ? 2 : 4),
                    Text(
                      'Lead pipeline, call outcomes and follow-ups ek screen par.',
                      maxLines: isCompact ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFFDBEAFE),
                        fontSize: isCompact ? 12 : 14,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: isCompact ? 4 : 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: Text(
                  _role.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: isCompact ? 10 : 11,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isCompact ? 10 : 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final tileWidth = width > 1100
                  ? (width - 30) / 4
                  : width > 700
                      ? (width - 10) / 2
                      : isCompact
                          ? (width - 8) / 2
                          : width;

              return Wrap(
                spacing: isCompact ? 8 : 10,
                runSpacing: isCompact ? 8 : 10,
                children: [
                  SizedBox(
                    width: tileWidth,
                    child: _kpiTile(
                      label: 'Total Leads',
                      value: '$total',
                      icon: Icons.group_outlined,
                      accent: const Color(0xFFBFDBFE),
                      compact: isCompact,
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: _kpiTile(
                      label: 'New / Due Follow Up',
                      value: '$fresh / $dueFollowUps',
                      icon: Icons.pending_actions_outlined,
                      accent: const Color(0xFFFDE68A),
                      compact: isCompact,
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: _kpiTile(
                      label: 'Today Calls / Connected',
                      value: '$todayCalls / $connected',
                      icon: Icons.support_agent_outlined,
                      accent: const Color(0xFFA7F3D0),
                      compact: isCompact,
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: _kpiTile(
                      label: 'Interested / Conversion',
                      value:
                          '$interestedCount (${conversionRate.toStringAsFixed(1)}%)',
                      icon: Icons.workspace_premium_outlined,
                      accent: const Color(0xFFFBCFE8),
                      compact: isCompact,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _pipelineSection(Map<String, int> statusCounts) {
    final statuses = _statusFilters.where((item) => item != 'ALL').toList();
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final totalLeads = statusCounts.values.fold<int>(
      0,
      (sum, value) => sum + value,
    );

    return Container(
      padding: EdgeInsets.all(isCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pipeline Snapshot',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: isCompact ? 15 : 17,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                margin: EdgeInsets.only(right: isCompact ? 6 : 8),
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: isCompact ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Card View',
                  style: TextStyle(
                    color: const Color(0xFF334155),
                    fontWeight: FontWeight.w700,
                    fontSize: isCompact ? 11 : 12,
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: isCompact ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Total $totalLeads',
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w700,
                    fontSize: isCompact ? 11 : 12,
                  ),
                ),
              ),
              if (_statusFilter != 'ALL')
                TextButton(
                  onPressed: () {
                    setState(() {
                      _statusFilter = 'ALL';
                    });
                    if (_isEmployeeMobileOnDemandMode) {
                      _requestMobileLeadLoadForCurrentFilters(
                        forceRemoteSync: false,
                      );
                    }
                  },
                  child: const Text('Show All'),
                ),
            ],
          ),
          SizedBox(height: isCompact ? 8 : 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final tileWidth = width > 1200
                  ? (width - 36) / 4
                  : width > 700
                      ? (width - 24) / 3
                      : (width - 12) / 2;

              return Wrap(
                spacing: isCompact ? 8 : 12,
                runSpacing: isCompact ? 8 : 12,
                children: statuses.map((status) {
                  final color = _statusColor(status);
                  final selected = _statusFilter == status;
                  final count = statusCounts[status] ?? 0;

                  return InkWell(
                    onTap: () {
                      setState(() {
                        _statusFilter = status;
                      });
                      if (_isEmployeeMobileOnDemandMode) {
                        _requestMobileLeadLoadForCurrentFilters(
                          forceRemoteSync: false,
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(isCompact ? 12 : 14),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: tileWidth,
                      padding: EdgeInsets.all(isCompact ? 9 : 12),
                      decoration: BoxDecoration(
                        color: selected
                            ? color.withValues(alpha: 0.16)
                            : color.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(
                          isCompact ? 12 : 14,
                        ),
                        border: Border.all(
                          color: selected
                              ? color.withValues(alpha: 0.9)
                              : color.withValues(alpha: 0.28),
                          width: selected ? 1.3 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _statusIcon(status),
                            color: color,
                            size: isCompact ? 16 : 18,
                          ),
                          SizedBox(width: isCompact ? 6 : 8),
                          Expanded(
                            child: Text(
                              _displayStatus(status),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w700,
                                fontSize: isCompact ? 11 : 12,
                              ),
                            ),
                          ),
                          SizedBox(width: isCompact ? 4 : 6),
                          Text(
                            '$count',
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.w800,
                              fontSize: isCompact ? 15 : 18,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _todayWorkSummaryCard({
    required int todayCalls,
    required int todayConnected,
    required int todayNoAnswer,
    required int todayFollowUp,
    required int todayInterested,
    required int todayNotInterested,
    required int todayCallback,
    required int todayRemarks,
    required int todayTouchedLeads,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final summaryItems = <({
      String label,
      int value,
      Color color,
      IconData icon,
    })>[
      (
        label: 'Total Calls',
        value: todayCalls,
        color: const Color(0xFF1D4ED8),
        icon: Icons.call_outlined,
      ),
      (
        label: 'Connected',
        value: todayConnected,
        color: const Color(0xFF15803D),
        icon: Icons.support_agent_outlined,
      ),
      (
        label: 'No Answer',
        value: todayNoAnswer,
        color: const Color(0xFFB45309),
        icon: Icons.call_missed_outgoing_rounded,
      ),
      (
        label: 'Follow Up',
        value: todayFollowUp,
        color: const Color(0xFF2563EB),
        icon: Icons.event_repeat_outlined,
      ),
      (
        label: 'Interested',
        value: todayInterested,
        color: const Color(0xFF166534),
        icon: Icons.thumb_up_alt_outlined,
      ),
      (
        label: 'Not Interested',
        value: todayNotInterested,
        color: const Color(0xFFB91C1C),
        icon: Icons.thumb_down_alt_outlined,
      ),
      (
        label: 'Callback',
        value: todayCallback,
        color: const Color(0xFF0E7490),
        icon: Icons.call_received_rounded,
      ),
      (
        label: 'Remarks Added',
        value: todayRemarks,
        color: const Color(0xFF7C3AED),
        icon: Icons.note_alt_outlined,
      ),
      (
        label: 'Leads Worked',
        value: todayTouchedLeads,
        color: const Color(0xFF334155),
        icon: Icons.groups_2_outlined,
      ),
    ];

    return Container(
      padding: EdgeInsets.all(isCompact ? 10 : 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 14 : 16),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Today Work Summary',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 14 : 16,
              color: const Color(0xFF0F172A),
            ),
          ),
          SizedBox(height: isCompact ? 8 : 10),
          Wrap(
            spacing: isCompact ? 7 : 9,
            runSpacing: isCompact ? 7 : 9,
            children: summaryItems.map((item) {
              return Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 8 : 10,
                  vertical: isCompact ? 6 : 7,
                ),
                decoration: BoxDecoration(
                  color: item.color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: item.color.withValues(alpha: 0.24)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(item.icon,
                        size: isCompact ? 13 : 14, color: item.color),
                    SizedBox(width: isCompact ? 5 : 6),
                    Text(
                      '${item.label}: ${item.value}',
                      style: TextStyle(
                        color: item.color,
                        fontWeight: FontWeight.w700,
                        fontSize: isCompact ? 10 : 11,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  _LeadFinderComputedData _computeLeadFinderData({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leadDocs,
    required bool showExtraObFilters,
    required bool showPreObExtraFilters,
  }) {
    var preObCount = 0;
    var preObZeptoCount = 0;
    var postObCount = 0;
    var trackerCount = 0;
    var unassignedLeadsCount = 0;
    var importantLeadsCount = 0;
    var preObAssignedCount = 0;
    var preObUnassignedCount = 0;
    var postObAssignedCount = 0;
    var postObUnassignedCount = 0;
    final onboardingDateSet = <String>{};
    final firstOrderDateSet = <String>{};
    final creatorSet = <String>{};
    final lifecycleStatusSet = <String>{};
    final g200OrderDateSet = <String>{};
    final lifetimeOrdersSet = <String>{};
    final preObIdSet = <String>{};
    final preObLeadExpireDateSet = <String>{};
    final preObNameSet = <String>{};
    final preObCitySet = <String>{};
    final preObStoreSet = <String>{};
    final preObCallingPrioritySet = <String>{};
    final preObUpfrontAmountSet = <String>{};
    final preObHealthyStoreSet = <String>{};
    final preObPanDetailsSet = <String>{};
    final preObChatClosedSet = <String>{};
    final preObReadSet = <String>{};
    final preObNtrestedSet = <String>{};
    final preObNotIntrestedSet = <String>{};
    final preObObDoneSet = <String>{};

    void addFilterOption(Set<String> target, String value) {
      target.add(value.trim());
    }

    for (final doc in leadDocs) {
      final data = doc.data();
      if (_assignedUidForLeadDoc(doc).isEmpty) {
        unassignedLeadsCount += 1;
      }
      if (_isImportantLead(data)) {
        importantLeadsCount += 1;
      }
      Map<String, dynamic>? normalizedData;
      Map<String, dynamic> ensureNormalizedData() =>
          normalizedData ??= _normalizedLeadDataForDoc(doc);
      String normalizedValue(String key) =>
          _valueFromNormalized(ensureNormalizedData(), key);
      final primaryObType = _detectObTypeForDoc(doc);
      final hasPreOb = primaryObType == 'PRE_OB';
      final hasPreObZepto = primaryObType == 'PRE_OB_ZEPTO';
      final hasPostOb = primaryObType == 'POST_OB';
      final hasFodTracker = primaryObType == 'FOD_TRACKER';
      if (hasPreOb) {
        preObCount += 1;
        final preAssigned = _assignedUidForLeadDoc(
          doc,
          obTypeContext: 'PRE_OB',
        );
        if (preAssigned.isNotEmpty) {
          preObAssignedCount += 1;
        } else {
          preObUnassignedCount += 1;
        }
        if (showPreObExtraFilters) {
          addFilterOption(preObIdSet, normalizedValue('id'));
          addFilterOption(
            preObLeadExpireDateSet,
            normalizedValue('lead_expire_date'),
          );
          var preObName = normalizedValue('name');
          if (preObName.isEmpty) {
            preObName = _text(data['customerName']);
          }
          addFilterOption(preObNameSet, preObName);
          addFilterOption(preObCitySet, normalizedValue('city_name'));
          addFilterOption(preObStoreSet, normalizedValue('store_selected'));
          addFilterOption(
            preObCallingPrioritySet,
            normalizedValue('calling_priority'),
          );
          addFilterOption(
            preObUpfrontAmountSet,
            normalizedValue('upfront_amount'),
          );
          addFilterOption(
            preObHealthyStoreSet,
            normalizedValue('healthy_store'),
          );
          addFilterOption(
            preObPanDetailsSet,
            normalizedValue('pan_details_belong_to_someone_else'),
          );
          addFilterOption(
            preObChatClosedSet,
            normalizedValue('chat_closed'),
          );
          addFilterOption(preObReadSet, normalizedValue('read'));
          addFilterOption(
            preObNtrestedSet,
            normalizedValue('ntrested'),
          );
          addFilterOption(
            preObNotIntrestedSet,
            normalizedValue('not_intrested'),
          );
          addFilterOption(preObObDoneSet, normalizedValue('ob_done'));
        }
      }
      if (hasPostOb) {
        postObCount += 1;
        final postAssigned = _assignedUidForLeadDoc(
          doc,
          obTypeContext: 'POST_OB',
        );
        if (postAssigned.isNotEmpty) {
          postObAssignedCount += 1;
        } else {
          postObUnassignedCount += 1;
        }
      }
      if (hasPreObZepto) {
        preObZeptoCount += 1;
      }
      if (hasFodTracker) {
        trackerCount += 1;
      }
      if (showExtraObFilters) {
        addFilterOption(onboardingDateSet, normalizedValue('onboarding_date'));
        addFilterOption(
          firstOrderDateSet,
          normalizedValue('first_order_date'),
        );
        addFilterOption(
          g200OrderDateSet,
          normalizedValue('g_200_order_date'),
        );
        addFilterOption(
          lifetimeOrdersSet,
          normalizedValue('lifetime_orders'),
        );

        var creator = normalizedValue('creator');
        if (creator.isEmpty) {
          creator = normalizedValue('created_by');
        }
        if (creator.isEmpty) {
          creator = normalizedValue('createdby');
        }
        addFilterOption(creatorSet, creator);
        addFilterOption(
          lifecycleStatusSet,
          _lifecycleStatusFromNormalized(ensureNormalizedData()),
        );
      }
    }

    return _LeadFinderComputedData(
      preObCount: preObCount,
      preObZeptoCount: preObZeptoCount,
      postObCount: postObCount,
      trackerCount: trackerCount,
      unassignedLeadsCount: unassignedLeadsCount,
      importantLeadsCount: importantLeadsCount,
      preObAssignedCount: preObAssignedCount,
      preObUnassignedCount: preObUnassignedCount,
      postObAssignedCount: postObAssignedCount,
      postObUnassignedCount: postObUnassignedCount,
      onboardingDateOptions: showExtraObFilters
          ? _sortedFilterOptions(onboardingDateSet)
          : const <String>[],
      firstOrderDateOptions: showExtraObFilters
          ? _sortedFilterOptions(firstOrderDateSet)
          : const <String>[],
      creatorOptions: showExtraObFilters
          ? _sortedFilterOptions(creatorSet)
          : const <String>[],
      lifecycleOptions: showExtraObFilters
          ? _sortedFilterOptions(lifecycleStatusSet)
          : const <String>[],
      g200OrderDateOptions: showExtraObFilters
          ? _sortedFilterOptions(g200OrderDateSet)
          : const <String>[],
      lifetimeOrdersOptions: showExtraObFilters
          ? _sortedFilterOptions(lifetimeOrdersSet)
          : const <String>[],
      preObIdOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObIdSet)
          : const <String>[],
      preObLeadExpireDateOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObLeadExpireDateSet)
          : const <String>[],
      preObNameOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObNameSet)
          : const <String>[],
      preObCityOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObCitySet)
          : const <String>[],
      preObStoreOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObStoreSet)
          : const <String>[],
      preObCallingPriorityOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObCallingPrioritySet)
          : const <String>[],
      preObUpfrontAmountOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObUpfrontAmountSet)
          : const <String>[],
      preObHealthyStoreOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObHealthyStoreSet)
          : const <String>[],
      preObPanDetailsOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObPanDetailsSet)
          : const <String>[],
      preObChatClosedOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObChatClosedSet)
          : const <String>[],
      preObReadOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObReadSet)
          : const <String>[],
      preObNtrestedOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObNtrestedSet)
          : const <String>[],
      preObNotIntrestedOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObNotIntrestedSet)
          : const <String>[],
      preObObDoneOptions: showPreObExtraFilters
          ? _sortedFilterOptions(preObObDoneSet)
          : const <String>[],
    );
  }

  _LeadFinderComputedData _leadFinderDataFor({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leadDocs,
    required bool showExtraObFilters,
    required bool showPreObExtraFilters,
    QuerySnapshot<Map<String, dynamic>>? sourceSnapshot,
  }) {
    final canUseFinderCache = _isWebLeadCacheEnabled(leadDocs.length);
    final cacheKey =
        '${_docsListCacheKey(leadDocs)}|${showExtraObFilters ? 1 : 0}|${showPreObExtraFilters ? 1 : 0}';
    final canReuseComputed = canUseFinderCache &&
        _leadFinderComputedCacheKey == cacheKey &&
        ((sourceSnapshot != null &&
                identical(_leadFinderComputedCacheSnapshot, sourceSnapshot)) ||
            (sourceSnapshot == null &&
                _leadFinderComputedCacheSnapshot == null));
    if (canReuseComputed) {
      return _leadFinderComputedCache;
    }
    if (!canUseFinderCache && (_leadFinderComputedCacheKey.isNotEmpty)) {
      _leadFinderComputedCacheKey = '';
      _leadFinderComputedCacheSnapshot = null;
      _leadFinderComputedCache = const _LeadFinderComputedData();
    }

    final computed = _computeLeadFinderData(
      leadDocs: leadDocs,
      showExtraObFilters: showExtraObFilters,
      showPreObExtraFilters: showPreObExtraFilters,
    );
    if (canUseFinderCache) {
      _leadFinderComputedCacheSnapshot = sourceSnapshot;
      _leadFinderComputedCacheKey = cacheKey;
      _leadFinderComputedCache = computed;
    }
    return computed;
  }

  List<_CrmDataOwnerFilterOption> _sharedOwnerOptionsForDocs(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
      {Object? sourceSnapshotKey}) {
    final snapshotIdentity = sourceSnapshotKey == null
        ? ''
        : '${identityHashCode(sourceSnapshotKey)}';
    final visibleOwnerIds = _visibleSharedDataOwnerIds().toList()..sort();
    final assigneeIds = _assignees.map((item) => item.uid).toList()..sort();
    final cacheKey =
        '${_docsListCacheKey(docs)}|$snapshotIdentity|${_canManageAll ? 1 : 0}|$_uid|${visibleOwnerIds.join(",")}|${assigneeIds.join(",")}';
    if (_sharedOwnerOptionsCacheKey == cacheKey) {
      return _sharedOwnerOptionsCache;
    }
    final options = _buildSharedDataOwnerOptions(docs);
    _sharedOwnerOptionsCacheKey = cacheKey;
    _sharedOwnerOptionsCache = options;
    return options;
  }

  _LeadSummarySnapshot _leadSummaryForDocs(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
      {Object? sourceSnapshotKey}) {
    final canUseSummaryCache = _isWebLeadCacheEnabled(docs.length);
    final now = DateTime.now();
    final minuteBucket = now.millisecondsSinceEpoch ~/ 60000;
    final snapshotIdentity = sourceSnapshotKey == null
        ? ''
        : '${identityHashCode(sourceSnapshotKey)}';
    final cacheKey =
        '${_docsListCacheKey(docs)}|$snapshotIdentity|$minuteBucket';
    if (canUseSummaryCache && _leadSummaryCacheKey == cacheKey) {
      return _leadSummaryCache;
    }
    if (!canUseSummaryCache && (_leadSummaryCacheKey.isNotEmpty)) {
      _leadSummaryCacheKey = '';
      _leadSummaryCache = const _LeadSummarySnapshot();
    }

    var fresh = 0;
    var dueFollowUps = 0;
    var connected = 0;
    var interestedCount = 0;
    final statusCounts = <String, int>{};

    for (final status in _statusFilters) {
      if (status != 'ALL') {
        statusCounts[status] = 0;
      }
    }

    for (final doc in docs) {
      final data = doc.data();
      final status = _normalizedStatus(
        _text(data['status'], fallback: 'NEW'),
      );
      statusCounts[status] = (statusCounts[status] ?? 0) + 1;

      if (status == 'NEW') {
        fresh += 1;
      }
      if (status == 'CONNECTED') {
        connected += 1;
      }
      if (status == 'INTERESTED' || status == 'CLOSED_WON') {
        interestedCount += 1;
      }

      final follow = _toDate(data['nextFollowUpAt']);
      if (follow != null &&
          !follow.isAfter(now) &&
          status != 'INTERESTED' &&
          status != 'NOT_INTERESTED' &&
          status != 'CLOSED_WON' &&
          status != 'CLOSED_LOST') {
        dueFollowUps += 1;
      }
    }

    final summary = _LeadSummarySnapshot(
      statusCounts: statusCounts,
      fresh: fresh,
      dueFollowUps: dueFollowUps,
      connected: connected,
      interestedCount: interestedCount,
    );
    if (canUseSummaryCache) {
      _leadSummaryCacheKey = cacheKey;
      _leadSummaryCache = summary;
    }
    return summary;
  }

  String _normalizePostObRemarkLabel(String raw) {
    final clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) {
      return 'NO_REMARK';
    }
    return clean.toUpperCase();
  }

  String _latestPostObRemarkForLead({
    required QueryDocumentSnapshot<Map<String, dynamic>> leadDoc,
    required Map<String, List<Map<String, dynamic>>> remarkSequencesByLead,
  }) {
    final sequence =
        remarkSequencesByLead[leadDoc.id] ?? const <Map<String, dynamic>>[];
    if (sequence.isNotEmpty) {
      final latestNotes = _text(sequence.first['notes']);
      if (latestNotes.isNotEmpty) {
        return latestNotes;
      }
    }
    final data = leadDoc.data();
    return _text(
      data['lastCallNotes'],
      fallback: _text(data['notes']),
    );
  }

  Map<String, dynamic> _leadStageSummaryForSearch({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> leadDocs,
    required String searchText,
  }) {
    final query = searchText.trim().toLowerCase();
    if (query.isEmpty) {
      return const <String, dynamic>{
        'count': 0,
        'pre': 0,
        'post': 0,
        'tracker': 0,
        'latestLead': null,
        'latestStatus': 'ALL',
      };
    }

    var count = 0;
    var pre = 0;
    var post = 0;
    var tracker = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? latestLead;
    var latestScore = -1;
    var latestStatus = 'ALL';

    for (final doc in leadDocs) {
      final haystack = _searchHaystackForDoc(doc);
      if (!haystack.contains(query)) {
        continue;
      }

      count += 1;
      final obType = _detectObTypeForDoc(doc);
      if (obType == 'PRE_OB') {
        pre += 1;
      } else if (obType == 'POST_OB') {
        post += 1;
      } else if (obType == 'FOD_TRACKER') {
        tracker += 1;
      }

      final score = _leadSortScoreForDoc(doc);
      if (score > latestScore) {
        latestScore = score;
        latestLead = doc;
        latestStatus = _normalizedStatus(
          _text(doc.data()['status'], fallback: 'NEW'),
        );
      }
    }

    return <String, dynamic>{
      'count': count,
      'pre': pre,
      'post': post,
      'tracker': tracker,
      'latestLead': latestLead,
      'latestStatus': latestStatus,
    };
  }

  Widget _leadFinderSection(
    Map<String, int> statusCounts,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leadDocs, {
    List<_CrmDataOwnerFilterOption> sharedDataOwnerOptions =
        const <_CrmDataOwnerFilterOption>[],
    String selectedSharedDataOwnerUid = '',
    QuerySnapshot<Map<String, dynamic>>? sourceSnapshot,
  }) {
    final rawShowExtraObFilters = _shouldShowObExtraFilters();
    final rawShowPreObExtraFilters = _shouldShowPreObExtraFilters();
    final disableHeavyExtraFilters =
        _isNativeMobilePlatform && leadDocs.length > 900;
    final showExtraObFilters =
        rawShowExtraObFilters && !disableHeavyExtraFilters;
    final showPreObExtraFilters = rawShowPreObExtraFilters;
    final useDeferredCountsOnly = _isEmployeeMobileOnDemandMode ||
        _shouldUseMobileDeferredCounts ||
        (kIsWeb && _webLazyLoadEnabled);
    final effectiveStatusCounts = useDeferredCountsOnly
        ? <String, int>{
            for (final status in _statusFilters)
              if (status != 'ALL') status: _webStatusCounts[status] ?? 0,
          }
        : statusCounts;
    var totalLeads = useDeferredCountsOnly
        ? _webTotalLeadCount
        : effectiveStatusCounts.values.fold<int>(
            0,
            (sum, value) => sum + value,
          );
    final finderData = useDeferredCountsOnly
        ? _webDeferredFinderData
        : _leadFinderDataFor(
            leadDocs: leadDocs,
            showExtraObFilters: showExtraObFilters,
            showPreObExtraFilters: showPreObExtraFilters,
            sourceSnapshot: sourceSnapshot,
          );
    var preObCount = finderData.preObCount;
    var preObZeptoCount = finderData.preObZeptoCount;
    var postObCount = finderData.postObCount;
    var trackerCount = finderData.trackerCount;
    var unassignedLeadsCount = finderData.unassignedLeadsCount;
    var importantLeadsCount = finderData.importantLeadsCount;
    var assignedLeadsCount = math.max(0, totalLeads - unassignedLeadsCount);
    var preObAssignedCount = finderData.preObAssignedCount;
    var postObAssignedCount = finderData.postObAssignedCount;
    var preObUnassignedCount = finderData.preObUnassignedCount;
    var postObUnassignedCount = finderData.postObUnassignedCount;
    if (useDeferredCountsOnly) {
      preObCount = _webObTypeCounts['PRE_OB'] ?? 0;
      preObZeptoCount = _webObTypeCounts['PRE_OB_ZEPTO'] ?? 0;
      postObCount = _webObTypeCounts['POST_OB'] ?? 0;
      trackerCount = _webObTypeCounts['FOD_TRACKER'] ?? 0;
      unassignedLeadsCount = _webAssignmentCounts['UNASSIGNED'] ?? 0;
      importantLeadsCount = _webAssignmentCounts['IMPORTANT'] ?? 0;
      assignedLeadsCount = _webAssignmentCounts['ASSIGNED'] ??
          math.max(0, totalLeads - unassignedLeadsCount);
      preObAssignedCount = _webAssignmentCounts['PRE_OB_ASSIGNED'] ?? 0;
      postObAssignedCount = _webAssignmentCounts['POST_OB_ASSIGNED'] ?? 0;
      preObUnassignedCount = _webAssignmentCounts['PRE_OB_UNASSIGNED'] ?? 0;
      postObUnassignedCount = _webAssignmentCounts['POST_OB_UNASSIGNED'] ?? 0;
      if (totalLeads <= 0) {
        totalLeads = effectiveStatusCounts.values.fold<int>(
          0,
          (sum, value) => sum + value,
        );
      }
    }
    final onboardingDateOptions = finderData.onboardingDateOptions;
    final firstOrderDateOptions = finderData.firstOrderDateOptions;
    final creatorOptions = finderData.creatorOptions;
    final lifecycleOptions = finderData.lifecycleOptions;
    final g200OrderDateOptions = finderData.g200OrderDateOptions;
    final lifetimeOrdersOptions = finderData.lifetimeOrdersOptions;
    final preObIdOptions = finderData.preObIdOptions;
    final preObLeadExpireDateOptions = finderData.preObLeadExpireDateOptions;
    final preObNameOptions = finderData.preObNameOptions;
    final preObCityOptions = finderData.preObCityOptions;
    final preObStoreOptions = finderData.preObStoreOptions;
    final preObCallingPriorityOptions = finderData.preObCallingPriorityOptions;
    final preObUpfrontAmountOptions = finderData.preObUpfrontAmountOptions;
    final preObHealthyStoreOptions = finderData.preObHealthyStoreOptions;
    final preObPanDetailsOptions = finderData.preObPanDetailsOptions;
    final preObChatClosedOptions = finderData.preObChatClosedOptions;
    final preObReadOptions = finderData.preObReadOptions;
    final preObNtrestedOptions = finderData.preObNtrestedOptions;
    final preObNotIntrestedOptions = finderData.preObNotIntrestedOptions;
    final preObObDoneOptions = finderData.preObObDoneOptions;
    final projectFilter = _normalizedCrmProjectFilter(_crmProjectFilter);
    final selectedProjectConfig = _crmProjectById(projectFilter);
    final projectTypeGuard =
        selectedProjectConfig?.projectType ?? projectFilter;
    final allowedObFilters = _obTypeFilters.where((type) {
      if (projectTypeGuard == 'BLINKIT' && type == 'PRE_OB_ZEPTO') {
        return false;
      }
      if (projectTypeGuard == 'ZEPTO' &&
          type != 'ALL' &&
          type != 'PRE_OB_ZEPTO') {
        return false;
      }
      return _obTypeMatchesFilterValue(
        actualObType: type,
        filterObType: _obAccessType,
        includePreObFamily: true,
      );
    }).toList();
    final visibleAssignmentFilters = _visibleAssignmentCategoryFilters();
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final searchInputRaw = _searchController.text.trim();
    final appliedSearchRaw = _searchQuery.trim();
    final hasAnySearch =
        searchInputRaw.isNotEmpty || appliedSearchRaw.isNotEmpty;
    final suppressDefaultChipSelection =
        _isEmployeeMobileOnDemandMode && !_mobileLeadQueryArmed;
    final preObFilterWidth = isCompact ? 168.0 : 210.0;
    final searchStageSummary = appliedSearchRaw.isNotEmpty
        ? _leadStageSummaryForSearch(
            leadDocs: leadDocs,
            searchText: appliedSearchRaw,
          )
        : null;

    List<Widget> buildStatusFilterChips() {
      return _statusFilters.map((status) {
        final isAll = status == 'ALL';
        final selected =
            !suppressDefaultChipSelection && _statusFilter == status;
        final count = isAll ? totalLeads : (effectiveStatusCounts[status] ?? 0);
        final color = isAll ? const Color(0xFF334155) : _statusColor(status);
        return FilterChip(
          selected: selected,
          onSelected: (_) {
            setState(() {
              _statusFilter = status;
              _assignmentCategoryFilter = 'ALL';
              _obTypeFilter = _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
              _postObRemarkFilter = 'ALL';
              _activeProjectChipId = '';
              _excelPage = 0;
              _cardPage = 0;
            });
            if (kIsWeb && _webLazyLoadEnabled) {
              _requestWebLeadLoad(resetLimit: true);
            }
            if (_isEmployeeMobileOnDemandMode) {
              _requestMobileLeadLoadForCurrentFilters(forceRemoteSync: false);
            }
          },
          label: Text('${_displayStatus(status)} ($count)'),
          side: BorderSide(
            color: selected
                ? color.withValues(alpha: 0.8)
                : const Color(0xFFCBD5E1),
          ),
          selectedColor: color.withValues(alpha: 0.14),
          labelStyle: TextStyle(
            color: selected ? color : const Color(0xFF475569),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            fontSize: isCompact ? 12 : 13,
          ),
          showCheckmark: false,
          visualDensity: isCompact ? VisualDensity.compact : null,
          materialTapTargetSize: isCompact
              ? MaterialTapTargetSize.shrinkWrap
              : MaterialTapTargetSize.padded,
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 8 : 10,
            vertical: isCompact ? 2 : 4,
          ),
          labelPadding: EdgeInsets.symmetric(horizontal: isCompact ? 2 : 4),
        );
      }).toList();
    }

    List<Widget> buildObTypeFilterChips() {
      return allowedObFilters.map((type) {
        final selected = !suppressDefaultChipSelection && _obTypeFilter == type;
        final count = type == 'ALL'
            ? totalLeads
            : type == 'PRE_OB'
                ? preObCount
                : type == 'PRE_OB_ZEPTO'
                    ? preObZeptoCount
                    : type == 'POST_OB'
                        ? postObCount
                        : trackerCount;
        final color = type == 'PRE_OB'
            ? const Color(0xFF7C3AED)
            : type == 'PRE_OB_ZEPTO'
                ? const Color(0xFF0F766E)
                : type == 'POST_OB'
                    ? const Color(0xFF0E7490)
                    : type == 'FOD_TRACKER'
                        ? const Color(0xFFB45309)
                        : const Color(0xFF334155);
        return FilterChip(
          selected: selected,
          onSelected: (_) {
            setState(() {
              _obTypeFilter = type;
              _statusFilter = 'ALL';
              _assignmentCategoryFilter = 'ALL';
              _postObRemarkFilter = 'ALL';
              _activeProjectChipId = '';
              _excelPage = 0;
              _cardPage = 0;
            });
            if (kIsWeb && _webLazyLoadEnabled) {
              _requestWebLeadLoad(resetLimit: true);
            }
            if (_isEmployeeMobileOnDemandMode) {
              _requestMobileLeadLoadForCurrentFilters(forceRemoteSync: false);
            }
          },
          label: Text('${type.replaceAll('_', ' ')} ($count)'),
          side: BorderSide(
            color: selected
                ? color.withValues(alpha: 0.8)
                : const Color(0xFFCBD5E1),
          ),
          selectedColor: color.withValues(alpha: 0.14),
          labelStyle: TextStyle(
            color: selected ? color : const Color(0xFF475569),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            fontSize: isCompact ? 12 : 13,
          ),
          showCheckmark: false,
          visualDensity: isCompact ? VisualDensity.compact : null,
          materialTapTargetSize: isCompact
              ? MaterialTapTargetSize.shrinkWrap
              : MaterialTapTargetSize.padded,
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 8 : 10,
            vertical: isCompact ? 2 : 4,
          ),
          labelPadding: EdgeInsets.symmetric(horizontal: isCompact ? 2 : 4),
        );
      }).toList();
    }

    Widget buildFilterStrip(List<Widget> chips) {
      if (!isCompact) {
        return Wrap(spacing: 8, runSpacing: 8, children: chips);
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: chips
              .map(
                (chip) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: chip,
                ),
              )
              .toList(),
        ),
      );
    }

    final configuredProjectChipWidgets = _buildConfiguredProjectChipWidgets(
      suppressDefaultSelection: suppressDefaultChipSelection,
      useDeferredCounts: useDeferredCountsOnly,
      leadDocs: leadDocs,
    );

    return Container(
      padding: EdgeInsets.all(isCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lead Finder',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 15 : 17,
              color: Color(0xFF0F172A),
            ),
          ),
          SizedBox(height: isCompact ? 2 : 4),
          Text(
            _canManageAll
                ? 'Search by name/phone/lead id/company. Admin ke liye bulk search bhi available hai.'
                : 'Search by name, phone, company ya status. Search button par click karne par filter apply hoga.',
            maxLines: isCompact ? 2 : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: isCompact ? 12 : 14,
            ),
          ),
          if (_obAccessType != 'ALL') ...[
            SizedBox(height: isCompact ? 4 : 6),
            Text(
              'OB access: ${_obAccessType.replaceAll('_', ' ')}',
              style: TextStyle(
                color: Color(0xFF1D4ED8),
                fontWeight: FontWeight.w700,
                fontSize: isCompact ? 12 : 13,
              ),
            ),
          ],
          SizedBox(height: isCompact ? 8 : 10),
          if (isCompact) ...[
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _applySearchFromInput(),
              onChanged: (_) {
                if (!mounted) {
                  return;
                }
                setState(() {});
              },
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                prefixIcon: const Icon(Icons.search, size: 22),
                hintText: 'Search name, phone, lead id, company, status',
                filled: true,
                fillColor: const Color(0xFFF8FAFF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _applySearchFromInput,
                    icon: const Icon(Icons.search_rounded, size: 18),
                    label: const Text('Search'),
                  ),
                ),
                if (hasAnySearch) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _clearSearchInputAndResults,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Clear'),
                    ),
                  ),
                ],
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _applySearchFromInput(),
                    onChanged: (_) {
                      if (!mounted) {
                        return;
                      }
                      setState(() {});
                    },
                    decoration: InputDecoration(
                      isDense: false,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                      prefixIcon: const Icon(Icons.search, size: 24),
                      hintText: 'Search name, phone, lead id, company, status',
                      filled: true,
                      fillColor: const Color(0xFFF8FAFF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _saving ? null : _applySearchFromInput,
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Search'),
                ),
                if (hasAnySearch) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _clearSearchInputAndResults,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Clear'),
                  ),
                ],
              ],
            ),
          ],
          if (appliedSearchRaw.isNotEmpty) ...[
            SizedBox(height: isCompact ? 6 : 8),
            Text(
              'Applied search: $appliedSearchRaw',
              style: TextStyle(
                color: const Color(0xFF1E3A8A),
                fontWeight: FontWeight.w700,
                fontSize: isCompact ? 11 : 12,
              ),
            ),
            if (searchStageSummary != null &&
                _intValue(searchStageSummary['count']) > 0) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Search match: ${_intValue(searchStageSummary['count'])}',
                      style: TextStyle(
                        color: const Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w800,
                        fontSize: isCompact ? 11 : 12,
                      ),
                    ),
                    Text(
                      'PRE OB: ${_intValue(searchStageSummary['pre'])}',
                      style: TextStyle(
                        color: const Color(0xFF6D28D9),
                        fontWeight: FontWeight.w700,
                        fontSize: isCompact ? 11 : 12,
                      ),
                    ),
                    Text(
                      'POST OB: ${_intValue(searchStageSummary['post'])}',
                      style: TextStyle(
                        color: const Color(0xFF0E7490),
                        fontWeight: FontWeight.w700,
                        fontSize: isCompact ? 11 : 12,
                      ),
                    ),
                    Text(
                      'FOD: ${_intValue(searchStageSummary['tracker'])}',
                      style: TextStyle(
                        color: const Color(0xFFB45309),
                        fontWeight: FontWeight.w700,
                        fontSize: isCompact ? 11 : 12,
                      ),
                    ),
                    Text(
                      'Current Status: ${_displayStatus(_text(searchStageSummary['latestStatus'], fallback: 'ALL'))}',
                      style: TextStyle(
                        color: const Color(0xFF334155),
                        fontWeight: FontWeight.w700,
                        fontSize: isCompact ? 11 : 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (sharedDataOwnerOptions.length > 1) ...[
            SizedBox(height: isCompact ? 8 : 10),
            DropdownButtonFormField<String>(
              initialValue: selectedSharedDataOwnerUid.trim().isEmpty
                  ? null
                  : selectedSharedDataOwnerUid,
              decoration: InputDecoration(
                isDense: isCompact,
                labelText: _canManageAll
                    ? 'Agent Switch (Admin)'
                    : 'Employee Data Filter',
                prefixIcon: Icon(
                  _canManageAll
                      ? Icons.swap_horiz_rounded
                      : Icons.person_search_outlined,
                  size: isCompact ? 20 : 24,
                ),
                helperText: !_canManageAll && _employeeNeedsSharedDataSelection
                    ? 'Data load se pehle employee select karna mandatory hai.'
                    : null,
                filled: true,
                fillColor: const Color(0xFFF8FAFF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(isCompact ? 12 : 14),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(isCompact ? 12 : 14),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
              ),
              items: sharedDataOwnerOptions
                  .map(
                    (option) => DropdownMenuItem<String>(
                      value: option.uid,
                      child: Text(option.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                final currentToken = _currentSharedOwnerSelectionToken();
                if (value == null || value == currentToken) {
                  return;
                }
                final resolvedUid = _resolveAssigneeUidToken(value);
                final nextUid = resolvedUid.isNotEmpty ? resolvedUid : value;
                if (nextUid == currentToken) {
                  return;
                }
                setState(() {
                  _sharedDataOwnerFilterUid = nextUid;
                  if (!_canManageAll) {
                    _activeSharedDataOwnerUid = nextUid;
                  }
                  _statusFilter = 'ALL';
                  _assignmentCategoryFilter = 'ALL';
                  _obTypeFilter =
                      _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
                  _postObRemarkFilter = 'ALL';
                  _activeProjectChipId = '';
                  _searchController.clear();
                  _searchQuery = '';
                  _bulkSearchRaw = '';
                  _bulkSearchTokens = <String>{};
                  _excelPage = 0;
                  _cardPage = 0;
                  if (_isEmployeeMobileOnDemandMode) {
                    _mobileLeadQueryArmed = false;
                    _resetMobilePagedLeadState(loading: false);
                    _mobilePagedLeadCountingTotal = true;
                  }
                });
                if (kIsWeb && _webLazyLoadEnabled) {
                  _requestWebLeadLoad(resetLimit: true);
                }
                if (_isEmployeeMobileOnDemandMode) {
                  unawaited(_loadWebDeferredFilterCounts(manual: true));
                  unawaited(_persistMobileLeadResumeState());
                }
              },
            ),
          ],
          if (disableHeavyExtraFilters && rawShowExtraObFilters) ...[
            SizedBox(height: isCompact ? 8 : 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Text(
                _isNativeMobilePlatform
                    ? 'Mobile fast mode active: POST/FOD heavy filters temporarily hidden to prevent app hang.'
                    : 'Web RAM-safe mode active: heavy extra filters temporarily hidden to reduce render load.',
                style: TextStyle(
                  color: Color(0xFF1E3A8A),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
          if (showExtraObFilters) ...[
            SizedBox(height: isCompact ? 8 : 10),
            Wrap(
              spacing: isCompact ? 6 : 8,
              runSpacing: isCompact ? 6 : 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _multiSelectFilterField(
                  label: 'Onboarding Date',
                  icon: Icons.event_available_outlined,
                  options: onboardingDateOptions,
                  selected: _onboardingDateSelections,
                  onApply: (values) {
                    setState(() {
                      _onboardingDateSelections = values;
                    });
                  },
                  width: 210,
                ),
                _multiSelectFilterField(
                  label: 'First Order Date',
                  icon: Icons.shopping_bag_outlined,
                  options: firstOrderDateOptions,
                  selected: _firstOrderDateSelections,
                  onApply: (values) {
                    setState(() {
                      _firstOrderDateSelections = values;
                    });
                  },
                  width: 210,
                ),
                _multiSelectFilterField(
                  label: 'Creator',
                  icon: Icons.person_search_outlined,
                  options: creatorOptions,
                  selected: _creatorSelections,
                  onApply: (values) {
                    setState(() {
                      _creatorSelections = values;
                    });
                  },
                  width: 210,
                ),
                _multiSelectFilterField(
                  label: 'Lifecycle Status',
                  icon: Icons.track_changes_outlined,
                  options: lifecycleOptions,
                  selected: _lifecycleStatusSelections,
                  onApply: (values) {
                    setState(() {
                      _lifecycleStatusSelections = values;
                    });
                  },
                  width: 220,
                ),
                _multiSelectFilterField(
                  label: 'G 200 Order Date',
                  icon: Icons.event_note_outlined,
                  options: g200OrderDateOptions,
                  selected: _g200OrderDateSelections,
                  onApply: (values) {
                    setState(() {
                      _g200OrderDateSelections = values;
                    });
                  },
                  width: 210,
                ),
                _multiSelectFilterField(
                  label: 'Lifetime Orders',
                  icon: Icons.format_list_numbered_outlined,
                  options: lifetimeOrdersOptions,
                  selected: _lifetimeOrdersSelections,
                  onApply: (values) {
                    setState(() {
                      _lifetimeOrdersSelections = values;
                    });
                  },
                  width: 210,
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _onboardingDateSelections = <String>{};
                      _firstOrderDateSelections = <String>{};
                      _creatorSelections = <String>{};
                      _lifecycleStatusSelections = <String>{};
                      _g200OrderDateSelections = <String>{};
                      _lifetimeOrdersSelections = <String>{};
                    });
                  },
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Clear Extra Filters'),
                ),
              ],
            ),
          ],
          if (showPreObExtraFilters) ...[
            SizedBox(height: isCompact ? 8 : 10),
            Wrap(
              spacing: isCompact ? 6 : 8,
              runSpacing: isCompact ? 6 : 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _multiSelectFilterField(
                  label: 'ID',
                  icon: Icons.badge_outlined,
                  options: preObIdOptions,
                  selected: _preObIdSelections,
                  onApply: (values) {
                    setState(() {
                      _preObIdSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Lead Expire Date',
                  icon: Icons.event_busy_outlined,
                  options: preObLeadExpireDateOptions,
                  selected: _preObLeadExpireDateSelections,
                  onApply: (values) {
                    setState(() {
                      _preObLeadExpireDateSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Name',
                  icon: Icons.person_outline_rounded,
                  options: preObNameOptions,
                  selected: _preObNameSelections,
                  onApply: (values) {
                    setState(() {
                      _preObNameSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'City',
                  icon: Icons.location_city_outlined,
                  options: preObCityOptions,
                  selected: _preObCitySelections,
                  onApply: (values) {
                    setState(() {
                      _preObCitySelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Store',
                  icon: Icons.store_outlined,
                  options: preObStoreOptions,
                  selected: _preObStoreSelections,
                  onApply: (values) {
                    setState(() {
                      _preObStoreSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Calling Priority',
                  icon: Icons.priority_high_rounded,
                  options: preObCallingPriorityOptions,
                  selected: _preObCallingPrioritySelections,
                  onApply: (values) {
                    setState(() {
                      _preObCallingPrioritySelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Upfront Amount',
                  icon: Icons.currency_rupee_rounded,
                  options: preObUpfrontAmountOptions,
                  selected: _preObUpfrontAmountSelections,
                  onApply: (values) {
                    setState(() {
                      _preObUpfrontAmountSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Healthy Store',
                  icon: Icons.health_and_safety_outlined,
                  options: preObHealthyStoreOptions,
                  selected: _preObHealthyStoreSelections,
                  onApply: (values) {
                    setState(() {
                      _preObHealthyStoreSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'PAN Details',
                  icon: Icons.description_outlined,
                  options: preObPanDetailsOptions,
                  selected: _preObPanDetailsSelections,
                  onApply: (values) {
                    setState(() {
                      _preObPanDetailsSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Chat Closed',
                  icon: Icons.chat_bubble_outline_rounded,
                  options: preObChatClosedOptions,
                  selected: _preObChatClosedSelections,
                  onApply: (values) {
                    setState(() {
                      _preObChatClosedSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Read',
                  icon: Icons.mark_email_read_outlined,
                  options: preObReadOptions,
                  selected: _preObReadSelections,
                  onApply: (values) {
                    setState(() {
                      _preObReadSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'NTRESTED',
                  icon: Icons.thumb_up_alt_outlined,
                  options: preObNtrestedOptions,
                  selected: _preObNtrestedSelections,
                  onApply: (values) {
                    setState(() {
                      _preObNtrestedSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Not INTRESTED',
                  icon: Icons.thumb_down_alt_outlined,
                  options: preObNotIntrestedOptions,
                  selected: _preObNotIntrestedSelections,
                  onApply: (values) {
                    setState(() {
                      _preObNotIntrestedSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                _multiSelectFilterField(
                  label: 'Ob Done',
                  icon: Icons.check_circle_outline_rounded,
                  options: preObObDoneOptions,
                  selected: _preObObDoneSelections,
                  onApply: (values) {
                    setState(() {
                      _preObObDoneSelections = values;
                    });
                  },
                  width: preObFilterWidth,
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _preObIdSelections = <String>{};
                      _preObLeadExpireDateSelections = <String>{};
                      _preObNameSelections = <String>{};
                      _preObCitySelections = <String>{};
                      _preObStoreSelections = <String>{};
                      _preObCallingPrioritySelections = <String>{};
                      _preObUpfrontAmountSelections = <String>{};
                      _preObHealthyStoreSelections = <String>{};
                      _preObPanDetailsSelections = <String>{};
                      _preObChatClosedSelections = <String>{};
                      _preObReadSelections = <String>{};
                      _preObNtrestedSelections = <String>{};
                      _preObNotIntrestedSelections = <String>{};
                      _preObObDoneSelections = <String>{};
                    });
                  },
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Clear PRE OB Filters'),
                ),
              ],
            ),
          ],
          if (_canManageAll) ...[
            SizedBox(height: isCompact ? 6 : 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openBulkSearchDialog(sourceLeads: leadDocs),
                  icon: const Icon(Icons.manage_search_outlined),
                  label: const Text('Bulk Search'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: isCompact ? VisualDensity.compact : null,
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 10 : 14,
                      vertical: isCompact ? 8 : 10,
                    ),
                  ),
                ),
                if (_bulkSearchTokens.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDBEAFE),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Bulk terms active: ${_bulkSearchTokens.length}',
                        style: const TextStyle(
                          color: Color(0xFF1E3A8A),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _bulkSearchRaw = '';
                        _bulkSearchTokens = <String>{};
                      });
                    },
                    child: const Text('Clear'),
                  ),
                ],
              ],
            ),
            SizedBox(height: isCompact ? 6 : 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () => _openDuplicateCleanupDialog(leads: leadDocs),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF92400E),
                  side: const BorderSide(color: Color(0xFFFCD34D)),
                  visualDensity: isCompact ? VisualDensity.compact : null,
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 10 : 14,
                    vertical: isCompact ? 8 : 10,
                  ),
                ),
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                label: const Text('Delete Duplicate Numbers'),
              ),
            ),
          ],
          SizedBox(height: isCompact ? 6 : 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: visibleAssignmentFilters.map((category) {
              final selected = !suppressDefaultChipSelection &&
                  _assignmentCategoryFilter == category;
              final count = category == 'UNASSIGNED'
                  ? unassignedLeadsCount
                  : category == 'ASSIGNED'
                      ? assignedLeadsCount
                      : category == 'IMPORTANT'
                          ? importantLeadsCount
                          : category == 'PRE_OB_ASSIGNED'
                              ? preObAssignedCount
                              : category == 'POST_OB_ASSIGNED'
                                  ? postObAssignedCount
                                  : category == 'PRE_OB_UNASSIGNED'
                                      ? preObUnassignedCount
                                      : category == 'POST_OB_UNASSIGNED'
                                          ? postObUnassignedCount
                                          : totalLeads;
              final color = category == 'UNASSIGNED'
                  ? const Color(0xFFB45309)
                  : category == 'ASSIGNED'
                      ? const Color(0xFF166534)
                      : category == 'IMPORTANT'
                          ? const Color(0xFFF59E0B)
                          : category == 'PRE_OB_ASSIGNED'
                              ? const Color(0xFF7C3AED)
                              : category == 'POST_OB_ASSIGNED'
                                  ? const Color(0xFF0E7490)
                                  : category == 'PRE_OB_UNASSIGNED'
                                      ? const Color(0xFF6D28D9)
                                      : category == 'POST_OB_UNASSIGNED'
                                          ? const Color(0xFF0F766E)
                                          : const Color(0xFF334155);
              final label = category == 'UNASSIGNED'
                  ? 'UNASSIGNED'
                  : category == 'ASSIGNED'
                      ? 'ASSIGNED'
                      : category == 'IMPORTANT'
                          ? 'IMPORTANT'
                          : category == 'PRE_OB_ASSIGNED'
                              ? 'PRE OB ASSIGNED'
                              : category == 'POST_OB_ASSIGNED'
                                  ? 'POST OB ASSIGNED'
                                  : category == 'PRE_OB_UNASSIGNED'
                                      ? 'PRE OB UNASSIGNED'
                                      : category == 'POST_OB_UNASSIGNED'
                                          ? 'POST OB UNASSIGNED'
                                          : 'ALL';
              final icon = category == 'UNASSIGNED'
                  ? Icons.person_off_outlined
                  : category == 'ASSIGNED'
                      ? Icons.person_outline_rounded
                      : category == 'IMPORTANT'
                          ? Icons.star_rounded
                          : category == 'PRE_OB_ASSIGNED'
                              ? Icons.assignment_ind_outlined
                              : category == 'POST_OB_ASSIGNED'
                                  ? Icons.assignment_turned_in_outlined
                                  : category == 'PRE_OB_UNASSIGNED'
                                      ? Icons.assignment_late_outlined
                                      : category == 'POST_OB_UNASSIGNED'
                                          ? Icons.assignment_late_outlined
                                          : Icons.groups_rounded;
              return FilterChip(
                selected: selected,
                showCheckmark: false,
                avatar: Icon(icon, size: 16, color: color),
                label: Text('$label ($count)'),
                selectedColor: color.withValues(alpha: 0.15),
                side: BorderSide(
                  color: selected
                      ? color.withValues(alpha: 0.8)
                      : const Color(0xFFCBD5E1),
                ),
                labelStyle: TextStyle(
                  color: selected ? color : const Color(0xFF475569),
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: isCompact ? 12 : 13,
                ),
                onSelected: (_) {
                  setState(() {
                    _assignmentCategoryFilter = category;
                    _statusFilter = 'ALL';
                    _obTypeFilter =
                        _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
                    _postObRemarkFilter = 'ALL';
                    _activeProjectChipId = '';
                    _excelPage = 0;
                    _cardPage = 0;
                  });
                  if (kIsWeb && _webLazyLoadEnabled) {
                    _requestWebLeadLoad(resetLimit: true);
                  }
                  if (_isEmployeeMobileOnDemandMode) {
                    _requestMobileLeadLoadForCurrentFilters(
                      forceRemoteSync: false,
                    );
                  }
                },
              );
            }).toList(),
          ),
          SizedBox(height: isCompact ? 8 : 10),
          buildFilterStrip(buildStatusFilterChips()),
          SizedBox(height: isCompact ? 6 : 10),
          buildFilterStrip(buildObTypeFilterChips()),
          if (configuredProjectChipWidgets.isNotEmpty) ...[
            SizedBox(height: isCompact ? 6 : 10),
            buildFilterStrip(configuredProjectChipWidgets),
          ],
        ],
      ),
    );
  }

  Future<void> _copyDataToClipboard(
    String rawText, {
    String successMessage = 'Data clipboard me copy ho gaya.',
  }) async {
    final text = rawText.trim();
    if (text.isEmpty || text == '-') {
      return;
    }

    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(successMessage),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  String _leadCopyPayload({
    required String leadId,
    required String customerName,
    required String company,
    required String source,
    required String status,
    required String priority,
    required String assigneeName,
    required int callCount,
    required String lastOutcome,
    required DateTime? nextFollowUpAt,
    required DateTime? lastCallAt,
    required String obType,
    required List<MapEntry<String, String>> obFieldPairs,
    required String obInlineLine,
    required String notes,
  }) {
    final buffer = StringBuffer()
      ..writeln('Lead ID: $leadId')
      ..writeln('Customer: $customerName')
      ..writeln('Company: $company')
      ..writeln('Source: $source')
      ..writeln('Owner: $assigneeName')
      ..writeln('Status: ${_displayStatus(status)}')
      ..writeln('Priority: $priority')
      ..writeln('Calls: $callCount')
      ..writeln('Last Outcome: ${_displayStatus(lastOutcome)}')
      ..writeln('Next Follow Up: ${_dateTimeLabel(nextFollowUpAt)}')
      ..writeln('Last Call: ${_dateTimeLabel(lastCallAt)}');

    if (obType != 'ALL') {
      buffer.writeln('Data Type: ${obType.replaceAll('_', ' ')}');
      if (obInlineLine.trim().isNotEmpty) {
        buffer.writeln('Data: ${obInlineLine.trim()}');
      } else if (obFieldPairs.isNotEmpty) {
        for (final item in obFieldPairs) {
          buffer.writeln('${item.key}: ${item.value}');
        }
      }
    }

    if (notes != '-') {
      buffer.writeln('Notes: $notes');
    }

    return buffer.toString().trim();
  }

  String _callLogCopyPayload({
    required String name,
    required String outcome,
    required String agent,
    required String notes,
    required DateTime? callAt,
    required int durationSec,
    required String recordingUrl,
  }) {
    final buffer = StringBuffer()
      ..writeln('Lead: $name')
      ..writeln('Outcome: $outcome')
      ..writeln('Agent: $agent')
      ..writeln('Remark: $notes')
      ..writeln('Call At: ${_dateTimeLabel(callAt)}')
      ..writeln('Duration: ${_durationLabel(durationSec)}');

    if (recordingUrl.trim().isNotEmpty) {
      buffer.writeln('Recording: $recordingUrl');
    }

    return buffer.toString().trim();
  }

  List<Map<String, dynamic>> _assignmentHistoryFromLeadData(
    Map<String, dynamic> data,
  ) {
    final raw = data['assignmentHistory'];
    if (raw is! Iterable) {
      return const <Map<String, dynamic>>[];
    }
    final history = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) {
        continue;
      }
      final map = <String, dynamic>{};
      item.forEach((key, value) {
        final cleanKey = key.toString().trim();
        if (cleanKey.isEmpty) {
          return;
        }
        map[cleanKey] = value;
      });
      if (map.isEmpty) {
        continue;
      }
      history.add(map);
    }
    history.sort((a, b) {
      final first = _toDate(a['changedAt']) ?? _toDate(a['at']);
      final second = _toDate(b['changedAt']) ?? _toDate(b['at']);
      if (first == null && second == null) {
        return 0;
      }
      if (first == null) {
        return 1;
      }
      if (second == null) {
        return -1;
      }
      return second.compareTo(first);
    });
    return history;
  }

  void _openLeadHistoryDialog({
    required String customerName,
    required Map<String, dynamic> leadData,
  }) {
    final assignmentHistory = _assignmentHistoryFromLeadData(leadData);
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Lead History • $customerName'),
          content: SizedBox(
            width: math.min(640, MediaQuery.sizeOf(context).width * 0.92),
            height: math.min(520, MediaQuery.sizeOf(context).height * 0.72),
            child: assignmentHistory.isEmpty
                ? const Text(
                    'Assignment history abhi available nahi hai. New reassign ke baad yahan timeline dikhegi.',
                    style: TextStyle(color: Color(0xFF64748B)),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: assignmentHistory.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = assignmentHistory[index];
                      final fromName = _text(
                        item['fromName'],
                        fallback:
                            _text(item['fromUid'], fallback: 'Unassigned'),
                      );
                      final toName = _text(
                        item['toName'],
                        fallback: _text(item['toUid'], fallback: 'Unassigned'),
                      );
                      final byName = _text(
                        item['changedByName'],
                        fallback:
                            _text(item['changedByUid'], fallback: 'system'),
                      );
                      final changedAt = _toDate(item['changedAt']) ??
                          _toDate(item['at']) ??
                          _toDate(item['createdAt']);
                      final event = _text(
                        item['event'],
                        fallback: 'REASSIGN',
                      ).replaceAll('_', ' ');

                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFDBE5F3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${index + 1}. $fromName -> $toName',
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Type: $event | By: $byName',
                              style: const TextStyle(
                                color: Color(0xFF475569),
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              'At: ${_dateTimeLabel(changedAt)}',
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _openLeadCallLogsDialog({
    required String customerName,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> logs,
  }) {
    final sortedLogs = logs.toList()
      ..sort(
        (a, b) => _logSortScore(b.data()).compareTo(_logSortScore(a.data())),
      );
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Last Call Action • $customerName'),
          content: SizedBox(
            width: math.min(860, MediaQuery.sizeOf(context).width * 0.96),
            height: math.min(560, MediaQuery.sizeOf(context).height * 0.76),
            child: sortedLogs.isEmpty
                ? const Text(
                    'Is lead ke call logs abhi nahi mile.',
                    style: TextStyle(color: Color(0xFF64748B)),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedLogs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _callLogTile(
                      sortedLogs[index],
                      compact: true,
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  String _lastCallPhoneForResume({
    required Map<String, dynamic> logData,
    required Map<String, dynamic> leadData,
  }) {
    final candidates = <String>[
      _text(logData['leadPhone']),
      _text(logData['phone']),
      _text(logData['phoneNumber']),
      _text(logData['dialedNumber']),
      _text(logData['to']),
      _text(logData['toNumber']),
      _leadPrimaryPhone(leadData),
    ];
    for (final candidate in candidates) {
      final dialable = _dialPhone(candidate);
      if (dialable.isNotEmpty) {
        return dialable;
      }
    }
    return '';
  }

  void _resumeFromLastCallAction({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> filteredLeads,
    required Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>
        callLogsByLead,
  }) {
    if (filteredLeads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Is filter me leads available nahi hain.')),
      );
      return;
    }

    final leadIndexById = <String, int>{};
    for (var i = 0; i < filteredLeads.length; i += 1) {
      leadIndexById[filteredLeads[i].id] = i;
    }

    QueryDocumentSnapshot<Map<String, dynamic>>? latestLogDoc;
    QueryDocumentSnapshot<Map<String, dynamic>>? latestLeadDoc;
    DateTime? latestCallAt;

    for (final entry in callLogsByLead.entries) {
      final leadIndex = leadIndexById[entry.key];
      if (leadIndex == null || entry.value.isEmpty) {
        continue;
      }
      final candidateLog = entry.value.first;
      final candidateData = candidateLog.data();
      final candidateCallAt = _toDate(candidateData['callAt']) ??
          _toDate(candidateData['createdAt']);
      if (candidateCallAt == null) {
        continue;
      }
      if (latestCallAt == null || candidateCallAt.isAfter(latestCallAt)) {
        latestCallAt = candidateCallAt;
        latestLogDoc = candidateLog;
        latestLeadDoc = filteredLeads[leadIndex];
      }
    }

    if (latestLeadDoc == null || latestLogDoc == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Last call action available nahi hai. Pehle call logs create honi chahiye.',
          ),
        ),
      );
      return;
    }

    final latestLeadIndex = leadIndexById[latestLeadDoc.id] ?? 0;
    final resumeIndex = latestLeadIndex + 1 < filteredLeads.length
        ? latestLeadIndex + 1
        : latestLeadIndex;
    final cardRowsPerPage = _cardRowsPerPageOptions.contains(_cardRowsPerPage)
        ? _cardRowsPerPage
        : _defaultCardRowsPerPage();
    final rowsPerPage = _excelRowsPerPageOptions.contains(_excelRowsPerPage)
        ? _excelRowsPerPage
        : _excelRowsPerPageOptions.first;
    final targetCardPage = resumeIndex ~/ cardRowsPerPage;
    final targetExcelPage = resumeIndex ~/ rowsPerPage;

    final latestLeadData = latestLeadDoc.data();
    final latestLogData = latestLogDoc.data();
    final calledPhone = _lastCallPhoneForResume(
      logData: latestLogData,
      leadData: latestLeadData,
    );
    final resumeLeadDoc = filteredLeads[resumeIndex];
    final resumeLeadName = _text(
      resumeLeadDoc.data()['customerName'],
      fallback: resumeLeadDoc.id,
    );

    setState(() {
      _cardPage = targetCardPage;
      _excelPage = targetExcelPage;
    });
    unawaited(_persistCardPaginationPrefs());

    final message = StringBuffer()
      ..write('Last call: ${_dateTimeLabel(latestCallAt)}')
      ..write(' • Number: ${_maskPhoneToLast4(calledPhone)}')
      ..write(
        resumeIndex == latestLeadIndex
            ? ' • Last lead par hi resume hua.'
            : ' • Resume: $resumeLeadName (Page ${targetCardPage + 1})',
      );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message.toString())),
    );
  }

  void _openAllCallLogsDialog(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> logs,
  ) {
    final sortedLogs = logs.toList()
      ..sort(
        (a, b) => _logSortScore(b.data()).compareTo(_logSortScore(a.data())),
      );
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Call Logs (${sortedLogs.length})'),
          content: SizedBox(
            width: math.min(960, MediaQuery.sizeOf(context).width * 0.98),
            height: math.min(560, MediaQuery.sizeOf(context).height * 0.76),
            child: sortedLogs.isEmpty
                ? const Text(
                    'Call logs abhi available nahi hain.',
                    style: TextStyle(color: Color(0xFF64748B)),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedLogs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _callLogTile(
                      sortedLogs[index],
                      compact: true,
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Widget _metaPill({
    required IconData icon,
    required String text,
    Color color = const Color(0xFF334155),
    bool compact = false,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap ?? () => _copyDataToClipboard(text),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 5 : 6,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFDBE5F3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 11 : 12, color: color),
              SizedBox(width: compact ? 2 : 3),
              Flexible(
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF334155),
                    fontSize: compact ? 9 : 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _leadCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    List<Map<String, dynamic>> remarkSequence = const <Map<String, dynamic>>[],
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leadLogs =
        const <QueryDocumentSnapshot<Map<String, dynamic>>>[],
    String forcedObTypeContext = '',
    bool selectionEnabled = false,
    bool selected = false,
    ValueChanged<bool>? onSelectionChanged,
  }) {
    final data = doc.data();
    final leadId = doc.id;
    final isMobileCompact = MediaQuery.sizeOf(context).width < 420;
    final customerName = _text(data['customerName'], fallback: leadId);
    final phone = _leadPrimaryPhone(data);
    final company = _text(data['company'], fallback: '-');
    final source = _text(data['source'], fallback: '-');
    final status = _normalizedStatus(_text(data['status'], fallback: 'NEW'));
    final priority = _text(data['priority'], fallback: 'MEDIUM').toUpperCase();
    final obType = forcedObTypeContext.trim().isNotEmpty
        ? _safeObType(forcedObTypeContext)
        : _detectObType(data);
    final assigneeName = _assignedNameForLeadData(data, obTypeContext: obType);
    final safeAssigneeName =
        _looksLikePhoneValue(assigneeName) ? 'Hidden' : assigneeName;
    final assigneeId = _assignedUidForLeadData(data, obTypeContext: obType);
    final useLookupAssigneeName =
        safeAssigneeName == '-' || _isPlaceholderOwnerLabel(safeAssigneeName);
    final assigneeLabel = assigneeId.isEmpty
        ? 'Unassigned'
        : useLookupAssigneeName
            ? _assigneeLabelByUid(assigneeId, fallback: 'Assigned')
            : safeAssigneeName;
    final callCount = _intValue(data['callCount']);
    final lastOutcome = _text(data['lastOutcome'], fallback: '-');
    final notes = _text(data['notes'], fallback: '-');
    final lastCallNotes = _text(data['lastCallNotes'], fallback: '-');
    final nextFollowUpAt = _toDate(data['nextFollowUpAt']);
    final lastCallAt = _toDate(data['lastCallAt']);
    final obSequencePairs = obType != 'ALL'
        ? _obSequencePairs(data, obType: obType, redactValues: false)
        : const <MapEntry<String, String>>[];
    final hasObSequenceData = obSequencePairs.any((entry) {
      final value = entry.value.trim();
      return value.isNotEmpty && value != '-';
    });
    final hasObData = obType != 'ALL' && hasObSequenceData;
    final isExpanded = _expandedLeadIds.contains(leadId);
    final showHeavyDetails = isExpanded;
    final obSequenceText = showHeavyDetails
        ? obSequencePairs
            .map((entry) => '${entry.key}: ${entry.value}')
            .join('\n')
        : '';
    final obFieldPairs = isExpanded
        ? _extractObFieldPairs(
            data,
            maxPairs: 10,
            redactValues: false,
          )
        : const <MapEntry<String, String>>[];
    final obFieldText =
        obFieldPairs.map((item) => '${item.key}: ${item.value}').join('\n');
    final remarkPreviewLimit = isMobileCompact ? 3 : 6;
    final isRemarkSaving = _savingRemarkLeadIds.contains(leadId);
    final isImportantLead = _isImportantLead(data);
    final isImportantSaving = _savingImportantLeadIds.contains(leadId);
    final obTypeColor = obType == 'POST_OB'
        ? const Color(0xFF0E7490)
        : obType == 'FOD_TRACKER'
            ? const Color(0xFFB45309)
            : obType == 'PRE_OB_ZEPTO'
                ? const Color(0xFF0F766E)
                : obType == 'PRE_OB'
                    ? const Color(0xFF7C3AED)
                    : const Color(0xFF334155);
    final statusColor = _statusColor(status);
    final priorityColor = _priorityColor(priority);
    final isClosed = status == 'INTERESTED' ||
        status == 'NOT_INTERESTED' ||
        status == 'CLOSED_WON' ||
        status == 'CLOSED_LOST';
    final isFollowUpDue = nextFollowUpAt != null &&
        !nextFollowUpAt.isAfter(DateTime.now()) &&
        !isClosed;
    final firstLetter = customerName.trim().isEmpty
        ? '?'
        : customerName.trim().substring(0, 1).toUpperCase();
    final fallbackRemarkSequence =
        (lastCallNotes != '-' && lastCallNotes.isNotEmpty)
            ? <Map<String, dynamic>>[
                <String, dynamic>{
                  'notes': lastCallNotes,
                  'outcome': lastOutcome,
                  'durationSec': _intValue(data['lastCallDurationSec']),
                  'callAt': lastCallAt,
                },
              ]
            : const <Map<String, dynamic>>[];
    final effectiveRemarkSequence =
        remarkSequence.isNotEmpty ? remarkSequence : fallbackRemarkSequence;
    final hasRemarkSequence = effectiveRemarkSequence.isNotEmpty;
    final latestRemarkNotes = hasRemarkSequence
        ? _text(effectiveRemarkSequence.first['notes'], fallback: '-')
        : '-';
    final latestRemarkOutcome = hasRemarkSequence
        ? _displayStatus(_text(effectiveRemarkSequence.first['outcome']))
        : '-';

    return RepaintBoundary(
      child: GestureDetector(
        onTap: hasObData && !isExpanded
            ? () {
                setState(() {
                  _expandedLeadIds.add(leadId);
                });
              }
            : null,
        child: Container(
          padding: EdgeInsets.all(isMobileCompact ? 4 : 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: statusColor.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selectionEnabled) ...[
                    Checkbox(
                      value: selected,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (onSelectionChanged == null || value == null) {
                                return;
                              }
                              onSelectionChanged(value);
                            },
                    ),
                    const SizedBox(width: 2),
                  ],
                  CircleAvatar(
                    radius: isMobileCompact ? 11 : 13,
                    backgroundColor: statusColor.withValues(alpha: 0.14),
                    child: Text(
                      firstLetter,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w800,
                        fontSize: isMobileCompact ? 12 : 13,
                      ),
                    ),
                  ),
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                            fontSize: isMobileCompact ? 12 : 12.5,
                          ),
                        ),
                        SizedBox(height: isMobileCompact ? 0 : 1),
                        Text(
                          company == '-' ? 'Company not set' : company,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: isMobileCompact ? 9 : 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _displayStatus(status),
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w700,
                            fontSize: isMobileCompact ? 8.5 : 9,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: priorityColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Priority: $priority',
                          style: TextStyle(
                            color: priorityColor,
                            fontWeight: FontWeight.w700,
                            fontSize: isMobileCompact ? 8.5 : 9,
                          ),
                        ),
                      ),
                      if (isImportantLead) ...[
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFF59E0B).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'IMPORTANT LEAD',
                            style: TextStyle(
                              color: const Color(0xFFB45309),
                              fontWeight: FontWeight.w700,
                              fontSize: isMobileCompact ? 8 : 8.5,
                            ),
                          ),
                        ),
                      ],
                      if (obType != 'ALL') ...[
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: obTypeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            obType.replaceAll('_', ' '),
                            style: TextStyle(
                              color: obTypeColor,
                              fontWeight: FontWeight.w700,
                              fontSize: isMobileCompact ? 8.5 : 9,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              SizedBox(height: isMobileCompact ? 3 : 4),
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                  horizontal: isMobileCompact ? 8 : 10,
                  vertical: isMobileCompact ? 5 : 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDBE5F3)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.badge_outlined,
                      size: isMobileCompact ? 14 : 15,
                      color: const Color(0xFF1D4ED8),
                    ),
                    SizedBox(width: isMobileCompact ? 6 : 8),
                    Expanded(
                      child: Text(
                        'Lead ID: $leadId',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFF1E293B),
                          fontWeight: FontWeight.w700,
                          fontSize: isMobileCompact ? 10.5 : 11.5,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy Lead ID',
                      onPressed: () => _copyDataToClipboard(
                        leadId,
                        successMessage: 'Lead ID copy ho gayi.',
                      ),
                      icon: const Icon(
                        Icons.copy_all_rounded,
                        size: 17,
                        color: Color(0xFF1D4ED8),
                      ),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              SizedBox(height: isMobileCompact ? 3 : 4),
              Wrap(
                spacing: 3,
                runSpacing: 3,
                children: [
                  _metaPill(
                    icon: Icons.person_outline_rounded,
                    text: 'Assigned: $assigneeLabel',
                    color: assigneeId.isEmpty
                        ? const Color(0xFFB45309)
                        : const Color(0xFF0E7490),
                    compact: isMobileCompact,
                  ),
                  _metaPill(
                    icon: Icons.call_outlined,
                    text: 'Calls: $callCount',
                    compact: isMobileCompact,
                  ),
                  _metaPill(
                    icon: Icons.phone_callback_outlined,
                    text: 'Last: ${_displayStatus(lastOutcome)}',
                    compact: isMobileCompact,
                    onTap: () {
                      if (leadLogs.isEmpty) {
                        _copyDataToClipboard(
                            'Last: ${_displayStatus(lastOutcome)}');
                        return;
                      }
                      _openLeadCallLogsDialog(
                        customerName: customerName,
                        logs: leadLogs,
                      );
                    },
                  ),
                  _metaPill(
                    icon: Icons.event_repeat_outlined,
                    text: 'Next: ${_dateTimeLabel(nextFollowUpAt)}',
                    color: isFollowUpDue
                        ? const Color(0xFFB91C1C)
                        : const Color(0xFF7C3AED),
                    compact: isMobileCompact,
                  ),
                  if (!isMobileCompact)
                    _metaPill(
                      icon: Icons.access_time_outlined,
                      text: 'Last Call: ${_dateTimeLabel(lastCallAt)}',
                      onTap: () {
                        if (leadLogs.isEmpty) {
                          _copyDataToClipboard(
                            'Last Call: ${_dateTimeLabel(lastCallAt)}',
                          );
                          return;
                        }
                        _openLeadCallLogsDialog(
                          customerName: customerName,
                          logs: leadLogs,
                        );
                      },
                    ),
                ],
              ),
              if (hasObData) ...[
                const SizedBox(height: 4),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() {
                        if (isExpanded) {
                          _expandedLeadIds.remove(leadId);
                        } else {
                          _expandedLeadIds.add(leadId);
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: const Color(0xFF475569),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isExpanded ? 'Hide OB data' : 'View OB data',
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (isExpanded && hasObData) ...[
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDBE5F3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _obSequenceTitle(obType),
                        style: TextStyle(
                          color: obTypeColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        obSequenceText,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w600,
                          fontSize: 9,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (isExpanded &&
                  !hasObData &&
                  obType != 'ALL' &&
                  obFieldPairs.isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDBE5F3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        obType == 'POST_OB'
                            ? 'Post OB Data'
                            : obType == 'FOD_TRACKER'
                                ? 'FOD Order Tracker Data'
                                : obType == 'PRE_OB_ZEPTO'
                                    ? 'Pre OB Zepto Data'
                                    : 'Pre OB Data',
                        style: TextStyle(
                          color: obTypeColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        obFieldText,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w600,
                          fontSize: 9,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (isExpanded && notes != '-') ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => _copyDataToClipboard(
                    notes,
                    successMessage: 'Notes copy ho gaye.',
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDBE5F3)),
                    ),
                    child: Text(
                      notes,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF334155),
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ],
              if (!isExpanded && hasRemarkSequence) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDBE5F3)),
                  ),
                  child: Text(
                    'Remarks: ${effectiveRemarkSequence.length} • Last: $latestRemarkOutcome • $latestRemarkNotes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF475569),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (isExpanded && effectiveRemarkSequence.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDBE5F3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Remark Sequence',
                        style: TextStyle(
                          color: Color(0xFF1D4ED8),
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...effectiveRemarkSequence
                          .take(remarkPreviewLimit)
                          .toList()
                          .asMap()
                          .entries
                          .map((entry) {
                        final item = entry.value;
                        final remarkCallAt = item['callAt'] is DateTime
                            ? item['callAt'] as DateTime
                            : _toDate(item['callAt']);
                        final remarkOutcome = _displayStatus(
                          _text(item['outcome'], fallback: '-'),
                        );
                        final remarkDuration = _durationLabel(
                          _intValue(item['durationSec']),
                        );
                        final remarkNotes = _text(
                          item['notes'],
                          fallback: '-',
                        );
                        final line =
                            '${entry.key + 1}. ${_dateTimeLabel(remarkCallAt)} | $remarkOutcome | $remarkDuration | $remarkNotes';

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: GestureDetector(
                            onTap: () => _copyDataToClipboard(
                              line,
                              successMessage: 'Remark line copy ho gayi.',
                            ),
                            child: Text(
                              line,
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                          ),
                        );
                      }),
                      if (effectiveRemarkSequence.length > remarkPreviewLimit)
                        Text(
                          '... +${effectiveRemarkSequence.length - remarkPreviewLimit} aur remarks',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: isMobileCompact ? 4 : 5),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1D4ED8),
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(
                          vertical: isMobileCompact ? 5 : 7,
                        ),
                        minimumSize: Size.fromHeight(isMobileCompact ? 32 : 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity:
                            isMobileCompact ? VisualDensity.compact : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _saving || isRemarkSaving
                          ? null
                          : () => _openLogCallDialog(
                                leadId: leadId,
                                leadCustomerName: customerName,
                                leadPhone: phone,
                                leadContext: data,
                              ),
                      icon: const Icon(Icons.call_outlined),
                      label: Text(
                        isRemarkSaving ? 'Saving...' : 'Add Remark',
                        style: TextStyle(fontSize: isMobileCompact ? 10 : 12),
                      ),
                    ),
                  ),
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  IconButton.outlined(
                    tooltip: 'Copy lead data',
                    onPressed: () {
                      final copyFields = _extractObFieldPairs(
                        data,
                        maxPairs: 16,
                        redactValues: false,
                      );
                      final copyInlineLine = obType != 'ALL'
                          ? _obSequenceDataLine(
                              data,
                              obType: obType,
                              redactValues: false,
                            )
                          : '';
                      final leadCopyText = _leadCopyPayload(
                        leadId: leadId,
                        customerName: customerName,
                        company: company,
                        source: source,
                        status: status,
                        priority: priority,
                        assigneeName: safeAssigneeName,
                        callCount: callCount,
                        lastOutcome: lastOutcome,
                        nextFollowUpAt: nextFollowUpAt,
                        lastCallAt: lastCallAt,
                        obType: obType,
                        obFieldPairs: copyFields,
                        obInlineLine: copyInlineLine,
                        notes: notes,
                      );
                      _copyDataToClipboard(
                        leadCopyText,
                        successMessage: 'Lead data copy ho gaya.',
                      );
                    },
                    icon: const Icon(Icons.content_copy_rounded),
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.square(isMobileCompact ? 32 : 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  IconButton.outlined(
                    tooltip: 'Call now',
                    onPressed: _dialPhone(phone).isEmpty
                        ? null
                        : () => _callLead(
                              phone,
                              leadId: leadId,
                              leadCustomerName: customerName,
                              leadContext: data,
                            ),
                    icon: const Icon(Icons.phone_in_talk_outlined),
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.square(isMobileCompact ? 32 : 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  if (obType == 'PRE_OB' ||
                      obType == 'PRE_OB_ZEPTO' ||
                      obType == 'POST_OB') ...[
                    SizedBox(width: isMobileCompact ? 4 : 6),
                    IconButton.outlined(
                      tooltip: (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO')
                          ? 'WhatsApp (Interakt)'
                          : 'WhatsApp',
                      onPressed: _whatsappPhone(phone).isEmpty
                          ? null
                          : () => _openWhatsAppMessageDialog(
                                customerName: customerName,
                                phoneRaw: phone,
                                obType: obType,
                              ),
                      icon: const Icon(
                        Icons.chat_outlined,
                        color: Color(0xFF16A34A),
                      ),
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.square(isMobileCompact ? 32 : 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  IconButton.outlined(
                    tooltip: isImportantLead
                        ? 'Important Lead se remove karein'
                        : 'Important Lead mark karein',
                    onPressed: !_canManageAll || _saving || isImportantSaving
                        ? null
                        : () => _setLeadImportantFlag(
                              leadId: leadId,
                              customerName: customerName,
                              isImportant: !isImportantLead,
                            ),
                    icon: isImportantSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            isImportantLead
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: isImportantLead
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF64748B),
                          ),
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.square(isMobileCompact ? 32 : 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  IconButton.outlined(
                    tooltip: 'Lead history',
                    onPressed: () => _openLeadHistoryDialog(
                      customerName: customerName,
                      leadData: data,
                    ),
                    icon: const Icon(Icons.history_rounded),
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.square(isMobileCompact ? 32 : 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  SizedBox(width: isMobileCompact ? 4 : 6),
                  if (_assignees.isNotEmpty)
                    PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'reassign') {
                          await _openReassignDialog(
                            leadId: leadId,
                            currentAssigneeId: assigneeId,
                          );
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem<String>(
                          value: 'reassign',
                          child: Text('Reassign Lead'),
                        ),
                      ],
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isMobileCompact ? 6 : 7,
                          vertical: isMobileCompact ? 6 : 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                              color: Color(0xFF1D4ED8),
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Reassign',
                              style: TextStyle(
                                color: Color(0xFF1D4ED8),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _onDemandChipSelectionHintCard() {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    return Container(
      padding: EdgeInsets.all(isCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Assigned Calling Leads',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 15 : 17,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Chip select karne ke baad hi selected data list load hogi. Default me ALL data auto-open nahi hoga.',
            style: TextStyle(
              color: Color(0xFF475569),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _leadsSection(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    QuerySnapshot<Map<String, dynamic>>? sourceSnapshot,
    Map<String, List<Map<String, dynamic>>> remarkSequencesByLead =
        const <String, List<Map<String, dynamic>>>{},
    Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>> callLogsByLead =
        const <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{},
  }) {
    var leads = _applyLeadFilters(
      docs,
      sourceSnapshot: sourceSnapshot,
    );
    if (_postObRemarkFilter != 'ALL') {
      final selectedRemark = _postObRemarkFilter;
      leads = leads.where((doc) {
        if (!_leadHasObTypeForDoc(doc, 'POST_OB')) {
          return false;
        }
        final latestRemark = _latestPostObRemarkForLead(
          leadDoc: doc,
          remarkSequencesByLead: remarkSequencesByLead,
        );
        return _normalizePostObRemarkLabel(latestRemark) == selectedRemark;
      }).toList();
    }
    final isMobileCompact = MediaQuery.sizeOf(context).width < 420;
    final cardRowsPerPage = _cardRowsPerPageOptions.contains(_cardRowsPerPage)
        ? _cardRowsPerPage
        : _defaultCardRowsPerPage();
    final cardMaxPage =
        leads.isEmpty ? 0 : ((leads.length - 1) ~/ cardRowsPerPage);
    final safeCardPage = _cardPage.clamp(0, cardMaxPage).toInt();
    if (safeCardPage != _cardPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _cardPage = safeCardPage;
        });
      });
    }
    final cardStart = leads.isEmpty ? 0 : safeCardPage * cardRowsPerPage;
    final cardEnd =
        leads.isEmpty ? 0 : math.min(cardStart + cardRowsPerPage, leads.length);
    final cardVisibleLeads = leads.isEmpty
        ? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]
        : leads.sublist(cardStart, cardEnd);
    final totalCardPages = leads.isEmpty ? 1 : (cardMaxPage + 1);
    final showExtraObFilters = _shouldShowObExtraFilters();
    final showPreObExtraFilters = _shouldShowPreObExtraFilters();
    final selectedLeadIdsInFiltered = _selectedLeadIdsInScope(leads);
    final selectedLeadsCount = selectedLeadIdsInFiltered.length;
    final rowsPerPage = _excelRowsPerPageOptions.contains(_excelRowsPerPage)
        ? _excelRowsPerPage
        : _excelRowsPerPageOptions.first;
    final maxPage = leads.isEmpty ? 0 : ((leads.length - 1) ~/ rowsPerPage);
    final safePage = _excelPage.clamp(0, maxPage);
    final pageStart = leads.isEmpty ? 0 : safePage * rowsPerPage;
    final pageEnd =
        leads.isEmpty ? 0 : math.min(pageStart + rowsPerPage, leads.length);
    final excelVisibleLeads = leads.isEmpty
        ? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]
        : leads.sublist(pageStart, pageEnd);
    final selectionVisibleLeads =
        _showExcelView ? excelVisibleLeads : cardVisibleLeads;
    final selectedVisibleCount = selectionVisibleLeads
        .where((doc) => selectedLeadIdsInFiltered.contains(doc.id))
        .length;

    if (leads.isEmpty) {
      final hasExtraObSelections = _onboardingDateSelections.isNotEmpty ||
          _firstOrderDateSelections.isNotEmpty ||
          _creatorSelections.isNotEmpty ||
          _lifecycleStatusSelections.isNotEmpty ||
          _g200OrderDateSelections.isNotEmpty ||
          _lifetimeOrdersSelections.isNotEmpty;
      final hasPreObSelections = _preObIdSelections.isNotEmpty ||
          _preObLeadExpireDateSelections.isNotEmpty ||
          _preObNameSelections.isNotEmpty ||
          _preObCitySelections.isNotEmpty ||
          _preObStoreSelections.isNotEmpty ||
          _preObCallingPrioritySelections.isNotEmpty ||
          _preObUpfrontAmountSelections.isNotEmpty ||
          _preObHealthyStoreSelections.isNotEmpty ||
          _preObPanDetailsSelections.isNotEmpty ||
          _preObChatClosedSelections.isNotEmpty ||
          _preObReadSelections.isNotEmpty ||
          _preObNtrestedSelections.isNotEmpty ||
          _preObNotIntrestedSelections.isNotEmpty ||
          _preObObDoneSelections.isNotEmpty;
      final hasSearch = _searchQuery.trim().isNotEmpty ||
          _bulkSearchTokens.isNotEmpty ||
          (showExtraObFilters && hasExtraObSelections) ||
          (showPreObExtraFilters && hasPreObSelections);
      final hasStatusFilter = _statusFilter != 'ALL';
      final hasTypeFilter =
          _obTypeFilter != 'ALL' || _assignmentCategoryFilter != 'ALL';
      final shouldShowFilterActions =
          hasSearch || hasStatusFilter || hasTypeFilter;

      return Container(
        padding: EdgeInsets.all(isMobileCompact ? 10 : 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(isMobileCompact ? 14 : 18),
          border: Border.all(color: const Color(0xFFDCE6F5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.search_off_outlined,
                    color: Color(0xFF7C3AED),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'No leads in this view',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              !shouldShowFilterActions
                  ? 'Abhi koi lead assign/create nahi hui.'
                  : hasStatusFilter
                      ? 'Status filter "${_displayStatus(_statusFilter)}" ki wajah se data hide ho sakta hai.'
                      : 'Filters active hain. Clear karke dubara check karein.',
              style: const TextStyle(color: Color(0xFF64748B)),
            ),
            if (shouldShowFilterActions) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (hasStatusFilter)
                    OutlinedButton.icon(
                      onPressed: () {
                        setState(() {
                          _statusFilter = 'ALL';
                        });
                      },
                      icon: const Icon(Icons.filter_alt_off_outlined),
                      label: const Text('Show All Status'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _clearAllLeadFinderFilters,
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Clear All Filters'),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.all(isMobileCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isMobileCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Assigned Calling Leads',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: isMobileCompact ? 15 : 17,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${leads.length}',
                  style: const TextStyle(
                    color: Color(0xFF334155),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isMobileCompact ? 6 : 8),
          Text(
            isMobileCompact
                ? 'Tip: Pill/copy icon se data copy karein.'
                : 'Tip: Data pill ya copy icon par tap karke data clipboard me copy kar sakte hain.',
            style: TextStyle(
              color: Color(0xFF64748B),
              fontSize: isMobileCompact ? 11 : 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: isMobileCompact ? 6 : 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: const Icon(Icons.view_agenda_outlined, size: 16),
                  label: const Text('Card View'),
                  backgroundColor: const Color(0xFFEFF6FF),
                  side: const BorderSide(color: Color(0xFFBFDBFE)),
                  labelStyle: const TextStyle(
                    color: Color(0xFF1E3A8A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _resumeFromLastCallAction(
                    filteredLeads: leads,
                    callLogsByLead: callLogsByLead,
                  ),
                  icon: const Icon(Icons.history_toggle_off_rounded, size: 18),
                  label: const Text('Last Call Action'),
                ),
              ],
            ),
          ),
          if (_canManageAll) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Selected: $selectedLeadsCount',
                    style: const TextStyle(
                      color: Color(0xFF334155),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: selectionVisibleLeads.isEmpty || _saving
                      ? null
                      : () => _selectLeadIds(
                            selectionVisibleLeads.map((doc) => doc.id),
                          ),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: Text(
                    'Select Visible (${selectionVisibleLeads.length})',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: selectedVisibleCount == 0 || _saving
                      ? null
                      : () => _clearLeadSelection(
                            leadIds: selectionVisibleLeads.map((doc) => doc.id),
                          ),
                  icon: const Icon(Icons.indeterminate_check_box_outlined,
                      size: 18),
                  label: Text('Unselect Visible ($selectedVisibleCount)'),
                ),
                OutlinedButton.icon(
                  onPressed: selectedLeadsCount == 0 || _saving
                      ? null
                      : () => _clearLeadSelection(
                            leadIds: selectedLeadIdsInFiltered,
                          ),
                  icon: const Icon(Icons.clear_all_rounded, size: 18),
                  label: Text('Clear Selected ($selectedLeadsCount)'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _exportFilteredLeadsCsv(leads: leads),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Bulk Export Filtered Leads'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _openBulkAssignDialog(
                              leads: leads,
                              selectedLeadIds: selectedLeadIdsInFiltered,
                            ),
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: Text(
                      _saving
                          ? 'Assigning...'
                          : selectedLeadsCount > 0
                              ? 'Bulk Assign Leads (with Selected Option)'
                              : 'Bulk Assign Filtered Leads',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _openBulkAssignDialog(
                              leads: leads,
                              selectedLeadIds: selectedLeadIdsInFiltered,
                              startWithUnassigned: true,
                            ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0E7490),
                      side: const BorderSide(color: Color(0xFF99F6E4)),
                    ),
                    icon: const Icon(Icons.group_work_rounded, size: 18),
                    label: const Text('Share Unassigned Data'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _openBulkDeleteDialog(leads: leads),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB91C1C),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Bulk Delete Filtered Leads'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          _autoDialerSection(leads),
          const SizedBox(height: 10),
          if (_showExcelView)
            _excelLeadsTable(leads)
          else
            Builder(
              builder: (context) {
                Widget buildCardList(
                  List<QueryDocumentSnapshot<Map<String, dynamic>>>
                      sectionLeads, {
                  String forcedObTypeContext = '',
                }) {
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: sectionLeads.length,
                    separatorBuilder: (_, __) =>
                        SizedBox(height: isMobileCompact ? 3 : 4),
                    itemBuilder: (context, index) {
                      final leadDoc = sectionLeads[index];
                      final remarkSequence =
                          remarkSequencesByLead[leadDoc.id] ??
                              const <Map<String, dynamic>>[];
                      return _leadCard(
                        leadDoc,
                        remarkSequence: remarkSequence,
                        leadLogs: callLogsByLead[leadDoc.id] ??
                            const <QueryDocumentSnapshot<
                                Map<String, dynamic>>>[],
                        forcedObTypeContext: forcedObTypeContext,
                        selectionEnabled: _canManageAll,
                        selected:
                            selectedLeadIdsInFiltered.contains(leadDoc.id),
                        onSelectionChanged: (value) =>
                            _toggleLeadSelection(leadDoc.id, value),
                      );
                    },
                  );
                }

                Widget buildTypeSection({
                  required String title,
                  required Color accentColor,
                  required List<QueryDocumentSnapshot<Map<String, dynamic>>>
                      sectionLeads,
                  String obTypeContext = '',
                }) {
                  if (sectionLeads.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin:
                            EdgeInsets.only(bottom: isMobileCompact ? 5 : 6),
                        padding: EdgeInsets.symmetric(
                          horizontal: isMobileCompact ? 8 : 10,
                          vertical: isMobileCompact ? 4 : 5,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.26),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: accentColor,
                                fontWeight: FontWeight.w800,
                                fontSize: isMobileCompact ? 11 : 12,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: accentColor.withValues(alpha: 0.24),
                                ),
                              ),
                              child: Text(
                                '${sectionLeads.length}',
                                style: TextStyle(
                                  color: accentColor,
                                  fontWeight: FontWeight.w800,
                                  fontSize: isMobileCompact ? 11 : 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      buildCardList(
                        sectionLeads,
                        forcedObTypeContext: obTypeContext,
                      ),
                    ],
                  );
                }

                Widget cardListWidget = buildCardList(cardVisibleLeads);
                if (_obTypeFilter == 'ALL') {
                  final preObLeads = cardVisibleLeads
                      .where((doc) => _leadHasObTypeForDoc(doc, 'PRE_OB'))
                      .toList();
                  final preObZeptoLeads = cardVisibleLeads
                      .where((doc) => _leadHasObTypeForDoc(doc, 'PRE_OB_ZEPTO'))
                      .toList();
                  final postObLeads = cardVisibleLeads
                      .where((doc) => _leadHasObTypeForDoc(doc, 'POST_OB'))
                      .toList();
                  final trackerLeads = cardVisibleLeads
                      .where((doc) => _leadHasObTypeForDoc(doc, 'FOD_TRACKER'))
                      .toList();
                  final otherLeads = cardVisibleLeads.where((doc) {
                    final primaryType = _detectObTypeForDoc(doc);
                    return primaryType != 'PRE_OB' &&
                        primaryType != 'PRE_OB_ZEPTO' &&
                        primaryType != 'POST_OB' &&
                        primaryType != 'FOD_TRACKER';
                  }).toList();

                  final sectionWidgets = <Widget>[];

                  void addSection(Widget section) {
                    if (sectionWidgets.isNotEmpty) {
                      sectionWidgets
                          .add(SizedBox(height: isMobileCompact ? 8 : 10));
                    }
                    sectionWidgets.add(section);
                  }

                  if (preObLeads.isNotEmpty) {
                    addSection(
                      buildTypeSection(
                        title: 'PRE OB Section',
                        accentColor: const Color(0xFF7C3AED),
                        sectionLeads: preObLeads,
                        obTypeContext: 'PRE_OB',
                      ),
                    );
                  }
                  if (postObLeads.isNotEmpty) {
                    addSection(
                      buildTypeSection(
                        title: 'POST OB Section',
                        accentColor: const Color(0xFF0E7490),
                        sectionLeads: postObLeads,
                        obTypeContext: 'POST_OB',
                      ),
                    );
                  }
                  if (preObZeptoLeads.isNotEmpty) {
                    addSection(
                      buildTypeSection(
                        title: 'PRE OB ZEPTO Section',
                        accentColor: const Color(0xFF0F766E),
                        sectionLeads: preObZeptoLeads,
                        obTypeContext: 'PRE_OB_ZEPTO',
                      ),
                    );
                  }
                  if (trackerLeads.isNotEmpty) {
                    addSection(
                      buildTypeSection(
                        title: 'FOD TRACKER Section',
                        accentColor: const Color(0xFFB45309),
                        sectionLeads: trackerLeads,
                        obTypeContext: 'FOD_TRACKER',
                      ),
                    );
                  }
                  if (otherLeads.isNotEmpty) {
                    addSection(
                      buildTypeSection(
                        title: 'Other Leads',
                        accentColor: const Color(0xFF475569),
                        sectionLeads: otherLeads,
                      ),
                    );
                  }

                  if (sectionWidgets.isNotEmpty) {
                    cardListWidget = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: sectionWidgets,
                    );
                  }
                } else if (_obTypeFilter == 'POST_OB') {
                  cardListWidget = buildTypeSection(
                    title: 'POST OB Section',
                    accentColor: const Color(0xFF0E7490),
                    sectionLeads: cardVisibleLeads,
                    obTypeContext: 'POST_OB',
                  );
                } else if (_obTypeFilter == 'PRE_OB') {
                  cardListWidget = buildTypeSection(
                    title: 'PRE OB Section',
                    accentColor: const Color(0xFF7C3AED),
                    sectionLeads: cardVisibleLeads,
                    obTypeContext: 'PRE_OB',
                  );
                } else if (_obTypeFilter == 'PRE_OB_ZEPTO') {
                  cardListWidget = buildTypeSection(
                    title: 'PRE OB ZEPTO Section',
                    accentColor: const Color(0xFF0F766E),
                    sectionLeads: cardVisibleLeads,
                    obTypeContext: 'PRE_OB_ZEPTO',
                  );
                } else if (_obTypeFilter == 'FOD_TRACKER') {
                  cardListWidget = buildTypeSection(
                    title: 'FOD TRACKER Section',
                    accentColor: const Color(0xFFB45309),
                    sectionLeads: cardVisibleLeads,
                    obTypeContext: 'FOD_TRACKER',
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cardListWidget,
                    const SizedBox(height: 8),
                    Text(
                      'Rows: ${cardStart + 1}-$cardEnd of ${leads.length} • Page ${safeCardPage + 1}/$totalCardPages',
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: safeCardPage <= 0
                              ? null
                              : () => _setCardPage(safeCardPage - 1),
                          icon: const Icon(Icons.chevron_left_rounded),
                          label: const Text('Prev'),
                        ),
                        OutlinedButton.icon(
                          onPressed: safeCardPage >= cardMaxPage
                              ? null
                              : () => _setCardPage(safeCardPage + 1),
                          icon: const Icon(Icons.chevron_right_rounded),
                          label: const Text('Next'),
                        ),
                        SizedBox(
                          width: isMobileCompact ? 132 : 160,
                          child: DropdownButtonFormField<int>(
                            initialValue: cardRowsPerPage,
                            isDense: true,
                            decoration: const InputDecoration(
                              labelText: 'Rows/Page',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                            ),
                            items: _cardRowsPerPageOptions
                                .map(
                                  (value) => DropdownMenuItem<int>(
                                    value: value,
                                    child: Text('$value'),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              if (value == null) {
                                return;
                              }
                              _setCardRowsPerPage(value);
                            },
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openCardPageJumpDialog(
                              totalPages: totalCardPages),
                          icon: const Icon(Icons.find_replace_rounded),
                          label: const Text('Jump Page'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Builder(
                      builder: (context) {
                        final pageIndexes = <int>{0, cardMaxPage, safeCardPage};
                        for (var i = safeCardPage - 2;
                            i <= safeCardPage + 2;
                            i++) {
                          if (i >= 0 && i <= cardMaxPage) {
                            pageIndexes.add(i);
                          }
                        }
                        final sortedPages = pageIndexes.toList()..sort();
                        return Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: sortedPages.map((pageIndex) {
                            final selected = pageIndex == safeCardPage;
                            return ChoiceChip(
                              selected: selected,
                              showCheckmark: false,
                              label: Text('${pageIndex + 1}'),
                              onSelected: (_) => _setCardPage(pageIndex),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _excelLeadsTable(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> leads,
  ) {
    final headers = _leadExportHeaders(leads);
    final hasPostObRows = leads.any(
      (doc) => _leadHasObTypeForDoc(doc, 'POST_OB'),
    );
    final tableHeaders = <String>['__actions__', ...headers];
    if (hasPostObRows && !tableHeaders.contains('post_ob_sequence')) {
      tableHeaders.add('post_ob_sequence');
    }
    final scrollableHeaders =
        tableHeaders.where((header) => header != '__actions__').toList();
    final total = leads.length;
    final rowsPerPage = _excelRowsPerPageOptions.contains(_excelRowsPerPage)
        ? _excelRowsPerPage
        : _excelRowsPerPageOptions.first;
    final maxPage = total == 0 ? 0 : ((total - 1) ~/ rowsPerPage);
    final safePage = _excelPage.clamp(0, maxPage);

    if (safePage != _excelPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _excelPage = safePage;
        });
      });
    }

    final start = total == 0 ? 0 : safePage * rowsPerPage;
    final end = total == 0 ? 0 : math.min(start + rowsPerPage, total);
    final fromLabel = total == 0 ? 0 : (start + 1);
    final pageLeads = total == 0
        ? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]
        : leads.sublist(start, end);
    final hasPrev = safePage > 0;
    final hasNext = safePage < maxPage;
    final bodyViewportHeight = math.min(
      520.0,
      math.max(180.0, pageLeads.length * 44.0),
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDBEAFE),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Excel Grid View',
                  style: TextStyle(
                    color: Color(0xFF1E3A8A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<int>(
                  initialValue: rowsPerPage,
                  decoration: const InputDecoration(
                    labelText: 'Rows per page',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                  items: _excelRowsPerPageOptions
                      .map(
                        (value) => DropdownMenuItem<int>(
                          value: value,
                          child: Text('$value rows'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setState(() {
                      _excelRowsPerPage = value;
                      _excelPage = 0;
                    });
                  },
                ),
              ),
              Text(
                'Rows: $fromLabel-$end of $total',
                style: const TextStyle(
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
              ),
              IconButton.outlined(
                tooltip: 'Previous',
                onPressed: hasPrev
                    ? () {
                        setState(() {
                          _excelPage -= 1;
                        });
                      }
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton.outlined(
                tooltip: 'Next',
                onPressed: hasNext
                    ? () {
                        setState(() {
                          _excelPage += 1;
                        });
                      }
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (pageLeads.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'No rows to show in Excel view.',
                style: TextStyle(color: Color(0xFF64748B)),
              ),
            )
          else
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDBE5F3)),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        decoration: const BoxDecoration(
                          border: Border(
                            right: BorderSide(color: Color(0xFFDBE5F3)),
                            bottom: BorderSide(color: Color(0xFFDBE5F3)),
                          ),
                        ),
                        child: DataTable(
                          headingRowHeight: 38,
                          horizontalMargin: 2,
                          columnSpacing: 4,
                          columns: [
                            DataColumn(
                              label: SizedBox(
                                width: _excelColumnWidth('__actions__'),
                                child: const Text(
                                  'Actions',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          rows: const [],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          controller: _excelHeaderHorizontalController,
                          scrollDirection: Axis.horizontal,
                          child: Container(
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: Color(0xFFDBE5F3)),
                              ),
                            ),
                            child: DataTable(
                              headingRowHeight: 38,
                              horizontalMargin: 2,
                              columnSpacing: 10,
                              columns: scrollableHeaders
                                  .map(
                                    (header) => DataColumn(
                                      label: SizedBox(
                                        width: _excelColumnWidth(header),
                                        child: Text(
                                          header == 'post_ob_sequence'
                                              ? 'Post OB Data (Sequence)'
                                              : header,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF0F172A),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              rows: const [],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: bodyViewportHeight,
                    child: SingleChildScrollView(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            decoration: const BoxDecoration(
                              border: Border(
                                right: BorderSide(color: Color(0xFFDBE5F3)),
                              ),
                            ),
                            child: DataTable(
                              headingRowHeight: 0,
                              dataRowMinHeight: 44,
                              dataRowMaxHeight: 44,
                              horizontalMargin: 2,
                              columnSpacing: 4,
                              columns: const [
                                DataColumn(label: SizedBox.shrink()),
                              ],
                              rows: pageLeads
                                  .map(
                                    (doc) => DataRow(
                                      cells: [
                                        DataCell(
                                          _excelLeadActions(
                                            doc,
                                            selectionEnabled: _canManageAll,
                                            selected: _selectedLeadIds
                                                .contains(doc.id),
                                            onSelectionChanged: (value) =>
                                                _toggleLeadSelection(
                                              doc.id,
                                              value,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              controller: _excelBodyHorizontalController,
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                headingRowHeight: 0,
                                dataRowMinHeight: 44,
                                dataRowMaxHeight: 44,
                                horizontalMargin: 2,
                                columnSpacing: 10,
                                columns: scrollableHeaders
                                    .map(
                                      (header) => DataColumn(
                                        label: SizedBox(
                                          width: _excelColumnWidth(header),
                                          child: const SizedBox.shrink(),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                rows: pageLeads.map((doc) {
                                  return DataRow(
                                    cells: scrollableHeaders.map((header) {
                                      final value = _excelLeadValue(
                                        doc: doc,
                                        header: header,
                                      );
                                      final display = _redactedValueForField(
                                        fieldKey: header,
                                        value: value,
                                      );
                                      return DataCell(
                                        SizedBox(
                                          width: _excelColumnWidth(header),
                                          child: Text(
                                            display.isEmpty ? '-' : display,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFF334155),
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  double _excelColumnWidth(String header) {
    if (header == '__actions__') {
      return 176;
    }
    if (header == 'company' ||
        header == 'blinkit_store_name' ||
        header == 'store_selected' ||
        header == 'store_name') {
      return 320;
    }
    if (header == 'post_ob_sequence') {
      return 520;
    }
    return 170;
  }

  String _excelLeadValue({
    required QueryDocumentSnapshot<Map<String, dynamic>> doc,
    required String header,
  }) {
    if (header == 'post_ob_sequence') {
      final data = doc.data();
      if (!_leadHasObTypeForDoc(doc, 'POST_OB')) {
        return '-';
      }
      return _postObInlineDataLine(data);
    }
    return _leadExportValue(doc: doc, key: header);
  }

  Widget _excelLeadActions(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    bool selectionEnabled = false,
    bool selected = false,
    ValueChanged<bool>? onSelectionChanged,
  }) {
    final data = doc.data();
    final leadId = doc.id;
    final phone = _text(data['phone'], fallback: '-');
    final customerName = _text(data['customerName'], fallback: leadId);
    final obType = _detectObTypeForDoc(doc);
    final isRemarkSaving = _savingRemarkLeadIds.contains(leadId);
    final isImportantLead = _isImportantLead(data);
    final isImportantSaving = _savingImportantLeadIds.contains(leadId);

    return SizedBox(
      width: 176,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selectionEnabled) ...[
            IconButton.outlined(
              tooltip: selected ? 'Unselect lead' : 'Select lead',
              onPressed: _saving || onSelectionChanged == null
                  ? null
                  : () => onSelectionChanged(!selected),
              icon: Icon(
                selected
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: 16,
                color: selected
                    ? const Color(0xFF1D4ED8)
                    : const Color(0xFF64748B),
              ),
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                minimumSize: const Size(22, 22),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(2),
              ),
            ),
            const SizedBox(width: 1),
          ],
          SizedBox(
            width: 62,
            height: 24,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1D4ED8),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                minimumSize: const Size(62, 24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: _saving || isRemarkSaving
                  ? null
                  : () => _openLogCallDialog(
                        leadId: leadId,
                        leadCustomerName: customerName,
                        leadPhone: phone,
                        leadContext: data,
                      ),
              child: Text(
                isRemarkSaving ? 'Saving' : 'Remark',
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 1),
          IconButton.outlined(
            tooltip: 'Call now',
            onPressed: _dialPhone(phone).isEmpty
                ? null
                : () => _callLead(
                      phone,
                      leadId: leadId,
                      leadCustomerName: customerName,
                      leadContext: data,
                    ),
            icon: const Icon(Icons.phone_in_talk_outlined, size: 14),
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              minimumSize: const Size(22, 22),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.all(2),
            ),
          ),
          if (obType == 'PRE_OB' ||
              obType == 'PRE_OB_ZEPTO' ||
              obType == 'POST_OB') ...[
            const SizedBox(width: 1),
            IconButton.outlined(
              tooltip: (obType == 'PRE_OB' || obType == 'PRE_OB_ZEPTO')
                  ? 'WhatsApp (Interakt)'
                  : 'WhatsApp',
              onPressed: _whatsappPhone(phone).isEmpty
                  ? null
                  : () => _openWhatsAppMessageDialog(
                        customerName: customerName,
                        phoneRaw: phone,
                        obType: obType,
                      ),
              icon: const Icon(
                Icons.chat_outlined,
                color: Color(0xFF16A34A),
                size: 14,
              ),
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                minimumSize: const Size(22, 22),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(2),
              ),
            ),
          ],
          const SizedBox(width: 1),
          IconButton.outlined(
            tooltip: isImportantLead
                ? 'Remove from important leads'
                : 'Mark as important lead',
            onPressed: !_canManageAll || _saving || isImportantSaving
                ? null
                : () => _setLeadImportantFlag(
                      leadId: leadId,
                      customerName: customerName,
                      isImportant: !isImportantLead,
                    ),
            icon: isImportantSaving
                ? const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    isImportantLead
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 14,
                    color: isImportantLead
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF64748B),
                  ),
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              minimumSize: const Size(22, 22),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.all(2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _callLogTile(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    bool compact = false,
  }) {
    final data = doc.data();
    final leadId = _text(data['leadId']);
    final name = _text(
      data['leadCustomerName'],
      fallback: leadId,
    );
    final outcomeRaw = _normalizedStatus(
      _text(data['outcome'], fallback: '-'),
    );
    final outcome = _displayStatus(outcomeRaw);
    final outcomeColor = _statusColor(outcomeRaw);
    final sec = _intValue(data['durationSec']);
    final agent = _text(data['agentName'], fallback: '-');
    final safeAgent = _looksLikePhoneValue(agent) ? '-' : agent;
    final remark = _text(data['notes'], fallback: '-');
    final leadPhone = _text(data['leadPhone']);
    final canCall = _dialPhone(leadPhone).isNotEmpty;
    final callAt = _toDate(data['callAt']);
    final recordingUrl = _text(data['recordingUrl']);
    final recordingFileName = _text(
      data['recordingFileName'],
      fallback: 'Call recording',
    );
    final logCopyText = _callLogCopyPayload(
      name: name,
      outcome: outcome,
      agent: safeAgent,
      notes: remark,
      callAt: callAt,
      durationSec: sec,
      recordingUrl: recordingUrl,
    );

    return Container(
      padding: EdgeInsets.all(compact ? 9 : 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDBE5F3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(compact ? 7 : 8),
            decoration: BoxDecoration(
              color: outcomeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _statusIcon(outcomeRaw),
              color: outcomeColor,
              size: compact ? 16 : 17,
            ),
          ),
          SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w700,
                    fontSize: compact ? 13 : 14,
                  ),
                ),
                SizedBox(height: compact ? 3 : 4),
                if (safeAgent != '-') ...[
                  Text(
                    'Agent: $safeAgent',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: compact ? 11 : 12,
                    ),
                  ),
                ],
                Text(
                  'Remark: $remark',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFF475569),
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${_dateTimeLabel(callAt)} | Duration: ${_durationLabel(sec)}',
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: compact ? 11 : 12,
                  ),
                ),
                if (recordingUrl.isNotEmpty) ...[
                  SizedBox(height: compact ? 3 : 4),
                  Text(
                    'Recording: $recordingFileName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFF1D4ED8),
                      fontSize: compact ? 11 : 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: compact ? 6 : 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton.outlined(
                tooltip: 'Copy log data',
                onPressed: () => _copyDataToClipboard(
                  logCopyText,
                  successMessage: 'Call log data copy ho gaya.',
                ),
                icon: const Icon(Icons.content_copy_rounded, size: 18),
                visualDensity: VisualDensity.compact,
              ),
              SizedBox(height: compact ? 3 : 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  SizedBox(
                    width: compact ? 68 : 78,
                    height: compact ? 28 : 30,
                    child: OutlinedButton.icon(
                      onPressed: canCall
                          ? () => _callLead(
                                leadPhone,
                                leadId: leadId,
                                leadCustomerName: name,
                                leadContext: data,
                              )
                          : null,
                      icon: const Icon(Icons.call_outlined, size: 14),
                      label: const Text('Call'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: compact ? 82 : 94,
                    height: compact ? 28 : 30,
                    child: OutlinedButton.icon(
                      onPressed: _saving ||
                              leadId.isEmpty ||
                              _savingRemarkLeadIds.contains(leadId)
                          ? null
                          : () => _openLogCallDialog(
                                leadId: leadId,
                                leadCustomerName: name,
                                leadPhone: leadPhone,
                                leadContext: data,
                              ),
                      icon: _savingRemarkLeadIds.contains(leadId)
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.edit_note_rounded, size: 14),
                      label: Text(
                        _savingRemarkLeadIds.contains(leadId)
                            ? 'Saving'
                            : 'Remark',
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: compact ? 4 : 5),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 7 : 8,
                  vertical: compact ? 4 : 5,
                ),
                decoration: BoxDecoration(
                  color: outcomeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  outcome,
                  style: TextStyle(
                    color: outcomeColor,
                    fontWeight: FontWeight.w700,
                    fontSize: compact ? 10 : 11,
                  ),
                ),
              ),
              if (recordingUrl.isNotEmpty) ...[
                SizedBox(height: compact ? 4 : 6),
                IconButton.outlined(
                  tooltip: 'Play recording',
                  onPressed: () => _openCallRecording(recordingUrl),
                  icon: const Icon(
                    Icons.play_circle_fill_rounded,
                    size: 20,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget? _agentLiveCallStatusCard(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> logs,
  ) {
    if (!_canManageAll) {
      return null;
    }

    final latestByAgent = <String, Map<String, dynamic>>{};
    for (final doc in logs) {
      final data = doc.data();
      final agentId = _text(data['agentId']);
      final agentName = _text(data['agentName'], fallback: agentId);
      if (agentName.isEmpty) {
        continue;
      }
      final callAt = _toDate(data['callAt']) ?? _toDate(data['createdAt']);
      if (callAt == null) {
        continue;
      }
      final key = agentId.isEmpty ? agentName : agentId;
      final existing = latestByAgent[key];
      final existingAt = existing == null
          ? null
          : (_toDate(existing['callAt']) ?? _toDate(existing['createdAt']));
      if (existingAt != null && !callAt.isAfter(existingAt)) {
        continue;
      }
      latestByAgent[key] = <String, dynamic>{
        ...data,
        'agentNameSafe': _looksLikePhoneValue(agentName) ? '-' : agentName,
      };
    }

    if (latestByAgent.isEmpty) {
      return null;
    }

    final items = latestByAgent.values.toList()
      ..sort((a, b) {
        final left = _toDate(a['callAt']) ?? _toDate(a['createdAt']);
        final right = _toDate(b['callAt']) ?? _toDate(b['createdAt']);
        final leftMs = left?.millisecondsSinceEpoch ?? 0;
        final rightMs = right?.millisecondsSinceEpoch ?? 0;
        return rightMs.compareTo(leftMs);
      });
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final visibleItems = items.take(isCompact ? 6 : 10).toList(growable: false);

    return Container(
      padding: EdgeInsets.all(isCompact ? 10 : 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isCompact ? 14 : 18),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Live Agent Call Status',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 15 : 17,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'हर एजेंट की आख़िरी कॉल का समय और करंट कॉल आउटकम यहां दिखता है।',
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: isCompact ? 12 : 13,
            ),
          ),
          const SizedBox(height: 8),
          ...visibleItems.map((item) {
            final callAt =
                _toDate(item['callAt']) ?? _toDate(item['createdAt']);
            final outcome = _normalizedStatus(
              _text(item['outcome'], fallback: 'NEW'),
            );
            final outcomeColor = _statusColor(outcome);
            final agentName = _text(
              item['agentNameSafe'],
              fallback: _text(item['agentName'], fallback: '-'),
            );
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFDBE5F3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      agentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF0F172A),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    _dateTimeLabel(callAt),
                    style: TextStyle(
                      color: const Color(0xFF475569),
                      fontWeight: FontWeight.w600,
                      fontSize: isCompact ? 11 : 12,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: outcomeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _displayStatus(outcome),
                      style: TextStyle(
                        color: outcomeColor,
                        fontWeight: FontWeight.w700,
                        fontSize: isCompact ? 10 : 11,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildBodyForLeadDocs({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> rawLeadDocs,
    QuerySnapshot<Map<String, dynamic>>? sourceSnapshot,
    required int callLogStreamLimit,
  }) {
    final mobileSyncProgressCard = _mobileLeadSyncProgressCard();
    final mobileOnDemandPanel = _mobileOnDemandDataLoadCard();
    final supportsSharedDataOwnerFilter = _supportsSharedDataOwnerFilter;
    var permissionScopedLeadDocs = rawLeadDocs.toList();
    if (supportsSharedDataOwnerFilter &&
        !_canManageAll &&
        !_crmCrossEmployeeWorkAll) {
      final visibleAssignees = _visibleSharedDataOwnerIds()
          .map((token) {
            final resolvedUid = _resolveAssigneeUidToken(token);
            return resolvedUid.isNotEmpty ? resolvedUid : token.trim();
          })
          .where((token) => token.isNotEmpty)
          .toList(growable: false);
      permissionScopedLeadDocs = permissionScopedLeadDocs.where((doc) {
        for (final ownerUid in visibleAssignees) {
          if (_matchesSelectedOwnerForDoc(
            doc,
            selectedOwnerUid: ownerUid,
            obTypeFilter: 'ALL',
          )) {
            return true;
          }
        }
        return false;
      }).toList();
    }
    final sharedDataOwnerOptions = supportsSharedDataOwnerFilter
        ? _sharedOwnerOptionsForDocs(
            permissionScopedLeadDocs,
            sourceSnapshotKey: sourceSnapshot,
          )
        : const <_CrmDataOwnerFilterOption>[];
    final selectedSharedDataOwnerUid = supportsSharedDataOwnerFilter
        ? _effectiveSharedDataOwnerUid(sharedDataOwnerOptions)
        : '';
    final requiresSharedOwnerSelection = !_canManageAll &&
        _employeeHasSharedDataAccess &&
        selectedSharedDataOwnerUid.trim().isEmpty;
    var leadDocs = requiresSharedOwnerSelection
        ? <QueryDocumentSnapshot<Map<String, dynamic>>>[]
        : supportsSharedDataOwnerFilter && selectedSharedDataOwnerUid.isNotEmpty
            ? _filterBySharedDataOwner(
                permissionScopedLeadDocs,
                selectedSharedDataOwnerUid,
              )
            : permissionScopedLeadDocs;
    if (leadDocs.isNotEmpty) {
      leadDocs = leadDocs.where((doc) {
        final primaryObType = _detectObTypeForDoc(doc);
        return _obTypeMatchesFilterValue(
          actualObType: primaryObType,
          filterObType: _obAccessType,
          includePreObFamily: true,
        );
      }).toList(growable: false);
    }
    final configuredProjects = _enabledCrmProjects();
    final useDeferredProjectCounts = kIsWeb && _webLazyLoadEnabled;
    final projectCounts = <String, int>{};
    if (useDeferredProjectCounts) {
      projectCounts.addAll(_webProjectCounts);
      if (projectCounts.isEmpty) {
        for (final project in configuredProjects) {
          projectCounts[project.id] = 0;
        }
        if (configuredProjects.isEmpty || _needsVirtualProjectType('BLINKIT')) {
          final deferredZeptoProjectCount =
              _webObTypeCounts['PRE_OB_ZEPTO'] ?? 0;
          final deferredBlinkitProjectCount =
              math.max(0, _webTotalLeadCount - deferredZeptoProjectCount);
          projectCounts['BLINKIT'] = deferredBlinkitProjectCount;
        }
        if (configuredProjects.isEmpty || _needsVirtualProjectType('ZEPTO')) {
          projectCounts['ZEPTO'] = _webObTypeCounts['PRE_OB_ZEPTO'] ?? 0;
        }
      }
    } else {
      if (configuredProjects.isEmpty || _needsVirtualProjectType('BLINKIT')) {
        projectCounts['BLINKIT'] = leadDocs
            .where((doc) =>
                _matchesProjectFilterForDoc(doc, projectFilter: 'BLINKIT'))
            .length;
      }
      if (configuredProjects.isEmpty || _needsVirtualProjectType('ZEPTO')) {
        projectCounts['ZEPTO'] = leadDocs
            .where(
              (doc) => _matchesProjectFilterForDoc(doc, projectFilter: 'ZEPTO'),
            )
            .length;
      }
      for (final project in configuredProjects) {
        projectCounts[project.id] = leadDocs
            .where((doc) =>
                _matchesProjectFilterForDoc(doc, projectFilter: project.id))
            .length;
      }
    }
    leadDocs = leadDocs
        .where((doc) => _matchesProjectFilterForDoc(doc))
        .toList(growable: false);
    final projectSwitchCard =
        _crmProjectSwitchCard(projectCounts: projectCounts);
    _syncWebLeadCachePolicy(leadDocs.length);
    final leadDocsCacheKey = _docsListCacheKey(leadDocs);
    if (_lastPrunedLeadDocsCacheKey != leadDocsCacheKey) {
      _pruneLeadCaches(leadDocs);
      _lastPrunedLeadDocsCacheKey = leadDocsCacheKey;
    }
    final useDeferredCountsOnly =
        _shouldUseMobileDeferredCounts || (kIsWeb && _webLazyLoadEnabled);
    final leadSummary = useDeferredCountsOnly
        ? const _LeadSummarySnapshot()
        : _leadSummaryForDocs(
            leadDocs,
            sourceSnapshotKey: sourceSnapshot,
          );
    final deferredStatusCounts = <String, int>{
      for (final status in _statusFilters)
        if (status != 'ALL') status: _webStatusCounts[status] ?? 0,
    };
    final now = DateTime.now();
    final statusCounts =
        useDeferredCountsOnly ? deferredStatusCounts : leadSummary.statusCounts;
    final fresh =
        useDeferredCountsOnly ? (statusCounts['NEW'] ?? 0) : leadSummary.fresh;
    final dueFollowUps = useDeferredCountsOnly ? 0 : leadSummary.dueFollowUps;
    final connected = useDeferredCountsOnly
        ? (statusCounts['CONNECTED'] ?? 0)
        : leadSummary.connected;
    final interestedCount = useDeferredCountsOnly
        ? (statusCounts['INTERESTED'] ?? 0)
        : leadSummary.interestedCount;
    final summaryTotal = useDeferredCountsOnly
        ? (_webTotalLeadCount > 0
            ? _webTotalLeadCount
            : statusCounts.values.fold<int>(0, (sum, value) => sum + value))
        : leadDocs.length;

    final leadFinderWidget = _leadFinderSection(
      statusCounts,
      leadDocs,
      sharedDataOwnerOptions: sharedDataOwnerOptions,
      selectedSharedDataOwnerUid: selectedSharedDataOwnerUid,
      sourceSnapshot: sourceSnapshot,
    );
    final Widget? leadStreamFastModeCard = null;
    final Widget? webOnDemandPanel = kIsWeb ? _webDeferredLoadPanel() : null;

    if (requiresSharedOwnerSelection) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          if (webOnDemandPanel != null) ...[
            webOnDemandPanel,
            const SizedBox(height: 8),
          ],
          if (mobileOnDemandPanel != null) ...[
            mobileOnDemandPanel,
            const SizedBox(height: 8),
          ],
          projectSwitchCard,
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDCE6F5)),
            ),
            child: const Text(
              'पहले Employee Data Filter से employee चुनें। उसके बाद ही selected employee का CRM data load होगा और actions start होंगे.',
              style: TextStyle(
                color: Color(0xFF334155),
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _employeeSharedDataGateCard(
            options: sharedDataOwnerOptions,
            selectedUid: selectedSharedDataOwnerUid,
          ),
        ],
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: CallingCrmService.callLogsStream(
        uid: _uid,
        role: _role,
        canManageAllOverride: _canManageAll,
        includeUnassignedAccess: _includeUnassignedAccessForCurrentUser(),
        limit: callLogStreamLimit,
      ),
      builder: (context, logSnapshot) {
        if (logSnapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _infoCard(
                icon: Icons.error_outline,
                title: 'Call logs load failed',
                subtitle: '${logSnapshot.error}',
                color: const Color(0xFFB91C1C),
              ),
            ),
          );
        }

        final visibleLeadIds = leadDocs.map((doc) => doc.id).toSet();
        final logs = (logSnapshot.data?.docs.toList() ?? const []).where((log) {
          final leadId = _text(log.data()['leadId']);
          return visibleLeadIds.contains(leadId);
        }).toList();
        _visibleCallLogsSnapshot = logs;
        final callLogsByLead =
            <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
        final remarkSequencesByLead = <String, List<Map<String, dynamic>>>{};
        for (final log in logs) {
          final logData = log.data();
          final leadId = _text(logData['leadId']);
          if (leadId.isEmpty) {
            continue;
          }
          callLogsByLead.putIfAbsent(
            leadId,
            () => <QueryDocumentSnapshot<Map<String, dynamic>>>[],
          );
          callLogsByLead[leadId]!.add(log);
          final notes = _text(logData['notes']);
          if (notes.isEmpty) {
            continue;
          }

          remarkSequencesByLead.putIfAbsent(
            leadId,
            () => <Map<String, dynamic>>[],
          );
          remarkSequencesByLead[leadId]!.add(<String, dynamic>{
            'notes': notes,
            'outcome': _text(logData['outcome'], fallback: '-'),
            'durationSec': _intValue(logData['durationSec']),
            'callAt': _toDate(logData['callAt']),
          });
        }

        for (final entry in remarkSequencesByLead.entries) {
          entry.value.sort((a, b) {
            final first = a['callAt'] as DateTime?;
            final second = b['callAt'] as DateTime?;
            if (first == null && second == null) {
              return 0;
            }
            if (first == null) {
              return 1;
            }
            if (second == null) {
              return -1;
            }
            return second.compareTo(first);
          });
        }
        for (final entry in callLogsByLead.entries) {
          entry.value.sort(
            (a, b) => _logSortScore(b.data()).compareTo(
              _logSortScore(a.data()),
            ),
          );
        }

        final agentLiveStatusCard = _agentLiveCallStatusCard(logs);

        final holdLeadsUntilChipSelection =
            _isEmployeeMobileOnDemandMode && !_mobileLeadQueryArmed;
        final leadsWidget = holdLeadsUntilChipSelection
            ? _onDemandChipSelectionHintCard()
            : _leadsSection(
                leadDocs,
                sourceSnapshot: sourceSnapshot,
                remarkSequencesByLead: remarkSequencesByLead,
                callLogsByLead: callLogsByLead,
              );

        var todayCalls = 0;
        var todayConnectedCalls = 0;
        var todayNoAnswerCalls = 0;
        var todayFollowUpCalls = 0;
        var todayInterestedCalls = 0;
        var todayNotInterestedCalls = 0;
        var todayCallbackCalls = 0;
        var todayRemarksAdded = 0;
        final todayTouchedLeadIds = <String>{};
        for (final doc in logs) {
          final logData = doc.data();
          final callAt = _toDate(logData['callAt']);
          if (callAt == null) {
            continue;
          }
          if (callAt.year == now.year &&
              callAt.month == now.month &&
              callAt.day == now.day) {
            todayCalls += 1;
            final logLeadId = _text(logData['leadId']);
            if (logLeadId.isNotEmpty) {
              todayTouchedLeadIds.add(logLeadId);
            }
            if (_text(logData['notes']).isNotEmpty) {
              todayRemarksAdded += 1;
            }
            final outcome = _normalizedStatus(
              _text(logData['outcome'], fallback: 'NEW'),
            );
            if (outcome == 'CONNECTED') {
              todayConnectedCalls += 1;
            } else if (outcome == 'NO_ANSWER') {
              todayNoAnswerCalls += 1;
            } else if (outcome == 'CALL_NOT_CONNECTED') {
              todayNoAnswerCalls += 1;
            } else if (outcome == 'FOLLOW_UP') {
              todayFollowUpCalls += 1;
            } else if (outcome == 'INTERESTED') {
              todayInterestedCalls += 1;
            } else if (outcome == 'NOT_INTERESTED') {
              todayNotInterestedCalls += 1;
            } else if (outcome == 'CALLBACK') {
              todayCallbackCalls += 1;
            }
          }
        }

        final conversionRate =
            leadDocs.isEmpty ? 0.0 : (interestedCount * 100) / leadDocs.length;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 1180;
            if (isWide) {
              return NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  _handleLazyDataLoadOnScroll(notification);
                  return false;
                },
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  child: Column(
                    children: [
                      if (webOnDemandPanel != null) ...[
                        webOnDemandPanel,
                        const SizedBox(height: 10),
                      ],
                      if (mobileOnDemandPanel != null) ...[
                        mobileOnDemandPanel,
                        const SizedBox(height: 10),
                      ],
                      if (mobileSyncProgressCard != null) ...[
                        mobileSyncProgressCard,
                        const SizedBox(height: 10),
                      ],
                      projectSwitchCard,
                      const SizedBox(height: 10),
                      _summaryCard(
                        total: summaryTotal,
                        fresh: fresh,
                        dueFollowUps: dueFollowUps,
                        todayCalls: todayCalls,
                        connected: connected,
                        interestedCount: interestedCount,
                        conversionRate: conversionRate,
                      ),
                      const SizedBox(height: 10),
                      _todayWorkSummaryCard(
                        todayCalls: todayCalls,
                        todayConnected: todayConnectedCalls,
                        todayNoAnswer: todayNoAnswerCalls,
                        todayFollowUp: todayFollowUpCalls,
                        todayInterested: todayInterestedCalls,
                        todayNotInterested: todayNotInterestedCalls,
                        todayCallback: todayCallbackCalls,
                        todayRemarks: todayRemarksAdded,
                        todayTouchedLeads: todayTouchedLeadIds.length,
                      ),
                      if (agentLiveStatusCard != null) ...[
                        const SizedBox(height: 12),
                        agentLiveStatusCard,
                      ],
                      const SizedBox(height: 12),
                      _pipelineSection(statusCounts),
                      const SizedBox(height: 12),
                      leadFinderWidget,
                      if (leadStreamFastModeCard != null) ...[
                        const SizedBox(height: 10),
                        leadStreamFastModeCard,
                      ],
                      const SizedBox(height: 12),
                      leadsWidget,
                    ],
                  ),
                ),
              );
            }

            return NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                _handleLazyDataLoadOnScroll(notification);
                return false;
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                children: [
                  if (webOnDemandPanel != null) ...[
                    webOnDemandPanel,
                    const SizedBox(height: 8),
                  ],
                  if (mobileOnDemandPanel != null) ...[
                    mobileOnDemandPanel,
                    const SizedBox(height: 8),
                  ],
                  if (mobileSyncProgressCard != null) ...[
                    mobileSyncProgressCard,
                    const SizedBox(height: 8),
                  ],
                  projectSwitchCard,
                  const SizedBox(height: 8),
                  _summaryCard(
                    total: summaryTotal,
                    fresh: fresh,
                    dueFollowUps: dueFollowUps,
                    todayCalls: todayCalls,
                    connected: connected,
                    interestedCount: interestedCount,
                    conversionRate: conversionRate,
                  ),
                  const SizedBox(height: 8),
                  _todayWorkSummaryCard(
                    todayCalls: todayCalls,
                    todayConnected: todayConnectedCalls,
                    todayNoAnswer: todayNoAnswerCalls,
                    todayFollowUp: todayFollowUpCalls,
                    todayInterested: todayInterestedCalls,
                    todayNotInterested: todayNotInterestedCalls,
                    todayCallback: todayCallbackCalls,
                    todayRemarks: todayRemarksAdded,
                    todayTouchedLeads: todayTouchedLeadIds.length,
                  ),
                  if (agentLiveStatusCard != null) ...[
                    const SizedBox(height: 10),
                    agentLiveStatusCard,
                  ],
                  const SizedBox(height: 10),
                  _pipelineSection(statusCounts),
                  const SizedBox(height: 10),
                  leadFinderWidget,
                  if (leadStreamFastModeCard != null) ...[
                    const SizedBox(height: 8),
                    leadStreamFastModeCard,
                  ],
                  const SizedBox(height: 10),
                  leadsWidget,
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _employeeSharedDataGateCard({
    required List<_CrmDataOwnerFilterOption> options,
    required String selectedUid,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final visibleOptions = options
        .where((item) => item.uid != _allDataOwnerFilterUid)
        .toList(growable: false);
    final safeSelectedUid = selectedUid.trim();

    void selectOwnerAndOpen(String rawUid) {
      final resolvedUid = _resolveAssigneeUidToken(rawUid);
      final nextUid = resolvedUid.isNotEmpty ? resolvedUid : rawUid;
      final currentToken = _currentSharedOwnerSelectionToken();
      if (nextUid.trim().isEmpty || nextUid == currentToken) {
        return;
      }
      setState(() {
        _sharedDataOwnerFilterUid = nextUid;
        _activeSharedDataOwnerUid = nextUid;
        _statusFilter = 'ALL';
        _assignmentCategoryFilter = 'ALL';
        _obTypeFilter = _obAccessType == 'ALL' ? 'ALL' : _obAccessType;
        _postObRemarkFilter = 'ALL';
        _activeProjectChipId = '';
        _searchController.clear();
        _searchQuery = '';
        _bulkSearchRaw = '';
        _bulkSearchTokens = <String>{};
        _excelPage = 0;
        _cardPage = 0;
        _mobileLeadQueryArmed = false;
        _resetMobilePagedLeadState(loading: false);
        _mobilePagedLeadCountingTotal = true;
      });
      unawaited(_loadWebDeferredFilterCounts(manual: true));
      unawaited(_persistMobileLeadResumeState());
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Employee Data Filter',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 14 : 15,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Agent par tap karke uska CRM खोलें। Total count yahi dikhega.',
                  style: TextStyle(
                    color: const Color(0xFF475569),
                    fontWeight: FontWeight.w600,
                    fontSize: isCompact ? 11 : 12,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh counts',
                onPressed: _sharedOwnerCountsLoading
                    ? null
                    : _loadSharedOwnerLeadCounts,
                icon: _sharedOwnerCountsLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (visibleOptions.isNotEmpty)
            ...visibleOptions.map((option) {
              final resolvedUid = _resolveAssigneeUidToken(option.uid);
              final ownerUid =
                  resolvedUid.isNotEmpty ? resolvedUid : option.uid;
              final count = _sharedOwnerLeadCounts[ownerUid] ??
                  _sharedOwnerLeadCounts[option.uid] ??
                  0;
              final selected =
                  safeSelectedUid == ownerUid || safeSelectedUid == option.uid;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _saving ? null : () => selectOwnerAndOpen(option.uid),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFF8FAFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFF3B82F6)
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                option.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: const Color(0xFF0F172A),
                                  fontWeight: FontWeight.w800,
                                  fontSize: isCompact ? 12 : 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Total Leads: $count',
                                style: TextStyle(
                                  color: const Color(0xFF475569),
                                  fontWeight: FontWeight.w700,
                                  fontSize: isCompact ? 11 : 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1D4ED8),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Open',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            })
          else
            const Text(
              'Shared employee options available nahi hain. Admin se access verify karayein.',
              style: TextStyle(
                color: Color(0xFFB91C1C),
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _projectSwitchItems({
    required Map<String, int> projectCounts,
  }) {
    final configuredProjects = _enabledCrmProjects();
    const palette = <Color>[
      Color(0xFF1D4ED8),
      Color(0xFF0F766E),
      Color(0xFF7C3AED),
      Color(0xFFB45309),
      Color(0xFF0E7490),
      Color(0xFF166534),
    ];
    final items = configuredProjects.asMap().entries.map((entry) {
      final index = entry.key;
      final project = entry.value;
      final color = palette[index % palette.length];
      return <String, dynamic>{
        'key': project.id,
        'label': project.name.trim().isEmpty ? project.id : project.name,
        'count': projectCounts[project.id] ?? 0,
        'color': color,
      };
    }).toList(growable: true);
    if (_needsVirtualProjectType('BLINKIT')) {
      items.insert(
        0,
        <String, dynamic>{
          'key': 'BLINKIT',
          'label': 'BLINKIT PROJECT',
          'count': projectCounts['BLINKIT'] ?? 0,
          'color': const Color(0xFF1D4ED8),
        },
      );
    }
    if (_needsVirtualProjectType('ZEPTO')) {
      items.add(
        <String, dynamic>{
          'key': 'ZEPTO',
          'label': 'ZEPTO PROJECT',
          'count': projectCounts['ZEPTO'] ?? 0,
          'color': const Color(0xFF0F766E),
        },
      );
    }
    if (items.isEmpty) {
      items.addAll(<Map<String, dynamic>>[
        <String, dynamic>{
          'key': 'BLINKIT',
          'label': 'BLINKIT PROJECT',
          'count': projectCounts['BLINKIT'] ?? 0,
          'color': const Color(0xFF1D4ED8),
        },
        <String, dynamic>{
          'key': 'ZEPTO',
          'label': 'ZEPTO PROJECT',
          'count': projectCounts['ZEPTO'] ?? 0,
          'color': const Color(0xFF0F766E),
        },
      ]);
    }
    return items;
  }

  Widget _crmProjectSwitchCard({
    required Map<String, int> projectCounts,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final selectedProject = _normalizedCrmProjectFilter(_crmProjectFilter);
    final projects = _projectSwitchItems(projectCounts: projectCounts);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE6F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Project View',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: isCompact ? 14 : 15,
              color: const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: projects.map((item) {
              final key = item['key'] as String;
              final label = item['label'] as String;
              final count = item['count'] as int;
              final color = item['color'] as Color;
              final selected = selectedProject == key;
              return FilterChip(
                selected: selected,
                onSelected: (_) {
                  if (_crmProjectFilter == key) {
                    return;
                  }
                  setState(() {
                    _crmProjectFilter = key;
                    final configuredProject = _crmProjectById(key);
                    if (configuredProject != null) {
                      final effectiveProjectType =
                          _effectiveProjectTypeForConfig(configuredProject);
                      if (effectiveProjectType == 'ZEPTO') {
                        _obTypeFilter = 'PRE_OB_ZEPTO';
                      } else if (effectiveProjectType == 'BLINKIT' &&
                          _obTypeFilter == 'PRE_OB_ZEPTO') {
                        _obTypeFilter = 'ALL';
                      }
                    } else if (key == 'ZEPTO') {
                      _obTypeFilter = 'PRE_OB_ZEPTO';
                    } else if (_obTypeFilter == 'PRE_OB_ZEPTO') {
                      _obTypeFilter = 'ALL';
                    }
                    _statusFilter = 'ALL';
                    _assignmentCategoryFilter = 'ALL';
                    _postObRemarkFilter = 'ALL';
                    _activeProjectChipId = '';
                    _webProjectChipCounts = <String, int>{};
                    _excelPage = 0;
                    _cardPage = 0;
                    if (kIsWeb && _webLazyLoadEnabled) {
                      _webTotalLeadCountLoading = true;
                      _webFilterCountsLoading = true;
                    }
                  });
                  if (kIsWeb && _webLazyLoadEnabled) {
                    unawaited(_loadWebDeferredFilterCounts(manual: true));
                    _requestWebLeadLoad(resetLimit: true);
                  }
                  if (_isEmployeeMobileOnDemandMode) {
                    _requestMobileLeadLoadForCurrentFilters(
                      forceRemoteSync: false,
                    );
                  }
                },
                label: Text('$label ($count)'),
                side: BorderSide(
                  color: selected
                      ? color.withValues(alpha: 0.85)
                      : const Color(0xFFCBD5E1),
                ),
                selectedColor: color.withValues(alpha: 0.14),
                labelStyle: TextStyle(
                  color: selected ? color : const Color(0xFF475569),
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: isCompact ? 12 : 13,
                ),
                showCheckmark: false,
                visualDensity: isCompact ? VisualDensity.compact : null,
                materialTapTargetSize: isCompact
                    ? MaterialTapTargetSize.shrinkWrap
                    : MaterialTapTargetSize.padded,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final leadStreamLimit = _leadStreamLimitForCurrentUser();
    final isCompactViewport = MediaQuery.sizeOf(context).width < 420;
    final callLogStreamLimit = isCompactViewport ? 80 : 140;

    if (_isNativeMobilePlatform) {
      if (_mobilePagedLeadInitialLoading && _mobilePagedLeadDocs.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_mobilePagedLeadError.isNotEmpty && _mobilePagedLeadDocs.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: _infoCard(
              icon: Icons.error_outline,
              title: 'Leads load failed',
              subtitle: _mobilePagedLeadError,
              color: const Color(0xFFB91C1C),
            ),
          ),
        );
      }
      final isMobileSyncing =
          _mobilePagedLeadInitialLoading || _mobilePagedLeadLoadingMore;
      if (_canManageAll && isMobileSyncing) {
        return _mobileSyncingLightweightBody();
      }
      final content = _buildBodyForLeadDocs(
        rawLeadDocs: _mobilePagedLeadDocs,
        callLogStreamLimit: callLogStreamLimit,
      );
      return Stack(
        children: [
          content,
          if (_mobilePagedLeadLoadingMore && _mobilePagedLeadDocs.isNotEmpty)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2.2,
                color: const Color(0xFF1D4ED8),
                backgroundColor: Colors.transparent,
              ),
            ),
        ],
      );
    }

    if (kIsWeb && _webPagedLeadMode) {
      if (_webPagedLeadDocs.isEmpty) {
        return _webDeferredLoadCard();
      }
      final content = _buildBodyForLeadDocs(
        rawLeadDocs: _webPagedLeadDocs,
        callLogStreamLimit: callLogStreamLimit,
      );
      return Stack(
        children: [
          content,
          if (_webPagedLeadLoading)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2.2,
                color: const Color(0xFF1D4ED8),
                backgroundColor: Colors.transparent,
              ),
            ),
        ],
      );
    }

    if (_shouldDeferWebLeadStreamLoad) {
      return _webDeferredLoadCard();
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: CallingCrmService.leadsStream(
        uid: _uid,
        role: _role,
        canManageAllOverride: _canManageAll,
        includeUnassignedAccess: _includeUnassignedAccessForCurrentUser(),
        obTypeContext: _obTypeFilter,
        limit: leadStreamLimit,
      ),
      builder: (context, leadSnapshot) {
        if (leadSnapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _infoCard(
                icon: Icons.error_outline,
                title: 'Leads load failed',
                subtitle: '${leadSnapshot.error}',
                color: const Color(0xFFB91C1C),
              ),
            ),
          );
        }

        if (!leadSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        return _buildBodyForLeadDocs(
          rawLeadDocs: leadSnapshot.data!.docs.toList(),
          sourceSnapshot: leadSnapshot.data!,
          callLogStreamLimit: callLogStreamLimit,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompactTopBar = screenWidth < 760;
    final disableSelectionArea =
        defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS ||
            screenWidth < 700;
    return Scaffold(
      backgroundColor: const Color(0xFFEFF3FB),
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: isCompactTopBar ? 56 : 66,
        titleSpacing: isCompactTopBar ? 6 : null,
        title: isCompactTopBar
            ? const Text(
                'Calling CRM',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 22,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Calling CRM',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${_canManageAll ? 'Team Pipeline View' : _canWorkCrossEmployeeLeads ? (_crmCrossEmployeeWorkAll ? 'Shared Work View' : 'Custom Shared View') : 'My Calling Workspace'} | $_crmBuildTag',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFDBEAFE),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
        actions: isCompactTopBar
            ? [
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () => _loadContext(forceRemoteSync: true),
                  icon: const Icon(Icons.refresh_rounded),
                ),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (value) async {
                    switch (value) {
                      case 'dial_pad':
                        await _openLeadDialPad(
                          leadCustomerName: 'Manual Dial',
                          seedPhone: '',
                        );
                        break;
                      case 'call_logs':
                        _openAllCallLogsDialog(_visibleCallLogsSnapshot);
                        break;
                      case 'smartflo_records':
                        await _fetchSmartfloCallRecords();
                        break;
                      case 'smartflo_live':
                        await _fetchSmartfloLiveCalls();
                        break;
                      case 'smartflo_recordings':
                        await _fetchSmartfloRecordings();
                        break;
                      case 'smartflo_hangup':
                        await _openSmartfloHangupDialog();
                        break;
                      case 'bulk_search':
                        _openBulkSearchDialog();
                        break;
                      case 'bulk_upload':
                        _openBulkUploadDialog();
                        break;
                      case 'crm_builder':
                        await _openCrmProjectBuilder();
                        break;
                      case 'create_lead':
                        _openCreateLeadDialog();
                        break;
                      default:
                        break;
                    }
                  },
                  itemBuilder: (context) {
                    final items = <PopupMenuEntry<String>>[
                      const PopupMenuItem<String>(
                        value: 'dial_pad',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.dialpad_rounded),
                          title: Text('Dial Pad'),
                        ),
                      ),
                      const PopupMenuItem<String>(
                        value: 'call_logs',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.history_toggle_off_rounded),
                          title: Text('Call Logs'),
                        ),
                      ),
                    ];
                    if (_smartfloEnabled) {
                      items.addAll(const <PopupMenuEntry<String>>[
                        PopupMenuDivider(height: 8),
                        PopupMenuItem<String>(
                          value: 'smartflo_records',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.history_rounded),
                            title: Text('Smartflo Records'),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'smartflo_live',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.wifi_calling_rounded),
                            title: Text('Smartflo Live Calls'),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'smartflo_recordings',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.library_music_rounded),
                            title: Text('Smartflo Recordings'),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'smartflo_hangup',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.call_end_rounded),
                            title: Text('Smartflo Hangup'),
                          ),
                        ),
                      ]);
                    }
                    if (_canManageAll) {
                      items.addAll(const <PopupMenuEntry<String>>[
                        PopupMenuDivider(height: 8),
                        PopupMenuItem<String>(
                          value: 'bulk_search',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.manage_search_rounded),
                            title: Text('Bulk Search'),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'bulk_upload',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.upload_file_rounded),
                            title: Text('Bulk Upload Leads'),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'crm_builder',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.tune_rounded),
                            title: Text('CRM Builder'),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'create_lead',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.person_add_alt_1_rounded),
                            title: Text('Create Lead'),
                          ),
                        ),
                      ]);
                    }
                    return items;
                  },
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Dial Pad',
                  onPressed: () => _openLeadDialPad(
                    leadCustomerName: 'Manual Dial',
                    seedPhone: '',
                  ),
                  icon: const Icon(Icons.dialpad_rounded),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: () => _loadContext(forceRemoteSync: true),
                  icon: const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  tooltip: 'Call Logs',
                  onPressed: () =>
                      _openAllCallLogsDialog(_visibleCallLogsSnapshot),
                  icon: const Icon(Icons.history_toggle_off_rounded),
                ),
                if (_smartfloEnabled)
                  IconButton(
                    tooltip: 'Smartflo Call Records',
                    onPressed: _smartfloRecordsLoading
                        ? null
                        : _fetchSmartfloCallRecords,
                    icon: _smartfloRecordsLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.history_rounded),
                  ),
                if (_smartfloEnabled)
                  IconButton(
                    tooltip: 'Smartflo Live Calls',
                    onPressed: _smartfloLiveCallsLoading
                        ? null
                        : _fetchSmartfloLiveCalls,
                    icon: _smartfloLiveCallsLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_calling_rounded),
                  ),
                if (_smartfloEnabled)
                  IconButton(
                    tooltip: 'Smartflo Recordings',
                    onPressed: _smartfloRecordingsLoading
                        ? null
                        : _fetchSmartfloRecordings,
                    icon: _smartfloRecordingsLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.library_music_rounded),
                  ),
                if (_smartfloEnabled)
                  IconButton(
                    tooltip: 'Smartflo Hangup',
                    onPressed: _smartfloHangupLoading
                        ? null
                        : _openSmartfloHangupDialog,
                    icon: _smartfloHangupLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.call_end_rounded),
                  ),
                if (_canManageAll)
                  IconButton(
                    tooltip: 'Bulk Search',
                    onPressed: _openBulkSearchDialog,
                    icon: const Icon(Icons.manage_search_rounded),
                  ),
                if (_canManageAll)
                  IconButton(
                    tooltip: 'Bulk Upload Leads',
                    onPressed: _saving ? null : _openBulkUploadDialog,
                    icon: const Icon(Icons.upload_file_rounded),
                  ),
                if (_canManageAll)
                  IconButton(
                    tooltip: 'CRM Builder',
                    onPressed: _openCrmProjectBuilder,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                if (_canManageAll)
                  IconButton(
                    tooltip: 'Create Lead',
                    onPressed: _saving ? null : _openCreateLeadDialog,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                  ),
              ],
      ),
      floatingActionButton: _canManageAll
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : _openCreateLeadDialog,
              backgroundColor: const Color(0xFF1D4ED8),
              foregroundColor: Colors.white,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_call),
              label: Text(_saving ? 'Saving...' : 'Create Lead'),
            )
          : null,
      body: _loadingContext
          ? const Center(child: CircularProgressIndicator())
          : Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFEFF3FB), Color(0xFFF8FAFF)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: disableSelectionArea
                  ? _buildBody()
                  : SelectionArea(child: _buildBody()),
            ),
    );
  }
}
