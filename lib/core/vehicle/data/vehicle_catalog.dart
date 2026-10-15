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

  static const List<VehicleMakeInfo> bikeMakes = [
    VehicleMakeInfo(
      make: 'Aprilia',
      emoji: '🏍️',
      popularModels: ['RS 660', 'Tuono 660', 'RSV4', 'Tuareg 660', 'Tuono V4', 'RS 457'],
    ),
    VehicleMakeInfo(
      make: 'Ducati',
      emoji: '🏁',
      popularModels: ['Panigale V4', 'Monster', 'Streetfighter V4', 'Hypermotard 698', 'Diavel V4', 'Multistrada V4'],
    ),
    VehicleMakeInfo(
      make: 'Yamaha',
      emoji: '🚀',
      popularModels: ['YZF-R7', 'MT-07', 'MT-09', 'YZF-R1', 'Tenere 700', 'YZF-R3', 'MT-10'],
    ),
    VehicleMakeInfo(
      make: 'Kawasaki',
      emoji: '💚',
      popularModels: ['Ninja 400', 'Ninja ZX-6R', 'Ninja ZX-10R', 'Z900', 'Z650', 'Ninja H2', 'Ninja 650'],
    ),
    VehicleMakeInfo(
      make: 'Honda',
      emoji: '🏎️',
      popularModels: ['CBR600RR', 'CBR1000RR-R', 'CB650R', 'Rebel 500', 'Africa Twin', 'CBR500R'],
    ),
    VehicleMakeInfo(
      make: 'BMW Motorrad',
      emoji: '⚡',
      popularModels: ['S1000RR', 'M1000RR', 'R1250GS', 'R1300GS', 'F900R', 'S1000R'],
    ),
    VehicleMakeInfo(
      make: 'KTM',
      emoji: '🔥',
      popularModels: ['1290 Super Duke R', '890 Duke', '390 Duke', 'RC 390', '890 Adventure'],
    ),
    VehicleMakeInfo(
      make: 'Suzuki',
      emoji: '💙',
      popularModels: ['GSX-R1000', 'GSX-R750', 'GSX-R600', 'Hayabusa', 'GSX-8S', 'SV650'],
    ),
    VehicleMakeInfo(
      make: 'Triumph',
      emoji: '🏁',
      popularModels: ['Street Triple 765', 'Speed Triple 1200', 'Daytona 660', 'Bonneville T120'],
    ),
    VehicleMakeInfo(
      make: 'Harley-Davidson',
      emoji: '🐎',
      popularModels: ['Sportster S', 'Iron 883', 'Street Glide', 'Fat Boy', 'Pan America 1250'],
    ),
    VehicleMakeInfo(
      make: 'Royal Enfield',
      emoji: '🏍️',
      popularModels: ['Continental GT 650', 'Interceptor 650', 'Hunter 350', 'Himalayan 450'],
    ),
  ];

  static List<VehicleMakeInfo> getMakesForType(String vehicleType) {
    final lower = vehicleType.toLowerCase();
    if (lower == 'motorbike' || lower == 'bike' || lower == 'motorcycle') {
      return bikeMakes;
    }
    return makes;
  }

  static List<int> get recentYears {
    final currentYear = DateTime.now().year + 1;
    return List.generate(35, (index) => currentYear - index);
  }
}
