class BusinessInfo {
  final String id;
  final String name;
  final String address;
  final String city;
  final String state;
  final String zip;
  final String country;
  final String phone;
  final String kvk;
  final String iban;
  final String website;
  final String? logoBase64;
  final int nextInvoiceNumber;

  /// Quotes run their own sequence, so an offerte never consumes an invoice
  /// number and leaves a gap in the Facturen tab.
  final int nextQuoteNumber;
  final String currency;
  final double defaultTaxRate;
  final String invoicePrefix;
  final String quotePrefix;
  final String? defaultNotes;
  final String emailTemplate;
  final List<String> favoriteCategories;
  final List<String> categoryOrder;

  /// Manual sub-category order, as `'<category>::<sub>'` keys across all
  /// categories. Sub-categories missing here sort alphabetically after.
  final List<String> subCategoryOrder;
  final String themeMode;

  /// How much the Voorraad's −/+ buttons take off or add per tap.
  final double stockStep;

  /// The steps offered in Instellingen.
  static const stockSteps = [0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0];

  const BusinessInfo({
    required this.id,
    required this.name,
    this.address = '',
    this.city = '',
    this.state = '',
    this.zip = '',
    this.country = '',
    this.phone = '',
    this.kvk = '',
    this.iban = '',
    this.website = '',
    this.logoBase64,
    this.nextInvoiceNumber = 1,
    this.nextQuoteNumber = 1,
    this.currency = '€',
    this.defaultTaxRate = 21.0,
    this.invoicePrefix = 'F',
    this.quotePrefix = 'OFF',
    this.defaultNotes,
    this.emailTemplate = kDefaultEmailTemplate,
    this.favoriteCategories = const [],
    this.categoryOrder = const [],
    this.subCategoryOrder = const [],
    this.themeMode = 'system',
    this.stockStep = 1,
  });

  static const kDefaultEmailTemplate =
      'Beste {naam},\n\n'
      'Bijgevoegd vindt u factuur {factuur_nummer} {voertuig_info}.\n\n'
      'Heeft u vragen over deze factuur? Neem dan gerust contact met ons op.\n\n'
      'Met vriendelijke groet,\n'
      '{bedrijfsnaam}';

  String get formattedAddress {
    final parts = [
      address,
      city,
      state,
      zip,
      country,
    ].where((s) => s.isNotEmpty).toList();
    return parts.join(', ');
  }

  String invoiceNumberFormatted(int number) =>
      '$invoicePrefix-${number.toString().padLeft(4, '0')}';

  Map<String, dynamic> toMap() => {
    'name': name,
    'address': address,
    'city': city,
    'state': state,
    'zip': zip,
    'country': country,
    'phone': phone,
    'kvk': kvk,
    'iban': iban,
    'website': website,
    'logoBase64': logoBase64,
    'nextInvoiceNumber': nextInvoiceNumber,
    'nextQuoteNumber': nextQuoteNumber,
    'currency': currency,
    'defaultTaxRate': defaultTaxRate,
    'invoicePrefix': invoicePrefix,
    'quotePrefix': quotePrefix,
    'defaultNotes': defaultNotes,
    'emailTemplate': emailTemplate,
    'favoriteCategories': favoriteCategories,
    'categoryOrder': categoryOrder,
    'subCategoryOrder': subCategoryOrder,
    'themeMode': themeMode,
    'stockStep': stockStep,
  };

  factory BusinessInfo.fromMap(String id, Map<String, dynamic> map) =>
      BusinessInfo(
        id: id,
        name: map['name'] ?? '',
        address: map['address'] ?? '',
        city: map['city'] ?? '',
        state: map['state'] ?? '',
        zip: map['zip'] ?? '',
        country: map['country'] ?? '',
        phone: map['phone'] ?? '',
        kvk: map['kvk'] ?? map['email'] ?? '',
        iban: map['iban'] ?? '',
        website: map['website'] ?? '',
        logoBase64: map['logoBase64'],
        nextInvoiceNumber: map['nextInvoiceNumber'] ?? 1,
        nextQuoteNumber: map['nextQuoteNumber'] ?? 1,
        currency: map['currency'] ?? '€',
        defaultTaxRate: (map['defaultTaxRate'] ?? 21.0).toDouble(),
        invoicePrefix: map['invoicePrefix'] ?? 'F',
        quotePrefix: map['quotePrefix'] ?? 'OFF',
        defaultNotes: map['defaultNotes'],
        emailTemplate: map['emailTemplate'] ?? kDefaultEmailTemplate,
        favoriteCategories: List<String>.from(map['favoriteCategories'] ?? []),
        categoryOrder: List<String>.from(map['categoryOrder'] ?? []),
        subCategoryOrder: List<String>.from(map['subCategoryOrder'] ?? []),
        themeMode: map['themeMode'] ?? 'system',
        stockStep: (map['stockStep'] as num?)?.toDouble() ?? 1,
      );

  BusinessInfo copyWith({
    String? name,
    String? address,
    String? city,
    String? state,
    String? zip,
    String? country,
    String? phone,
    String? kvk,
    String? iban,
    String? website,
    String? logoBase64,
    bool clearLogo = false,
    int? nextInvoiceNumber,
    int? nextQuoteNumber,
    String? currency,
    double? defaultTaxRate,
    String? invoicePrefix,
    String? quotePrefix,
    String? defaultNotes,
    String? emailTemplate,
    List<String>? favoriteCategories,
    List<String>? categoryOrder,
    List<String>? subCategoryOrder,
    String? themeMode,
    double? stockStep,
  }) => BusinessInfo(
    id: id,
    name: name ?? this.name,
    address: address ?? this.address,
    city: city ?? this.city,
    state: state ?? this.state,
    zip: zip ?? this.zip,
    country: country ?? this.country,
    phone: phone ?? this.phone,
    kvk: kvk ?? this.kvk,
    iban: iban ?? this.iban,
    website: website ?? this.website,
    logoBase64: clearLogo ? null : (logoBase64 ?? this.logoBase64),
    nextInvoiceNumber: nextInvoiceNumber ?? this.nextInvoiceNumber,
    nextQuoteNumber: nextQuoteNumber ?? this.nextQuoteNumber,
    currency: currency ?? this.currency,
    defaultTaxRate: defaultTaxRate ?? this.defaultTaxRate,
    invoicePrefix: invoicePrefix ?? this.invoicePrefix,
    quotePrefix: quotePrefix ?? this.quotePrefix,
    defaultNotes: defaultNotes ?? this.defaultNotes,
    emailTemplate: emailTemplate ?? this.emailTemplate,
    favoriteCategories: favoriteCategories ?? this.favoriteCategories,
    categoryOrder: categoryOrder ?? this.categoryOrder,
    subCategoryOrder: subCategoryOrder ?? this.subCategoryOrder,
    themeMode: themeMode ?? this.themeMode,
    stockStep: stockStep ?? this.stockStep,
  );
}
