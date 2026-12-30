/// What the API returns. Each type reads its fields straight from the JSON.
extension type Me(Map<String, dynamic> _j) {
  String get phone => _j['phone'] as String;
  String? get name => _j['name'] as String?;
  String get language => _j['language'] as String;
  bool get agreed => (_j['consents'] as Map)['service'] != null;
}

typedef SampleNumber = ({String phone, String code});

extension type Zone(Map<String, dynamic> _j) {
  String name(bool ar) => _j[ar ? 'name_ar' : 'name_en'] as String;
}

extension type Property(Map<String, dynamic> _j) {
  String get id => _j['id'] as String;
  String get name => _j['name'] as String;
  String get type => _j['type'] as String;
  String get district => _j['district'] as String;
  double get latitude => (_j['latitude'] as num).toDouble();
  double get longitude => (_j['longitude'] as num).toDouble();
  String? get accessNotes => _j['access_notes'] as String?;
  int get tankCount => _j['tank_count'] as int;
  Zone? get zone => (_j['zone'] as Map?)?['id'] == null ? null : Zone(_j['zone'] as Map<String, dynamic>);
}

extension type Tank(Map<String, dynamic> _j) {
  String get id => _j['id'] as String;
  String get number => _j['tank_number'] as String;
  String get propertyId => _j['property_id'] as String;
  String get name => _j['name'] as String;
  String get type => _j['type'] as String;
  String get band => _j['size_band'] as String;
  int? get litres => _j['litres'] as int?;
  String get material => _j['material'] as String;
  String? get locationNote => _j['location_note'] as String?;
  int? get installedYear => _j['installed_year'] as int?;
  String? get lastCleanedOn => _j['last_cleaned_on'] as String?;
  String? get lastCleanedSource => _j['last_cleaned_source'] as String?;
  String? get reminderOn => _j['reminder_on'] as String?;
  String? get reminderSource => _j['reminder_source'] as String?;
}

extension type SizeBand(Map<String, dynamic> _j) {
  String get type => _j['type'] as String;
  String get band => _j['band'] as String;
  int get min => _j['min_litres'] as int;
  int? get max => _j['max_litres'] as int?;
  bool holds(int litres) => litres >= min && (max == null || litres <= max!);
}

extension type ServiceRequest(Map<String, dynamic> _j) {
  String get id => _j['id'] as String;
  String get number => _j['request_number'] as String;
  bool get isCleaning => _j['kind'] == 'cleaning';
  String get status => _j['status'] as String;
  bool get isOpen => status == 'new' || status == 'confirmed';
  /// Reports sent without a saved tank have no property and no tanks. They say the district and the tank type instead.
  bool get hasProperty => _j['property_id'] != null;
  String? get tankType => _j['tank_type'] as String?;
  String get propertyName => _j['property_name'] as String;
  String? get preferredOn => _j['preferred_on'] as String?;
  String? get timeOfDay => _j['time_of_day'] as String?;
  bool get disinfection => _j['disinfection'] as bool;
  String? get note => _j['note'] as String?;
  String? get contactName => _j['contact_name'] as String?;
  String? get contactPhone => _j['contact_phone'] as String?;
  String? get address => _j['address'] as String?;
  List<String> get photos => [...?(_j['photos'] as List?)?.cast<String>()];
  List<String> get tankNames => [for (final t in _j['tanks'] as List) t['name'] as String];

  /// The key of its title in words.dart.
  String get title => isCleaning ? 'cleaning_request' : 'problem_${_j['problem']}';
}
