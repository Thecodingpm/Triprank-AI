import 'package:purchases_flutter/purchases_flutter.dart';

/// Resolves exactly the selected billing period. Never substitutes another plan.
Package? packageForPlan(Offerings? offerings, String plan) {
  final type = switch (plan) {
    'annual' => PackageType.annual,
    'weekly' => PackageType.weekly,
    'monthly' => PackageType.monthly,
    _ => null,
  };
  if (type == null) return null;
  return offerings?.current?.availablePackages
      .where((package) => package.packageType == type)
      .firstOrNull;
}

/// The paywall's second plan: weekly when the current offering has it,
/// otherwise monthly (e.g. a store where the weekly product isn't live yet).
String secondaryPlanFor(Offerings? offerings) =>
    packageForPlan(offerings, 'weekly') != null ? 'weekly' : 'monthly';
