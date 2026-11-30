/// The colour a licence plate is issued in. Yellow is the default: a plate
/// stored before the field existed is a yellow one.
enum PlateColor {
  yellow,
  blue;

  static PlateColor fromName(Object? name) => name == blue.name ? blue : yellow;

  String get label => this == blue ? 'Blauw' : 'Geel';
}

/// What a workshop record is for: a vehicle identified by its licence plate,
/// or another product identified by its type (a bike, a lawnmower, ...).
/// Records stored before the field existed are vehicles.
enum VehicleKind {
  vehicle,
  product;

  static VehicleKind fromName(Object? name) =>
      name == product.name ? product : vehicle;
}

/// The icon picked for a record on the Overig page. Records stored before
/// the choice existed were fatbikes, so they read back as a bike.
enum RecordIcon {
  bike,
  scooter,
  car,
  wrench;

  static RecordIcon fromName(Object? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => bike);

  String get label => switch (this) {
    bike => 'Fiets',
    scooter => 'Scooter',
    car => 'Auto',
    wrench => 'Overig',
  };
}

/// A vehicle (or product) currently in the shop, tied to the invoice being
/// built for it.
class Vehicle {
  final String id;

  /// Owner's phone number as typed — mirrors the invoice's
  /// `clientTelefoonnummer`, and is what the direct WhatsApp send targets.
  final String phone;

  /// Owner's name — optional, mirrors the invoice's `clientNaam`. Empty when
  /// the vehicle was booked in on a phone number alone.
  final String name;

  /// Vehicle or product — which of [plate] / [productType] identifies it.
  final VehicleKind kind;

  /// Licence plate — mirrors the invoice's `clientKenteken`. Empty for a
  /// product.
  final String plate;

  /// Product type — mirrors the invoice's `clientProductType`. Empty for a
  /// vehicle.
  final String productType;

  /// Frame number — optional, mirrors the invoice's `clientFramenummer`.
  /// Only used for a product.
  final String frameNumber;

  /// The icon shown on the card — picked when a product is added. Vehicles
  /// always show a scooter.
  final RecordIcon icon;

  /// Colour of the plate: yellow for a bromfiets, blue for a snorfiets.
  /// Cosmetic — it only styles the plate badge. Vehicles booked in before
  /// the field existed read back as yellow.
  final PlateColor plateColor;

  /// Odometer reading as typed — optional, mirrors the invoice's
  /// `clientKmstand`. Empty when it was not filled in.
  final String kmstand;

  /// The invoice this vehicle's work is billed on. Tapping the vehicle opens
  /// it straight at the Producten step.
  final String invoiceId;

  final DateTime createdAt;

  const Vehicle({
    required this.id,
    required this.phone,
    this.name = '',
    this.kind = VehicleKind.vehicle,
    this.plate = '',
    this.productType = '',
    this.frameNumber = '',
    this.icon = RecordIcon.bike,
    this.plateColor = PlateColor.yellow,
    this.kmstand = '',
    required this.invoiceId,
    required this.createdAt,
  });

  bool get isProduct => kind == VehicleKind.product;

  /// What identifies the record in messages: the plate, or the product type.
  String get reference => isProduct ? productType : plate;

  Map<String, dynamic> toMap() => {
    'phone': phone,
    'name': name,
    'kind': kind.name,
    'plate': plate,
    'productType': productType,
    'frameNumber': frameNumber,
    'icon': icon.name,
    'plateColor': plateColor.name,
    'kmstand': kmstand,
    'invoiceId': invoiceId,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Vehicle.fromMap(String id, Map<String, dynamic> map) => Vehicle(
    id: id,
    phone: map['phone'] ?? '',
    // 'ownerName' is what the name was stored under before the phone
    // number became the primary field.
    name: map['name'] ?? map['ownerName'] ?? '',
    kind: VehicleKind.fromName(map['kind']),
    plate: map['plate'] ?? '',
    productType: map['productType'] ?? '',
    frameNumber: map['frameNumber'] ?? '',
    icon: RecordIcon.fromName(map['icon']),
    plateColor: PlateColor.fromName(map['plateColor']),
    kmstand: map['kmstand'] ?? '',
    invoiceId: map['invoiceId'] ?? '',
    createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
  );

  Vehicle copyWith({
    String? phone,
    String? name,
    String? plate,
    String? productType,
    String? frameNumber,
    RecordIcon? icon,
    PlateColor? plateColor,
    String? kmstand,
    String? invoiceId,
  }) => Vehicle(
    id: id,
    phone: phone ?? this.phone,
    name: name ?? this.name,
    kind: kind,
    plate: plate ?? this.plate,
    productType: productType ?? this.productType,
    frameNumber: frameNumber ?? this.frameNumber,
    icon: icon ?? this.icon,
    plateColor: plateColor ?? this.plateColor,
    kmstand: kmstand ?? this.kmstand,
    invoiceId: invoiceId ?? this.invoiceId,
    createdAt: createdAt,
  );
}
