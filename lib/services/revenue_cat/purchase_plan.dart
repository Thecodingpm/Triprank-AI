import 'package:purchases_flutter/purchases_flutter.dart';

/// Resolves exactly the selected billing period. Never substitutes another plan.
Package? packageForPlan(Offerings? offerings, String plan) {
  final type = switch (plan) {
    'annual' => PackageType.annual,
    'monthly' => PackageType.monthly,
    _ => null,
  };
  if (type == null) return null;
  return offerings?.current?.availablePackages
      .where((package) => package.packageType == type)
      .firstOrNull;
}
