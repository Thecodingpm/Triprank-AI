import 'package:equatable/equatable.dart';

class Vehicle extends Equatable {
  final String make;
  final String model;
  final int year;
  final String category;
  final String emoji;

  final String? nickname;

  const Vehicle({
    required this.make,
    required this.model,
    required this.year,
    this.category = 'Sports / Coupe',
    this.emoji = '🏎️',
    this.nickname,
  });

  String get fullName => '$year $make $model'.trim();
  String get shortName => '$make $model'.trim();

  bool get isEmpty {
    final cleanMake = make.trim();
    final cleanModel = model.trim();
    if (cleanMake.isEmpty && cleanModel.isEmpty) return true;
    if (cleanMake.isEmpty &&
        (int.tryParse(cleanModel) != null ||
            cleanModel == '2024' ||
            cleanModel == '2025' ||
            cleanModel == '2026')) {
      return true;
    }
    return false;
  }

  bool get isNotEmpty => !isEmpty;

  Vehicle copyWith({
    String? make,
    String? model,
    int? year,
    String? category,
    String? emoji,
    String? nickname,
  }) {
    return Vehicle(
      make: make ?? this.make,
      model: model ?? this.model,
      year: year ?? this.year,
      category: category ?? this.category,
      emoji: emoji ?? this.emoji,
      nickname: nickname ?? this.nickname,
    );
  }

  Map<String, dynamic> toMap() => {
    'make': make,
    'model': model,
    'year': year,
    'category': category,
    'emoji': emoji,
    'fullName': fullName,
    if (nickname != null && nickname!.isNotEmpty) 'nickname': nickname,
  };

  factory Vehicle.fromMap(Map<String, dynamic> map) => Vehicle(
    make: map['make'] as String? ?? '',
    model: map['model'] as String? ?? '',
    year: (map['year'] as num?)?.toInt() ?? DateTime.now().year,
    category: map['category'] as String? ?? 'Sports / Coupe',
    emoji: map['emoji'] as String? ?? '🏎️',
    nickname: map['nickname'] as String?,
  );

  static const empty = Vehicle(
    make: '',
    model: '',
    year: 2024,
    category: '',
    emoji: '🚘',
  );

  @override
  List<Object?> get props => [make, model, year, category, emoji, nickname];
}
