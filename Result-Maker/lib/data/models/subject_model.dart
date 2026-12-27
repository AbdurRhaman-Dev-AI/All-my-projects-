class SubjectModel {
  const SubjectModel({
    this.id,
    required this.nameBn,
    required this.nameEn,
    this.monthlyMax = 20,
    this.termMax = 80,
    this.passPercentage = 33,
    this.sortOrder = 0,
    this.isArchived = false,
  });

  final int? id;
  final String nameBn;
  final String nameEn;
  final double monthlyMax;
  final double termMax;
  final double passPercentage;
  final int sortOrder;
  final bool isArchived;

  double get combinedTermMax => monthlyMax + termMax;
  double get finalMax => combinedTermMax * 3;

  String displayName(bool isBn) {
    if (isBn) return nameBn.trim().isNotEmpty ? nameBn : nameEn;
    return nameEn.trim().isNotEmpty ? nameEn : nameBn;
  }

  SubjectModel copyWith({
    int? id,
    String? nameBn,
    String? nameEn,
    double? monthlyMax,
    double? termMax,
    double? passPercentage,
    int? sortOrder,
    bool? isArchived,
  }) {
    return SubjectModel(
      id: id ?? this.id,
      nameBn: nameBn ?? this.nameBn,
      nameEn: nameEn ?? this.nameEn,
      monthlyMax: monthlyMax ?? this.monthlyMax,
      termMax: termMax ?? this.termMax,
      passPercentage: passPercentage ?? this.passPercentage,
      sortOrder: sortOrder ?? this.sortOrder,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name_bn': nameBn,
        'name_en': nameEn,
        'monthly_max': monthlyMax,
        'term_max': termMax,
        'pass_percentage': passPercentage,
        'sort_order': sortOrder,
        'is_archived': isArchived ? 1 : 0,
      };

  factory SubjectModel.fromMap(Map<String, Object?> map) => SubjectModel(
        id: map['id'] as int?,
        nameBn: (map['name_bn'] as String?) ?? '',
        nameEn: (map['name_en'] as String?) ?? '',
        monthlyMax: ((map['monthly_max'] as num?) ?? 20).toDouble(),
        termMax: ((map['term_max'] as num?) ?? 80).toDouble(),
        passPercentage: ((map['pass_percentage'] as num?) ?? 33).toDouble(),
        sortOrder: (map['sort_order'] as int?) ?? 0,
        isArchived: ((map['is_archived'] as int?) ?? 0) == 1,
      );
}
