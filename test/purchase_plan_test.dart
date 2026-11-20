import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:trip_pulse_ai/services/revenue_cat/purchase_plan.dart';
Package pkg(PackageType type) => Package(type.name,type,
  StoreProduct(type.name,'','',10,r'$10','USD'),const PresentedOfferingContext('main',null,null));
Offerings offering(List<Package> packages) => Offerings({},current:Offering('main','',{},packages));
void main() {
  test('monthly never falls back to annual or lifetime', () {
    expect(packageForPlan(offering([pkg(PackageType.annual),pkg(PackageType.lifetime)]),'monthly'),isNull);
  });
  test('annual never falls back to lifetime or monthly', () {
    expect(packageForPlan(offering([pkg(PackageType.monthly),pkg(PackageType.lifetime)]),'annual'),isNull);
  });
  test('selected package preserves exact store product and period', () {
    final monthly=pkg(PackageType.monthly), annual=pkg(PackageType.annual);
    final offers=offering([monthly,annual]);
    expect(packageForPlan(offers,'monthly'),same(monthly));
    expect(packageForPlan(offers,'annual'),same(annual));
    expect(packageForPlan(offers,'unknown'),isNull);
    expect(packageForPlan(null,'monthly'),isNull);
  });
  test('weekly resolves exactly and never falls back', () {
    final weekly=pkg(PackageType.weekly);
    expect(packageForPlan(offering([weekly,pkg(PackageType.annual)]),'weekly'),same(weekly));
    expect(packageForPlan(offering([pkg(PackageType.monthly)]),'weekly'),isNull);
  });
  test('secondary plan is weekly when offered, otherwise monthly', () {
    expect(secondaryPlanFor(offering([pkg(PackageType.annual),pkg(PackageType.weekly),pkg(PackageType.monthly)])),'weekly');
    expect(secondaryPlanFor(offering([pkg(PackageType.annual),pkg(PackageType.monthly)])),'monthly');
    expect(secondaryPlanFor(null),'monthly');
  });
}
