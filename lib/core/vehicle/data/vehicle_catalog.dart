class VehicleMakeInfo {
  final String make;
  final String emoji;
  final List<String> popularModels;

  const VehicleMakeInfo({
    required this.make,
    required this.emoji,
    required this.popularModels,
  });
}

class VehicleCatalog {
  static const List<VehicleMakeInfo> makes = [
    VehicleMakeInfo(
      make: 'BMW',
      emoji: '🏎️',
      popularModels: [
        'M4 Competition',
        'M3 Competition',
        'M2',
        'M5',
        'M340i',
        '330i',
        '440i Gran Coupe',
        'M8 Competition',
        'X3 M',
        'X5 M',
        'Z4 M40i',
      ],
    ),
    VehicleMakeInfo(
      make: 'Porsche',
      emoji: '🏁',
      popularModels: [
        '911 GT3',
        '911 Carrera S',
        '911 Turbo S',
        '718 Cayman GT4',
        '718 Boxster GTS',
        'Taycan Turbo',
        'Macan GTS',
        'Panamera GTS',
      ],
    ),
    VehicleMakeInfo(
      make: 'Mercedes-AMG',
      emoji: '⚡',
      popularModels: [
        'C63 AMG',
        'A45 S AMG',
        'E63 S AMG',
        'AMG GT Coupe',
        'CLA 45 AMG',
        'C43 AMG',
        'G63 AMG',
        'SL 63 AMG',
      ],
    ),
    VehicleMakeInfo(
      make: 'Audi',
      emoji: '🚀',
      popularModels: [
        'RS3 Sedan',
        'RS6 Avant',
        'RS5 Coupe',
        'S4',
        'S5',
        'R8 V10',
        'TT RS',
        'RS7 Sportback',
        'S3',
      ],
    ),
    VehicleMakeInfo(
      make: 'Ford',
      emoji: '🐎',
      popularModels: [
        'Mustang GT',
        'Mustang Dark Horse',
        'Mustang Shelby GT500',
        'Mustang Mach 1',
        'Focus RS',
        'Fiesta ST',
        'F-150 Raptor',
      ],
    ),
    VehicleMakeInfo(
      make: 'Toyota',
      emoji: '🔥',
      popularModels: [
        'GR Supra 3.0',
        'GR86',
        'GR Yaris',
        'GR Corolla',
        'Camry TRD',
        'Tacoma TRD Pro',
      ],
    ),
    VehicleMakeInfo(
      make: 'Honda',
      emoji: '🏎️',
      popularModels: [
        'Civic Type R (FL5)',
        'Civic Type R (FK8)',
        'Civic Si',
        'S2000',
        'Integra Type S',
        'Accord 2.0T',
      ],
    ),
    VehicleMakeInfo(
      make: 'Nissan',
      emoji: '⚡',
      popularModels: [
        'GT-R Nismo (R35)',
        'GT-R Premium',
        'Z (400Z)',
        '370Z Nismo',
        '350Z',
        'Skyline GT-R',
      ],
    ),
    VehicleMakeInfo(
      make: 'Chevrolet',
      emoji: '🏁',
      popularModels: [
        'Corvette C8 Stingray',
        'Corvette C8 Z06',
        'Camaro ZL1',
        'Camaro SS',
        'Silverado RST',
      ],
    ),
    VehicleMakeInfo(
      make: 'Volkswagen',
      emoji: '🏎️',
      popularModels: [
        'Golf R',
        'Golf GTI',
        'Scirocco R',
        'Jetta GLI',
        'Arteon R',
      ],
    ),
    VehicleMakeInfo(
      make: 'Subaru',
      emoji: '💙',
      popularModels: ['WRX STI', 'WRX', 'BRZ', 'Forester XT'],
    ),
    VehicleMakeInfo(
      make: 'Tesla',
      emoji: '⚡',
      popularModels: [
        'Model 3 Performance',
        'Model S Plaid',
        'Model Y Performance',
        'Cybertruck Cyberbeast',
      ],
    ),
    VehicleMakeInfo(
      make: 'Hyundai',
      emoji: '🏁',
      popularModels: ['Elantra N', 'i30 N', 'Ioniq 5 N', 'Veloster N'],
    ),
    VehicleMakeInfo(
      make: 'Mazda',
      emoji: '🏎️',
      popularModels: [
        'MX-5 Miata RF',
        'MX-5 Miata Club',
        'RX-7 FD',
        'Mazda 3 Turbo',
      ],
    ),
    VehicleMakeInfo(
      make: 'Dodge',
      emoji: '🔥',
      popularModels: [
        'Challenger SRT Hellcat',
        'Charger Scat Pack 392',
        'Viper GTS',
        'Durango SRT Hellcat',
      ],
    ),
    VehicleMakeInfo(
      make: 'Ferrari',
      emoji: '🐎',
      popularModels: [
        '458 Italia',
        '488 GTB',
        'F8 Tributo',
        '296 GTB',
        'SF90 Stradale',
      ],
    ),
    VehicleMakeInfo(
      make: 'Lamborghini',
      emoji: '🐂',
      popularModels: [
        'Huracan EVO',
        'Huracan STO',
        'Urus Performante',
        'Aventador SVJ',
      ],
    ),
    VehicleMakeInfo(
      make: 'McLaren',
      emoji: '🚀',
      popularModels: ['720S', '570S', 'Artura', '765LT'],
    ),
  ];

  static List<int> get recentYears {
    final currentYear = DateTime.now().year + 1;
    return List.generate(35, (index) => currentYear - index);
  }
}
