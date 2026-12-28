import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/claim.dart';
import '../../services/auth_service.dart';
import '../../services/claims_service.dart';
import '../../theme/claims_theme.dart';
import '../../widgets/claims/claims_widgets.dart';
import 'claim_confirmation_screen.dart';

class ClaimReportScreen extends StatefulWidget {
  const ClaimReportScreen({super.key, required this.type});
  final ClaimType type;

  @override
  State<ClaimReportScreen> createState() => _ClaimReportScreenState();
}

class _ClaimReportScreenState extends State<ClaimReportScreen> {
  final _draft = ClaimDraft();
  final _auth = AuthService();
  final _scroll = ScrollController();
  int _step = 1;
  bool _showErrors = false;
  bool _submitting = false;
  String? _bannerError;

  static const _aircraftTypes = ['Airbus A320', 'Airbus A321', 'Boeing 737', 'Other'];
  static const _incidentCategories = [
    'Ground collision',
    'Foreign object damage',
    'Bird strike',
    'Weather',
    'Other',
  ];
  static const _majorCategories = [
    'Hull - serious damage',
    'Catastrophe',
    'Total loss',
    'Other',
  ];
  static const _phases = ['Taxi', 'Take-off', 'Climb', 'Cruise', 'Descent', 'Landing', 'Parked'];
  static const _statuses = [
    'Damaged - not airworthy',
    'Damaged - airworthy',
    'Unknown',
  ];
  static const _roles = ['Passenger', 'Crew', 'Ground staff', 'Third party'];
  static const _severities = ['Minor', 'Serious', 'Fatal'];
  static const _tpTypes = ['Company', 'Individual', 'Airport', 'Other'];

  @override
  void initState() {
    super.initState();
    _draft.type = widget.type;
    _prefill();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _prefill() async {
    final name = await _auth.getUserName();
    final email = await _auth.getUserEmail();
    final user = await _auth.getUserData();
    if (!mounted) return;
    setState(() {
      _draft.fullName = name;
      _draft.email = email;
      final airline = user?['airline'];
      if (airline is Map) {
        final n = airline['name'] ?? '';
        final c = airline['code'] ?? '';
        _draft.airline = c.toString().isEmpty ? n.toString() : '$n ($c)';
      }
    });
  }

  /// Six steps of data plus the review.
  int get _total => 7;

  String get _title {
    if (_step == _total) return 'Review';
    switch (_step) {
      case 1:
        return 'You';
      case 2:
        return 'When';
      default:
        return _stepTitle;
    }
  }

  String get _stepTitle {
    switch (widget.type) {
      case ClaimType.majorLoss:
        return const ['', '', '', 'Aircraft', 'Damage', 'Third party', 'Files'][_step];
      case ClaimType.incident:
        return const ['', '', '', 'Aircraft', 'Details', 'People', 'Files'][_step];
      case ClaimType.injuries:
        return const ['', '', '', 'Injured', 'Injuries', 'Aircraft', 'Files'][_step];
      case ClaimType.liability:
        return const ['', '', '', 'Third party', 'Claim', 'Aircraft', 'Files'][_step];
    }
  }

  bool _validate() {
    final missing = _missingFields();
    if (missing.isEmpty) {
      _bannerError = null;
      return true;
    }
    final names = missing.join(', ');
    _bannerError =
        'Complete the required field${missing.length > 1 ? 's' : ''}: $names${names.endsWith('?') ? '' : '.'}';
    return false;
  }

  /// Labels of the empty required fields of the current step, as shown in it.
  List<String> _missingFields() {
    final d = _draft;
    bool blank(String v) => v.trim().isEmpty;
    switch (_step) {
      case 1:
        return [
          if (blank(d.fullName)) 'Full name',
          if (blank(d.airline)) 'Airline',
          if (blank(d.email)) 'Email',
          if (blank(d.phone)) 'Phone',
        ];
      case 2:
        return [
          if (d.date == null) 'Date',
          if (blank(d.time)) 'Time (local)',
          if (blank(d.location)) 'Location',
        ];
    }
    switch ((widget.type, _step)) {
      case (ClaimType.majorLoss || ClaimType.incident, 3):
        return [
          if (blank(d.category)) 'Category',
          if (blank(d.registration)) 'Registration',
          if (blank(d.aircraftType)) 'Aircraft type',
          if (widget.type == ClaimType.majorLoss && blank(d.aircraftStatus))
            'Aircraft status',
        ];
      case (ClaimType.majorLoss, 4):
        return [if (blank(d.description)) 'Describe the damage'];
      case (ClaimType.majorLoss, 5):
        return [
          if (d.thirdPartyInvolved == null) 'Is a third party involved?',
          if (d.thirdPartyInvolved == true && blank(d.thirdPartyName))
            'Third party name',
          if (d.authoritiesNotified == null) 'Were the authorities notified?',
        ];
      case (ClaimType.incident, 4):
        return [
          if (blank(d.description)) 'What happened?',
          if (d.damageOccurred == null) 'Was there damage?',
          if (d.damageOccurred == true && blank(d.damageDescription))
            'Describe the damage',
        ];
      case (ClaimType.incident, 5):
        return [
          if (d.injuriesOccurred == null) 'Were there people injured?',
          if (d.injuriesOccurred == true && blank(d.injuriesText))
            'Injured and fatalities (how many)?',
          if (d.authoritiesNotified == null) 'Were the authorities notified?',
        ];
      case (ClaimType.injuries, 3):
        return [
          if (blank(d.injuredRole)) 'Role',
          if (blank(d.numberInjured)) 'Number injured',
          if (blank(d.severity)) 'Severity',
        ];
      case (ClaimType.injuries, 4):
        return [
          if (blank(d.description)) 'Describe the injuries',
          if (d.medicalAttention == null) 'Did they receive medical attention?',
          if (d.medicalAttention == true && blank(d.hospital))
            'Hospital or medical centre',
        ];
      case (ClaimType.liability, 3):
        return [if (blank(d.thirdPartyName)) 'Name'];
      case (ClaimType.liability, 4):
        return [
          if (blank(d.claimDamage)) 'What damage did they suffer?',
          if (d.writtenClaim == null) 'Did you receive a written claim?',
          if (d.legalAction == null) 'Has legal action been taken?',
        ];
      case (ClaimType.injuries || ClaimType.liability, 5):
        return [
          if (d.authoritiesNotified == null) 'Were the authorities notified?',
        ];
      default:
        return const [];
    }
  }

  void _goTo(int step) {
    setState(() {
      _step = step;
      _showErrors = false;
      _bannerError = null;
    });
    _scrollToTop();
  }

  /// The banner and the step title are at the top of the scroll.
  void _scrollToTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _continue() async {
    if (_submitting) return;
    setState(() => _showErrors = true);
    if (!_validate()) {
      setState(() {});
      _scrollToTop();
      return;
    }
    setState(() {
      _showErrors = false;
      _bannerError = null;
    });
    if (_step == _total) {
      setState(() => _submitting = true);
      final result = await ClaimsService.instance.submit(_draft);
      if (!mounted) return;
      setState(() => _submitting = false);
      if (result.data != null && !result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.error ?? 'The claim was created, but the files were not uploaded.')),
        );
      } else if (!result.success || result.data == null) {
        final fields = result.fieldErrors.values.where((e) => e.isNotEmpty);
        setState(() {
          _bannerError = [
            result.error ?? 'Could not submit the claim.',
            if (fields.isNotEmpty) fields.join('\n'),
          ].join('\n');
        });
        _scrollToTop();
        return;
      }
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => ClaimConfirmationScreen(claim: result.data!),
        ),
        (route) => route.isFirst,
      );
      return;
    }
    _goTo(_step + 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ClaimsTheme.formPage,
      body: Column(
        children: [
          // Cabecera y barra de progreso dentro del scroll para que en
          // pantallas pequeñas (320x568) quede espacio para el formulario.
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: EdgeInsets.zero,
              children: [
                const ClaimsP2Header(
                  selected: ClaimsP2Tab.report,
                  showBack: true,
                ),
                StepProgressBar(
                  step: _step,
                  total: _total,
                  caption: widget.type.eyebrow,
                  title: _title,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_bannerError != null)
                        ErrorBanner(text: _bannerError!),
                      ..._bodyWithNote(),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: _submitting
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: CircularProgressIndicator(color: ClaimsTheme.navy),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FormNavBar(
                          onContinue: () {
                            _continue();
                          },
                          onBack: _step == 1
                              ? null
                              : () => _goTo(_step - 1),
                          continueLabel:
                              _step == _total ? 'Submit claim' : 'Continue',
                          showArrow: _step != _total,
                        ),
                        Container(
                          width: 110,
                          height: 4,
                          margin: const EdgeInsets.only(top: 14),
                          decoration: BoxDecoration(
                            color: ClaimsTheme.navy,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _outsideNote;

  /// Selectores de fecha y hora con los colores de la app (no el morado).
  Widget _pickerTheme(BuildContext context, Widget? child) {
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        colorScheme: base.colorScheme.copyWith(
          primary: ClaimsTheme.navy,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFE3E9F5),
          onPrimaryContainer: ClaimsTheme.navy,
          surface: Colors.white,
          onSurface: ClaimsTheme.ink,
          secondary: ClaimsTheme.gold,
        ),
        dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
        datePickerTheme: const DatePickerThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        timePickerTheme: const TimePickerThemeData(
          backgroundColor: Colors.white,
        ),
      ),
      child: child!,
    );
  }

  /// Tarjeta blanca del paso; en Files la nota va fuera de la tarjeta.
  List<Widget> _bodyWithNote() {
    _outsideNote = null;
    // Key by step so each step gets fresh text fields; otherwise Flutter
    // reuses the previous step's field state and shows stale text.
    final card = WhiteCard(
      child: KeyedSubtree(key: ValueKey(_step), child: _stepBody()),
    );
    return [card, if (_outsideNote != null) _outsideNote!];
  }

  Widget _stepBody() {
    if (_step == _total) return _review();
    if (_step == 1) return _you();
    if (_step == 2) return _when();
    switch (widget.type) {
      case ClaimType.majorLoss:
        if (_step == 3) return _aircraft(required: true, major: true);
        if (_step == 4) return _majorDamage();
        if (_step == 5) return _majorThirdParty();
        return _files(
          'Have you called ARTS / Howden? A major loss must also be reported by phone.',
          gold: true,
        );
      case ClaimType.incident:
        if (_step == 3) return _aircraft(required: true, major: false);
        if (_step == 4) return _incidentDetails();
        if (_step == 5) return _incidentPeople();
        return _files(
          'You can add more files later from My claims. ARTS will contact you if anything is missing.',
        );
      case ClaimType.injuries:
        if (_step == 3) return _injuredPerson();
        if (_step == 4) return _injuries();
        if (_step == 5) return _optionalAircraft();
        return _files(
          'Do not upload medical records unless ARTS asks for them. A short note from the medical centre is enough.',
        );
      case ClaimType.liability:
        if (_step == 3) return _liabilityThirdParty();
        if (_step == 4) return _liabilityClaim();
        if (_step == 5) return _optionalAircraft();
        return _files(
          'Do not admit liability or agree to any payment with the third party. ARTS will handle the claim.',
        );
    }
  }

  Widget _you() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.type == ClaimType.majorLoss) ...[
          const InfoBanner(
            icon: Icons.phone_in_talk_outlined,
            text:
                'Call ARTS / Howden first\nSerious damage, death and/or serious injury? Give immediate notice to ARTS and/or Howden by phone before filling in this form (Major Loss procedure).',
          ),
          const SizedBox(height: 16),
        ],
        const Text(
          'Your details',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        Text(
          'Pre-filled from your profile. You can edit them.',
          style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: Colors.grey[600]),
        ),
        const FieldLabel('Full name', required: true),
        _text((v) => _draft.fullName = v, _draft.fullName, 'Full name',
            fieldKey: ValueKey('name-${_draft.fullName}')),
        const FieldLabel('Airline', required: true),
        _text((v) => _draft.airline = v, _draft.airline, 'Airline',
            fieldKey: ValueKey('airline-${_draft.airline}')),
        const FieldLabel('Email', required: true),
        _text((v) => _draft.email = v, _draft.email, 'Email',
            type: TextInputType.emailAddress,
            fieldKey: ValueKey('email-${_draft.email}')),
        const FieldLabel('Phone', required: true),
        _text((v) => _draft.phone = v, _draft.phone, 'Phone',
            type: TextInputType.phone),
      ],
    );
  }

  Widget _when() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'When and where',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Date', required: true),
                  _pickerField(
                    _draft.date == null
                        ? ''
                        : DateFormat('dd MMM yyyy').format(_draft.date!),
                    Icons.calendar_today_outlined,
                    () async {
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _draft.date ?? now,
                        firstDate: DateTime(now.year - 5),
                        lastDate: now,
                        builder: _pickerTheme,
                      );
                      if (picked != null) setState(() => _draft.date = picked);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Time (local)', required: true),
                  _pickerField(
                    _draft.time,
                    Icons.schedule,
                    () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.now(),
                        builder: _pickerTheme,
                      );
                      if (t != null) {
                        setState(() {
                          _draft.time =
                              '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const FieldLabel('Location', required: true),
        _text((v) => _draft.location = v, _draft.location,
            'Miami International Airport (MIA)',
            suffix: const Icon(Icons.location_on_outlined,
                size: 22, color: Color(0xFF6B7280))),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Can be added later',
            style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: Colors.grey[500]),
          ),
        ),
      ],
    );
  }

  Widget _aircraft({required bool required, required bool major}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          required ? 'Aircraft and category' : 'Aircraft',
          style: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        if (!required)
          Text(
            'Optional. Fill in if an aircraft was involved.',
            style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: Colors.grey[600]),
          ),
        if (required) ...[
          FieldLabel('Category', required: required),
          _dropdown(
            _draft.category,
            major ? _majorCategories : _incidentCategories,
            (v) => setState(() => _draft.category = v ?? ''),
          ),
        ],
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FieldLabel(
                      required ? 'Registration' : 'Registration(optional)',
                      required: required),
                  _text((v) => _draft.registration = v, _draft.registration,
                      required ? 'Registration' : 'Registration(optional)'),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FieldLabel(
                      required ? 'Aircraft type' : 'Aircraft type(optional)',
                      required: required),
                  _dropdown(
                    _draft.aircraftType.isEmpty ? null : _draft.aircraftType,
                    _aircraftTypes,
                    (v) => setState(() => _draft.aircraftType = v ?? ''),
                  ),
                ],
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FieldLabel('Flight number(optional)', required: false),
                  _text((v) => _draft.flightNumber = v, _draft.flightNumber,
                      'Flight number(optional)'),
                ],
              ),
            ),
            if (required) ...[
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FieldLabel(major ? 'Flight phase' : 'Flight phase',
                        required: false),
                    _dropdown(
                      _draft.flightPhase.isEmpty ? null : _draft.flightPhase,
                      _phases,
                      (v) => setState(() => _draft.flightPhase = v ?? ''),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        if (major) ...[
          const FieldLabel('Aircraft status', required: true),
          _dropdown(
            _draft.aircraftStatus.isEmpty ? null : _draft.aircraftStatus,
            _statuses,
            (v) => setState(() => _draft.aircraftStatus = v ?? ''),
          ),
        ],
      ],
    );
  }

  Widget _optionalAircraft() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _aircraft(required: false, major: false),
        const SizedBox(height: 16),
        const Text(
          'Authorities',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('Were the authorities notified?', required: true),
        YesNoToggle(
          value: _draft.authoritiesNotified,
          error: _showErrors && _draft.authoritiesNotified == null,
          onChanged: (v) => setState(() => _draft.authoritiesNotified = v),
        ),
      ],
    );
  }

  Widget _majorDamage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Damage',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('Describe the damage', required: true),
        _area((v) => _draft.description = v, _draft.description, 2000),
        const FieldLabel('Estimated amount(optional)'),
        _text((v) => _draft.estimatedAmount = v, _draft.estimatedAmount, 'USD 0.00',
            type: TextInputType.number),
      ],
    );
  }

  Widget _majorThirdParty() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Third party and authorities',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('Is a third party involved?', required: true),
        YesNoToggle(
          value: _draft.thirdPartyInvolved,
          error: _showErrors && _draft.thirdPartyInvolved == null,
          onChanged: (v) => setState(() => _draft.thirdPartyInvolved = v),
        ),
        if (_draft.thirdPartyInvolved == true) ...[
          const FieldLabel('Third party name', required: true),
          _text((v) => _draft.thirdPartyName = v, _draft.thirdPartyName, 'Name'),
        ],
        const FieldLabel('Were the authorities notified?', required: true),
        YesNoToggle(
          value: _draft.authoritiesNotified,
          error: _showErrors && _draft.authoritiesNotified == null,
          onChanged: (v) => setState(() => _draft.authoritiesNotified = v),
        ),
        const FieldLabel('Report or reference number(optional)'),
        _text((v) => _draft.authorityRef = v, _draft.authorityRef, 'Reference'),
      ],
    );
  }

  Widget _incidentDetails() {
    final descError = _showErrors && _draft.description.trim().isEmpty;
    final dmgError = _showErrors && _draft.damageOccurred == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'What happened',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        FieldLabel('What happened?', required: true),
        _area((v) => _draft.description = v, _draft.description, 2000,
            error: descError, hint: 'Describe the incident'),
        if (descError)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('This field is required',
                style: TextStyle(color: Color(0xFFE24C4B), fontSize: 12, fontFamily: 'Inter')),
          ),
        const FieldLabel('Was there damage?', required: true),
        YesNoToggle(
          value: _draft.damageOccurred,
          error: dmgError,
          onChanged: (v) => setState(() => _draft.damageOccurred = v),
        ),
        if (dmgError)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Choose Yes or No',
                style: TextStyle(color: Color(0xFFE24C4B), fontSize: 12, fontFamily: 'Inter')),
          ),
        if (_draft.damageOccurred == true) ...[
          const FieldLabel('Describe the damage', required: true),
          _area((v) => _draft.damageDescription = v, _draft.damageDescription, 500),
        ],
      ],
    );
  }

  Widget _incidentPeople() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'People and authorities',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('Were there people injured?', required: true),
        YesNoToggle(
          value: _draft.injuriesOccurred,
          error: _showErrors && _draft.injuriesOccurred == null,
          onChanged: (v) => setState(() => _draft.injuriesOccurred = v),
        ),
        if (_draft.injuriesOccurred == true) ...[
          const FieldLabel('Injured and fatalities (how many)?', required: true),
          _area((v) => _draft.injuriesText = v, _draft.injuriesText, 500),
          const SizedBox(height: 8),
          const InfoBanner(
            text: 'Please also open an Injuries claim for the people involved.',
          ),
        ],
        const FieldLabel('Were the authorities notified?', required: true),
        YesNoToggle(
          value: _draft.authoritiesNotified,
          error: _showErrors && _draft.authoritiesNotified == null,
          onChanged: (v) => setState(() => _draft.authoritiesNotified = v),
        ),
        const FieldLabel('Report or reference number(optional)'),
        _text((v) => _draft.authorityRef = v, _draft.authorityRef, 'Reference'),
      ],
    );
  }

  Widget _injuredPerson() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Injured person',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel("Injured person's name(optional)"),
        _text((v) => _draft.injuredName = v, _draft.injuredName, 'Full name'),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Role', required: true),
                  _dropdown(
                    _draft.injuredRole.isEmpty ? null : _draft.injuredRole,
                    _roles,
                    (v) => setState(() => _draft.injuredRole = v ?? ''),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Number injured', required: true),
                  _text((v) => _draft.numberInjured = v, _draft.numberInjured, '1',
                      type: TextInputType.number),
                ],
              ),
            ),
          ],
        ),
        const FieldLabel('Severity', required: true),
        _dropdown(
          _draft.severity.isEmpty ? null : _draft.severity,
          _severities,
          (v) => setState(() => _draft.severity = v ?? ''),
        ),
      ],
    );
  }

  Widget _injuries() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Injuries',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('Describe the injuries', required: true),
        _area((v) => _draft.description = v, _draft.description, 2000),
        const FieldLabel('Did they receive medical attention?', required: true),
        YesNoToggle(
          value: _draft.medicalAttention,
          error: _showErrors && _draft.medicalAttention == null,
          onChanged: (v) => setState(() => _draft.medicalAttention = v),
        ),
        if (_draft.medicalAttention == true) ...[
          const FieldLabel('Hospital or medical centre', required: true),
          // Keyed so Witnesses, right below, does not take over this field's state.
          _text((v) => _draft.hospital = v, _draft.hospital, 'Hospital',
              fieldKey: const ValueKey('hospital')),
        ],
        const FieldLabel('Witnesses(optional)'),
        _area((v) => _draft.witnesses = v, _draft.witnesses, 2000,
            hint: 'Names and contact details of any witnesses'),
      ],
    );
  }

  Widget _liabilityThirdParty() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Third party',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('Name', required: true),
        _text((v) => _draft.thirdPartyName = v, _draft.thirdPartyName, 'Name'),
        const FieldLabel('Type', required: false),
        _dropdown(
          _draft.thirdPartyType.isEmpty ? null : _draft.thirdPartyType,
          _tpTypes,
          (v) => setState(() => _draft.thirdPartyType = v ?? ''),
        ),
        const FieldLabel('Contact(optional)'),
        _text((v) => _draft.thirdPartyContact = v, _draft.thirdPartyContact,
            'Email or phone'),
        const FieldLabel('Their insurer(optional)'),
        _text((v) => _draft.theirInsurer = v, _draft.theirInsurer, 'Insurer name'),
      ],
    );
  }

  Widget _liabilityClaim() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Claim',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        const FieldLabel('What damage did they suffer?', required: true),
        _area((v) => _draft.claimDamage = v, _draft.claimDamage, 2000),
        const FieldLabel('Amount claimed(optional)'),
        _text((v) => _draft.amountClaimed = v, _draft.amountClaimed, 'USD 0.00',
            type: TextInputType.number),
        const FieldLabel('Did you receive a written claim?', required: true),
        YesNoToggle(
          value: _draft.writtenClaim,
          error: _showErrors && _draft.writtenClaim == null,
          onChanged: (v) => setState(() => _draft.writtenClaim = v),
        ),
        const FieldLabel('Has legal action been taken?', required: true),
        YesNoToggle(
          value: _draft.legalAction,
          error: _showErrors && _draft.legalAction == null,
          onChanged: (v) => setState(() => _draft.legalAction = v),
        ),
        const FieldLabel('Lawyer or law firm(optional)'),
        _text((v) => _draft.lawyer = v, _draft.lawyer, 'Name and contact'),
      ],
    );
  }

  /// Read-only summary of what will be sent. Blank optional fields are left out.
  Widget _review() {
    final d = _draft;
    String yesNo(bool? v) => v == null ? '' : (v ? 'Yes' : 'No');
    final hasCategory = widget.type == ClaimType.majorLoss ||
        widget.type == ClaimType.incident;
    final contact = [
      ('Full name', d.fullName),
      ('Airline', d.airline),
      ('Email', d.email),
      ('Phone', d.phone),
    ];
    final when = [
      ('Date', d.date == null ? '' : DateFormat('dd MMM yyyy').format(d.date!)),
      ('Time (local)', d.time),
      ('Location', d.location),
    ];
    final aircraft = [
      if (hasCategory) ('Category', d.category),
      ('Registration', d.registration),
      ('Aircraft type', d.aircraftType),
      ('Flight number', d.flightNumber),
      if (hasCategory) ('Flight phase', d.flightPhase),
      if (widget.type == ClaimType.majorLoss)
        ('Aircraft status', d.aircraftStatus),
    ];
    final authorities =
        ('Were the authorities notified?', yesNo(d.authoritiesNotified));
    final details = switch (widget.type) {
      ClaimType.majorLoss => [
          ('Describe the damage', d.description),
          ('Estimated amount', d.estimatedAmount),
          ('Is a third party involved?', yesNo(d.thirdPartyInvolved)),
          if (d.thirdPartyInvolved == true)
            ('Third party name', d.thirdPartyName),
          authorities,
          ('Report or reference number', d.authorityRef),
        ],
      ClaimType.incident => [
          ('What happened?', d.description),
          ('Was there damage?', yesNo(d.damageOccurred)),
          if (d.damageOccurred == true)
            ('Describe the damage', d.damageDescription),
          ('Were there people injured?', yesNo(d.injuriesOccurred)),
          if (d.injuriesOccurred == true)
            ('Injured and fatalities (how many)?', d.injuriesText),
          authorities,
          ('Report or reference number', d.authorityRef),
        ],
      ClaimType.injuries => [
          ("Injured person's name", d.injuredName),
          ('Role', d.injuredRole),
          ('Number injured', d.numberInjured),
          ('Severity', d.severity),
          ('Describe the injuries', d.description),
          ('Did they receive medical attention?', yesNo(d.medicalAttention)),
          if (d.medicalAttention == true)
            ('Hospital or medical centre', d.hospital),
          ('Witnesses', d.witnesses),
          authorities,
        ],
      ClaimType.liability => [
          ('Third party name', d.thirdPartyName),
          ('Type', d.thirdPartyType),
          ('Contact', d.thirdPartyContact),
          ('Their insurer', d.theirInsurer),
          ('What damage did they suffer?', d.claimDamage),
          ('Amount claimed', d.amountClaimed),
          ('Did you receive a written claim?', yesNo(d.writtenClaim)),
          ('Has legal action been taken?', yesNo(d.legalAction)),
          ('Lawyer or law firm', d.lawyer),
          authorities,
        ],
    };
    final files = [...d.photos, ...d.files].map((f) => f.name).join('\n');

    const heading = TextStyle(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w700,
      fontSize: 18,
      color: ClaimsTheme.ink,
    );
    List<Widget> section(String title, List<(String, String)> rows) {
      final filled = rows.where((r) => r.$2.trim().isNotEmpty);
      if (filled.isEmpty) return const [];
      return [
        const SizedBox(height: 20),
        Text(title, style: heading.copyWith(fontSize: 16)),
        for (final (label, value) in filled) ...[
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
                fontFamily: 'Inter', fontSize: 12, color: Colors.grey[600]),
          ),
          Text(
            value.trim(),
            style: const TextStyle(
                fontFamily: 'Inter', fontSize: 15, color: ClaimsTheme.ink),
          ),
        ],
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Review your claim', style: heading),
        Text(
          'Check the details before you submit. Go back to change them.',
          style: TextStyle(
              fontFamily: 'Inter', fontSize: 12, color: Colors.grey[600]),
        ),
        ...section('Your details', contact),
        ...section('When and where', when),
        ...section('Aircraft', aircraft),
        ...section('Claim details', details),
        ...section(
            'Attachments', [('Files', files.isEmpty ? 'No files' : files)]),
      ],
    );
  }

  Widget _files(String note, {bool gold = false}) {
    _outsideNote = NoteBar(
      text: note,
      color: gold ? const Color(0xFFFDF3E0) : const Color(0xFFE8F1FB),
      barColor: gold ? ClaimsTheme.gold : const Color(0xFF5B8DEF),
      icon: gold ? Icons.warning_amber_rounded : Icons.info_outline,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Attachments',
          style: TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: ClaimsTheme.ink,
          ),
        ),
        Text(
          widget.type == ClaimType.liability
              ? 'Add the written claim if you have it.'
              : 'Everything here is optional.',
          style: TextStyle(fontFamily: 'Inter', fontSize: 14, color: Colors.grey[600]),
        ),
        const FieldLabel('Photos(optional)'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _addPhoto(),
            ..._draft.photos.map(_photoChip),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${_draft.photos.length + _draft.files.length} of 10 files · JPEG, PNG, WEBP, HEIC, GIF or PDF, max 10 MB each',
          style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: Colors.grey[600]),
        ),
        const FieldLabel('Other files(optional)'),
        ..._draft.files.map(_fileRow),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _pickFiles(photosOnly: false),
          child: const DashedBox(
            child: SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.attach_file, color: ClaimsTheme.ink, size: 22),
                  SizedBox(width: 6),
                  Text(
                    'Attach a file',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: ClaimsTheme.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _fileRow(ClaimAttachment f) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F5F8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDDE1E7)),
      ),
      child: Row(
        children: [
          const Icon(Icons.insert_drive_file_outlined,
              color: ClaimsTheme.ink, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: ClaimsTheme.ink,
                  ),
                ),
                Text(
                  f.sizeLabel,
                  style: TextStyle(
                      fontFamily: 'Inter', fontSize: 13, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Color(0xFF6B7280)),
            onPressed: () => setState(() => _draft.files.remove(f)),
          ),
        ],
      ),
    );
  }

  Widget _addPhoto() {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _pickFiles(photosOnly: true),
      child: const DashedBox(
        color: ClaimsTheme.gold,
        fill: Color(0xFFFBF5EC),
        child: SizedBox(
          width: 92,
          height: 92,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.photo_camera_outlined, color: ClaimsTheme.gold),
              SizedBox(height: 6),
              Text('Add photo',
                  style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: ClaimsTheme.ink)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoChip(ClaimAttachment a) {
    return Stack(
      children: [
        Container(
          width: 92,
          height: 92,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFD9DDE3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: a.bytes == null
              ? const Icon(Icons.image, color: Colors.white)
              : Image.memory(
                  Uint8List.fromList(a.bytes!),
                  fit: BoxFit.cover,
                ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => setState(() => _draft.photos.remove(a)),
            child: const CircleAvatar(
              radius: 11,
              backgroundColor: Color(0xFF4B5563),
              child: Icon(Icons.close, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickFiles({required bool photosOnly}) async {
    final remaining = ClaimsService.maxFiles - _draft.photos.length - _draft.files.length;
    if (remaining <= 0) {
      setState(() => _bannerError = 'You can attach up to 10 files.');
      return;
    }
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: photosOnly
          ? const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'gif']
          : const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'gif', 'pdf'],
    );
    if (picked == null || !mounted) return;

    final added = <ClaimAttachment>[];
    for (final file in picked.files) {
      if (added.length >= remaining) break;
      final bytes = file.bytes;
      if (bytes == null) continue;
      added.add(ClaimAttachment(
        name: file.name,
        sizeLabel: _sizeLabel(bytes.length),
        isPhoto: photosOnly || !file.name.toLowerCase().endsWith('.pdf'),
        bytes: bytes,
        path: kIsWeb ? null : file.path,
      ));
    }
    final error = ClaimsService.instance.validateFiles(
      added,
      alreadyAttached: _draft.photos.length + _draft.files.length,
    );
    if (error != null) {
      setState(() => _bannerError = error);
      return;
    }
    setState(() {
      _bannerError = null;
      if (photosOnly) {
        _draft.photos.addAll(added);
      } else {
        _draft.files.addAll(added);
      }
    });
  }

  String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _text(
    ValueChanged<String> onChanged,
    String value,
    String hint, {
    TextInputType type = TextInputType.text,
    Key? fieldKey,
    Widget? suffix,
  }) {
    return TextFormField(
      key: fieldKey,
      initialValue: value,
      keyboardType: type,
      onChanged: onChanged,
      style: const TextStyle(
          fontFamily: 'Inter', fontSize: 16, color: ClaimsTheme.ink),
      decoration: ClaimsTheme.field(hint).copyWith(
        suffixIcon: suffix,
        suffixIconConstraints:
            const BoxConstraints(minWidth: 28, minHeight: 20),
      ),
    );
  }

  Widget _area(ValueChanged<String> onChanged, String value, int max,
      {bool error = false, String hint = ''}) {
    return TextFormField(
      initialValue: value,
      onChanged: onChanged,
      maxLines: 4,
      maxLength: max,
      style: const TextStyle(
          fontFamily: 'Inter', fontSize: 16, color: ClaimsTheme.ink),
      decoration: ClaimsTheme.field(hint).copyWith(
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(
            color: error ? const Color(0xFFE24C4B) : const Color(0xFF9AA0A8),
            width: error ? 1.6 : 1.2,
          ),
        ),
      ),
    );
  }

  Widget _dropdown(
    String? value,
    List<String> items,
    ValueChanged<String?> onChanged,
  ) {
    final v = (value != null && items.contains(value)) ? value : null;
    return DropdownButtonFormField<String>(
      value: v,
      items: items
          .map((e) => DropdownMenuItem(value: e, child: Text(e, overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: onChanged,
      decoration: ClaimsTheme.field(''),
      style: const TextStyle(fontFamily: 'Inter', fontSize: 14, color: ClaimsTheme.navy),
    );
  }

  Widget _pickerField(String value, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: ClaimsTheme.field('').copyWith(
          suffixIcon: Icon(icon, size: 18, color: Colors.grey[600]),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value.isEmpty ? ' ' : value,
            maxLines: 1,
            style: const TextStyle(
                fontFamily: 'Inter', fontSize: 16, color: ClaimsTheme.ink),
          ),
        ),
      ),
    );
  }
}
