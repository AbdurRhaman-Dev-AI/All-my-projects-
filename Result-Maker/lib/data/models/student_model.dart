class StudentModel {
  const StudentModel({
    this.id,
    required this.name,
    required this.rollNumber,
    required this.className,
    required this.section,
    required this.academicYear,
    this.studentIdCode,
    this.photoPath,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final int rollNumber;
  final String className;
  final String section;
  final int academicYear;
  final String? studentIdCode;
  final String? photoPath;
  final String createdAt;

  StudentModel copyWith({
    int? id,
    String? name,
    int? rollNumber,
    String? className,
    String? section,
    int? academicYear,
    String? studentIdCode,
    bool clearStudentIdCode = false,
    String? photoPath,
    bool clearPhotoPath = false,
    String? createdAt,
  }) {
    return StudentModel(
      id: id ?? this.id,
      name: name ?? this.name,
      rollNumber: rollNumber ?? this.rollNumber,
      className: className ?? this.className,
      section: section ?? this.section,
      academicYear: academicYear ?? this.academicYear,
      studentIdCode:
          clearStudentIdCode ? null : (studentIdCode ?? this.studentIdCode),
      photoPath: clearPhotoPath ? null : (photoPath ?? this.photoPath),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'roll_number': rollNumber,
        'class_name': className,
        'section': section,
        'academic_year': academicYear,
        'student_id_code': studentIdCode,
        'photo_path': photoPath,
        'created_at': createdAt,
      };

  factory StudentModel.fromMap(Map<String, Object?> map) => StudentModel(
        id: map['id'] as int?,
        name: (map['name'] as String?) ?? '',
        rollNumber: (map['roll_number'] as int?) ?? 0,
        className: (map['class_name'] as String?) ?? 'Class 1',
        section: (map['section'] as String?) ?? 'A',
        academicYear: (map['academic_year'] as int?) ?? DateTime.now().year,
        studentIdCode: map['student_id_code'] as String?,
        photoPath: map['photo_path'] as String?,
        createdAt:
            (map['created_at'] as String?) ?? DateTime.now().toIso8601String(),
      );
}
