enum ClaimType {
  majorLoss,
  incident,
  injuries,
  liability,
}

enum ClaimStatus {
  open,
  inReview,
  awaitingYou,
  settled,
  closed,
}

extension ClaimTypeX on ClaimType {
  String get label {
    switch (this) {
      case ClaimType.majorLoss:
        return 'Major Loss';
      case ClaimType.incident:
        return 'Incident';
      case ClaimType.injuries:
        return 'Injuries';
      case ClaimType.liability:
        return 'Liability';
    }
  }

  String get shortLabel => label;

  String get formCaption {
    switch (this) {
      case ClaimType.majorLoss:
        return 'Major loss claim';
      case ClaimType.incident:
        return 'Incident claim';
      case ClaimType.injuries:
        return 'Injuries claim';
      case ClaimType.liability:
        return 'Liability claim';
    }
  }

  String get eyebrow => '${label.toUpperCase()} CLAIM';

  String get pickerTitle {
    switch (this) {
      case ClaimType.majorLoss:
        return 'Major Loss';
      case ClaimType.incident:
        return 'Incident';
      case ClaimType.injuries:
        return 'Injuries';
      case ClaimType.liability:
        return 'Liability';
    }
  }

  String get pickerBody {
    switch (this) {
      case ClaimType.majorLoss:
        return 'Serious aircraft damage and/or multiple deaths or serious injuries (accident).\nCall ARTS / Howden by phone first';
      case ClaimType.incident:
        return 'Damage to the aircraft, an engine, spares or ground equipment (including FOD).';
      case ClaimType.injuries:
        return 'Death or bodily injury to passengers, crew or third parties.';
      case ClaimType.liability:
        return 'Third-party property damage, passenger baggage or cargo.';
    }
  }

  String get numberPrefix {
    switch (this) {
      case ClaimType.majorLoss:
        return 'ML';
      case ClaimType.incident:
        return 'IN';
      case ClaimType.injuries:
        return 'IJ';
      case ClaimType.liability:
        return 'LB';
    }
  }
}

extension ClaimStatusX on ClaimStatus {
  String get label {
    switch (this) {
      case ClaimStatus.open:
        return 'Received';
      case ClaimStatus.inReview:
        return 'In review';
      case ClaimStatus.awaitingYou:
        return 'Awaiting you';
      case ClaimStatus.settled:
        return 'Settled';
      case ClaimStatus.closed:
        return 'Closed';
    }
  }

  bool get isClosedTab =>
      this == ClaimStatus.closed || this == ClaimStatus.settled;

  /// Proposal 2 list / detail labels.
  String get p2Label {
    switch (this) {
      case ClaimStatus.open:
        return 'Received';
      case ClaimStatus.inReview:
      case ClaimStatus.awaitingYou:
        return 'In progress';
      case ClaimStatus.settled:
      case ClaimStatus.closed:
        return 'Resolved';
    }
  }

  int get p2Stage {
    switch (this) {
      case ClaimStatus.open:
        return 0;
      case ClaimStatus.inReview:
      case ClaimStatus.awaitingYou:
        return 1;
      case ClaimStatus.settled:
      case ClaimStatus.closed:
        return 2;
    }
  }
}

class ClaimAttachment {
  final String? id;
  final String name;
  final String sizeLabel;
  final bool isPhoto;
  final String? url;
  final DateTime? urlExpiresAt;
  final String? mimeType;
  final List<int>? bytes;
  final String? path;

  const ClaimAttachment({
    this.id,
    required this.name,
    required this.sizeLabel,
    this.isPhoto = false,
    this.url,
    this.urlExpiresAt,
    this.mimeType,
    this.bytes,
    this.path,
  });

  bool get isVideo {
    final lower = name.toLowerCase();
    return (mimeType?.startsWith('video/') ?? false) ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov');
  }

  bool get hasFreshUrl {
    final value = url?.trim() ?? '';
    if (value.isEmpty) return false;
    final expires = urlExpiresAt;
    if (expires == null) return true;
    return expires.isAfter(DateTime.now().add(const Duration(seconds: 5)));
  }

  factory ClaimAttachment.fromJson(Map<String, dynamic> json) {
    final mime = json['mimeType'] as String?;
    final isPhoto = json['isPhoto'] == true ||
        (mime != null &&
            (mime.startsWith('image/') || mime.startsWith('video/'))) ||
        _imageName(json['name'] as String? ?? '');
    return ClaimAttachment(
      id: json['id'] as String?,
      name: json['name'] as String? ?? 'file',
      sizeLabel: json['sizeLabel'] as String? ??
          json['size']?.toString() ??
          '',
      isPhoto: isPhoto,
      url: json['url'] as String?,
      urlExpiresAt: DateTime.tryParse(json['urlExpiresAt']?.toString() ?? ''),
      mimeType: mime,
    );
  }

  static bool _imageName(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.heic') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov');
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        if (sizeLabel.isNotEmpty) 'sizeLabel': sizeLabel,
        'isPhoto': isPhoto,
        if (mimeType != null) 'mimeType': mimeType,
        if (url != null) 'url': url,
      };
}

class ClaimEvent {
  final String? id;
  final ClaimStatus? status;
  final String title;
  final String? note;
  final bool internal;
  final DateTime? createdAt;

  const ClaimEvent({
    this.id,
    this.status,
    required this.title,
    this.note,
    this.internal = false,
    this.createdAt,
  });

  factory ClaimEvent.fromJson(Map<String, dynamic> json) {
    return ClaimEvent(
      id: json['id'] as String?,
      status: claimStatusFromApi(json['status'] as String?),
      title: json['title'] as String? ?? '',
      note: json['note'] as String?,
      internal: json['internal'] == true,
      createdAt: _parseDate(json['createdAt']),
    );
  }
}

ClaimType? claimTypeFromApi(String? raw) {
  if (raw == null) return null;
  final v = raw.trim();
  for (final t in ClaimType.values) {
    if (t.name == v) return t;
  }
  switch (v.toLowerCase()) {
    case 'majorloss':
    case 'major_loss':
    case 'major-loss':
      return ClaimType.majorLoss;
    case 'incident':
      return ClaimType.incident;
    case 'injuries':
    case 'injury':
      return ClaimType.injuries;
    case 'liability':
      return ClaimType.liability;
  }
  return null;
}

ClaimStatus? claimStatusFromApi(String? raw) {
  if (raw == null) return null;
  final v = raw.trim();
  for (final s in ClaimStatus.values) {
    if (s.name == v) return s;
  }
  switch (v.toLowerCase()) {
    case 'received':
    case 'open':
      return ClaimStatus.open;
    case 'inreview':
    case 'in_review':
    case 'underreview':
    case 'under_review':
    case 'in progress':
    case 'inprogress':
      return ClaimStatus.inReview;
    case 'awaitingyou':
    case 'awaiting_you':
    case 'awaiting requester':
      return ClaimStatus.awaitingYou;
    case 'settled':
    case 'resolved':
      return ClaimStatus.settled;
    case 'closed':
      return ClaimStatus.closed;
  }
  return null;
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}

class Claim {
  final String id;
  final String number;
  final ClaimType type;
  final ClaimStatus status;
  final DateTime reportedAt;
  final DateTime? lossDate;
  final String? registration;
  final String? aircraftType;
  final String? location;
  final String? cause;
  final String? damage;
  final String reporterName;
  final String reporterEmail;
  final Map<String, String> fields;
  final List<ClaimAttachment> attachments;
  final List<ClaimEvent> events;

  const Claim({
    required this.id,
    required this.number,
    required this.type,
    required this.status,
    required this.reportedAt,
    this.lossDate,
    this.registration,
    this.aircraftType,
    this.location,
    this.cause,
    this.damage,
    this.reporterName = '',
    this.reporterEmail = '',
    this.fields = const {},
    this.attachments = const [],
    this.events = const [],
    this.unreadCount = 0,
  });

  /// Agent replies not read yet, counted by the server for this user.
  /// PROPOSED: `unreadCount` is not in the Swagger yet; 0 when missing.
  /// `--dart-define=FAKE_UNREAD=3` simulates it.
  final int unreadCount;

  /// Claims read in the simulated conversation (only with FAKE_UNREAD).
  static final fakeRead = <String>{};

  static int _unreadFrom(Map<String, dynamic> json) {
    final value = json['unreadCount'];
    if (value is int) return value < 0 ? 0 : value;
    return fakeRead.contains(json['id'])
        ? 0
        : const int.fromEnvironment('FAKE_UNREAD');
  }

  factory Claim.fromJson(Map<String, dynamic> json) {
    final formRaw = json['form'];
    final form = formRaw is Map
        ? Map<String, dynamic>.from(formRaw)
        : <String, dynamic>{};
    final reporter = json['reporter'];
    final reporterMap =
        reporter is Map ? Map<String, dynamic>.from(reporter) : null;

    String? pick(String key) {
      final v = json[key] ?? form[key];
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    final fieldsRaw = json['fields'];
    final fields = <String, String>{};
    if (fieldsRaw is Map) {
      fieldsRaw.forEach((k, v) {
        if (v != null) fields['$k'] = '$v';
      });
    }
    form.forEach((k, v) {
      if (v != null && !fields.containsKey(k)) fields[k] = '$v';
    });

    final reporterName = pick('reporterName') ??
        [
          reporterMap?['firstName'],
          reporterMap?['lastName'],
        ].whereType<String>().join(' ').trim();

    final attachmentsRaw = json['attachments'] ?? form['attachments'];
    final events = (json['events'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => ClaimEvent.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => !e.internal)
        .toList();

    return Claim(
      id: json['id'] as String? ?? '',
      number: pick('number') ?? '',
      type: claimTypeFromApi(pick('type')) ?? ClaimType.incident,
      status: claimStatusFromApi(_statusCode(json['status'])) ??
          claimStatusFromApi(_statusCode(json['visibleStatus'])) ??
          claimStatusFromApi(pick('estado')) ??
          ClaimStatus.open,
      reportedAt: _parseDate(json['reportedAt'] ?? json['createdAt']) ??
          DateTime.now(),
      lossDate: _parseDate(json['lossDate'] ?? form['date']),
      registration: pick('registration'),
      aircraftType: pick('aircraftType'),
      location: pick('location'),
      cause: pick('cause') ?? pick('description'),
      damage: pick('damage') ?? pick('damageDescription'),
      reporterName: reporterName,
      reporterEmail:
          pick('reporterEmail') ?? pick('email') ?? reporterMap?['email']?.toString() ?? '',
      fields: fields,
      attachments: (attachmentsRaw as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => ClaimAttachment.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      events: events,
      unreadCount: _unreadFrom(json),
    );
  }
}

String? _statusCode(dynamic raw) {
  if (raw is String && raw.trim().isNotEmpty) return raw.trim();
  if (raw is Map) {
    final code = raw['code'] ?? raw['status'];
    if (code is String && code.trim().isNotEmpty) return code.trim();
  }
  return null;
}

/// KAN-22: show "number injured" in each affected person's form.
/// false = it only lives in the initial per-role count (pending confirmation).
const kNumberInjuredPerAffected = false;

/// Most injured (or fatal) people that can be entered per role. One form is
/// built for each person, so this also keeps the step usable.
const kMaxAffectedPerRole = 300;

/// One injured / fatal person of an Injuries claim (one form each).
class AffectedPerson {
  AffectedPerson({required this.role, required this.fatal})
      : severity = fatal ? 'Fatal' : '';
  final String role;
  final bool fatal;
  String severity;
  String numberInjured = '1';

  bool get isComplete =>
      severity.isNotEmpty &&
      (!kNumberInjuredPerAffected || numberInjured.trim().isNotEmpty);
}

/// A nationality and how many injured (or fatal) people have it.
class NationalityCount {
  NationalityCount({this.nationality = '', this.quantity = 1});
  String nationality;
  int quantity;

  bool get isComplete => nationality.trim().isNotEmpty && quantity > 0;
}

/// Extra aircraft of a Liability claim (besides the first one).
class ExtraAircraft {
  String registration = '';
  String aircraftType = '';

  bool get isEmpty => registration.trim().isEmpty && aircraftType.isEmpty;
  bool get isComplete => registration.trim().isNotEmpty && aircraftType.isNotEmpty;
}

class ClaimDraft {
  /// Kept between retries so the backend creates a single claim.
  String? idempotencyKey;

  ClaimType? type;
  String fullName = '';
  String airline = '';
  String email = '';
  String phone = '';
  DateTime? date;
  String time = '';
  String location = '';
  /// Official claim number the insurer already assigned (optional).
  String insurerClaimNumber = '';
  String category = '';
  String registration = '';
  String aircraftType = '';
  String flightNumber = '';
  String flightPhase = '';
  String description = '';
  String estimatedAmount = '';
  bool? damageOccurred;
  String damageDescription = '';
  bool? thirdPartyInvolved;
  String thirdPartyName = '';
  bool? authoritiesNotified;
  String authorityRef = '';
  bool? injuriesOccurred;
  String injuriesText = '';
  // Injuries claim: counts per role, then one AffectedPerson per count.
  final Map<String, int> injuredCounts = {};
  final Map<String, int> fatalCounts = {};
  List<AffectedPerson> affected = [];
  bool hasInjured = false;
  bool hasFatal = false;
  final List<NationalityCount> injuredNationalities = [];
  final List<NationalityCount> fatalNationalities = [];
  final List<ExtraAircraft> extraAircraft = [];
  String injuredRole = '';
  String numberInjured = '';
  String severity = '';
  bool? medicalAttention;
  String hospital = '';
  String witnesses = '';
  String thirdPartyType = '';
  String thirdPartyContact = '';
  String theirInsurer = '';
  String claimDamage = '';
  String amountClaimed = '';

  int get injuredTotal => injuredCounts.values.fold(0, (a, b) => a + b);
  int get fatalTotal => fatalCounts.values.fold(0, (a, b) => a + b);
  int get injuredNationalityTotal =>
      injuredNationalities.fold(0, (a, b) => a + b.quantity);
  int get fatalNationalityTotal =>
      fatalNationalities.fold(0, (a, b) => a + b.quantity);

  /// Rebuilds [affected] from the counts, keeping data already typed and
  /// dropping surplus forms (last ones of each role/kind first).
  void syncAffected(List<String> roles) {
    final old = affected;
    affected = [];
    for (final role in roles) {
      for (final fatal in [false, true]) {
        final n = (fatal ? fatalCounts : injuredCounts)[role] ?? 0;
        final prev =
            old.where((a) => a.role == role && a.fatal == fatal).toList();
        for (var i = 0; i < n; i++) {
          affected.add(
              i < prev.length ? prev[i] : AffectedPerson(role: role, fatal: fatal));
        }
      }
    }
  }
  bool? writtenClaim;
  bool? legalAction;
  String lawyer = '';
  final List<ClaimAttachment> photos = [];
  final List<ClaimAttachment> files = [];
}
