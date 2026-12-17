class Airline {
  final String id;
  final String name;
  final String code;
  final bool active;
  final int usersCount;
  final int manualsCount;

  Airline({
    required this.id,
    required this.name,
    required this.code,
    required this.active,
    required this.usersCount,
    required this.manualsCount,
  });

  factory Airline.fromJson(Map<String, dynamic> json) {
    final count = json['_count'];
    final counts = count is Map ? count : const {};
    return Airline(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      active: json['active'] == true || json['isActive'] == true,
      usersCount: counts['users'] is int ? counts['users'] as int : 0,
      manualsCount: counts['manualChapters'] is int
          ? counts['manualChapters'] as int
          : 0,
    );
  }
}