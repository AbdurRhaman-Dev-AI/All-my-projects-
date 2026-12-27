class SchoolProfile {
  const SchoolProfile({
    this.id = 1,
    required this.nameBn,
    required this.nameEn,
    this.address = '',
    this.eiin = '',
    this.logoPath,
    this.classTeacherLabelBn = 'শ্রেণি শিক্ষক',
    this.classTeacherLabelEn = 'Class Teacher',
    this.headTeacherLabelBn = 'প্রধান শিক্ষক',
    this.headTeacherLabelEn = 'Head Teacher',
  });

  final int id;
  final String nameBn;
  final String nameEn;
  final String address;
  final String eiin;
  final String? logoPath;
  final String classTeacherLabelBn;
  final String classTeacherLabelEn;
  final String headTeacherLabelBn;
  final String headTeacherLabelEn;

  String displayName(bool isBn) {
    if (isBn) return nameBn.trim().isNotEmpty ? nameBn : nameEn;
    return nameEn.trim().isNotEmpty ? nameEn : nameBn;
  }

  String classTeacherLabel(bool isBn) =>
      isBn ? classTeacherLabelBn : classTeacherLabelEn;

  String headTeacherLabel(bool isBn) =>
      isBn ? headTeacherLabelBn : headTeacherLabelEn;

  SchoolProfile copyWith({
    int? id,
    String? nameBn,
    String? nameEn,
    String? address,
    String? eiin,
    String? logoPath,
    bool clearLogo = false,
    String? classTeacherLabelBn,
    String? classTeacherLabelEn,
    String? headTeacherLabelBn,
    String? headTeacherLabelEn,
  }) {
    return SchoolProfile(
      id: id ?? this.id,
      nameBn: nameBn ?? this.nameBn,
      nameEn: nameEn ?? this.nameEn,
      address: address ?? this.address,
      eiin: eiin ?? this.eiin,
      logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
      classTeacherLabelBn: classTeacherLabelBn ?? this.classTeacherLabelBn,
      classTeacherLabelEn: classTeacherLabelEn ?? this.classTeacherLabelEn,
      headTeacherLabelBn: headTeacherLabelBn ?? this.headTeacherLabelBn,
      headTeacherLabelEn: headTeacherLabelEn ?? this.headTeacherLabelEn,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'name_bn': nameBn,
        'name_en': nameEn,
        'address': address,
        'eiin': eiin,
        'logo_path': logoPath,
        'class_teacher_label_bn': classTeacherLabelBn,
        'class_teacher_label_en': classTeacherLabelEn,
        'head_teacher_label_bn': headTeacherLabelBn,
        'head_teacher_label_en': headTeacherLabelEn,
      };

  factory SchoolProfile.fromMap(Map<String, Object?> map) => SchoolProfile(
        id: (map['id'] as int?) ?? 1,
        nameBn: (map['name_bn'] as String?) ?? 'আদর্শ প্রাথমিক বিদ্যালয়',
        nameEn: (map['name_en'] as String?) ?? 'Model Primary School',
        address: (map['address'] as String?) ?? '',
        eiin: (map['eiin'] as String?) ?? '',
        logoPath: map['logo_path'] as String?,
        classTeacherLabelBn:
            (map['class_teacher_label_bn'] as String?) ?? 'শ্রেণি শিক্ষক',
        classTeacherLabelEn:
            (map['class_teacher_label_en'] as String?) ?? 'Class Teacher',
        headTeacherLabelBn:
            (map['head_teacher_label_bn'] as String?) ?? 'প্রধান শিক্ষক',
        headTeacherLabelEn:
            (map['head_teacher_label_en'] as String?) ?? 'Head Teacher',
      );
}
